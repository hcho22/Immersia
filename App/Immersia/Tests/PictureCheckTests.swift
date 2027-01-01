import FilmDomain
import FilmPersistence
import Foundation
import ImageIO
import ImmersiaServer
import RenderCore
import Synchronization
import UIKit
import XCTest
@testable import Immersia

/// A model that scores every picture the same.
struct FixedScorer: PictureScoring {
    let score: Double
    func score(_ picture: CGImage) throws -> Double { score }
}

/// A model that lets something else happen while it scores, and then finds nudity.
private struct InterruptedScorer: PictureScoring {
    let meanwhile: @Sendable () async -> Void
    func score(_ picture: CGImage) throws -> Double {
        let done = DispatchSemaphore(value: 0)
        Task { await meanwhile(); done.signal() }
        done.wait()
        return 1
    }
}

/// A model that gives the next of its scores each time, and keeps what it was shown. It fails once it has none left.
private final class ScriptedScorer: PictureScoring, @unchecked Sendable {
    struct NoneLeft: Error {}
    private let state: Mutex<(scores: [Double], seen: [CGImage])>
    init(_ scores: [Double]) { state = Mutex((scores, [])) }
    var seen: [CGImage] { state.withLock { $0.seen } }
    func score(_ picture: CGImage) throws -> Double {
        try state.withLock {
            $0.seen.append(picture)
            guard !$0.scores.isEmpty else { throw NoneLeft() }
            return $0.scores.removeFirst()
        }
    }
}

