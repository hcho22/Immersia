import FilmDomain
import FilmPersistence
import Foundation
import ImmersiaServer
import NativeAdapters
import Synchronization
import UIKit
import XCTest
@testable import Immersia

/// Storage at the addresses the server hands out. It counts the files sent to it, by exposure, and holds each until the
/// test lets them through.
private final class HeldStorage: URLProtocol, @unchecked Sendable {
    private struct State {
        var sent: [String: Int] = [:]
        var held: [HeldStorage] = []
        var open = false
        var turnsAway = false
        var stored: Set<String> = []
    }
    private static let state = Mutex(State())
    private static let host = "storage.example.invalid"

    static var sent: [String: Int] { state.withLock { $0.sent } }
    static func start() {
        state.withLock { $0 = State() }
        URLProtocol.registerClass(self)
    }
    /// From now on every file is turned away.
    static func turnAway() { state.withLock { ($0.open, $0.turnsAway) = (true, true) } }
    static func stop() { URLProtocol.unregisterClass(self) }

    /// What the server answers (`Backend/convex/pictures.ts`): an address for a picture it does not hold.
    static func answer(_ path: String, _ args: [String: JSONValue]) -> JSONValue {
        let exposure = String(Int(args["exposureNumber"]?.number ?? 0))
        if path == "pictures:confirmUpload" { state.withLock { _ = $0.stored.insert(exposure) } }
        if state.withLock({ $0.stored.contains(exposure) }) { return ["status": "stored"] }
        return ["status": "upload", "url": .string("https://\(host)/\(exposure)"), "headers": [:],
                "view": ["url": .string("https://\(host)/\(exposure)-view"), "headers": [:]]]
    }

