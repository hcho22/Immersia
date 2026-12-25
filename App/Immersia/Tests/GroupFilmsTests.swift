import FilmDomain
import FilmPersistence
import Foundation
import ImmersiaServer
import NativeAdapters
import Synchronization
import UIKit
import XCTest
@testable import Immersia

/// Group Films on the phone (v2 PRD V2-FR-31 to V2-FR-36, V2-FR-50, V2-FR-53, V2-FR-07), against the Debug stand-in for
/// the server's event functions behind a switch that takes the network away: a guest who joined shoots offline and every
/// picture develops and waits; with a connection each one uploads and its original goes; Withdraw Before Reveal made
/// offline deletes what waits at once and tells the server later; a removed guest's phone deletes what waits for the
/// event; and an event Roll never uses the Trial.
@MainActor
final class GroupFilmsTests: XCTestCase {
    /// The stand-in server, or no network at all.
    private final class Network: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let offline = Mutex(false)
        let paths = Mutex<[String]>([])
        /// The exposures the server counts as used, as the real server's `reserveUpload` counts them (the stand-in
        /// leaves its count at 0), so a join reply carries where the Roll stands.
        let stored = Mutex(0)
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            if offline.withLock({ $0 }) { throw .unreachable }
            paths.withLock { $0.append(path) }
            let reply = try await server.call(kind, path, args)
            if path == "pictures:requestUpload" {
                let number = Int(args["exposureNumber"]?.number ?? 0)
                stored.withLock { $0 = max($0, number) }
            }
            if path == "joining:join" || path == "joining:memberView", case var .object(fields) = reply {
                fields["exposuresUsed"] = .number(Double(stored.withLock { $0 }))
                return .object(fields)
            }
            return reply
        }
    }

    private var base: URL!
    private var network: Network!
    private var backend: DebugEventBackend!
    private var groupFilms: GroupFilms!
    private var identities: MemoryGuestIdentityStore!
    private var server: DebugHostingServer!

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appending(path: "GroupFilmsTests-\(UUID().uuidString)")
        server = DebugHostingServer(accountName: nil)
        identities = MemoryGuestIdentityStore()
        backend = DebugEventBackend()
        backend.seedOpenEvent(code: DebugGroupFilms.openCode)
        server.events = backend
        network = Network(server)
        let signIn = DebugHostSignIn(server: server, signedIn: false)
        let hosting = HostingSession(signIn: signIn, functions: network,
                                     defaults: UserDefaults(suiteName: "GroupFilmsTests-\(UUID().uuidString)")!)
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base, isShared: false), identities: identities,
                                              joinHost: DebugGroupFilms.joinHost, supportAddress: nil)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: base)
    }

    private func joined() async throws -> (eventID: String, filmID: UUID) {
        let ok = await groupFilms.join(code: DebugGroupFilms.openCode, guestName: "Jo")
        XCTAssertTrue(ok, groupFilms.notice ?? "")
        let place = try XCTUnwrap(groupFilms.places.first)
        return (place.eventID, try XCTUnwrap(place.rollFilmID))
    }

    /// Saves a capture through the real capture commit path, as the shooting screen's backend does.
    private func shoot(_ filmID: UUID) async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).image { context in
            UIColor(hue: .random(in: 0...1), saturation: 0.6, brightness: 0.7, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
            UIColor.white.setFill()
            context.fill(CGRect(x: 300, y: 200, width: 400, height: 300))
        }
        let source = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString).jpg")
        try XCTUnwrap(image.jpegData(compressionQuality: 0.9)).write(to: source)
        let receiver = try await groupFilms.rolls.trial.receiver(filmID: filmID)
        try await receiver.commit(.photoSaved(source))
        groupFilms.rolls.refresh()
    }

    private func source(_ filmID: UUID, _ sequence: Int) throws -> StoredMediaAsset? {
        try groupFilms.rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .source)
    }

    func testAGuestShootsOfflineAndEveryPictureUploadsAndItsOriginalGoesOnceStored() async throws {
        let (eventID, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        try await shoot(filmID)
        await groupFilms.developPending()
        XCTAssertEqual(groupFilms.waiting[eventID], 2, "Both pictures developed offline and wait")
        await groupFilms.uploadPass()
        XCTAssertEqual(groupFilms.waiting[eventID], 2, "Nothing is lost while the server cannot be reached")
        XCTAssertNotNil(try source(filmID, 1), "The original stays until the server has the picture")
        let sealed = try XCTUnwrap(groupFilms.rolls.film(filmID)).captures.map(\.revealState)
        XCTAssertEqual(sealed, [.sealed, .sealed], "Nobody sees a Disposable picture before the reveal, its shooter included")

        network.offline.withLock { $0 = false }
        await groupFilms.uploadPass()
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
        XCTAssertEqual(groupFilms.sent[eventID], 2)
        XCTAssertNil(try source(filmID, 1), "The original goes once the server has the picture whole")
        XCTAssertNil(try source(filmID, 2))
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.remainingExposures, 25, "The exposures stay used")
        XCTAssertEqual(network.paths.withLock { $0.filter { $0 == "pictures:requestUpload" }.count }, 2)
    }

    func testWithdrawingOfflineDeletesWhatWaitsAtOnceAndTellsTheServerLater() async throws {
        let (eventID, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        await groupFilms.developPending()
        XCTAssertEqual(groupFilms.waiting[eventID], 1)
        await groupFilms.withdraw(eventID)
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0, "A withdrawn picture that waited never uploads")
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.captures.map(\.revealState), [.discardedPlaceholder])
        XCTAssertEqual(groupFilms.place(eventID)?.pendingWithdrawal, 1)
        network.offline.withLock { $0 = false }
        await groupFilms.sync(eventID)
        XCTAssertNil(groupFilms.place(eventID)?.pendingWithdrawal)
        XCTAssertTrue(network.paths.withLock { $0.contains("joining:withdraw") })
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.remainingExposures, 26, "No exposure comes back")
    }

    func testARemovedGuestsPhoneDeletesItsWaitingPicturesWhenItNextComesOnline() async throws {
        let (eventID, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        await groupFilms.developPending()
        // The Host removes Jo while Jo's phone is offline.
        _ = try backend.call("hosting:removeGuest", ["membershipId": "member-1"], signedIn: true, accountName: "Maya")
        network.offline.withLock { $0 = false }
        await groupFilms.sync(eventID)
        XCTAssertEqual(groupFilms.place(eventID)?.place, .removed)
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
        XCTAssertNil(try source(filmID, 1))
    }

    func testAnEventRollNeverUsesTheTrialAndLivesApartFromPersonalFilms() async throws {
        let (_, filmID) = try await joined()
        // The Group Films' Journal refuses every Trial use (NoTrialStore), so a save that touched the Trial would fail.
        try await shoot(filmID)
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.savedCaptureCount, 1)
        XCTAssertEqual(try groupFilms.rolls.repository.filmAccess(filmID: filmID), .groupRoll(eventID: "event-open"))
        XCTAssertTrue(groupFilms.rollsRoot.path.hasPrefix(base.path), "Event Rolls live in their own store")
        XCTAssertEqual(groupFilms.rolls.packEndOriginalQuestion(filmID), [], "Event originals have no question")
        let trialState = try await groupFilms.rolls.trial.state()
        XCTAssertEqual(trialState, .unused)
    }

    /// Review round 1, "roll-numbering-restarts": a guest who reinstalls the app keeps their guest identity (Keychain) but
    /// not the Roll's local Film, so joining again makes the Film anew. It must continue after the exposures the server
    /// already holds, never restart at exposure 1 (which the server refuses as taken, losing the picture).
    func testARollMadeAgainAfterAReinstallContinuesWhereTheServerHasIt() async throws {
        let (eventID, filmID) = try await joined()
        for _ in 0..<3 { try await shoot(filmID) }
        await groupFilms.developPending()
        await groupFilms.uploadPass()
        XCTAssertEqual(groupFilms.sent[eventID], 3)

        // The reinstall: a new store, the same guest identity and server.
        let freshBase = FileManager.default.temporaryDirectory.appending(path: "GroupFilmsTests-reinstall-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: freshBase) }
        let hosting = HostingSession(signIn: DebugHostSignIn(server: server, signedIn: false), functions: network,
                                     defaults: UserDefaults(suiteName: "GroupFilmsTests-\(UUID().uuidString)")!)
        let reinstalled = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: freshBase, isShared: false), identities: identities,
                                                   joinHost: DebugGroupFilms.joinHost, supportAddress: nil)
        let ok = await reinstalled.join(code: DebugGroupFilms.openCode, guestName: "Jo")
        XCTAssertTrue(ok, reinstalled.notice ?? "")
        let newFilmID = try XCTUnwrap(reinstalled.place(eventID)?.rollFilmID)
        XCTAssertNotEqual(newFilmID, filmID, "The reinstalled phone made the Roll's Film anew")
        let film = try XCTUnwrap(reinstalled.rolls.film(newFilmID))
        XCTAssertEqual(film.remainingExposures, 24, "The three exposures the server holds stay used")

        let receiver = try await reinstalled.rolls.trial.receiver(filmID: newFilmID)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        }
        let source = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString).jpg")
        try XCTUnwrap(image.jpegData(compressionQuality: 0.9)).write(to: source)
        try await receiver.commit(.photoSaved(source))
        reinstalled.rolls.refresh()
        XCTAssertEqual(reinstalled.rolls.film(newFilmID)?.captures.last?.sequenceNumber, 4,
                       "The next picture takes exposure 4, not exposure 1 the server already holds")
        await reinstalled.developPending()
        await reinstalled.uploadPass()
        let uploads = network.paths.withLock { $0.filter { $0 == "pictures:requestUpload" }.count }
        XCTAssertEqual(uploads, 4)
        XCTAssertEqual(network.stored.withLock { $0 }, 4, "The fourth picture reached the server as exposure 4")
    }

    /// Review round 1, "develop-continues-with-camera-open": Development stops between pictures while the shooting screen
    /// is up (RK-V2-12) and picks up again when it closes.
    func testDevelopmentWaitsWhileTheCameraIsOpenAndResumesWhenItCloses() async throws {
        let (eventID, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        try await shoot(filmID)
        groupFilms.rolls.capture.presented = true
        await groupFilms.developPending()
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0, "Nothing develops while the camera is open")
        groupFilms.rolls.capture.presented = false
        await groupFilms.developPending()
        XCTAssertEqual(groupFilms.waiting[eventID], 2, "Both develop once the camera closes")
    }
}