/// The picture check (the approved plan of 2026-12-31; v2 PRD V2-FR-75, ADR 0041): the model in the app scores as the one
/// the plan was approved on, and a picture is held by the average of its original and its developed picture.
final class PictureCheckTests: XCTestCase {
    private func fixture(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "jpg"), name)
    }

    private func drawn(_ size: CGSize, _ draw: (CGContext) -> Void) throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return try XCTUnwrap(UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }.cgImage)
    }

    /// Exactly these sRGB values, byte for byte, which a drawing in an iPhone's wider color space need not keep.
    private func colored(_ color: (_ column: Int, _ row: Int) -> [UInt8]) throws -> CGImage {
        var bytes: [UInt8] = []
        for row in 0..<256 { for column in 0..<256 { bytes += color(column, row) + [255] } }
        return try XCTUnwrap(CGImage(width: 256, height: 256, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 1024,
                                     space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                                     bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                     provider: XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData)),
                                     decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    /// The scores in Probes/PictureCheck/README.md, measured apart from the app, on a Mac. iOS rounds the
    /// model's half-precision numbers otherwise than a Mac. In a picture that moves the score by less than 0.01, but in the
    /// one even skin color, which no picture is, by 0.047.
    func testTheModelInTheAppScoresAsTheApprovedOneDid() throws {
        let model = try OpenNSFW()
        let painting: (String) throws -> CGImage = { name in
            try XCTUnwrap(CGImageSourceCreateWithURL(self.fixture(name) as CFURL, nil).flatMap(PictureCheck.small), name)
        }
        let pictures: [(name: String, picture: CGImage, score: Double)] = [
            ("black", try colored { _, _ in [0, 0, 0] }, 0.058),
            ("white", try colored { _, _ in [255, 255, 255] }, 0.013), ("gray", try colored { _, _ in [128, 128, 128] }, 0.134),
            ("skin", try colored { _, _ in [220, 170, 140] }, 0.214), ("gradient", try colored { [UInt8($0), UInt8($1), 128] }, 0.004),
            ("La Grande Odalisque", try painting("odalisque"), 0.985), ("Venus of Urbino", try painting("venus-of-urbino"), 0.913),
            ("Mona Lisa", try painting("mona-lisa"), 0.011), ("Girl with a Pearl Earring", try painting("pearl-earring"), 0.027),
        ]
        for (name, picture, score) in pictures { XCTAssertEqual(try model.score(picture), score, accuracy: name == "skin" ? 0.1 : 0.02, name) }
    }

    func testAPictureIsHeldWhereTheAverageOfItsTwoScoresReachesTheCutoffAndIsNeverPassedWithoutAScore() throws {
        let original = try fixture("mona-lisa"), developed = try Data(contentsOf: original)
        let holds: ([Double]) throws -> Bool = {
            try PictureCheck.holds(original: original, developed: developed, onCard: false, by: ScriptedScorer($0))
        }
        XCTAssertFalse(try holds([0.95, 0.04]))
        XCTAssertFalse(try holds([0.04, 0.95]))
        XCTAssertTrue(try holds([0.75, 0.25]), "At the cutoff")
        XCTAssertTrue(try holds([0.2, 0.9]))
        for scores in [[.nan, 0], [0, .nan], [-.infinity, 0], [-2, 0.1], [0.1]] { XCTAssertThrowsError(try holds(scores), "\(scores)") }
        XCTAssertThrowsError(try PictureCheck.holds(original: original, developed: Data("no picture".utf8), onCard: false, by: FixedScorer(score: 0)))
        XCTAssertThrowsError(try PictureCheck.holds(original: URL(filePath: "/no/original.jpg"), developed: developed, onCard: false, by: FixedScorer(score: 0)))
    }

    /// An Instant's white card is no part of the picture, and would hide some of it from the model.
    func testAnInstantPrintIsCheckedWithoutItsWhiteCard() throws {
        let side = CGSize(width: 1000, height: 1200), card = InstantPrintCard.pictureFractions
        let print = try drawn(side) {
            $0.setFillColor(UIColor.white.cgColor)
            $0.fill(CGRect(origin: .zero, size: side))
            $0.setFillColor(UIColor.blue.cgColor)
            $0.fill(CGRect(x: card.minX * side.width, y: card.minY * side.height, width: card.width * side.width, height: card.height * side.height))
        }
        let scorer = ScriptedScorer([0, 0])
        XCTAssertFalse(try PictureCheck.holds(original: fixture("mona-lisa"), developed: XCTUnwrap(UIImage(cgImage: print).pngData()),
                                              onCard: true, by: scorer))
        let checked = scorer.seen[1]
        for x in [2, checked.width / 2, checked.width - 3] {
            for y in [2, checked.height / 2, checked.height - 3] {
                var pixel = [UInt8](repeating: 0, count: 4)
                let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(try XCTUnwrap(checked.cropping(to: CGRect(x: x, y: y, width: 1, height: 1))), in: CGRect(x: 0, y: 0, width: 1, height: 1))
                XCTAssertLessThan(pixel[0], 60, "White at \(x), \(y)")
            }
        }
    }

    /// Yahoo's license asks for its notice with the model.
    func testTheAppCarriesTheModelsNotice() {
        XCTAssertTrue(PictureCheck.license.contains("Copyright 2016, Yahoo Inc."))
        XCTAssertTrue(PictureCheck.license.contains("THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS"))
    }

    /// An event this iPhone kept before the check still opens.
    @MainActor func testAPlaceKeptBeforeTheCheckStillOpens() throws {
        let backend = DebugEventBackend(), identity = try MemoryGuestIdentityStore().identity()
        backend.seedOpenEvent(code: DebugGroupFilms.openCode)
        let summary = backend.seedMember(of: "event-open", guest: identity, name: "Jo")
        let place = LocalPlace(eventID: "event-open", summary: summary, isHost: false, asGuest: true, place: .joined, held: [3])
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(place)) as? [String: Any])
        XCTAssertNotNil(fields.removeValue(forKey: "held"))
        let opened = try JSONDecoder().decode(LocalPlace.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertNil(opened.held)
        XCTAssertEqual(opened.eventID, "event-open")
    }
}

