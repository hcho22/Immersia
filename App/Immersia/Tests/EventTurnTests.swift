import FilmDomain
import ImmersiaServer
import SwiftUI
import Synchronization
import XCTest
@testable import Immersia

/// A Group Film's page left open when the event opens, ends shooting or reveals (v2 PRD V2-FR-31, V2-FR-38;
/// Evidence/NativeApp/event-page-turns-138.md): it asks the server at that moment and shows what pulling it down shows,
/// and only the server's answer turns it. The waits are the tests' own and the server's clock is moved instead, so no
/// test waits for a turn.
@MainActor
final class EventTurnTests: XCTestCase {
    /// The stand-in server behind a connection the test takes away or holds an answer on. A question its task gave up on
    /// fails, as URLSession's do.
    private final class Connection: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let offline = Mutex(false)
        let held = Mutex<String?>(nil)
        let asked = Mutex<[String]>([])
        let answered = Mutex<[String]>([])
        init(_ server: DebugHostingServer) { self.server = server }

        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            asked.withLock { $0.append(path) }
            if offline.withLock({ $0 }) { throw .unreachable }
            while held.withLock({ $0 == path }) {
                // In a task of its own, so that the hold outlasts the asking task's cancellation.
                await Task { try? await Task.sleep(for: .milliseconds(5)) }.value
            }
            if Task.isCancelled { throw .unreachable }
            let reply = try await server.call(kind, path, args)
            answered.withLock { $0.append(path) }
            return reply
        }

        func count(_ path: String) -> Int { asked.withLock { $0.filter { $0.hasPrefix(path) }.count } }
        var total: Int { asked.withLock { $0.count } }
    }

    /// The page's waits, each written down and held until the test lets it pass or the page gives it up.
    @MainActor private final class HeldClock {
        private(set) var waits: [Double] = []
        private var held: [Int: AsyncStream<Void>.Continuation] = [:]
        var waiting: Int { held.count }

        func pause(_ wait: Duration) async throws {
            let id = waits.count
            waits.append(wait / .seconds(1))
            let (ends, passes) = AsyncStream<Void>.makeStream()
            held[id] = passes
            defer { held[id] = nil }
            for await _ in ends { return }
            throw CancellationError()
        }

        func pass() { for passes in held.values { passes.yield() } }
    }

    /// The page as the app shows it: open or closed, in front or away.
    @Observable @MainActor final class Front {
        var open = true
        var phase = ScenePhase.active
    }

    private struct Page: View {
        let front: Front
        let groupFilms: GroupFilms
        let eventID: String

        var body: some View {
            NavigationStack { if front.open { GroupFilmEventView(eventID: eventID) } }
                .environment(\.groupFilms, groupFilms).environment(groupFilms.rolls)
                .environment(\.scenePhase, front.phase)
        }
    }

    private var base: URL!
    private var backend: DebugEventBackend!
    private var connection: Connection!
    private var groupFilms: GroupFilms!
    private var window: UIWindow?

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appending(path: "EventTurnTests-\(UUID().uuidString)")
        UIView.setAnimationsEnabled(false)
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        UIView.setAnimationsEnabled(true)
        DebugEventBackend.clockAhead.withLock { $0 = 0 }
        try? FileManager.default.removeItem(at: base)
    }

    /// A phone and the one event in `scenario`, which hosts it when `host` is set and has joined it otherwise.
    private func enter(_ scenario: String, host: Bool = false) async throws -> String {
        let server = DebugHostingServer(accountName: host ? "Maya" : nil)
        backend = DebugEventBackend()
        backend.seedOpenEvent(code: DebugGroupFilms.openCode, state: scenario)
        server.events = backend
        server.rolls = DebugRollBackend(onSale: true, events: { server.events })
        connection = Connection(server)
        let hosting = HostingSession(signIn: DebugHostSignIn(server: server, signedIn: host), functions: connection,
                                     defaults: UserDefaults(suiteName: "EventTurnTests-\(UUID().uuidString)")!)
        await hosting.refresh()
        // As `GroupFilmsSetup` makes them, but with a camera that asks no permission.
        let folder = base.appending(path: UUID().uuidString), rollsRoot = folder.appending(path: "Rolls")
        let rolls = try JournalModel(root: rollsRoot, trialStore: NoTrialStore(), cameraAuthorizer: SyntheticCamera(granted: false),
                                     subscriptions: nil)
        groupFilms = GroupFilms(server: EventServer(functions: connection), hosting: hosting, rolls: rolls, rollsRoot: rollsRoot,
                                queue: try UploadQueue(directory: folder.appending(path: "Uploads")),
                                albumCopies: AlbumCopies(directory: folder.appending(path: "Album")) { true },
                                folder: GroupFilmsFolder(url: folder, isShared: false), identities: MemoryGuestIdentityStore(),
                                joinHost: DebugGroupFilms.joinHost, supportAddress: nil, functions: connection)
        if host {
            await groupFilms.refresh()
            await groupFilms.sync("event-open")   // Brings the code the Host takes a Roll with.
            await groupFilms.takeHostRoll("event-open")
        } else {
            _ = await groupFilms.join(code: DebugGroupFilms.openCode, guestName: "Jo")
        }
        XCTAssertNotNil(groupFilms.place("event-open")?.rollFilmID, groupFilms.notice ?? "")
        return "event-open"
    }

    /// Opens the event's page on a clock the test holds, and returns once it has asked what opening it asks and waits.
    private func open(_ eventID: String, on clock: HeldClock, front: Front = Front()) async throws {
        groupFilms.pause = clock.pause
        let window = UIWindow(windowScene: try await hostWindowScene())
        window.rootViewController = UIHostingController(rootView: Page(front: front, groupFilms: groupFilms, eventID: eventID))
        window.makeKeyAndVisible()
        self.window = window
        let views = connection.count("joining:memberView")
        try await waitUntil("the page has asked and waits") { connection.count("joining:memberView") > views && clock.waiting == 1 }
    }

    private func moveServer(to date: Date) {
        DebugEventBackend.clockAhead.withLock { $0 = date.timeIntervalSinceNow }
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Waited 30 seconds until \(what)")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    // MARK: The page

    /// "No question while the page is closed or the app is away ... Count the requests of a page left open for an hour
    /// before the reveal: none beyond today's", and "a page open at the reveal shows what pulling it down shows".
    func testAPageLeftOpenForTheLastHourAsksOnlyAtTheRevealAndThenShowsTheAlbum() async throws {
        let eventID = try await enter("ended"), clock = HeldClock()
        let before = connection.total
        try await open(eventID, on: clock)
        let reveal = try XCTUnwrap(groupFilms.place(eventID)?.summary.revealsAt)
        XCTAssertEqual(connection.total - before, 2, "Opening the page asks for the standing and the member's view, as it did")
        XCTAssertEqual(try XCTUnwrap(clock.waits.first), 3_600, accuracy: 30, "The event reveals an hour after it is joined")

        moveServer(to: reveal)
        clock.pass()
        try await waitUntil("the album is asked for") { connection.count("reads:album") == 1 }
        XCTAssertEqual(groupFilms.place(eventID)?.summary.phase, .revealed)
        XCTAssertEqual(connection.total - before, 5, "The turn asks what a pull asks, and the album comes once")
        XCTAssertEqual(clock.waiting, 0, "Nothing is left to wait for after the reveal")
        XCTAssertEqual(clock.waits.count, 1)
    }

    /// "Start again when any of the three times changes": the Host brings the End Time forward and puts it back.
    func testTheWaitFollowsAnEndTimeTheHostMoves() async throws {
        let eventID = try await enter("open", host: true), clock = HeldClock()
        try await open(eventID, on: clock)
        XCTAssertEqual(try XCTUnwrap(clock.waits.last), 6 * 3_600, accuracy: 30)
        for hours in [1.0, 8] {
            let moves = clock.waits.count
            let moved = await groupFilms.updateTimes(eventID, start: nil, endsAt: .now.addingTimeInterval(hours * 3_600), revealDelay: nil)
            XCTAssertTrue(moved, groupFilms.notice ?? "")
            try await waitUntil("the page waits for the new End Time") { clock.waits.count > moves && clock.waiting == 1 }
            XCTAssertEqual(try XCTUnwrap(clock.waits.last), hours * 3_600, accuracy: 30)
        }
    }

    /// "No question while the page is closed or the app is away, no timer left behind", and none under the shooting
    /// screen, which ends shooting itself.
    func testThePageWaitsOnlyWhileItIsInFront() async throws {
        let eventID = try await enter("open"), clock = HeldClock(), front = Front()
        try await open(eventID, on: clock, front: front)
        front.phase = .inactive
        try await waitUntil("a page whose app is away waits for nothing") { clock.waiting == 0 }
        front.phase = .active
        try await waitUntil("a page back in front waits again") { clock.waiting == 1 }
        front.open = false
        try await waitUntil("a closed page waits for nothing") { clock.waiting == 0 }

        groupFilms.shootOnArrival = eventID
        front.open = true
        let root = window?.rootViewController
        try await waitUntil("the shooting screen covers the page") {
            root?.presentedViewController?.view.window != nil && root?.presentedViewController?.isBeingPresented == false
        }
        try await waitUntil("a page under the shooting screen waits for nothing") { clock.waiting == 0 }
        root?.dismiss(animated: false)
        try await waitUntil("the page waits again once the camera closes") { clock.waiting == 1 }
    }

    /// "No lost scroll place": the Host has scrolled down to their guests as shooting ends, and again at the reveal.
    func testThePageStaysWhereItWasScrolledToThroughTwoTurns() async throws {
        let eventID = try await enter("open", host: true), clock = HeldClock()
        for number in 1...20 { _ = backend.seedMember(of: eventID, guest: .make(), name: "Guest \(number)") }
        try await open(eventID, on: clock)
        let page = try XCTUnwrap(window?.rootViewController?.view), list = try XCTUnwrap(Self.scrollView(in: page))
        try await waitUntil("the page lists its guests") { list.contentSize.height > list.bounds.height + 700 }
        list.contentOffset.y = 400
        for (turn, phase) in [(\EventSummary.endsAt, EventPhase.ended), (\.revealsAt, .revealed)] {
            let height = list.contentSize.height
            moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary[keyPath: turn]))
            clock.pass()
            try await waitUntil("the page shows \(phase)") {
                groupFilms.place(eventID)?.summary.phase == phase && list.contentSize.height != height
            }
            XCTAssertEqual(list.contentOffset.y, 400, "\(phase)")
        }
    }

    /// "No sheet or alert closed": the Host is buying Rolls as shooting ends, which takes the sheet's button off the
    /// page. The Host's section starts with the sheet up, since a hosted test cannot press that button.
    func testTheRollsSheetStaysUpAsShootingEnds() async throws {
        let eventID = try await enter("open", host: true)
        let shop = RollShop(hosting: groupFilms.hosting, functions: connection, store: DebugRollStore(scenario: "onSale"),
                            subscriptionProductIDs: [], supportAddress: nil)
        let window = UIWindow(windowScene: try await hostWindowScene())
        let root = UIHostingController(rootView: GroupHostSection(eventID: eventID, buyingRolls: true)
            .environment(\.groupFilms, groupFilms).environment(\.rollShop, shop))
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window
        try await waitUntil("the Rolls sheet is up") { root.presentedViewController?.view.window != nil }
        let sheet = root.presentedViewController, height = root.sizeThatFits(in: CGSize(width: 402, height: 5_000)).height
        moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary.endsAt))
        await groupFilms.sync(eventID)
        try await waitUntil("the section has taken its controls away") {
            root.sizeThatFits(in: CGSize(width: 402, height: 5_000)).height < height
        }
        XCTAssertTrue(sheet != nil && root.presentedViewController === sheet && sheet?.isBeingDismissed == false)
    }

    // MARK: The questions

    /// "The server alone decides the phase ... a phone set an hour ahead shows nothing early", and "if the phase has not
    /// turned (a phone clock that runs ahead, no answer), ask again after 1, 2, 4 s and so on, at most every 30 s".
    func testAPhoneAheadOfTheServerOrWithoutAnAnswerShowsNothingEarlyAndAsksAgainLessOften() async throws {
        let eventID = try await enter("ended"), reveal = groupFilms.place(eventID)!.summary.revealsAt
        moveServer(to: reveal.addingTimeInterval(-3_600))
        var waits: [Double] = [], phases: [EventPhase?] = []
        let asked = connection.count("joining:standing")
        groupFilms.pause = { [self] wait in
            waits.append(wait / .seconds(1))
            phases.append(groupFilms.place(eventID)?.summary.phase)
            connection.offline.withLock { $0 = (2...4).contains(waits.count) }
            if waits.count == 8 { moveServer(to: reveal) }
            if waits.count > 20 { throw CancellationError() }
        }
        await groupFilms.askAtTheTurn(reveal, of: eventID)
        XCTAssertEqual(waits.dropFirst(), [1, 2, 4, 8, 16, 30, 30])
        XCTAssertEqual(phases, Array(repeating: .ended, count: 8), "Nothing turns before the server says so")
        XCTAssertEqual(connection.count("joining:standing") - asked, 8, "One question for each wait, and none once it has turned")
        XCTAssertEqual(groupFilms.place(eventID)?.summary.phase, .revealed)
    }

    /// "Spread the first question by a random 0.2 to 2 s, so that a whole event does not ask in one instant": the 200
    /// guests an event can have, all on the page at the reveal.
    func testAnEventsGuestsSpreadTheirFirstQuestion() async throws {
        let eventID = try await enter("ended"), reveal = groupFilms.place(eventID)!.summary.revealsAt
        var after: [Double] = []
        groupFilms.pause = { wait in
            after.append(wait / .seconds(1) - reveal.timeIntervalSinceNow)
            throw CancellationError()
        }
        for _ in 1...200 { await groupFilms.askAtTheTurn(reveal, of: eventID) }
        XCTAssertEqual(after.count, 200)
        XCTAssertGreaterThanOrEqual(after.min()!, 0.2)
        XCTAssertLessThan(after.max()!, 2.1)
        XCTAssertLessThan(after.min()!, 0.5)
        XCTAssertGreaterThan(after.max()!, 1.7)
    }

    /// The page's task ends as soon as the first answer turns the event, while the rest of a Host's questions is still
    /// being asked, and "a page open at the reveal shows what pulling it down shows today": the rest is answered too.
    func testAHostsTurnIsLearntWholeThoughTheFirstAnswerEndsThePagesWait() async throws {
        let eventID = try await enter("ended", host: true), reveal = groupFilms.place(eventID)!.summary.revealsAt
        groupFilms.pause = { _ in }
        moveServer(to: reveal)
        connection.held.withLock { $0 = "joining:memberView" }
        connection.answered.withLock { $0 = [] }
        let asked = connection.count("joining:memberView")
        let page = Task { await groupFilms.askAtTheTurn(reveal, of: eventID) }
        try await waitUntil("the Host's answer has turned the event") {
            groupFilms.place(eventID)?.summary.phase == .revealed && connection.count("joining:memberView") > asked
        }
        page.cancel()
        connection.held.withLock { $0 = nil }
        await page.value
        XCTAssertEqual(connection.answered.withLock { $0.filter { $0 == "joining:memberView" }.count }, 1)
    }

    /// An event deleted, or a guest removed, just before the turn: the page asks once, learns it and never asks again.
    func testNothingIsAskedAgainOfADeletedEventOrForARemovedGuest() async throws {
        for (function, arguments) in [("hosting:deleteEvent", ["eventId": "event-open"]),
                                      ("hosting:removeGuest", ["membershipId": "member-1"])] as [(String, [String: JSONValue])] {
            let eventID = try await enter("ended"), reveal = groupFilms.place(eventID)!.summary.revealsAt
            _ = try backend.call(function, arguments, signedIn: true, accountName: "Maya")
            var waits = 0
            groupFilms.pause = { _ in
                waits += 1
                if waits > 3 { throw CancellationError() }
            }
            let asked = connection.count("joining:standing")
            await groupFilms.askAtTheTurn(reveal, of: eventID)
            XCTAssertEqual(waits, 1, function)
            XCTAssertEqual(connection.count("joining:standing") - asked, 1, function)
            XCTAssertNil(groupFilms.place(eventID)?.nextTurn, function)
        }
    }

    // MARK: Reading the page

    private static func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap(scrollView).first
    }
}