    static func letThrough() {
        let held = state.withLock {
            $0.open = true
            let held = $0.held
            $0.held = []
            return held
        }
        held.forEach { $0.finish() }
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == host }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let open = Self.state.withLock {
            $0.sent[request.url!.lastPathComponent, default: 0] += 1
            if !$0.open { $0.held.append(self) }
            return $0.open
        }
        if open { finish() }
    }
    override func stopLoading() {}
    private func finish() {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.state.withLock { $0.turnsAway } ? 403 : 200,
                                                                     httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// The time Group Films ask iOS for as the app leaves the screen, and what they give back, seen at UIApplication itself.
@MainActor
private final class BackgroundTimeRecord {
    private(set) var asked: [Int] = []
    private(set) var givenBack: [Int] = []
    private var expirations: [() -> Void] = []
    private var restore: [() -> Void] = []

    init() throws {
        typealias Expiration = @convention(block) () -> Void
        let begin = #selector(UIApplication.beginBackgroundTask(withName:expirationHandler:))
        let beginning = try XCTUnwrap(class_getInstanceMethod(UIApplication.self, begin))
        let iOSBegins = method_getImplementation(beginning)
        let asks: @convention(block) (UIApplication, NSString?, Expiration?) -> Int = { [unowned self] application, name, expiration in
            let time = unsafeBitCast(iOSBegins, to: (@convention(c) (UIApplication, Selector, NSString?, Expiration?) -> Int).self)(
                application, begin, name, expiration)
            if name == "Group Film uploads" {
                asked.append(time)
                expirations.append { expiration?() }
            }
            return time
        }
        method_setImplementation(beginning, imp_implementationWithBlock(asks))
        restore.append { method_setImplementation(beginning, iOSBegins) }

        let end = #selector(UIApplication.endBackgroundTask(_:))
        let ending = try XCTUnwrap(class_getInstanceMethod(UIApplication.self, end))
        let iOSEnds = method_getImplementation(ending)
        let givesBack: @convention(block) (UIApplication, Int) -> Void = { [unowned self] application, time in
            if asked.contains(time) { givenBack.append(time) }
            unsafeBitCast(iOSEnds, to: (@convention(c) (UIApplication, Selector, Int) -> Void).self)(application, end, time)
        }
        method_setImplementation(ending, imp_implementationWithBlock(givesBack))
        restore.append { method_setImplementation(ending, iOSEnds) }
    }

    /// iOS says a time is up.
    func runOut(_ index: Int) { expirations[index]() }
    func stop() { restore.forEach { $0() } }
}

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
        /// Whether pictures go to `HeldStorage` at an address of their own, as with the real server; the stand-in calls a
        /// picture stored as soon as it is announced.
        let storage = Mutex(false)
        /// The exposures the server counts as used in each event, as the real server's `reserveUpload` counts them (the
        /// stand-in leaves its count at 0), so a join reply carries where that event's Roll stands.
        let stored = Mutex<[String: Int]>([:])
        /// What happens on the phone while the server is asked for an upload, given the exposure.
        let duringRequest = Mutex<(@Sendable (Int) async -> Void)?>(nil)
        /// The exposure of every upload request, in order.
        let requested = Mutex<[Int]>([])
        /// The SHA-256 each of them gave for its developed picture, which is all the server can hold the picture to.
        let announced = Mutex<[String]>([])
        /// The Host deleted the event: every upload is refused and its standing says so.
        let eventDeleted = Mutex(false)
        /// This iPhone is a blocked person's. Asked about it, the server blocks whoever asks, as `phones:check` does.
        let phoneIsBlocked = Mutex(false)
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            if offline.withLock({ $0 }) { throw .unreachable }
            paths.withLock { $0.append(path) }
            if path == "phones:check" {
                server.events?.guestsBlocked = true
                return ["blocked": true, "marked": true, "reference": .string(DebugHostingServer.blockReference)]
            }
            if path == "pictures:requestUpload" {
                let number = Int(args["exposureNumber"]?.number ?? 0)
                requested.withLock { $0.append(number) }
                announced.withLock { $0.append(args["sha256"]?.string ?? "") }
                await duringRequest.withLock { $0 }?(number)
            }
            if eventDeleted.withLock({ $0 }) {
                if path == "joining:standing" { return ["event": "deleted", "place": "none"] }
                throw .refused(.eventGone)
            }
            if path.hasPrefix("pictures:"), storage.withLock({ $0 }) { return HeldStorage.answer(path, args) }
            let reply = try await server.call(kind, path, args)
            if path == "pictures:requestUpload" {
                let number = Int(args["exposureNumber"]?.number ?? 0), event = args["eventId"]?.string ?? ""
                stored.withLock { $0[event] = max($0[event] ?? 0, number) }
            }
            if path == "joining:join" || path == "joining:memberView", case var .object(fields) = reply {
                let event = fields["event"]?["eventId"]?.string ?? ""
                fields["exposuresUsed"] = .number(Double(stored.withLock { $0[event] ?? 0 }))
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
        let folder = GroupFilmsFolder(url: base, isShared: false)
        // An iPhone that is not blocked gives no token here, so that only the tests of a blocked one ask about it.
        let phone = PhoneCheck(functions: network, folder: folder, environment: .development) { [network] in
            network!.phoneIsBlocked.withLock { $0 } ? Data("token".utf8) : nil
        }
        let hosting = HostingSession(signIn: signIn, functions: network, phone: phone,
                                     defaults: UserDefaults(suiteName: "GroupFilmsTests-\(UUID().uuidString)")!)
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: folder, identities: identities,
                                              joinHost: DebugGroupFilms.joinHost, supportAddress: nil)
        // PictureCheckTests own what the check holds back; here every picture passes it.
        groupFilms.makePictureScorer = { FixedScorer(score: 0) }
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

    /// Joins Garden Party, an event of its own with that Camera.
    private func joinedGardenParty(camera: String) async throws -> (eventID: String, filmID: UUID) {
        let inAnHour = (Date.now.timeIntervalSince1970 + 3600) * 1000
        let event = try backend.call("hosting:create", ["title": "Garden Party", "camera": .string(camera), "endsAt": .number(inAnHour)],
                                     signedIn: true, accountName: "Maya")
        let joined = await groupFilms.join(code: try XCTUnwrap(event?["joinCode"]?.string), guestName: "Jo")
        XCTAssertTrue(joined, groupFilms.notice ?? "")
        let place = try XCTUnwrap(groupFilms.places.last)
        return (place.eventID, try XCTUnwrap(place.rollFilmID))
    }

    private func edit(_ file: URL, _ change: (inout Data) -> Void) throws {
        var bytes = try Data(contentsOf: file)
        change(&bytes)
        try bytes.write(to: file)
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

    /// The captain's plan of 2026-12-30: Load Film opens at 3 Rolls, or at the balance when that is less, and never below 1.
    func testLoadFilmOpensAtThreeRollsOrAtWhatTheBalanceHolds() {
        let opensAt: [(balance: Int?, rolls: Int)] = [(nil, 3), (-4, 1), (0, 1), (1, 1), (2, 2), (3, 3), (4, 3), (200, 3)]
        for (balance, rolls) in opensAt {
            XCTAssertEqual(GroupFilmLoadView.openingRolls(balance: balance), rolls, "With \(balance.map(String.init) ?? "no") balance")
        }
    }

    /// A balance that could not be read showed as 0 Rolls for as long as Load Film was open (found 2027-01-01).
    func testTheRollBalanceIsReadAgainUntilTheServerAnswersAndNeverShownAs0() async {
        XCTAssertEqual(GroupFilmLoadView.balanceLine(nil), RollsCopy.groupFilmsDidNotOpen)
        XCTAssertEqual(GroupFilmLoadView.balanceLine(groupFilms), RollsCopy.reading)
        network.offline.withLock { $0 = true }
        var waits: [Duration] = [], said: [String] = []
        groupFilms.pause = { [unowned self] wait in
            waits.append(wait)
            said.append(GroupFilmLoadView.balanceLine(groupFilms))
            if waits.count == 3 { network.offline.withLock { $0 = false } }
        }
        await groupFilms.readBalance()
        XCTAssertEqual(waits, [.seconds(1), .seconds(2), .seconds(4)])
        XCTAssertEqual(Set(said), [RollsCopy.notRead])
        XCTAssertEqual(GroupFilmLoadView.balanceLine(groupFilms), "Your balance: 3 Rolls.")

        network.offline.withLock { $0 = true }
        await groupFilms.refreshBalance()
        XCTAssertEqual(groupFilms.balance, 3, "Add Rolls stays on after a reading that fails")
        XCTAssertEqual(GroupFilmLoadView.balanceLine(groupFilms), RollsCopy.notRead)
    }

    /// Shooting lasts at most 7 days from the opening, and 7 days exactly are allowed (V2-FR-12).
    func testTheEndTimeStaysWithin7DaysOfAnOpeningThatMoved() {
        let opening = Date(timeIntervalSince1970: 1_798_761_600), sixHours: TimeInterval = 21_600, sevenDays: TimeInterval = 604_800
        for (after, expected) in [(sevenDays, sevenDays), (sevenDays + 1, sixHours), (1, 1), (0, sixHours), (-86_400, sixHours)] {
            XCTAssertEqual(EndTime.following(opening.addingTimeInterval(after), opening: opening).timeIntervalSince(opening), expected,
                           "An End Time \(after) seconds after the opening")
        }
    }

    /// The Times can stay open past the end of an event of 7 days; its picker's range then has nothing left to offer.
    func testTheEndTimesOfferedAreStillARangeOnceThe7DaysHavePassed() {
        let opening = Date.now.addingTimeInterval(-8 * 86_400)
        XCTAssertEqual(EndTime.offered(opening: opening).upperBound.timeIntervalSince(opening), 604_800)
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

    /// A block deletes nothing (V2-FR-58): what a blocked guest took waits on the phone, unsent, and goes once support has
    /// lifted the block.
    func testABlockedGuestsPicturesWaitUnsentAndGoOnceTheBlockIsLifted() async throws {
        let (eventID, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        await groupFilms.developPending()
        backend.guestsBlocked = true
        network.offline.withLock { $0 = false }
        await groupFilms.sync(eventID)
        XCTAssertEqual(groupFilms.place(eventID)?.blockReference, "K7MW-4QXD")
        XCTAssertEqual(groupFilms.place(eventID)?.place, .joined)
        await groupFilms.uploadPass()
        XCTAssertEqual(network.requested.withLock { $0 }, [])
        XCTAssertEqual(groupFilms.waiting[eventID], 1)
        XCTAssertNotNil(try source(filmID, 1))

        backend.guestsBlocked = false
        await groupFilms.sync(eventID)
        XCTAssertNil(groupFilms.place(eventID)?.blockReference)
        await groupFilms.uploadPass()
        XCTAssertEqual(network.requested.withLock { $0 }, [1])
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
    }

    /// Delete Guest Identity would otherwise give a blocked guest a new identity the block does not name (V2-FR-58).
    func testABlockedGuestKeepsTheirIdentityWhenTheyDeleteTheirPictures() async throws {
        let (eventID, _) = try await joined()
        let identity = try identities.read()
        XCTAssertNotNil(identity)
        backend.guestsBlocked = true
        await groupFilms.deleteGuestIdentity()
        XCTAssertNil(groupFilms.place(eventID), "Their place and pictures go")
        XCTAssertEqual(try identities.read(), identity)

        backend.guestsBlocked = false
        await groupFilms.deleteGuestIdentity()
        XCTAssertNil(try identities.read(), "Without a block the identity goes too")
    }

    /// The block covers the iPhone its person used (V2-FR-58): a guest who starts over on it takes no Roll and is told why.
    func testAGuestWhoStartsOverOnABlockedIPhoneTakesNoRoll() async throws {
        let first = try await groupFilms.preview(code: DebugGroupFilms.openCode)
        XCTAssertEqual(first.status, .open, "The iPhone is asked about only once someone joins")
        network.phoneIsBlocked.withLock { $0 = true }
        let joined = await groupFilms.join(code: DebugGroupFilms.openCode, guestName: "Jo")
        XCTAssertFalse(joined)
        XCTAssertFalse(network.paths.withLock { $0 }.contains("joining:join"))
        XCTAssertEqual(groupFilms.places, [])
        let now = try await groupFilms.preview(code: DebugGroupFilms.openCode)
        XCTAssertEqual(now.status, .blocked)
        XCTAssertEqual(now.blockReference, "K7MW-4QXD")
    }

    /// A guest already in an event, on an iPhone that someone else's block has marked since, is told at the next sync, and
    /// nothing of theirs is deleted (V2-FR-58).
    func testAGuestOnAnIPhoneMarkedSinceIsToldAtTheNextSync() async throws {
        let (eventID, _) = try await joined()
        network.phoneIsBlocked.withLock { $0 = true }
        _ = await groupFilms.hosting.phone?.letsIn(.account)
        backend.guestsBlocked = false
        await groupFilms.sync(eventID)
        XCTAssertEqual(groupFilms.place(eventID)?.blockReference, "K7MW-4QXD")
        XCTAssertEqual(groupFilms.place(eventID)?.place, .joined)
    }

    // MARK: Leaving the app while pictures are sent

    /// Waits for what the app does by itself.
    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("The condition did not hold within 30 seconds") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Joins, takes pictures and has the first one on its way to storage, which holds it.
    private func sending(_ pictures: Int) async throws -> (eventID: String, filmID: UUID) {
        let joined = try await joined()
        HeldStorage.start()
        addTeardownBlock { HeldStorage.stop() }
        network.storage.withLock { $0 = true }
        for _ in 0..<pictures { try await shoot(joined.filmID) }
        await groupFilms.developPending()
        groupFilms.startUploads()
        try await waitUntil { HeldStorage.sent == ["1": 1] }
        return joined
    }

    /// Each time the app was left, a second pass of the queue began beside the one that ran, and both sent every picture
    /// that waited (Evidence/NativeApp/pictures-sent-once-135.md). A picture queued after the first pass had read the
    /// queue still goes in the time iOS gives an app that leaves the screen (V2-FR-35).
    func testLeavingTheAppWhilePicturesAreSentSendsEachOnceTheLastOneShotToo() async throws {
        let (eventID, filmID) = try await sending(3)
        try await shoot(filmID)
        await groupFilms.developPending()
        let time = try BackgroundTimeRecord()
        defer { time.stop() }
        for _ in 0..<3 { groupFilms.enteredBackground() }
        try await waitUntil { HeldStorage.sent == ["1": 1, "2": 1] }
        HeldStorage.letThrough()
        try await waitUntil { time.givenBack.count == 3 && groupFilms.sent[eventID] == 4 }
        XCTAssertEqual(HeldStorage.sent, ["1": 1, "1-view": 1, "2": 1, "2-view": 1, "3": 1, "3-view": 1, "4": 1, "4-view": 1])
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
        for number in 1...4 { XCTAssertNil(try source(filmID, number), "The original goes once the server has the picture whole") }
    }

    /// The time iOS gives (V2-FR-35) covers the pass that ran when the app was left, and goes back to iOS once: when
    /// nothing is left to send, or when iOS says it is up, which leaves the pass running.
    func testTheTimeAfterLeavingCoversTheRunningPassAndGoesBackOnce() async throws {
        let (eventID, _) = try await sending(1)
        let time = try BackgroundTimeRecord()
        defer { time.stop() }
        groupFilms.enteredBackground()
        groupFilms.enteredBackground()
        XCTAssertEqual(time.asked.count, 2)
        // Longer than a pass with nothing to wait for takes to end.
        for _ in 0..<50 { _ = await groupFilms.queue.pending() }
        XCTAssertEqual(time.givenBack, [], "The picture is still on its way")
        time.runOut(0)
        XCTAssertEqual(time.givenBack, [time.asked[0]])
        HeldStorage.letThrough()
        try await waitUntil { time.givenBack.count > 1 && groupFilms.sent[eventID] == 1 }
        for _ in 0..<50 { _ = await groupFilms.queue.pending() }
        XCTAssertEqual(time.givenBack, time.asked, "Each time goes back once")
    }

    /// Leaving the app begins one pass and no more, so a picture that storage turns away is sent the uploader's three
    /// times, however long iOS would let the app run.
    func testLeavingTheAppTriesAPictureStorageTurnsAwayInOnePass() async throws {
        let (eventID, filmID) = try await joined()
        HeldStorage.start()
        addTeardownBlock { HeldStorage.stop() }
        HeldStorage.turnAway()
        network.storage.withLock { $0 = true }
        try await shoot(filmID)
        await groupFilms.developPending()
        let time = try BackgroundTimeRecord()
        defer { time.stop() }
        groupFilms.enteredBackground()
        try await waitUntil { !time.givenBack.isEmpty }
        XCTAssertEqual(HeldStorage.sent, ["1": 3])
        XCTAssertEqual(groupFilms.waiting[eventID], 1)
        XCTAssertNotNil(try source(filmID, 1), "Nothing leaves the phone's keeping unconfirmed")
    }

    // MARK: One pass over many pictures

    /// V2-FR-35 and V2-FR-36 (`Evidence/NativeApp/upload-pass-141.md`): the count follows each picture, a stored one's
    /// original goes at once, and the half-minute timer's Development, coming during a pass, takes no sent picture again.
    func testEachPictureIsDoneWithBeforeTheNextOneIsSent() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        try await shoot(filmID)
        await groupFilms.developPending()
        network.duringRequest.withLock {
            $0 = { @MainActor [self] (exposure: Int) async -> Void in
                guard exposure == 2 else { return }
                XCTAssertEqual(groupFilms.waiting[eventID], 1)
                XCTAssertEqual(groupFilms.sent[eventID], 1)
                XCTAssertNil(try source(filmID, 1), "The server has the first picture whole")
                XCTAssertNotNil(try source(filmID, 2), "The second is not confirmed yet")
                await groupFilms.developPending()
                let queued = await groupFilms.queue.pending().map(\.exposureNumber)
                XCTAssertEqual(queued, [2], "The first picture is not developed and queued again")
            }
        }
        await groupFilms.uploadPass()
        XCTAssertEqual(network.requested.withLock { $0 }, [1, 2])
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
        XCTAssertEqual(groupFilms.sent[eventID], 2)
    }

    /// A picture queued while an earlier one is being sent goes as soon as that one is there, not half a minute later.
    func testAPictureQueuedDuringAPassIsSentRightAfterIt() async throws {
        let (eventID, filmID) = try await sending(1)
        try await shoot(filmID)
        await groupFilms.developPending()
        groupFilms.startUploads()
        HeldStorage.letThrough()
        try await waitUntil { groupFilms.sent[eventID] == 2 }
        XCTAssertEqual(HeldStorage.sent, ["1": 1, "1-view": 1, "2": 1, "2-view": 1])
    }

    /// V2-FR-55 (`Evidence/NativeApp/upload-pass-141.md`): a refusal that ends the event empties the queue in the middle
    /// of a pass, which then asks for none of the pictures that are gone.
    func testAnEventDeletedDuringAPassLeavesNothingAndAsksForNoOtherPicture() async throws {
        let (eventID, filmID) = try await joined()
        for _ in 0..<3 { try await shoot(filmID) }
        await groupFilms.developPending()
        network.duringRequest.withLock { $0 = { [network] exposure in if exposure == 2 { network!.eventDeleted.withLock { $0 = true } } } }
        await groupFilms.uploadPass()
        XCTAssertEqual(network.requested.withLock { $0 }, [1, 2])
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued, [])
        XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0)
        XCTAssertNil(groupFilms.place(eventID))
        XCTAssertNil(groupFilms.rolls.film(filmID))
        XCTAssertNotNil(groupFilms.ending)
    }

    // MARK: A damaged Instant print

    /// V2-FR-36 and the v2 PRD's case of a picture that can never develop (`Evidence/NativeApp/damaged-instant-print-158.md`):
    /// the server confirms whatever arrives whole and the original goes on its word, so a print damaged on the phone is
    /// not sent. Its shooter is told, and the Roll's other pictures go.
    func testADamagedInstantPrintIsNotSentAndItsOriginalStays() async throws {
        let (_, filmID) = try await joinedGardenParty(camera: "instant")
        for _ in 0..<3 {
            try await shoot(filmID)
            try await groupFilms.rolls.develop(filmID)
        }
        func damage(_ sequence: Int, _ change: (inout Data) -> Void) throws {
            try edit(try XCTUnwrap(groupFilms.rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .master)).url, change)
        }
        try damage(1) { $0[$0.count / 2] ^= 0xFF }
        try damage(2) { $0.removeLast($0.count / 2) }

        // The half-minute timer's turns: the app tries a picture three times before it says so.
        for _ in 0..<3 {
            await groupFilms.developPending()
            await groupFilms.uploadPass()
        }
        XCTAssertEqual(network.requested.withLock { $0 }, [3], "Only the whole print is sent")
        XCTAssertNotNil(try source(filmID, 1), "One byte of its print changed")
        XCTAssertNotNil(try source(filmID, 2), "Its print was cut in half")
        XCTAssertNil(try source(filmID, 3), "The server has the third picture whole")
        XCTAssertEqual(groupFilms.notice, "This iPhone could not develop a picture of Garden Party. It stays on this iPhone and is not sent undeveloped.")
    }

    // MARK: A copy damaged while it waits

    /// V2-FR-34 to V2-FR-36 (`Evidence/NativeApp/damaged-waiting-picture-160.md`): the queue keeps a copy of its own of
    /// every developed picture until it is sent. One that changed there is not told to the server, which would confirm it
    /// and have the original deleted. The page goes on counting the picture as waiting, and it goes once developed again.
    func testACopyDamagedWhileItWaitsIsNotSentAndThePictureGoesOnceDevelopedAgain() async throws {
        for camera in ["disposable", "instant"] {
            let (eventID, filmID) = try await joinedGardenParty(camera: camera)
            network.offline.withLock { $0 = true }
            try await shoot(filmID)
            if camera == "instant" { try await groupFilms.rolls.develop(filmID) }
            await groupFilms.developPending()
            let waiting = await groupFilms.queue.pending()
            let copy = await groupFilms.queue.developedFile(of: try XCTUnwrap(waiting.first, camera))
            let asDeveloped = try PictureUploader.fingerprint(of: copy).sha256
            try edit(copy) { $0[$0.count / 2] ^= 0xFF }

            network.offline.withLock { $0 = false }
            network.announced.withLock { $0 = [] }
            await groupFilms.uploadPass()
            XCTAssertEqual(network.announced.withLock { $0 }, [], "\(camera): the server hears nothing of the damaged copy")
            XCTAssertNotNil(try source(filmID, 1), "\(camera): the original stays")
            XCTAssertEqual(groupFilms.waiting[eventID], 1, camera)

            // The half-minute timer's next turn.
            await groupFilms.developPending()
            await groupFilms.uploadPass()
            XCTAssertEqual(network.announced.withLock { $0 }, [asDeveloped], camera)
            XCTAssertNil(try source(filmID, 1), "\(camera): the server has the picture as it was developed")
            XCTAssertEqual(groupFilms.waiting[eventID] ?? 0, 0, camera)
        }
    }

    // MARK: What the page says of the pictures

    /// The page said "All your pictures are sent" beside the notice that one could not be developed
    /// (`Evidence/NativeApp/pictures-that-stay-164.md`). One still on the iPhone waits while Development has yet to make it
    /// or tries it again, as the v2 PRD's case of a picture that cannot develop has it, and is counted as staying after that.
    func testThePageNeverSaysAllAreSentWhileAPictureStaysOnTheIPhone() async throws {
        let (eventID, filmID) = try await joinedGardenParty(camera: "disposable")
        try await shoot(filmID)
        await groupFilms.developPending()
        await groupFilms.uploadPass()
        XCTAssertEqual(groupFilms.uploadCount(eventID), "All your pictures are sent")

        try await shoot(filmID)
        try edit(try XCTUnwrap(source(filmID, 2)).url) { $0 = Data(count: $0.count) }
        await groupFilms.countWaiting()
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 waiting to send, 1 sent", "Still to develop")

        // The half-minute timer's turns.
        for turn in 1...3 {
            XCTAssertNil(groupFilms.notice)
            XCTAssertEqual(groupFilms.uploadCount(eventID), "1 waiting to send, 1 sent", "Before turn \(turn)")
            await groupFilms.developPending()
            await groupFilms.uploadPass()
        }
        XCTAssertEqual(groupFilms.notice, "This iPhone could not develop a picture of Garden Party. It stays on this iPhone and is not sent undeveloped.")
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 sent, 1 stays on this iPhone")
        XCTAssertNotNil(try source(filmID, 2))
        XCTAssertEqual(network.requested.withLock { $0 }, [1])
    }

    /// A picture can also stay with a copy in the upload queue: an Instant whose waiting copy and stored print are both
    /// damaged (`Evidence/NativeApp/damaged-waiting-picture-160.md`). It is counted once, as staying.
    func testAPictureThatStaysWithACopyInTheQueueIsNotCountedAsWaiting() async throws {
        let (eventID, filmID) = try await joinedGardenParty(camera: "instant")
        network.offline.withLock { $0 = true }
        for _ in 0..<2 {
            try await shoot(filmID)
            try await groupFilms.rolls.develop(filmID)
        }
        await groupFilms.developPending()
        for picture in await groupFilms.queue.pending() {
            let print = try groupFilms.rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: picture.exposureNumber, kind: .master)
            for file in [await groupFilms.queue.developedFile(of: picture), try XCTUnwrap(print).url] {
                try edit(file) { $0[$0.count / 2] ^= 0xFF }
            }
        }
        network.offline.withLock { $0 = false }
        await groupFilms.uploadPass()
        XCTAssertEqual(groupFilms.uploadCount(eventID), "2 waiting to send, 0 sent")
        for _ in 0..<3 { await groupFilms.developPending() }
        XCTAssertEqual(groupFilms.uploadCount(eventID), "2 stay on this iPhone")
        XCTAssertEqual(network.requested.withLock { $0 }, [])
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
        XCTAssertEqual(network.stored.withLock { $0[eventID] }, 4, "The fourth picture reached the server as exposure 4")
    }

    /// `Evidence/NativeApp/unfinished-deletion-170.md`: a deleted event's picture that iOS will not remove kept Group Films
    /// from opening, at every launch.
    func testADeletedEventsPictureThatCannotBeRemovedKeepsNoOtherGroupFilmFromOpening() async throws {
        let (keptEvent, keptFilm) = try await joined()
        let (deletedEvent, deletedFilm) = try await joinedGardenParty(camera: "disposable")
        for film in [keptFilm, deletedFilm] { try await shoot(film) }
        let folder = base.appending(path: "Rolls/Media/\(deletedFilm)")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        _ = try backend.call("hosting:deleteEvent", ["eventId": .string(deletedEvent)], signedIn: true, accountName: "Maya")
        await groupFilms.sync(deletedEvent)
        XCTAssertNil(groupFilms.place(deletedEvent))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path), "The picture could not be removed")

        func launch() throws -> GroupFilms {
            let hosting = HostingSession(signIn: DebugHostSignIn(server: server, signedIn: false), functions: network,
                                         defaults: UserDefaults(suiteName: "GroupFilmsTests-\(UUID().uuidString)")!)
            return try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base, isShared: false), identities: identities,
                                            joinHost: DebugGroupFilms.joinHost, supportAddress: nil)
        }
        for _ in 1...2 {
            let opened = try launch()
            XCTAssertEqual(opened.places.map(\.eventID), [keptEvent])
            XCTAssertEqual(opened.rolls.films.map(\.id), [keptFilm])
            XCTAssertNotNil(try opened.rolls.repository.mediaAsset(filmID: keptFilm, sequenceNumber: 1, kind: .source))
            XCTAssertNil(try opened.rolls.repository.mediaAsset(filmID: deletedFilm, sequenceNumber: 1, kind: .source))
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path), "Still to be removed")
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        XCTAssertEqual(try launch().rolls.films.map(\.id), [keptFilm])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "Tried again, and finished")
    }

    /// Review round 1, "develop-continues-with-camera-open": Development stops between pictures while the shooting screen
    /// is up (RK-V2-12) and picks up again when it closes.
    func testDevelopmentWaitsWhileTheCameraIsOpenAndResumesWhenItCloses() async throws {
        let (_, filmID) = try await joined()
        network.offline.withLock { $0 = true }
        try await shoot(filmID)
        try await shoot(filmID)
        groupFilms.rolls.capture.presented = true
        await groupFilms.developPending()
        let whileOpen = await groupFilms.queue.pending().map(\.exposureNumber)
        XCTAssertEqual(whileOpen, [], "Nothing develops while the camera is open")
        groupFilms.rolls.capture.presented = false
        await groupFilms.developPending()
        let onceClosed = await groupFilms.queue.pending().map(\.exposureNumber)
        XCTAssertEqual(onceClosed, [1, 2], "Both develop once the camera closes")
    }
}