/// Coming back to the app with Group Films (the owner's ask of 2026-12-24: find where the app makes a person wait). News
/// of a reveal, a removal or a deleted event (V2-FR-31, V2-FR-53, V2-FR-55) comes for every place side by side, held here
/// by how many questions are on their way at once, and an answer changes its own place only, whatever order answers come in.
@MainActor
final class GroupFilmsRefreshTests: XCTestCase {
    private struct Question: Hashable {
        let path: String
        let eventID: String
    }

    /// A server that keeps the answers to the questions a test holds until the test lets them go.
    private final class HeldAnswers: ServerFunctions, @unchecked Sendable {
        private struct State {
            var holds: @Sendable (Question) -> Bool = { _ in false }
            var asked: [Question] = []
            var waiting: [(question: Question, go: CheckedContinuation<Bool, Never>)] = []
            var watches: [(count: Int, reached: XCTestExpectation)] = []
            var standings: [String: JSONValue] = [:]
        }
        private let state = Mutex(State())

        var asked: [Question] { state.withLock { $0.asked } }
        var waiting: Set<Question> { state.withLock { Set($0.waiting.map(\.question)) } }
        func hold(_ holds: @escaping @Sendable (Question) -> Bool) { state.withLock { $0.holds = holds; $0.asked = [] } }
        func answer(_ eventID: String, standing: JSONValue) { state.withLock { $0.standings[eventID] = standing } }

