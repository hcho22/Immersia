import FilmDomain
import ImmersiaServer
import StoreKit
import SwiftUI
import Synchronization
import XCTest
@testable import Immersia

/// A Group Film's page left open when the event opens, ends shooting or reveals (v2 PRD V2-FR-31, V2-FR-38;
/// Evidence/NativeApp/event-page-turns-138.md): it asks the server at that moment and shows what pulling it down shows,
/// and only the server's answer turns it. The waits are the tests' own and the server's clock is moved instead, so no
/// test waits for a turn. The shooting screen over the page ends shooting by the iPhone's own clock.
@MainActor
final class EventTurnTests: XCTestCase {
    /// The stand-in server behind a connection the test takes away or holds an answer on. A question its task gave up on
    /// fails, as URLSession's do.
    private final class Connection: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let offline = Mutex(false)
        let failure = Mutex<(path: String, error: ServerError)?>(nil)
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
            if let failure = failure.withLock({ $0 }), failure.path == path { throw failure.error }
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

    /// An iPhone with the shooting screen open, whose time goes on only by the screen's own waits, each as late as iOS may
    /// end one with no tolerance given: by a tenth of its length, up to a minute.
    @MainActor private final class IPhoneLeftOpen {
        /// How long the screen has been open.
        private(set) var open = 0.0
        private let clockSet: (after: Double, by: Double)?
        private let cameraRuns: () -> Bool
        init(clockSet: (after: Double, by: Double)?, cameraRuns: @escaping () -> Bool) {
            (self.clockSet, self.cameraRuns) = (clockSet, cameraRuns)
        }

        /// What its clock shows.
        var now: Date {
            Date(timeIntervalSinceReferenceDate: open + (clockSet.map { open >= $0.after ? $0.by : 0 } ?? 0))
        }

        func pause(_ wait: Duration) async throws {
            while !cameraRuns() { try await Task.sleep(for: .milliseconds(5)) }
            open += wait / .seconds(1) + min(wait / .seconds(10), 60)
        }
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
        let editingName: Bool

        var body: some View {
            NavigationStack { if front.open { GroupFilmEventView(eventID: eventID, editingName: editingName) } }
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
        // The Host's join code asks StoreKit where the app came from. Outside a local StoreKit session a simulator then
        // starts an App Store sign-in that nobody answers, and storekitd, which outlives the test process, answers no
        // question about the app's transactions after it: every StoreKit test that follows runs out of time.
        AppInstall.known = .sandbox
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
                                queue: try UploadQueue(directory: folder.appending(path: "Uploads"), check: PictureCheck.version),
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

    /// Joins the open event on a phone whose camera runs, and returns the Roll's Film.
    private func enterWithACamera() async throws -> UUID {
        let eventID = try await enter("open")
        groupFilms.rolls.capture.setForTesting(standIn: .threeLenses)
        return try XCTUnwrap(groupFilms.place(eventID)?.rollFilmID)
    }

    /// Opens the event's page on a clock the test holds, and returns once it has asked what opening it asks and waits. A
    /// hosted test cannot press the page's buttons, so the page starts with the sheet up where one is to be.
    private func open(_ eventID: String, on clock: HeldClock, front: Front = Front(), editingName: Bool = false) async throws {
        groupFilms.pause = clock.pause
        let window = UIWindow(windowScene: try await hostWindowScene())
        window.rootViewController = UIHostingController(rootView: Page(front: front, groupFilms: groupFilms, eventID: eventID, editingName: editingName))
        window.makeKeyAndVisible()
        self.window = window
        let views = connection.count("joining:memberView")
        try await waitUntil("the page has asked and waits") { connection.count("joining:memberView") > views && clock.waiting == 1 }
    }

    /// Opens the page of a Host with 20 guests, which is over two screens long.
    private func openWithGuests(_ eventID: String, on clock: HeldClock) async throws -> UIScrollView {
        for number in 1...20 { _ = backend.seedMember(of: eventID, guest: .make(), name: "Guest \(number)") }
        try await open(eventID, on: clock)
        let list = try XCTUnwrap(Self.scrollView(in: try XCTUnwrap(window?.rootViewController?.view)))
        try await waitUntil("the page lists its guests") { list.contentSize.height > list.bounds.height + 1_100 }
        return list
    }

    /// The event reveals, and the open page has its album.
    private func reveal(_ eventID: String, on clock: HeldClock) async throws {
        moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary.revealsAt))
        clock.pass()
        try await waitUntil("the album is here") { connection.answered.withLock { $0.contains("reads:album") } }
        try await settle()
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