/// Coming back to the app with Group Films (the owner's ask of 2026-12-24: find where the app makes a person wait). News
/// of a reveal, a removal or a deleted event (V2-FR-31, V2-FR-53, V2-FR-55) comes for every place side by side, held here
/// by how many questions are on their way at once, and one at a time again once the server does not answer (the owner's ask
/// of 2026-12-25: as little risk as possible). An answer changes its own place only, whatever order answers come in.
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
            var waiting: [(id: UUID, question: Question, go: CheckedContinuation<ServerError?, Never>)] = []
            var watches: [(count: Int, reached: XCTestExpectation)] = []
            var standings: [String: JSONValue] = [:]
            var news = "News"
            var fails: @Sendable (Question) -> ServerError? = { _ in nil }
        }
        private let state = Mutex(State())

        var asked: [Question] { state.withLock { $0.asked } }
        var waiting: Set<Question> { state.withLock { Set($0.waiting.map(\.question)) } }
        func hold(_ holds: @escaping @Sendable (Question) -> Bool) { state.withLock { $0.holds = holds; $0.asked = [] } }
        func answer(_ eventID: String, standing: JSONValue) { state.withLock { $0.standings[eventID] = standing } }
        /// What the server knows of its events from now on; a question already on its way brings what was known when it was asked.
        func know(_ news: String) { state.withLock { $0.news = news } }
        /// What the server fails, or never answers, from now on.
        func fail(_ fails: @escaping @Sendable (Question) -> ServerError?) { state.withLock { $0.fails = fails } }

        /// Met once this many answers are waiting to be let go.
        func waits(for count: Int) -> XCTestExpectation {
            let reached = XCTestExpectation(description: "\(count) questions on their way at once")
            state.withLock { state in
                if state.waiting.count >= count { reached.fulfill() } else { state.watches.append((count, reached)) }
            }
            return reached
        }

        /// Lets answers go, or fails them, as a dropped connection or a busy server does.
        func letGo(failing error: ServerError? = nil, _ which: (Question) -> Bool = { _ in true }) {
            letGo(failing: error) { which($1) }
        }

        private func letGo(failing error: ServerError?, _ which: (UUID, Question) -> Bool) {
            let going = state.withLock { state in
                let going = state.waiting.filter { which($0.id, $0.question) }
                state.waiting.removeAll { which($0.id, $0.question) }
                return going
            }
            for one in going { one.go.resume(returning: error) }
        }

        /// Lets one answer go, the one chosen among all that wait.
        func letOneGo(_ choose: (Int) -> Int) {
            let one = state.withLock { state in state.waiting.isEmpty ? nil : state.waiting.remove(at: choose(state.waiting.count)) }
            one?.go.resume(returning: nil)
        }

        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            let question = Question(path: path, eventID: args["eventId"]?.string ?? "")
            let (held, standing, news, failure) = state.withLock { state in
                state.asked.append(question)
                return (state.holds(question), state.standings[question.eventID], state.news, state.fails(question))
            }
            if held {
                let id = UUID()
                let error = await withTaskCancellationHandler {
                    await withCheckedContinuation { go in
                        state.withLock { state in
                            state.waiting.append((id, question, go))
                            for watch in state.watches where state.waiting.count >= watch.count { watch.reached.fulfill() }
                            state.watches.removeAll { state.waiting.count >= $0.count }
                        }
                        if Task.isCancelled { letGo(failing: .unreachable) { waiting, _ in waiting == id } }
                    }
                } onCancel: {
                    letGo(failing: .unreachable) { waiting, _ in waiting == id }
                }
                if let error { throw error }
            }
            if let failure { throw failure }
            switch path {
            case "guests:startSession":
                return ["token": "token", "expiresAt": .number(Date.now.addingTimeInterval(3_600).timeIntervalSince1970 * 1000)]
            case "joining:standing":
                return standing ?? ["event": "open", "place": "joined"]
            case "joining:memberView":
                return ["event": GroupFilmsRefreshTests.summary(question.eventID, title: "\(news) of \(question.eventID)"), "isHost": false,
                        "membershipId": "m", "guestName": "Jo", "status": "joined", "exposuresUsed": 0, "withdrawnThrough": 0,
                        "storedExposures": [], "removedExposures": []]
            case "hosting:view":
                guard case .object(var view) = GroupFilmsRefreshTests.summary(question.eventID, title: "The Host's \(news)") else { return .null }
                view.merge(["rolls": ["setAside": 25, "taken": 1, "free": 24, "limit": 200], "picturesArrived": 0, "guests": [],
                            "reports": [], "webAlbum": false]) { _, new in new }
                return .object(view)
            default:
                return [:]
            }
        }
    }

    /// An event numbered by its id, a higher number joined and opened later.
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
        try startAfresh()
    }

    /// A phone that holds no Group Film yet, in a folder of its own, and a server that holds no answer yet. What the phone
    /// before still asks, the server before answers.
    private func startAfresh() throws {
        server?.hold { _ in false }
        server?.letGo()
        server = HeldAnswers()
        let hosting = HostingSession(signIn: DebugHostSignIn(server: DebugHostingServer(accountName: nil), signedIn: false), functions: server,
                                     defaults: UserDefaults(suiteName: "GroupFilmsRefreshTests-\(UUID().uuidString)")!)
        let identities = MemoryGuestIdentityStore()
        _ = try identities.identity()
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base.appending(path: UUID().uuidString), isShared: false),
                                              identities: identities, joinHost: nil, supportAddress: nil)
    }

    override func tearDown() async throws {
        server.hold { _ in false }
        server.letGo()
        groupFilms.enteredBackground()
        try? FileManager.default.removeItem(at: base)
    }

    /// Places a guest joined, one after another, each with its Roll's Film unless the test needs none.
    private func place(_ count: Int, withRolls: Bool = true, asGuest guest: String? = nil) throws {
        for number in 1...count {
            let eventID = "event-\(number)"
            let summary: EventSummary = try Self.summary(eventID, title: "Before").decoded()
            let film = withRolls ? try groupFilms.rolls.loadEventRoll(eventID: eventID, camera: CameraCatalog.disposable1990s, title: "Before",
                                                                      filmStock: nil, exposuresUsed: 0) : nil
            groupFilms.adoptForTesting(LocalPlace(eventID: eventID, summary: summary, isHost: false, asGuest: true, guestPublicID: guest,
                                                  place: .joined, rollFilmID: film?.id, guestName: "Jo"))
        }
    }

    /// One event whose Host has a Roll in it too.
    private func hostOnePlace() throws {
        try place(1)
        var hosted = try XCTUnwrap(groupFilms.place("event-1"))
        hosted.isHost = true
        hosted.asGuest = false
        groupFilms.adoptForTesting(hosted)
    }

    private func questions(_ numbers: some Sequence<Int>) -> Set<Question> {
        Set(numbers.flatMap { number in ["joining:standing", "joining:memberView"].map { Question(path: $0, eventID: "event-\(number)") } })
    }

    /// The place asked about next, alone and with both questions at once, or one after the other. They are answered.
    private func answerNextPlace(together: Bool) async throws -> String {
        let next = server.waits(for: together ? 2 : 1)
        await fulfillment(of: [next], timeout: 30)
        let eventID = try XCTUnwrap(server.waiting.first?.eventID)
        let standing = Question(path: "joining:standing", eventID: eventID), view = Question(path: "joining:memberView", eventID: eventID)
        XCTAssertEqual(server.waiting, together ? [standing, view] : [standing])
        server.letGo()
        if !together {
            let after = server.waits(for: 1)
            await fulfillment(of: [after], timeout: 30)
            XCTAssertEqual(server.waiting, [view])
            server.letGo()
        }
        return eventID
    }

    private func oweAWithdrawal(_ eventID: String, through exposure: Int = 1) {
        XCTAssertNotNil(groupFilms.place(eventID))
        // Each place anew, since one taken in alone would become the last that was joined.
        for var place in groupFilms.places {
            if place.eventID == eventID { place.pendingWithdrawal = exposure }
            groupFilms.adoptForTesting(place)
        }
    }

    /// A picture taken after a withdrawal the server is still owed.
    private func queueAPictureAfterAWithdrawal(_ eventID: String) async throws {
        oweAWithdrawal(eventID)
        try await groupFilms.queue.enqueue(eventID: eventID, exposureNumber: 2, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil, check: PictureCheck.version)
    }

    /// In the order they were joined, as one after another, so none is asked about later than before.
    func testTenPlacesAreAskedAboutInTwoRoundTripsInTheOrderTheyWereJoined() async throws {
        try place(10)
        await groupFilms.refresh()
        server.hold { _ in true }
        let first = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [first], timeout: 30)
        XCTAssertEqual(server.waiting, questions(1...5), "Five places at once, both questions of each, and no sixth")
        server.letGo()
        let second = server.waits(for: 10)
        await fulfillment(of: [second], timeout: 30)
        XCTAssertEqual(server.waiting, questions(6...10))
        server.letGo()
        await pass.value
        XCTAssertEqual(server.asked.count, 20, "The same two questions a place as one after another")
        XCTAssertEqual(Set(groupFilms.places.map(\.summary.title)), Set((1...10).map { "News of event-\($0)" }))
    }

    /// V2-FR-50 and V2-FR-53: a removed guest's pictures never leave the phone, and a withdrawal is told before a later
    /// picture of its guest is sent.
    func testAPassSendsPicturesOnlyOnceEveryPlaceHasAnswered() async throws {
        try place(2)
        server.answer("event-1", standing: ["event": "open", "place": "removed"])
        try await groupFilms.queue.enqueue(eventID: "event-1", exposureNumber: 2, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil, check: PictureCheck.version)
        try await queueAPictureAfterAWithdrawal("event-2")
        server.hold { $0.path == "joining:standing" || $0.path == "pictures:requestUpload" }
        let standings = server.waits(for: 2)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [standings], timeout: 30)
        let early = server.waits(for: 3)
        early.isInverted = true
        // Nothing tells that no upload has begun. One that has asks well within this; one that comes later passes without
        // showing anything, and never fails.
        await fulfillment(of: [early], timeout: 0.2)
        server.letGo()
        let upload = server.waits(for: 1)
        await fulfillment(of: [upload], timeout: 30)
        await pass.value
        let told = try XCTUnwrap(server.asked.firstIndex(of: Question(path: "joining:withdraw", eventID: "event-2")))
        let sent = try XCTUnwrap(server.asked.firstIndex(of: Question(path: "pictures:requestUpload", eventID: "event-2")))
        let viewed = try XCTUnwrap(server.asked.firstIndex(of: Question(path: "joining:memberView", eventID: "event-2")))
        XCTAssertLessThan(told, sent)
        XCTAssertLessThan(told, viewed, "The view knows of the withdrawal")
        XCTAssertFalse(server.asked.contains(Question(path: "pictures:requestUpload", eventID: "event-1")))
    }

    /// V2-FR-50: the server takes every picture it holds of a guest who withdraws, so one sent before it was told would
    /// be lost.
    func testAPictureTakenAfterAWithdrawalWaitsUntilTheServerWasTold() async throws {
        let withdraw = Question(path: "joining:withdraw", eventID: "event-1"), upload = Question(path: "pictures:requestUpload", eventID: "event-1")
        for error in [ServerError.unreachable, .failed("HTTP 429"), .refused(.unauthenticated)] {
            try startAfresh()
            try place(1, withRolls: false)
            await groupFilms.sync("event-1")
            try await queueAPictureAfterAWithdrawal("event-1")
            server.fail { $0 == withdraw ? error : nil }
            server.hold { _ in false }
            await groupFilms.uploadPass()
            XCTAssertEqual(server.asked, [withdraw], "\(error)")
            server.fail { _ in nil }
            server.hold { _ in false }
            await groupFilms.uploadPass()
            XCTAssertEqual(server.asked.prefix(2), [withdraw, upload], "\(error)")
            XCTAssertNil(groupFilms.place("event-1")?.pendingWithdrawal)
        }
    }

    /// V2-FR-50: a second one that came late would take the pictures sent after the first.
    func testAWithdrawalIsToldOnceAtATimeAndOneMadeMeanwhileAfterIt() async throws {
        let withdraw = Question(path: "joining:withdraw", eventID: "event-1")
        try place(1, withRolls: false)
        await groupFilms.sync("event-1")
        try await queueAPictureAfterAWithdrawal("event-1")
        server.hold { $0 == withdraw }
        let first = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [first], timeout: 30)
        let second = server.waits(for: 2)
        second.isInverted = true
        let uploads = Task { await groupFilms.uploadPass() }
        // Nothing tells when the upload has met the withdrawal on its way. One that has not by now passes without showing
        // anything, and never fails.
        await fulfillment(of: [second], timeout: 0.2)
        oweAWithdrawal("event-1", through: 2)
        server.letGo()
        let last = server.waits(for: 1)
        await fulfillment(of: [last], timeout: 30)
        XCTAssertFalse(server.asked.contains { $0.path == "pictures:requestUpload" })
        server.letGo()
        await sync.value
        await uploads.value
        XCTAssertEqual(server.asked.count { $0 == withdraw }, 2)
        XCTAssertNil(groupFilms.place("event-1")?.pendingWithdrawal)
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

    func testAnAnswerForWhoeverHeldThePlaceBeforeLeavesTheNewGuestsPicturesAlone() async throws {
        try place(1, withRolls: false)
        server.answer("event-1", standing: ["event": "open", "place": "removed"])
        server.hold { $0.path == "joining:standing" }
        let standing = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [standing], timeout: 30)
        await groupFilms.deleteGuestIdentity()
        try place(1, withRolls: false, asGuest: "someone-new")
        try await groupFilms.queue.enqueue(eventID: "event-1", exposureNumber: 1, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil, check: PictureCheck.version)
        server.letGo()
        _ = await sync.value
        XCTAssertEqual(groupFilms.place("event-1")?.place, .joined)
        let waiting = await groupFilms.queue.pending()
        XCTAssertEqual(waiting.count, 1)
    }

    func testLeavingAndANewGuestNameAreNotUndoneByAViewAskedForBefore() async throws {
        try place(2, withRolls: false)
        await groupFilms.refresh()
        server.hold { $0.path == "joining:memberView" }
        let views = server.waits(for: 2)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [views], timeout: 30)
        await groupFilms.leave("event-1")
        let named = await groupFilms.setGuestName("event-2", "Joanna")
        XCTAssertTrue(named)
        server.letGo()
        await pass.value
        XCTAssertEqual(groupFilms.place("event-1")?.place, .left)
        XCTAssertEqual(groupFilms.place("event-2")?.guestName, "Joanna")
    }

    /// The Host's view is there while the one as a member is still on its way, and the one asked for last has the last word.
    func testAHostHasTheirOwnViewFirstAndEndsWithTheNewerOne() async throws {
        try hostOnePlace()
        server.hold { _ in true }
        let first = server.waits(for: 2)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [first], timeout: 30)
        XCTAssertEqual(server.waiting, Set(["joining:standing", "hosting:view"].map { Question(path: $0, eventID: "event-1") }), "Both at once")
        server.know("Newer news")
        server.letGo()
        let last = server.waits(for: 1)
        await fulfillment(of: [last], timeout: 30)
        XCTAssertEqual(server.waiting, [Question(path: "joining:memberView", eventID: "event-1")])
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "The Host's News")
        server.letGo()
        _ = await sync.value
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "Newer news of event-1")
    }

    /// The Host changed their event while a view as a member was still on its way, and then the other way round.
    func testAViewAskedForEarlierNeverReplacesTheNewerOneOfTheOtherKind() async throws {
        try hostOnePlace()
        server.hold { $0.path == "joining:memberView" }
        let member = server.waits(for: 1)
        let sync = Task { await groupFilms.sync("event-1") }
        await fulfillment(of: [member], timeout: 30)
        server.know("Newer news")
        await groupFilms.refreshHostView("event-1")
        server.letGo()
        _ = await sync.value
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "The Host's Newer news")

        server.hold { $0.path == "hosting:view" }
        let host = server.waits(for: 1)
        let earlier = Task { await groupFilms.refreshHostView("event-1") }
        await fulfillment(of: [host], timeout: 30)
        server.hold { _ in false }
        server.fail { $0.path == "hosting:view" ? .unreachable : nil }
        server.know("Newest news")
        await groupFilms.sync("event-1")
        server.letGo()
        _ = await earlier.value
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "Newest news of event-1")
    }

    func testAHostsViewLeavesThePlaceOfWhoeverHoldsItMeanwhileAlone() async throws {
        try hostOnePlace()
        server.hold { _ in true }
        let view = server.waits(for: 1)
        let asking = Task { await groupFilms.refreshHostView("event-1") }
        await fulfillment(of: [view], timeout: 30)
        try place(1, withRolls: false, asGuest: "someone-new")
        server.letGo()
        _ = await asking.value
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "Before")
        XCTAssertNil(groupFilms.hostViews["event-1"])
    }

    func testAViewTheHostAskedForEarlierNeverReplacesANewerOne() async throws {
        try hostOnePlace()
        server.hold { _ in true }
        let first = server.waits(for: 1)
        let earlier = Task { await groupFilms.refreshHostView("event-1") }
        await fulfillment(of: [first], timeout: 30)
        server.hold { _ in false }
        server.know("newer news")
        await groupFilms.refreshHostView("event-1")
        server.letGo()
        _ = await earlier.value
        XCTAssertEqual(groupFilms.place("event-1")?.summary.title, "The Host's newer news")
        XCTAssertEqual(groupFilms.hostViews["event-1"]?.summary.title, "The Host's newer news")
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

    func testAfterADroppedConnectionPlacesAreAskedAboutOneAtATime() async throws {
        try place(7)
        await groupFilms.refresh()
        for place in groupFilms.places { groupFilms.adoptForTesting(try place.with(title: "Before")) }
        server.hold { _ in true }
        let five = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [five], timeout: 30)
        server.letGo(failing: .unreachable)
        var alone: [String] = []
        for together in [false, true, false, true, true, true, true] { alone.append(try await answerNextPlace(together: together)) }
        await pass.value
        XCTAssertEqual(alone, ["event-6", "event-7", "event-1", "event-2", "event-3", "event-4", "event-5"],
                       "Those not asked about yet, then those the server did not answer for, each in the order they were joined")
        XCTAssertEqual(Set(groupFilms.places.map(\.summary.title)), Set((1...7).map { "News of event-\($0)" }))
        XCTAssertEqual(server.asked.count, 24)
    }

    /// The server has too much to do and refuses some of what it is asked at once.
    func testAPlaceABusyServerTurnedAwayIsAskedAboutOnceMoreAlone() async throws {
        try place(7)
        await groupFilms.refresh()
        server.hold { _ in true }
        let five = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [five], timeout: 30)
        server.letGo { !["event-1", "event-3"].contains($0.eventID) }
        let rest = server.waits(for: 8)
        await fulfillment(of: [rest], timeout: 30)
        server.letGo(failing: .failed("HTTP 429")) { ["event-1", "event-3"].contains($0.eventID) }
        server.letGo()
        let alone = [try await answerNextPlace(together: false), try await answerNextPlace(together: true)]
        await pass.value
        XCTAssertEqual(alone, ["event-1", "event-3"])
        XCTAssertEqual(server.asked.count, 18, "A place that was answered for is not asked about again")
    }

    /// In the order they were joined, whichever was turned away first.
    func testEveryPlaceABusyServerTurnedAwayIsAskedAboutOnceMore() async throws {
        try place(2, withRolls: false)
        for var place in groupFilms.places {
            place.isHost = place.eventID == "event-1"
            groupFilms.adoptForTesting(place)
        }
        await groupFilms.refresh()
        server.hold { _ in true }
        let both = server.waits(for: 4)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [both], timeout: 30)
        server.letGo(failing: .failed("HTTP 429")) { $0.eventID == "event-2" }
        server.letGo()
        // A Host's view as a member follows their own, so the first event is turned away after the second.
        let hosted = server.waits(for: 1)
        await fulfillment(of: [hosted], timeout: 30)
        XCTAssertEqual(server.waiting, [Question(path: "joining:memberView", eventID: "event-1")])
        server.letGo(failing: .failed("HTTP 429"))
        let alone = server.waits(for: 1)
        await fulfillment(of: [alone], timeout: 30)
        XCTAssertEqual(server.waiting, [Question(path: "joining:standing", eventID: "event-1")])
        server.letGo(failing: .failed("HTTP 429"))
        let last = server.waits(for: 1)
        await fulfillment(of: [last], timeout: 30)
        XCTAssertEqual(server.waiting, [Question(path: "joining:standing", eventID: "event-2")])
        server.hold { _ in false }
        server.letGo()
        await pass.value
    }

    /// Whichever of its questions has no answer, and whyever: a phone that could not get a sign-in token for a moment is told
    /// it is not signed in.
    func testAPlaceIsAskedAboutOnceMoreWhicheverQuestionHasNoAnswer() async throws {
        let standing = Question(path: "joining:standing", eventID: "event-2")
        for path in ["joining:standing", "joining:memberView", "hosting:view"] {
            for error in [ServerError.unreachable, .failed("HTTP 429"), .refused(.unauthenticated)] {
                try startAfresh()
                try place(2, withRolls: false)
                var asked = try XCTUnwrap(groupFilms.place("event-2"))
                asked.isHost = path == "hosting:view"
                groupFilms.adoptForTesting(asked)
                await groupFilms.refresh()
                // The two asked for together are both held, so neither is asked for only after the hold has changed.
                server.hold { $0.eventID == "event-2" }
                let first = server.waits(for: 2)
                let pass = Task { await groupFilms.refresh() }
                await fulfillment(of: [first], timeout: 30)
                server.hold { $0 == standing }
                server.letGo { $0 == standing && path != standing.path }
                server.letGo(failing: error)
                let again = server.waits(for: 1)
                await fulfillment(of: [again], timeout: 30)
                XCTAssertEqual(server.waiting, [standing], "\(path) \(error)")
                server.letGo()
                await pass.value
            }
        }
    }

    func testARefusalIsTheServersWordAndPlacesStaySideBySide() async throws {
        try place(6, withRolls: false)
        await groupFilms.refresh()
        server.hold { _ in true }
        let five = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [five], timeout: 30)
        server.letGo(failing: .refused(.notAMember)) { $0.eventID == "event-1" }
        let next = server.waits(for: 10)
        await fulfillment(of: [next], timeout: 30)
        XCTAssertEqual(server.waiting, questions(2...6))
        server.letGo()
        await pass.value
        XCTAssertEqual(server.asked.count, 12)
    }

    /// One failed request for a sign-in token fails every question waiting for it, and says nothing of the server.
    func testPlacesStaySideBySideWhereASignInTokenCouldNotBeHad() async throws {
        try place(7, withRolls: false)
        await groupFilms.refresh()
        server.hold { _ in true }
        let five = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [five], timeout: 30)
        server.letGo(failing: .refused(.unauthenticated))
        let rest = server.waits(for: 4)
        await fulfillment(of: [rest], timeout: 30)
        XCTAssertEqual(server.waiting, questions(6...7), "Those not asked about yet")
        server.letGo()
        let again = server.waits(for: 10)
        await fulfillment(of: [again], timeout: 30)
        XCTAssertEqual(server.waiting, questions(1...5), "Then those without an answer")
        server.letGo()
        await pass.value
    }

    /// A pass gives up on a silent network no later than one place after another did: what is asked together is one wait,
    /// and every place after it asks one question. Then each asks one once more, with the pictures under way. The silence
    /// starts with a return, or after the first answers of the first check, when only the session of a place that owes a
    /// withdrawal is still to be started.
    func testASilentNetworkIsWaitedForNoOftenerThanThereArePlaces() async throws {
        for count in [1, 2, 3, 7] {
            let all = (1...count).map { "event-\($0)" }, together = all.prefix(5)
            for isReturn in [true, false] {
                try startAfresh()
                try place(count, withRolls: false)
                if isReturn { await groupFilms.refresh() }
                let last = together.last!
                if !isReturn { oweAWithdrawal(last) }
                server.hold { isReturn || $0.path != "guests:startSession" || $0.eventID == last }
                let silent = server.waits(for: 2 * together.count)
                let pass = Task { await groupFilms.refresh() }
                await fulfillment(of: [silent], timeout: 30)
                if !isReturn { server.letGo { $0 == Question(path: "joining:standing", eventID: last) } }
                server.fail { _ in .unreachable }
                server.hold { _ in false }
                server.letGo(failing: .unreachable)
                await pass.value
                let after = server.asked.map(\.eventID)
                XCTAssertEqual(after.prefix(count - together.count), all.dropFirst(5), "One wait for those asked together, and one for each after them")
                XCTAssertEqual(after.dropFirst(count - together.count).sorted(), all.sorted())
            }
        }
    }

    /// The pictures wait for no place a second time.
    func testAPlaceTheConnectionFailedForHoldsNoPictureUp() async throws {
        try place(2, withRolls: false)
        // Not a pass, whose uploads could still be running when the picture joins the queue.
        for number in 1...2 { await groupFilms.sync("event-\(number)") }
        try await groupFilms.queue.enqueue(eventID: "event-1", exposureNumber: 1, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil, check: PictureCheck.version)
        server.hold { _ in true }
        let both = server.waits(for: 4)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [both], timeout: 30)
        server.letGo(failing: .unreachable)
        // The upload and the standing of the first of the two asked about again, neither of them answered.
        let next = server.waits(for: 2)
        await fulfillment(of: [next], timeout: 30)
        XCTAssertEqual(server.waiting.count { $0.path == "pictures:requestUpload" }, 1)
        server.hold { _ in false }
        server.letGo()
        await pass.value
    }

    /// One place after another asked for no session where the standing had no answer, and so waited for none.
    func testAPlaceWithoutAStandingWaitsForNoGuestSession() async throws {
        try place(2, withRolls: false)
        let paths = ["joining:standing", "guests:startSession", "joining:memberView"]
        server.hold { _ in true }
        let first = server.waits(for: 2)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [first], timeout: 30)
        XCTAssertEqual(server.waiting, Set(paths.prefix(2).map { Question(path: $0, eventID: "event-1") }), "Both at once")
        server.hold { _ in false }
        server.letGo(failing: .unreachable) { $0.path == "joining:standing" }
        await pass.value
        XCTAssertEqual(server.asked, [2, 1].flatMap { number in paths.map { Question(path: $0, eventID: "event-\(number)") } })
    }

    /// Convex refused some of eight sessions started at once for one guest.
    func testAFirstCheckStartsOneGuestSessionAtATime() async throws {
        try place(7, withRolls: false)
        server.hold { $0.path == "guests:startSession" }
        let pass = Task { await groupFilms.refresh() }
        for number in 1...7 {
            let next = server.waits(for: 1)
            await fulfillment(of: [next], timeout: 30)
            XCTAssertEqual(server.waiting, [Question(path: "guests:startSession", eventID: "event-\(number)")])
            server.letGo()
        }
        await pass.value
        XCTAssertEqual(server.asked.count, 21)
    }

    func testAReturnTakesOverFromThePassBefore() async throws {
        try place(7)
        await groupFilms.refresh()
        server.hold { _ in true }
        let before = server.waits(for: 10)
        let pass = Task { await groupFilms.refresh() }
        await fulfillment(of: [before], timeout: 30)
        let anew = server.waits(for: 20)
        groupFilms.becameActive()
        await fulfillment(of: [anew], timeout: 30)
        server.letGo()
        let last = server.waits(for: 4)
        await fulfillment(of: [last], timeout: 30)
        await pass.value
        XCTAssertEqual(server.waiting, questions(6...7))
        XCTAssertEqual(server.asked.count, 24, "The pass from before asks about no further place")
    }

    func testAReturnTakesOverFromAPassThatAsksOnceMore() async throws {
        try place(2, withRolls: false)
        await groupFilms.refresh()
        server.hold { _ in true }
        let both = server.waits(for: 4)
        let before = Task { await groupFilms.refresh() }
        await fulfillment(of: [both], timeout: 30)
        server.letGo(failing: .failed("HTTP 429"))
        let again = server.waits(for: 1)
        await fulfillment(of: [again], timeout: 30)
        let anew = server.waits(for: 5)
        let next = Task { await groupFilms.refresh() }
        await fulfillment(of: [anew], timeout: 30)
        server.hold { _ in false }
        server.letGo()
        await before.value
        await next.value
        XCTAssertEqual(server.asked.map(\.path), ["joining:memberView"], "The place it had begun with, and not the other")
    }

    /// Two returns and an event's own page, all on their way at once, with their answers let go in 40 different orders. The
    /// server's news changes between the first questions and the last, one event is deleted, one guest removed while a
    /// picture waits, one owes a withdrawal and has a later picture waiting, and one event is never answered for.
    func testInWhateverOrderAnswersComeEveryPlaceEndsWithTheNewestNews() async throws {
        for seed in 1...40 {
            var random = Seeded(state: UInt64(seed))
            try startAfresh()
            try place(7, withRolls: false)
            // Not a pass, whose uploads could still be running when the pictures below join the queue.
            for number in 1...7 { await groupFilms.sync("event-\(number)") }
            try await groupFilms.queue.enqueue(eventID: "event-2", exposureNumber: 2, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil, check: PictureCheck.version)
            try await queueAPictureAfterAWithdrawal("event-3")

            server.fail { $0.eventID == "event-6" ? .unreachable : nil }
            server.hold { _ in true }
            // The place that owes a withdrawal is asked about one question at a time.
            let before = server.waits(for: 9)
            let earlier = Task { await groupFilms.refresh() }
            await fulfillment(of: [before], timeout: 30)
            for _ in 0..<Int.random(in: 0...9, using: &random) {
                server.letOneGo { Int.random(in: 0..<$0, using: &random) }
                await Task.yield()
            }
            server.know("New news")
            server.answer("event-1", standing: ["event": "deleted", "place": "none"])
            server.answer("event-2", standing: ["event": "open", "place": "removed"])
            let opened = "event-\(Int.random(in: 1...7, using: &random))"
            let asking = [earlier, Task { await groupFilms.refresh() }, Task { await groupFilms.sync(opened) }]
            let ended = Mutex(false)
            let all = Task { for one in asking { await one.value }; ended.withLock { $0 = true } }
            while !ended.withLock({ $0 }) {
                server.letOneGo { Int.random(in: 0..<$0, using: &random) }
                try await Task.sleep(for: .microseconds(200))
            }
            await all.value
            var asked = server.asked
            server.hold { _ in false }
            server.letGo()
            await groupFilms.uploadPass()
            asked += server.asked

            XCTAssertNil(groupFilms.place("event-1"), "seed \(seed)")
            XCTAssertEqual(groupFilms.place("event-2")?.place, .removed, "seed \(seed)")
            for number in [3, 4, 5, 7] {
                XCTAssertEqual(groupFilms.place("event-\(number)")?.summary.title, "New news of event-\(number)", "seed \(seed)")
            }
            XCTAssertEqual(groupFilms.place("event-6")?.place, .joined, "seed \(seed)")
            let told = try XCTUnwrap(asked.firstIndex(of: Question(path: "joining:withdraw", eventID: "event-3")), "seed \(seed)")
            let sent = try XCTUnwrap(asked.firstIndex(of: Question(path: "pictures:requestUpload", eventID: "event-3")), "seed \(seed)")
            XCTAssertLessThan(told, sent, "seed \(seed)")
            XCTAssertFalse(asked.contains(Question(path: "pictures:requestUpload", eventID: "event-2")), "seed \(seed)")
        }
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

/// The same numbers for the same seed, so an order that failed comes back.
private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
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