        /// Met once this many answers are waiting to be let go.
        func waits(for count: Int) -> XCTestExpectation {
            let reached = XCTestExpectation(description: "\(count) questions on their way at once")
            state.withLock { state in
                if state.waiting.count >= count { reached.fulfill() } else { state.watches.append((count, reached)) }
            }
            return reached
        }

        /// Lets answers go, or cuts them off, as a dropped connection does.
        func letGo(answered: Bool = true, _ which: (Question) -> Bool = { _ in true }) {
            let going = state.withLock { state in
                let going = state.waiting.filter { which($0.question) }
                state.waiting.removeAll { which($0.question) }
                return going
            }
            for one in going { one.go.resume(returning: answered) }
        }

        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            let question = Question(path: path, eventID: args["eventId"]?.string ?? "")
            let held = state.withLock { $0.asked.append(question); return $0.holds(question) }
            if held {
                let answered = await withCheckedContinuation { go in
                    state.withLock { state in
                        state.waiting.append((question, go))
                        for watch in state.watches where state.waiting.count >= watch.count { watch.reached.fulfill() }
                        state.watches.removeAll { state.waiting.count >= $0.count }
                    }
                }
                if !answered { throw .unreachable }
            }
            switch path {
            case "guests:startSession":
                return ["token": "token", "expiresAt": .number(Date.now.addingTimeInterval(3_600).timeIntervalSince1970 * 1000)]
            case "joining:standing":
                return state.withLock { $0.standings[question.eventID] } ?? ["event": "open", "place": "joined"]
            case "joining:memberView":
                return ["event": GroupFilmsRefreshTests.summary(question.eventID, title: "News of \(question.eventID)"), "isHost": false,
                        "membershipId": "m", "guestName": "Jo", "status": "joined", "exposuresUsed": 0, "withdrawnThrough": 0,
                        "storedExposures": [], "removedExposures": []]
            default:
                return [:]
            }
        }
    }

    /// An event numbered by its id, a higher number opened later.
    nonisolated private static func summary(_ eventID: String, title: String) -> JSONValue {
        let now = Date.now.timeIntervalSince1970 * 1000
        return ["eventId": .string(eventID), "title": .string(title), "hostName": "Maya", "hostLeft": false, "camera": "disposable",
                "exposuresPerRoll": 27, "phase": "open", "opensAt": .number(Double(eventID.split(separator: "-").last ?? "") ?? 0), "endsAt": .number(now + 3_600_000),
                "revealDelayMs": 0, "revealsAt": .number(now + 3_600_000), "albumEndsAt": .number(now + 86_400_000),
                "albumNotice": "none", "joiningPaused": false]
    }

    private var base: URL!
    private var server: HeldAnswers!
    private var groupFilms: GroupFilms!

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appending(path: "GroupFilmsRefreshTests-\(UUID().uuidString)")
        server = HeldAnswers()
        let hosting = HostingSession(signIn: DebugHostSignIn(server: DebugHostingServer(accountName: nil), signedIn: false), functions: server,
                                     defaults: UserDefaults(suiteName: "GroupFilmsRefreshTests-\(UUID().uuidString)")!)
        let identities = MemoryGuestIdentityStore()
        _ = try identities.identity()
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base, isShared: false),
                                              identities: identities, joinHost: nil, supportAddress: nil)
    }

    override func tearDown() async throws {
        server.hold { _ in false }
        server.letGo()
        groupFilms.enteredBackground()
        try? FileManager.default.removeItem(at: base)
    }

    /// Places a guest joined, the last one opened most recently, each with its Roll's Film unless the test needs none.
    private func place(_ count: Int, withRolls: Bool = true) throws {
        for number in 1...count {
            let eventID = "event-\(number)"
            let summary: EventSummary = try Self.summary(eventID, title: "Before").decoded()
            let film = withRolls ? try groupFilms.rolls.loadEventRoll(eventID: eventID, camera: CameraCatalog.disposable1990s, title: "Before",
                                                                      filmStock: nil, exposuresUsed: 0) : nil
            groupFilms.adoptForTesting(LocalPlace(eventID: eventID, summary: summary, isHost: false, asGuest: true, place: .joined,
                                                  rollFilmID: film?.id, guestName: "Jo"))
        }
    }

    private func questions(_ numbers: some Sequence<Int>) -> Set<Question> {
        Set(numbers.flatMap { number in ["joining:standing", "joining:memberView"].map { Question(path: $0, eventID: "event-\(number)") } })
    }

    func testTenPlacesAreAskedAboutInTwoRoundTripsTheNewestFirst() async throws {
        try place(10)
        await groupFilms.refresh()
        server.hold { _ in true }
        let first = server.waits(for: 16)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [first], timeout: 30)
        XCTAssertEqual(server.waiting, questions(3...10), "Eight places at once, both questions of each, and no ninth")
        server.letGo()
        let second = server.waits(for: 4)
        await fulfillment(of: [second], timeout: 30)
        XCTAssertEqual(server.waiting, questions(1...2))
        server.letGo()
        await pass.value
        XCTAssertEqual(server.asked.count, 20, "The same two questions a place as one after another")
        XCTAssertEqual(Set(groupFilms.places.map(\.summary.title)), Set((1...10).map { "News of event-\($0)" }))
    }

    func testAPictureThatWaitsIsSentBeforeAnyPlaceHasAnswered() async throws {
        try place(1)
        try await groupFilms.queue.enqueue(eventID: "event-1", exposureNumber: 1, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil)
        server.hold { ["joining:standing", "pictures:requestUpload"].contains($0.path) }
        let all = server.waits(for: 2)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [all], timeout: 30)
        server.letGo()
        await pass.value
    }

    func testAStandingIsActedOnBeforeAMemberViewThatCameFirst() async throws {
        try place(2)
        await groupFilms.refresh()
        server.answer("event-1", standing: ["event": "open", "place": "removed"])
        server.answer("event-2", standing: ["event": "deleted", "place": "none"])
        for eventID in ["event-1", "event-2"] {
            server.hold { _ in true }
            let both = server.waits(for: 2)
            let sync = Task { await groupFilms.sync(eventID) }
            await fulfillment(of: [both], timeout: 30)
            server.letGo { $0.path == "joining:memberView" }
            server.hold { _ in false }
            server.letGo()
            _ = await sync.value
        }
        XCTAssertEqual(groupFilms.places.map(\.eventID), ["event-1"], "The deleted event is not written back")
        XCTAssertEqual(groupFilms.place("event-1")?.place, .removed, "The member's view still said joined")
        XCTAssertEqual(groupFilms.rolls.films.count, 1, "The deleted event's Roll went")
        XCTAssertEqual(groupFilms.ending?.message, "News of event-2 was deleted by its Host. Its pictures are gone for everyone.")
    }

    func testAnAnswerForAPlaceThatLeftThePhoneMeanwhileChangesNothing() async throws {
        try place(1, withRolls: false)
        server.hold { $0.path == "joining:memberView" }
        let view = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [view], timeout: 30)
        await groupFilms.deleteGuestIdentity()
        server.letGo()
        _ = await sync.value
        XCTAssertEqual(groupFilms.places, [])
        XCTAssertEqual(groupFilms.rolls.films, [], "No Roll is made for an event the phone no longer holds")
    }

    func testADeletedEventIsToldOnceWhenItsPageAndTheReturnBothAsked() async throws {
        try place(1)
        await groupFilms.refresh()
        server.answer("event-1", standing: ["event": "deleted", "place": "none"])
        server.hold { $0.path == "joining:standing" }
        let first = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [first], timeout: 30)
        server.hold { _ in false }
        await groupFilms.sync("event-1")
        XCTAssertNotNil(groupFilms.ending)
        groupFilms.ending = nil
        server.letGo()
        _ = await sync.value
        XCTAssertNil(groupFilms.ending, "The person read it once")
    }

    func testPlacesADroppedConnectionCutOffAreAskedAboutOnceMoreAndNoMore() async throws {
        try place(3)
        await groupFilms.refresh()
        for dropped in 1...2 {
            for place in groupFilms.places { groupFilms.adoptForTesting(try place.with(title: "Before")) }
            server.hold { _ in true }
            let all = server.waits(for: 6)
            let pass = Task { await groupFilms.refresh() }
            await fulfillment(of: [all], timeout: 30)
            server.letGo(answered: false)
            let again = server.waits(for: 6)
            await fulfillment(of: [again], timeout: 30)
            server.letGo(answered: dropped == 1)
            await pass.value
            XCTAssertEqual(server.asked.count, 12)
            XCTAssertEqual(Set(groupFilms.places.map(\.summary.title)),
                           dropped == 1 ? ["News of event-1", "News of event-2", "News of event-3"] : ["Before"])
        }
    }

    func testAPassThatIsRunningIsNotDoubledButAReturnFromTheBackgroundAsksAnew() async throws {
        try place(9)
        await groupFilms.refresh()
        server.hold { _ in true }
        let eight = server.waits(for: 16)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [eight], timeout: 30)
        let ended = XCTestExpectation(description: "A second pass beside the first ends at once")
        Task { await groupFilms.refresh(); ended.fulfill() }
        await fulfillment(of: [ended], timeout: 30)
        XCTAssertEqual(server.asked.count, 16, "and asks nothing")

        groupFilms.enteredBackground()
        let anew = server.waits(for: 32)
        groupFilms.becameActive()
        await fulfillment(of: [anew], timeout: 30)
        server.letGo()
        let last = server.waits(for: 2)
        await fulfillment(of: [last], timeout: 30)
        await pass.value
        XCTAssertEqual(server.waiting, questions(1...1))
        XCTAssertEqual(server.asked.count, 34, "The pass from before asks about no further place")
    }

    func testAPictureStillDevelopingWhenItsGuestIsRemovedNeverWaitsToUpload() async throws {
        try place(1)
        let filmID = try XCTUnwrap(groupFilms.place("event-1")?.rollFilmID)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        }
        let source = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString).jpg")
        try XCTUnwrap(image.jpegData(compressionQuality: 0.9)).write(to: source)
        try await groupFilms.rolls.trial.receiver(filmID: filmID).commit(.photoSaved(source))
        groupFilms.rolls.refresh()
        server.answer("event-1", standing: ["event": "open", "place": "removed"])
        server.hold { $0.path == "joining:standing" }
        let standing = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [standing], timeout: 30)
        let developed = Task { await groupFilms.developPending() }
        // Nothing tells when a Development is under way. One that has ended by now, or not begun, passes without showing
        // anything, and never fails.
        try await Task.sleep(for: .milliseconds(100))
        server.letGo()
        _ = await sync.value
        await developed.value
        let waiting = await groupFilms.queue.pending()
        XCTAssertEqual(waiting, [], "V2-FR-53: what a removed guest's phone holds for the event goes")
    }
}

private extension LocalPlace {
    func with(title: String) throws -> LocalPlace {
        var place = self
        guard case .object(var fields) = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(summary)) else { return place }
        fields["title"] = .string(title)
        place.summary = try JSONValue.object(fields).decoded()
        return place
    }
}