    /// "The same happens to someone waiting on the page for the event to open": it opens, and waits for its end.
    func testAPageLeftOpenTurnsAsTheEventOpens() async throws {
        let eventID = try await enter("scheduled"), clock = HeldClock()
        try await open(eventID, on: clock)
        let (opens, ends) = try XCTUnwrap(groupFilms.place(eventID).map { ($0.summary.opensAt, $0.summary.endsAt) })
        XCTAssertEqual(try XCTUnwrap(clock.waits.first), opens.timeIntervalSinceNow, accuracy: 30)
        moveServer(to: opens)
        clock.pass()
        try await waitUntil("the page waits for the end") { clock.waits.count == 2 && clock.waiting == 1 }
        XCTAssertEqual(groupFilms.place(eventID)?.summary.phase, .open)
        XCTAssertEqual(clock.waits[1], ends.timeIntervalSinceNow, accuracy: 30, "By this iPhone's clock, which has not moved")
    }

    /// An album that every open page asks for at once can be refused by a busy server, and nobody is to press Try Again
    /// for it: the page asks again by itself, less and less often, only in front, and not once the server has said no.
    func testAnAlbumThatDoesNotComeIsAskedForAgain() async throws {
        let eventID = try await enter("ended"), clock = HeldClock(), front = Front()
        try await open(eventID, on: clock, front: front)
        connection.failure.withLock { $0 = ("reads:album", .failed("Too many concurrent requests")) }
        moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary.revealsAt))
        clock.pass()
        for (tries, wait) in [1.0, 2, 4, 8, 16, 30, 30].enumerated() {
            try await waitUntil("the page waits to ask again") { clock.waits.count == tries + 2 && clock.waiting == 1 }
            XCTAssertEqual(clock.waits.last, wait)
            XCTAssertEqual(connection.count("reads:album"), tries + 1)
            if tries < 6 { clock.pass() }
        }
        front.phase = .background
        try await waitUntil("a page whose app is away asks for nothing") { clock.waiting == 0 }
        connection.failure.withLock { $0 = nil }
        front.phase = .active
        try await waitUntil("a page back in front waits again") { clock.waiting == 1 }
        clock.pass()
        try await waitUntil("the album is here") { connection.answered.withLock { $0.contains("reads:album") } && clock.waiting == 0 }
        XCTAssertEqual(connection.count("reads:album"), 8)