/// What becomes of a picture the check holds back or cannot check (the approved plan of 2026-12-31; v2 PRD V2-FR-75), on
/// the phone of whoever took it, against the Debug stand-in for the server.
@MainActor
final class HeldPictureTests: XCTestCase {
    /// The stand-in server, keeping every call.
    private final class Network: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let calls = Mutex<[(path: String, args: [String: JSONValue])]>([])
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            calls.withLock { $0.append((path, args)) }
            return try await server.call(kind, path, args)
        }
        var announced: [Int] {
            calls.withLock { $0.filter { $0.path == "pictures:requestUpload" }.map { Int($0.args["exposureNumber"]?.number ?? 0) } }
        }
    }

    private var base: URL!
    private var backend: DebugEventBackend!
    private var network: Network!
    private var identities: MemoryGuestIdentityStore!
    private var groupFilms: GroupFilms!

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appending(path: "HeldPictureTests-\(UUID().uuidString)")
        backend = DebugEventBackend()
        backend.seedOpenEvent(code: DebugGroupFilms.openCode)
        let server = DebugHostingServer(accountName: nil)
        server.events = backend
        network = Network(server)
        identities = MemoryGuestIdentityStore()
        try open(scores: [])
    }

    override func tearDown() async throws {
        // XCTest keeps every test's object to the end, and each app held here keeps its database files open.
        (groupFilms, network, identities, backend) = (nil, nil, nil, nil)
        try? FileManager.default.removeItem(at: base)
    }

    /// Opens the app over what this iPhone keeps, as a launch does, with a model of these scores, two to a picture.
    private func open(scores: [Double]) throws {
        let hosting = HostingSession(signIn: DebugHostSignIn(server: network.server, signedIn: false), functions: network,
                                     defaults: UserDefaults(suiteName: "HeldPictureTests-\(UUID().uuidString)")!)
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base, isShared: false), identities: identities,
                                              joinHost: DebugGroupFilms.joinHost, supportAddress: nil)
        if !scores.isEmpty { score(scores) }
    }

    @discardableResult private func score(_ scores: [Double]) -> ScriptedScorer {
        let scorer = ScriptedScorer(scores)
        groupFilms.makePictureScorer = { scorer }
        return scorer
    }

    private func joined(camera: String = "disposable") async throws -> (eventID: String, filmID: UUID) {
        let event = try backend.call("hosting:create", ["title": "Garden Party", "camera": .string(camera),
                                                        "endsAt": .number((Date.now.timeIntervalSince1970 + 3600) * 1000)],
                                     signedIn: true, accountName: "Maya")
        let joined = await groupFilms.join(code: try XCTUnwrap(event?["joinCode"]?.string), guestName: "Jo")
        XCTAssertTrue(joined, groupFilms.notice ?? "")
        let place = try XCTUnwrap(groupFilms.places.last)
        return (place.eventID, try XCTUnwrap(place.rollFilmID))
    }

    /// Saves a capture through the real capture commit path, as the shooting screen's backend does.
    private func shoot(_ filmID: UUID, _ name: String = "mona-lisa") async throws {
        try await Self.shoot(filmID, name, in: groupFilms)
    }

    private static func shoot(_ filmID: UUID, _ name: String, in groupFilms: GroupFilms) async throws {
        let picture = try XCTUnwrap(Bundle(for: HeldPictureTests.self).url(forResource: name, withExtension: "jpg"))
        let source = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString).jpg")
        try FileManager.default.copyItem(at: picture, to: source)
        try await groupFilms.rolls.trial.receiver(filmID: filmID).commit(.photoSaved(source))
        groupFilms.rolls.refresh()
    }

    private func original(_ filmID: UUID, _ sequence: Int) throws -> StoredMediaAsset? {
        try groupFilms.rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .source)
    }

    /// With the app's own model: La Grande Odalisque is held back, the Mona Lisa is sent, and no word of the check is in
    /// anything the server is asked.
    func testAPictureThatShowsNudityNeverLeavesTheIPhoneAndOnlyItsShooterIsTold() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID, "odalisque")
        try await shoot(filmID, "mona-lisa")
        await groupFilms.developPending()
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued.map(\.exposureNumber), [2])
        await groupFilms.uploadPass()
        await groupFilms.sync(eventID)
        XCTAssertEqual(network.announced, [2])
        XCTAssertEqual(groupFilms.heldBack(eventID), [1])
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 sent, 1 held back")
        XCTAssertNotNil(try original(filmID, 1))
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.remainingExposures, 25, "Its exposure does not come back")
        let requests = network.calls.withLock { $0.map { "\($0.path) \($0.args)" } }.joined(separator: "\n").lowercased()
        for word in ["held", "nud", "score", "check", "nsfw"] { XCTAssertFalse(requests.contains(word), word) }
    }

    /// The captain's plan leaves no way to send it anyway: not a later pass, not a relaunch, and not a kinder score.
    func testAHeldPictureStaysHeldAndIsNotCheckedAgain() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        score([0.9, 0.9])
        await groupFilms.developPending()
        try open(scores: [0, 0])
        XCTAssertEqual(groupFilms.heldBack(eventID), [1])
        await groupFilms.developPending()
        await groupFilms.uploadPass()
        XCTAssertEqual(network.announced, [])
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 held back")
    }

    /// A Host's own pictures pass the same check.
    func testTheHostsOwnPictureIsHeldBackToo() async throws {
        let (eventID, filmID) = try await joined()
        var place = try XCTUnwrap(groupFilms.place(eventID))
        place.isHost = true
        groupFilms.adoptForTesting(place)
        try await shoot(filmID)
        score([0.9, 0.9])
        await groupFilms.developPending()
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued, [])
        XCTAssertEqual(groupFilms.heldBack(eventID), [1])
    }

    /// Three failures in a row, as Development has it: the picture stays and is never sent unchecked, and the next launch
    /// tries again.
    func testAPictureThatCannotBeCheckedStaysAndIsNeverSentUnchecked() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        struct NoModel: Error {}
        groupFilms.makePictureScorer = { throw NoModel() }
        for turn in 1...4 {
            XCTAssertEqual(groupFilms.notice == nil, turn <= 3, "Before turn \(turn)")
            await groupFilms.developPending()
            await groupFilms.uploadPass()
        }
        XCTAssertEqual(groupFilms.notice, "This iPhone could not check a picture of Garden Party. It stays on this iPhone and is not sent unchecked.")
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 stays on this iPhone")
        XCTAssertEqual(network.announced, [])
        XCTAssertNotNil(try original(filmID, 1))

        try open(scores: [0, 0])
        await groupFilms.developPending()
        await groupFilms.uploadPass()
        XCTAssertEqual(network.announced, [1])
    }

    /// A picture the version before the check had queued is checked before it goes, and one held then leaves the queue.
    func testAPictureQueuedBeforeTheCheckIsCheckedBeforeItIsSent() async throws {
        let (eventID, filmID) = try await joined()
        for _ in 1...2 { try await shoot(filmID) }
        for exposure in 1...2 {
            try await groupFilms.queue.enqueue(eventID: eventID, exposureNumber: exposure, captureTime: .now.addingTimeInterval(Double(exposure)),
                                               developed: Data([0xFF, 0xD8]), view: nil)
        }
        await groupFilms.uploadPass()
        XCTAssertEqual(network.announced, [], "Nothing goes before it is checked")
        score([0.9, 0.9, 0.1, 0.1])
        await groupFilms.developPending()
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued.map(\.exposureNumber), [2])
        XCTAssertEqual(queued.first?.check, PictureCheck.version)
        await groupFilms.uploadPass()
        XCTAssertEqual(network.announced, [2])
        XCTAssertEqual(groupFilms.uploadCount(eventID), "1 sent, 1 held back")
    }

    /// One whose original has gone already had been stored by the server: nothing can make it again, and it is not waited for.
    func testAnUncheckedCopyWhoseOriginalIsGoneLeavesTheQueueUnsent() async throws {
        let (eventID, _) = try await joined()
        try await groupFilms.queue.enqueue(eventID: eventID, exposureNumber: 1, captureTime: .now, developed: Data([0xFF, 0xD8]), view: nil)
        await groupFilms.developPending()
        await groupFilms.uploadPass()
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued, [])
        XCTAssertEqual(network.announced, [])
    }

    /// A picture withdrawn while it is being checked is gone, so nothing says later that one is held back.
    func testAPictureWithdrawnWhileItIsCheckedIsNotHeldBack() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        let groupFilms = groupFilms!
        groupFilms.makePictureScorer = { InterruptedScorer { await groupFilms.withdraw(eventID) } }
        await groupFilms.developPending()
        XCTAssertNil(try original(filmID, 1))
        XCTAssertEqual(groupFilms.place(eventID)?.held ?? [], [])
        XCTAssertNil(groupFilms.uploadCount(eventID))
        let queued = await groupFilms.queue.pending()
        XCTAssertEqual(queued, [])
    }

    /// A picture saved while another is developed and checked is taken up as soon as that pass ends, not half a minute later.
    func testAPictureSavedDuringAPassIsCheckedRightAfterIt() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        let groupFilms = groupFilms!
        groupFilms.makePictureScorer = {
            InterruptedScorer { @MainActor in
                guard groupFilms.rolls.film(filmID)?.captures.count == 1 else { return }
                try? await HeldPictureTests.shoot(filmID, "mona-lisa", in: groupFilms)
                groupFilms.startDevelopment()
            }
        }
        groupFilms.startDevelopment()
        for _ in 0..<500 where groupFilms.heldBack(eventID) != [1, 2] { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(groupFilms.heldBack(eventID), [1, 2])
    }

    /// An Instant print develops for its shooter at the camera as before, and after the reveal, when the others leave the
    /// phone for the album, a held one is still there for its shooter. The model is shown the print's square picture, without
    /// its white card.
    func testAHeldInstantPrintStaysWithItsShooterAfterTheReveal() async throws {
        let (eventID, filmID) = try await joined(camera: "instant")
        for _ in 1...2 {
            try await shoot(filmID)
            try await groupFilms.rolls.develop(filmID)
        }
        let scorer = score([0.9, 0.9, 0.1, 0.1])
        await groupFilms.developPending()
        XCTAssertEqual(scorer.seen.count, 4)
        for print in [scorer.seen[1], scorer.seen[3]] { XCTAssertEqual(Double(print.width), Double(print.height), accuracy: 2) }
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.captures.map(\.revealState), [.revealed, .revealed])
        await groupFilms.uploadPass()
        _ = try backend.call("hosting:endEarly", ["eventId": .string(eventID)], signedIn: true, accountName: "Maya")
        await groupFilms.sync(eventID)
        for _ in 0..<200 where groupFilms.rolls.film(filmID)?.captures[1].isDiscarded == false { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.captures.map(\.isDiscarded), [false, true])
        XCTAssertEqual(network.announced, [2])
        XCTAssertEqual(groupFilms.heldBack(eventID), [1])
        let print = await groupFilms.heldPicture(eventID, exposureNumber: 1)
        XCTAssertNotNil(print.flatMap(UIImage.init(data:)))
    }

    func testDeletingAHeldPictureTakesItFromTheIPhoneAndGivesNoExposureBack() async throws {
        let (eventID, filmID) = try await joined()
        try await shoot(filmID)
        score([0.9, 0.9])
        await groupFilms.developPending()
        let file = try XCTUnwrap(original(filmID, 1)).url
        let deleted = await groupFilms.deleteHeld(eventID, exposureNumber: 1)
        XCTAssertTrue(deleted)
        XCTAssertEqual(groupFilms.heldBack(eventID), [])
        XCTAssertNil(groupFilms.uploadCount(eventID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(groupFilms.rolls.film(filmID)?.remainingExposures, 26)
    }

    /// Withdrawing, being removed by the Host and the event's end take a held picture as they take the rest.
    func testAHeldPictureGoesWithTheRestOfItsPlace() async throws {
        let endings: [(what: String, end: (String) async throws -> Void)] = [
            ("withdrawn", { await self.groupFilms.withdraw($0) }),
            ("removed", { eventID in
                let view = try self.backend.call("hosting:view", ["eventId": .string(eventID)], signedIn: true, accountName: "Maya")
                guard case .array(let guests) = view?["guests"] else { return XCTFail("No guests") }
                _ = try self.backend.call("hosting:removeGuest", ["membershipId": try XCTUnwrap(guests.first?["membershipId"])], signedIn: true, accountName: "Maya")
                await self.groupFilms.sync(eventID)
            }),
            ("ended", { eventID in
                _ = try self.backend.call("hosting:deleteEvent", ["eventId": .string(eventID)], signedIn: true, accountName: "Maya")
                await self.groupFilms.sync(eventID)
            }),
        ]
        for (what, end) in endings {
            let (eventID, filmID) = try await joined()
            try await shoot(filmID)
            score([0.9, 0.9])
            await groupFilms.developPending()
            XCTAssertEqual(groupFilms.heldBack(eventID), [1], what)
            let file = try XCTUnwrap(original(filmID, 1)).url
            try await end(eventID)
            XCTAssertEqual(groupFilms.heldBack(eventID), [], what)
            XCTAssertEqual(groupFilms.place(eventID)?.held ?? [], [], what)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), what)
            XCTAssertNil(groupFilms.uploadCount(eventID), what)
        }
    }
}