        connection.failure.withLock { $0 = ("reads:album", .refused(.notAMember)) }
        let waits = clock.waits.count
        front.open = false
        try await waitUntil("the page is closed") { Self.scrollView(in: window!) == nil }
        front.open = true
        try await waitUntil("the album is refused") { connection.count("reads:album") == 9 }
        try await settle()
        XCTAssertEqual(clock.waits.count, waits, "The server's no is not asked about again")
    }

    /// "Your Film is ready" shows the first time a member opens the album (V2-FR-38), so not under the sheet of someone who
    /// is changing their name as it reveals.
    func testYourFilmIsReadyWaitsUnderASheet() async throws {
        let eventID = try await enter("ended"), clock = HeldClock()
        try await open(eventID, on: clock, editingName: true)
        let root = try XCTUnwrap(window?.rootViewController)
        try await waitUntil("the name is being changed") { root.presentedViewController?.view.window != nil }
        try await reveal(eventID, on: clock)
        XCTAssertEqual(groupFilms.place(eventID)?.revealSeen, false)
        root.dismiss(animated: false)
        try await waitUntil("it has shown") { groupFilms.place(eventID)?.revealSeen == true }
    }

    /// Nor to a Host who has scrolled away from it, to their guests: it shows once they are back.
    func testYourFilmIsReadyWaitsUntilItIsOnTheScreen() async throws {
        let eventID = try await enter("ended", host: true), clock = HeldClock()
        let list = try await openWithGuests(eventID, on: clock)
        list.contentOffset.y = 1_100
        try await reveal(eventID, on: clock)
        XCTAssertEqual(groupFilms.place(eventID)?.revealSeen, false)
        list.contentOffset.y = -list.adjustedContentInset.top
        try await waitUntil("it has shown") { groupFilms.place(eventID)?.revealSeen == true }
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

    /// "No lost scroll place": what the Host reads is where it was on the screen as shooting ends and as the album comes in
    /// above it, wherever they have scrolled to: their guests, or the event's code. A page at its top stays there.
    func testWhatIsBeingReadStaysWhereItIsThroughTwoTurns() async throws {
        for place in [1_100.0, 420, 0] {
            let eventID = try await enter("open", host: true), clock = HeldClock()
            let list = try await openWithGuests(eventID, on: clock)
            list.contentOffset.y = place - list.adjustedContentInset.top
            try await settle()
            let read = picture()
            for (turn, phase) in [(\EventSummary.endsAt, EventPhase.ended), (\.revealsAt, .revealed)] {
                let height = list.contentSize.height
                moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary[keyPath: turn]))
                clock.pass()
                try await waitUntil("the page shows \(phase)") {
                    groupFilms.place(eventID)?.summary.phase == phase && list.contentSize.height != height
                }
                if phase == .revealed {
                    try await waitUntil("the album is here") { connection.answered.withLock { $0.contains("reads:album") } }
                }
                try await settle()
                if place > 0 {
                    XCTAssertEqual(picture(), read, "\(phase), scrolled to \(place)")
                } else {
                    XCTAssertEqual(list.contentOffset.y, -list.adjustedContentInset.top, "\(phase)")
                }
            }
            window?.isHidden = true
        }
    }

    /// The page's text keeps its place when the album appears (Evidence/NativeApp/album-squares-162.md): a guest's page,
    /// whose longest line is not as wide as the screen.
    func testThePagesTextKeepsItsPlaceAsTheAlbumComesIn() async throws {
        let eventID = try await enter("ended"), clock = HeldClock()
        try await open(eventID, on: clock)
        try await settle()
        let before = try textEdge()
        try await reveal(eventID, on: clock)
        XCTAssertEqual(try textEdge(), before, accuracy: 1)
    }

    /// "No sheet or alert closed", and a Host who moves the Start Time as the event opens is told, as before, that it cannot
    /// be moved: the Rolls sheet stays though its button goes, and the times keep the Start Time they were opened with.
    func testTheHostsSheetsStayAsTheyWereThroughATurn() async throws {
        for (scenario, buying, turn) in [("open", true, \EventSummary.endsAt), ("scheduled", false, \.opensAt)] {
            let eventID = try await enter(scenario, host: true)
            let shop = RollShop(hosting: groupFilms.hosting, functions: connection, store: DebugRollStore(scenario: "onSale"),
                                subscriptionProductIDs: [], supportAddress: nil)
            let window = UIWindow(windowScene: try await hostWindowScene())
            var sheetUp = false
            let root = UIHostingController(rootView: GroupHostSection(eventID: eventID, editingTimes: !buying, buyingRolls: buying)
                .onPreferenceChange(HostSheetUp.self) { up in MainActor.assumeIsolated { sheetUp = up } }
                .environment(\.groupFilms, groupFilms).environment(\.rollShop, shop))
            window.rootViewController = root
            window.makeKeyAndVisible()
            self.window = window
            try await waitUntil("the sheet is up") { root.presentedViewController?.view.window != nil }
            XCTAssertTrue(sheetUp, "The page knows of it")
            let sheet = try XCTUnwrap(root.presentedViewController), phase = groupFilms.place(eventID)?.summary.phase
            if !buying { try await waitUntil("the times are there") { Self.formRows(in: sheet.view) > 0 } }
            let rows = Self.formRows(in: sheet.view)
            moveServer(to: try XCTUnwrap(groupFilms.place(eventID)?.summary[keyPath: turn]))
            await groupFilms.sync(eventID)
            XCTAssertNotEqual(groupFilms.place(eventID)?.summary.phase, phase)
            try await settle()
            XCTAssertTrue(root.presentedViewController === sheet && !sheet.isBeingDismissed, scenario)
            if !buying { XCTAssertEqual(Self.formRows(in: sheet.view), rows, "The Start Time is still there to be refused") }
            window.isHidden = true
        }
    }

    // MARK: The shooting screen

    /// "On an event Roll the shooting screen stops within about a second of the event's End Time, however long it has been
    /// open" (V2-FR-31; Evidence/NativeApp/end-time-on-time-165.md), also where the iPhone's clock is set right meanwhile.
    func testTheShootingScreenStopsAtTheEndTimeHoweverLongItHasBeenOpen() async throws {
        let filmID = try await enterWithACamera(), capture = groupFilms.rolls.capture, minute = 60.0, hour = 3_600.0
        // The End Time on the iPhone's clock, how far that is set after how long, and when the End Time then comes.
        for (ends, clockSet, comes) in [
            (10 * minute, nil, 10 * minute), (6 * hour, nil, 6 * hour),
            (65 * minute, (10 * minute, hour), 10 * minute), (10 * minute, (5 * minute, -5 * minute), 15 * minute),
        ] as [(Double, (after: Double, by: Double)?, Double)] {
            let phone = IPhoneLeftOpen(clockSet: clockSet) { capture.phase == .idle }, probe = CaptureLayoutProbe()
            var screen = CaptureView(filmID: filmID)
            screen.clock = ShootingClock(now: { phone.now }, pause: phone.pause)
            screen.probe = probe
            let window = UIWindow(windowScene: try await hostWindowScene())
            window.rootViewController = UIHostingController(rootView: screen.environment(groupFilms.rolls)
                .environment(\.eventShooting, EventShooting(endsAt: Date(timeIntervalSinceReferenceDate: ends))))
            window.makeKeyAndVisible()
            self.window = window
            try await waitUntil("the camera has stopped") { phone.open > 0 && capture.phase == .interrupted }
            try await waitUntil("the shutter has gone") { !probe.offersShutter }
            XCTAssertGreaterThanOrEqual(phone.open, comes, "It never stops early")
            XCTAssertLessThan(phone.open - comes, 1.2, "Open for \(phone.open) s")
            window.isHidden = true
            window.rootViewController = nil
            try await waitUntil("the screen is closed") { !capture.shootingSessionActive }
        }
    }

    /// "Moving the End Time while a guest is online stops their shooting at the new time" (V2-FR-31), by the iPhone's own
    /// clock and for a guest who opened the camera from the event's page.
    func testAnOpenCameraStopsAtAnEndTimeTheHostMoved() async throws {
        _ = try await enterWithACamera()
        let eventID = "event-open", capture = groupFilms.rolls.capture
        groupFilms.shootOnArrival = eventID
        let window = UIWindow(windowScene: try await hostWindowScene())
        window.rootViewController = UIHostingController(
            rootView: Page(front: Front(), groupFilms: groupFilms, eventID: eventID, editingName: false))
        window.makeKeyAndVisible()
        self.window = window
        try await waitUntil("the camera runs") { capture.phase == .idle }
        let ends = Date.now.addingTimeInterval(2)
        _ = try backend.call("hosting:updateTimes", ["eventId": .string(eventID), "endsAt": .number(ends.timeIntervalSince1970 * 1000)],
                             signedIn: true, accountName: "Maya")
        await groupFilms.sync(eventID)
        try await waitUntil("the camera has stopped") { capture.phase == .interrupted }
        XCTAssertGreaterThanOrEqual(Date.now, ends)
        XCTAssertTrue(capture.shootingSessionActive, "The screen stays, to say that shooting has ended")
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
    /// guests an event can have, all on the page at the reveal, or all back at it 10 minutes after one they missed.
    func testAnEventsGuestsSpreadTheirFirstQuestion() async throws {
        for ago in [0.0, 600] {
            let eventID = try await enter("ended")
            if ago > 0 {
                _ = try backend.call("hosting:updateTimes", ["eventId": "event-open", "endsAt": .number((Date.now.timeIntervalSince1970 - ago) * 1000),
                                                             "revealDelayMs": 0], signedIn: true, accountName: "Maya")
                moveServer(to: .now.addingTimeInterval(-2 * ago))
                await groupFilms.sync(eventID)
            }
            let reveal = try XCTUnwrap(groupFilms.place(eventID)?.nextTurn)
            XCTAssertEqual(reveal < .now, ago > 0)
            var after: [Double] = []
            groupFilms.pause = { wait in
                after.append(wait / .seconds(1) - max(0, reveal.timeIntervalSinceNow))
                throw CancellationError()
            }
            for _ in 1...200 { await groupFilms.askAtTheTurn(reveal, of: eventID) }
            XCTAssertEqual(after.count, 200)
            XCTAssertGreaterThanOrEqual(after.min()!, 0.2)
            XCTAssertLessThan(after.max()!, 2.1)
            XCTAssertLessThan(after.min()!, 0.5)
            XCTAssertGreaterThan(after.max()!, 1.7)
        }
    }

    /// The wait the app itself makes, which every other test here replaces: it ends when its time has come, not before,
    /// and at once with the page.
    func testTheAppsOwnWaitLastsAndEndsWithThePage() async throws {
        _ = try await enter("ended")
        let began = ContinuousClock.now
        try await groupFilms.pause(.milliseconds(50))
        XCTAssertGreaterThanOrEqual(ContinuousClock.now - began, .milliseconds(50))
        let wait = Task { try await groupFilms.pause(.seconds(3_600)) }
        wait.cancel()
        let ended = await wait.result
        XCTAssertThrowsError(try ended.get())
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

    /// How many rows the form has. Its views do not say: it keeps a removed row's, hidden, to use again.
    private static func formRows(in view: UIView) -> Int {
        guard let list = view as? UICollectionView else { return view.subviews.map(formRows).reduce(0, +) }
        return (0..<list.numberOfSections).map(list.numberOfItems).reduce(0, +)
    }

    /// The window under its bar, as drawn now.
    private func picture() -> Data? {
        window.flatMap { window in
            UIGraphicsImageRenderer(bounds: window.bounds.inset(by: UIEdgeInsets(top: 160, left: 0, bottom: 0, right: 0))).image {
                window.layer.render(in: $0.cgContext)
            }.pngData()
        }
    }

    /// Where the page's text begins, in points from the window's left side: its first column with anything as bright as text.
    private func textEdge() throws -> CGFloat {
        let picture = try XCTUnwrap(UIImage(data: try XCTUnwrap(picture()))?.cgImage), window = try XCTUnwrap(window)
        let width = picture.width, height = picture.height
        var levels = [UInt8](repeating: 0, count: width * height)
        let gray = CGContext(data: &levels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        try XCTUnwrap(gray).draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        let column = try XCTUnwrap((0..<width).first { column in (0..<height).contains { levels[$0 * width + column] > 0x80 } })
        return CGFloat(column) * window.bounds.width / CGFloat(width)
    }

    /// Lets what the page does by itself after an answer happen: SwiftUI's updates, and tasks that have nothing to wait for.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(300)) }
}
