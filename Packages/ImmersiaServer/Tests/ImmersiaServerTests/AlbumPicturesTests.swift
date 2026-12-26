import CoreGraphics
import Foundation
@testable import ImmersiaServer
import Synchronization
import XCTest

/// How the revealed album and its pictures reach the screen (v2 PRD V2-FR-45): the album a page at a time, and the
/// pictures from their copies on this iPhone, or from read addresses that last a minute (Backend/convex/lib/storage.ts).
/// What was slow is held by what the server and the bucket are asked for (Evidence/NativeApp/album-pictures-kept-128.md,
/// album-pages-130.md).
@MainActor
final class AlbumPicturesTests: XCTestCase {
    private let event = "k57event"
    private var root: URL!
    private var picture = Data()
    private var copies: AlbumCopies!
    private var clock = ContinuousClock.now
    private var server: AlbumServer!
    /// How long a reply takes on this connection.
    private var replyTakes = Duration.zero

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "album-copies-\(UUID().uuidString)", directoryHint: .isDirectory)
        copies = AlbumCopies(directory: root)
        // A picture developed by the Disposable, 800 x 1200.
        picture = try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../App/Immersia/Sources/Resources/Introduction/introduction-disposable.jpg"))
        PictureBucket.start(with: picture)
    }

    override func tearDown() async throws {
        PictureBucket.release()
        try? FileManager.default.removeItem(at: root)
    }

    /// The album of this many pictures just opened, with what the app does around the server's replies (`GroupFilms`).
    private func page(of pictures: Int, onAnOlderServer isOlder: Bool = false) async throws -> AlbumPictures {
        if server == nil { server = AlbumServer(pictures: pictures, isOlder: isOlder) }
        let functions = EventServer(functions: server)
        let page = AlbumPictures(eventID: event, copies: copies, session: PictureBucket.session(), pause: .milliseconds(5),
                                 now: { [unowned self] in clock }) { [unowned self] next, limit in
            let asked = clock
            clock += replyTakes
            let page = try await functions.albumPage(eventID: event, after: next, limit: limit, as: .account)
            await copies.list(page, eventID: event, asked: asked)
            return page
        } askForAddresses: { [unowned self] pictures in
            clock += replyTakes
            let addresses = try await functions.pictureAddresses(eventID: event, pictureIDs: pictures, as: .account)
            await copies.remove(Set(pictures).subtracting(addresses.map(\.pictureId)), eventID: event)
            return addresses
        }
        try await page.load()
        return page
    }

    /// The pictures of the album as shown, each at the place of its number, nil where there is a gap.
    private func shown(_ page: AlbumPictures) -> [String?] {
        let entries = page.album?.entries ?? []
        XCTAssertEqual(entries.map(\.number), Array(1..<entries.count + 1))
        return entries.map { if case .picture(let picture) = $0 { picture.pictureId } else { nil } }
    }

    /// The pictures as the grid's cells ask for them, all at once; how many came.
    private func cells(_ numbers: ClosedRange<Int>, of page: AlbumPictures) async -> Int {
        let tasks = numbers.map { number in Task { await page.image(of: "p\(number)", covering: 423) != nil } }
        var came = 0
        for task in tasks where await task.value { came += 1 }
        return came
    }

    private func kept(_ picture: String) -> Data? { try? Data(contentsOf: copies.file(picture, eventID: event)) }

    // MARK: Opening again

    func testOpeningTheAlbumAgainDownloadsNoPictureAgain() async throws {
        let first = await cells(1...15, of: try await page(of: 50))
        XCTAssertEqual(first, 15)
        XCTAssertEqual(PictureBucket.asked.count, 15)
        let again = await cells(1...15, of: try await page(of: 50))
        XCTAssertEqual(again, 15)
        XCTAssertEqual(PictureBucket.asked.count, 15, "the second opening reads the copies")
        XCTAssertEqual(server.asked, ["60 from 1", "60 from 1"], "each opening asks the server, which decides who sees the album")
    }

    func testTheGridDecodesAPictureAtItsCellsSizeAndFullScreenWhole() async throws {
        let page = try await page(of: 1)
        let cell = await page.image(of: "p1", covering: 423), whole = await page.image(of: "p1")
        XCTAssertEqual(cell.map { [$0.width, $0.height] }, [423, 635])
        XCTAssertEqual(whole.map { [$0.width, $0.height] }, [800, 1200])
    }

    // MARK: A page at a time

    func testTheAlbumOpensWithItsFirstPageAndReadsOnAsThePersonScrolls() async throws {
        let page = try await page(of: 5_400)
        XCTAssertEqual(server.asked, ["60 from 1"], "opening the largest album reads one page of it")
        XCTAssertEqual(page.album?.places, 5_400, "every picture has its number before its page is read")
        XCTAssertEqual(page.album?.pictures(), 5_400)
        for number in 1...30 { await page.reach(number + 30) }
        XCTAssertEqual(server.asked.count, 1, "nothing is asked before it is near")
        await page.reach(61)
        XCTAssertEqual(server.asked, ["60 from 1", "60 from 61"])
        XCTAssertEqual(shown(page), (1...120).map { "p\($0)" })
        // As far as a person flings the list.
        await page.reach(700)
        XCTAssertEqual(server.asked.dropFirst(2), ["200 from 121", "200 from 321", "180 from 521"])
        XCTAssertEqual(shown(page), (1...700).map { "p\($0)" })
        await page.reach(5_430)
        XCTAssertEqual(shown(page), (1...5_400).map { "p\($0)" })
        let asked = server.asked.count
        await page.reach(5_430)
        XCTAssertEqual(server.asked.count, asked, "the end was read")
    }

    /// Every picture in capture order with its number (V2-FR-41, V2-FR-43), whichever page a late one lands on.
    func testALatePictureOnAPageReadBeforeMovesEveryNumberAfterIt() async throws {
        let page = try await page(of: 300)
        await page.reach(100)
        server.change { $0.pictures.insert(("late", 3.5), at: 3) }
        await page.reach(150)
        XCTAssertEqual(shown(page), Array(server.album.prefix(180)))
        XCTAssertEqual(shown(page)[3], "late")
        // One on a page not read yet, and one while the album is read again.
        server.change { $0.pictures.insert(("later", 250.5), at: 251) }
        server.change { $0.meanwhile = { $0.pictures.insert(("latest", 1.5), at: 1) } }
        await page.reach(400)
        try await page.load()
        XCTAssertEqual(shown(page), server.album)
        XCTAssertEqual(page.album?.places, 303)
        XCTAssertEqual(Set(shown(page)).count, 303)
    }

    /// A removed picture leaves the album as a gap with its number (V2-FR-41, V2-FR-53), on a page read before too.
    func testAPictureRemovedBetweenTwoPagesIsAGapOnBothAndItsCopyGoes() async throws {
        let page = try await page(of: 300)
        _ = await cells(1...4, of: page)
        XCTAssertNotNil(kept("p3"))
        server.change { $0.removed = ["p3", "p100", "p290"] }
        await page.reach(110)
        XCTAssertEqual(shown(page), server.album.prefix(120).map { $0 })
        XCTAssertEqual(page.album?.pictures(), 297, "those of pages not read yet are counted out too")
        XCTAssertNil(kept("p3"))
        let image = await page.image(of: "p3", covering: 423)
        XCTAssertNil(image)
        XCTAssertNotNil(kept("p4"))
    }

    func testTheNextPageComesOnceTheConnectionIsBackWithNothingTapped() async throws {
        let page = try await page(of: 300)
        server.change { $0.failures = [.unreachable, .unreachable, .failed("The server failed.")] }
        await page.reach(90)
        XCTAssertEqual(shown(page), (1...120).map { "p\($0)" })
        XCTAssertEqual(server.asked, ["60 from 1", "60 from 61", "60 from 61", "60 from 61", "60 from 61"])
        // Someone the Host removed meanwhile gets no more of it.
        server.change { $0.failures = [.refused(.notAMember)] }
        await page.reach(180)
        XCTAssertEqual(server.asked.count, 6)
        XCTAssertEqual(shown(page).count, 120)
    }

    /// The app reaches phones before the server's new functions do, or after them.
    func testAServerFromBeforeThePagesGivesTheAlbumWholeAndItsAddressesWithIt() async throws {
        let page = try await page(of: 300, onAnOlderServer: true)
        XCTAssertEqual(shown(page), (1...300).map { "p\($0)" })
        await page.reach(330)
        _ = await cells(200...203, of: page)
        XCTAssertEqual(server.asked, ["60 from 1", "whole album"])
        server.change { $0.removed = ["p201"] }
        clock += .seconds(65)
        let came = await cells(200...203, of: page)
        XCTAssertEqual(came, 3)
        XCTAssertEqual(server.asked.dropFirst(2), ["addresses of 60", "60 from 1", "whole album"])
        XCTAssertEqual(shown(page), server.album)
        XCTAssertNil(kept("p201"))
        XCTAssertNotNil(kept("p200"))
        let saved = try await page.next(notAmong: ["p1", "p2"])
        XCTAssertEqual(saved?.pictureId, "p3")
        XCTAssertEqual(server.asked.count, 5)
    }

    // MARK: Saving

    func testSavingAPictureAsksForItsAddressAlone() async throws {
        let page = try await page(of: 300)
        await page.reach(100)
        clock += .seconds(65)
        let asked = server.asked.count
        let fresh = try await page.current("p100")
        XCTAssertEqual(server.asked.dropFirst(asked), ["addresses of 1"])
        XCTAssertEqual(fresh?.url.query(), "signature=\(server.asked.count)")
        server.change { $0.removed = ["p7"] }
        let gone = try await page.current("p7")
        XCTAssertNil(gone)
        XCTAssertNil(shown(page)[6])
    }

    /// Any member saves the whole album (V2-FR-44), in its order, resuming after an interruption. It took a whole album's
    /// reply each time the addresses ran out.
    func testSavingTheWholeAlbumReadsOnAndAsksForTheAddressesOfAFewPicturesAtATime() async throws {
        let page = try await page(of: 450)
        var saved: [String] = [], failed = 0
        func save() async throws {
            while let picture = try await page.next(notAmong: Set(saved)) {
                saved.append(picture.pictureId)
                clock += .seconds(10)
                if saved.count == 100 { server.change { $0.removed = ["p5", "p130", "p400"]; $0.failures = [.unreachable] } }
            }
        }
        do { try await save() } catch ServerError.unreachable { failed += 1 }
        XCTAssertEqual(failed, 1)
        XCTAssertLessThan(saved.count, 110)
        try await save()
        XCTAssertEqual(saved, (1...450).map { "p\($0)" }.filter { $0 != "p130" && $0 != "p400" })
        XCTAssertEqual(server.asked.filter { $0.contains("from") }, ["60 from 1", "200 from 61", "200 from 261"])
        let addresses = server.asked.compactMap { $0.contains("addresses") ? Int($0.split(separator: " ").last!) : nil }
        XCTAssertEqual(addresses.max(), 20)
        XCTAssertLessThan(addresses.count, 80, "about one question for the pictures a minute saves")
    }

    // MARK: Addresses that run out

    func testAPageLeftOpenAsksForNewAddressesOnceForAllItsCells() async throws {
        let page = try await page(of: 300)
        await page.reach(300)
        let asked = server.asked.count
        clock += .seconds(65)
        let came = await cells(130...153, of: page)
        XCTAssertEqual(came, 24)
        XCTAssertEqual(server.asked.dropFirst(asked), ["addresses of 60"])
        XCTAssertEqual(Set(PictureBucket.asked.map(\.signature)), [asked + 1], "an address that has run out is never tried")
        // Full screen it is one picture, whatever is around it.
        let full = await page.image(of: "p250")
        XCTAssertNotNil(full)
        XCTAssertEqual(server.asked.dropFirst(asked + 1), ["addresses of 1"])
    }

    /// A removed picture leaves the album within a minute (V2-FR-51, V2-FR-53), so a kept copy too is drawn only while a
    /// reply that lists it is under a minute old.
    func testACopyOfAPictureRemovedSinceIsNotDrawnFromAnOldReply() async throws {
        let shown = await cells(1...4, of: try await page(of: 4))
        XCTAssertEqual(shown, 4)
        let page = try await page(of: 4)
        server.change { $0.removed = ["p3"] }
        clock += .seconds(65)
        let came = await cells(1...4, of: page)
        XCTAssertEqual(came, 3)
        XCTAssertEqual(server.asked, ["60 from 1", "60 from 1", "addresses of 4"])
        XCTAssertNil(kept("p3"))
        XCTAssertEqual(PictureBucket.asked.count, 4, "the others are read from their copies")
    }

    func testAnAddressTheBucketRefusesIsAskedForOnceMore() async throws {
        let page = try await page(of: 50)
        PictureBucket.change { $0.refusesSignaturesUpTo = 1 }
        let came = await cells(1...8, of: page)
        XCTAssertEqual(came, 8)
        XCTAssertEqual(server.asked, ["60 from 1", "addresses of 50"])
        PictureBucket.change { $0.refusesSignaturesUpTo = .max }
        let refused = await page.image(of: "p9", covering: 423)
        XCTAssertNil(refused)
        XCTAssertEqual(server.asked.count, 3)
        XCTAssertEqual(PictureBucket.asked.filter { $0.picture == "p9" }.map(\.signature), [2, 3])
    }

    /// The largest album's reply, whole, can take over a minute on a slow connection: asking for it over and over would
    /// show no more and use up the person's data.
    func testAReplySlowerThanItsAddressesLastIsNotAskedForAgain() async throws {
        replyTakes = .seconds(64)
        let page = try await page(of: 50, onAnOlderServer: true)
        PictureBucket.change { $0.refusesSignaturesUpTo = .max }
        let came = await cells(1...24, of: page)
        XCTAssertEqual(came, 0)
        XCTAssertEqual(server.asked, ["60 from 1", "whole album"])
        // A tap on Save asks again.
        replyTakes = .zero
        let tapped = try await page.current("p1")
        XCTAssertNotNil(tapped)
    }

    // MARK: A connection that drops

    func testPicturesComeOnceTheConnectionIsBackWithNothingTapped() async throws {
        let page = try await page(of: 50)
        PictureBucket.change { $0.connectionsThatFail = 20 }
        let came = await cells(1...8, of: page)
        XCTAssertEqual(came, 8)
        XCTAssertEqual(PictureBucket.asked.count, 28)
    }

    func testAPictureCutShortIsNeverKeptAndIsDownloadedAgain() async throws {
        let page = try await page(of: 1)
        PictureBucket.change { $0.cutShort = 1; $0.holds = true }
        let cell = Task { await page.image(of: "p1") }
        try await PictureBucket.waits(for: 1)
        PictureBucket.releaseHeld()
        // The second request shows the first was not taken for the picture.
        try await PictureBucket.waits(for: 2)
        XCTAssertNil(kept("p1"))
        PictureBucket.release()
        let image = await cell.value
        XCTAssertNotNil(image)
        XCTAssertEqual(kept("p1"), picture)
    }

    func testAPictureWhoseLengthTheServerDoesNotSayIsShownAndNotKept() async throws {
        let page = try await page(of: 1)
        PictureBucket.change { $0.saysLength = false }
        let image = await page.image(of: "p1")
        XCTAssertNotNil(image)
        XCTAssertNil(kept("p1"), "nothing tells whether all of it came")
    }

    // MARK: Scrolling

    func testAScreenOfPicturesDownloadsAtATimeAndACellThatLeavesAsksForNone() async throws {
        let page = try await page(of: 100)
        PictureBucket.change { $0.holds = true }
        func cells(_ numbers: ClosedRange<Int>) -> [Task<Bool, Never>] {
            numbers.map { number in Task { await page.image(of: "p\(number)", covering: 423) != nil } }
        }
        let screen = cells(1...24)
        try await PictureBucket.waits(for: 24)
        let next = cells(25...48)
        // One opened full screen does not wait behind the grid.
        let full = Task { await page.image(of: "p60") }
        try await PictureBucket.waits(for: 25)
        for cell in next { cell.cancel() }
        for cell in next { _ = await cell.value }
        PictureBucket.release()
        for cell in screen { _ = await cell.value }
        _ = await full.value
        XCTAssertEqual(Set(PictureBucket.asked.map(\.picture)), Set((1...24).map { "p\($0)" } + ["p60"]))
    }

    // MARK: What is kept

    /// The Host removed the event's album from this person, or a picture from the album, while a picture was on its way.
    func testAPictureThatArrivesAfterItsEventLeftIsNotKept() async throws {
        let page = try await page(of: 1)
        PictureBucket.change { $0.holds = true }
        let cell = Task { await page.image(of: "p1") }
        try await PictureBucket.waits(for: 1)
        await copies.remove(eventID: event)
        PictureBucket.release()
        _ = await cell.value
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appending(path: event).path))
    }
}

/// What this iPhone may keep of other people's pictures (v2 PRD V2-FR-45, V2-FR-51 to V2-FR-57): nothing that has left
/// the album, and nothing of an event that has gone.
final class AlbumCopiesTests: XCTestCase {
    private var root: URL!
    private var copies: AlbumCopies!
    private let start = ContinuousClock.now

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "album-copies-\(UUID().uuidString)", directoryHint: .isDirectory)
        copies = AlbumCopies(directory: root)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func keep(_ pictures: [String], of event: String, asked: Duration = .zero) async throws {
        await copies.list(try albumReply(pictures), eventID: event, asked: start + asked)
        for picture in pictures { await copies.keep(Data(repeating: 1, count: 1_000), of: picture, eventID: event) }
    }

    private func files(_ event: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: event).path)) ?? [])
    }

    func testACopyGoesWithTheFirstReplyThatNoLongerListsItsPicture() async throws {
        try await keep(["p1", "p2", "p3"], of: "wedding")
        XCTAssertEqual(files("wedding"), ["p1", "p2", "p3"])
        await copies.list(try albumReply(["p1", "p3"]), eventID: "wedding", asked: start + .seconds(5))
        XCTAssertEqual(files("wedding"), ["p1", "p3"])
        await copies.keep(Data([1]), of: "p2", eventID: "wedding")
        XCTAssertEqual(files("wedding"), ["p1", "p3"], "one still on its way is not kept either")
        // A reply asked for earlier that arrives last.
        await copies.list(try albumReply(["p1", "p2", "p3"]), eventID: "wedding", asked: start + .seconds(2))
        await copies.keep(Data([1]), of: "p2", eventID: "wedding")
        XCTAssertEqual(files("wedding"), ["p1", "p3"])
    }

    /// An album opened again reads its first page alone, which says nothing of the pictures after it but which have gone.
    func testAPageTakesOnlyTheCopiesOfThePicturesItSaysHaveGone() async throws {
        try await keep(["p1", "p2", "p3", "p4"], of: "wedding")
        await copies.list(try albumReply(["p1", "p2"], of: 4), eventID: "wedding", asked: start + .seconds(5))
        XCTAssertEqual(files("wedding"), ["p1", "p2", "p3", "p4"])
        await copies.list(try albumReply(["p1", "p2"], of: 4, gone: ["p3"]), eventID: "wedding", asked: start + .seconds(6))
        XCTAssertEqual(files("wedding"), ["p1", "p2", "p4"])
        await copies.keep(Data([1]), of: "p3", eventID: "wedding")
        XCTAssertEqual(files("wedding"), ["p1", "p2", "p4"], "one still on its way is not kept either")
    }

    func testAnEventsCopiesGoWithItAndNoneIsKeptUntilTheServerListsThemAgain() async throws {
        try await keep(["p1"], of: "wedding")
        try await keep(["p1"], of: "party")
        await copies.keepOnly(eventIDs: ["party"])
        await copies.keep(Data([1]), of: "p1", eventID: "wedding")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["party"])
        XCTAssertEqual(files("party"), ["p1"])
        // After a launch, with nothing listed yet, as a stop before the deletion leaves it.
        await AlbumCopies(directory: root).keepOnly(eventIDs: [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testTheOldestCopiesPastTheLimitGo() async throws {
        try await keep(["p1", "p2"], of: "wedding")
        try await keep(["p1", "p2"], of: "party")
        for (index, file) in ["wedding/p1", "party/p1", "wedding/p2", "party/p2"].enumerated() {
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000 + Double(index))],
                                                  ofItemAtPath: root.appending(path: file).path)
        }
        await copies.trim(to: 2_500)
        XCTAssertEqual(files("wedding"), ["p2"])
        XCTAssertEqual(files("party"), ["p2"])
    }

    func testTheCopiesAreInNoBackup() async throws {
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}

/// An album reply listing the pictures: the whole album, or its first page where it has more.
private func albumReply(_ pictures: [String], of length: Int? = nil, gone: [String] = []) throws -> Album {
    var reply: [String: JSONValue] = ["camera": "disposable", "isHost": false,
                                      "entries": .array(pictures.enumerated().map { entry($1, number: $0 + 1, captureTime: 0, signature: 1) })]
    if let length {
        reply["length"] = .number(Double(length))
        reply["gone"] = .array(gone.map(JSONValue.string))
        reply["next"] = ["captureTime": 0, "createdAt": 0, "number": .number(Double(pictures.count))]
    }
    return try JSONValue.object(reply).decoded()
}

private func entry(_ picture: String, number: Int, captureTime: Double, signature: Int) -> JSONValue {
    ["number": .number(Double(number)), "removed": false, "pictureId": .string(picture), "exposureNumber": .number(Double(number)),
     "shooterName": "Jo", "captureTime": .number(captureTime), "contentType": "image/jpeg", "size": 5_000_000, "sha256": "x",
     "url": .string("https://bucket.example/full/\(picture)?signature=\(signature)"),
     "viewUrl": .string("https://bucket.example/\(picture)?signature=\(signature)"), "expiresAt": 1_790_000_060_000, "mine": false]
}

/// The server's album functions (Backend/convex/reads.ts) over one event's pictures, or those of a server from before the
/// pages. Every reply signs new addresses.
private final class AlbumServer: ServerFunctions, @unchecked Sendable {
    struct State {
        /// In capture order.
        var pictures: [(id: String, captureTime: Double)]
        var removed: Set<String> = []
        let isOlder: Bool
        /// What the next questions meet in place of an answer.
        var failures: [ServerError] = []
        /// What happens to the album right after the next answer.
        var meanwhile: ((inout State) -> Void)?
        fileprivate var asked: [String] = []
    }

    private let state: Mutex<State>

    init(pictures: Int, isOlder: Bool) {
        state = Mutex(State(pictures: (1...pictures).map { ("p\($0)", Double($0)) }, isOlder: isOlder))
    }

    func change(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }
    var asked: [String] { state.withLock { $0.asked } }
    /// Every place of the album in order, nil where a picture was removed.
    var album: [String?] { state.withLock { state in state.pictures.map { state.removed.contains($0.id) ? nil : $0.id } } }

    func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
        try state.withLock { (state) throws(ServerError) -> JSONValue in
            let after = args["after"], limit = args["limit"]?.number.map(Int.init), named = args["pictureIds"]?.array
            let first = Int(after?["number"]?.number ?? 0) + 1
            state.asked.append(named.map { "addresses of \($0.count)" } ?? limit.map { "\($0) from \(first)" } ?? "whole album")
            if !state.failures.isEmpty { throw state.failures.removeFirst() }
            // What a deployment in production answers for a function it does not have.
            if state.isOlder, path != "reads:album" { throw .failed("[Request ID: 1] Server Error") }
            defer { state.meanwhile?(&state); state.meanwhile = nil }
            let signature = state.asked.count
            if let named {
                return .array(state.pictures.filter { named.contains(.string($0.id)) && !state.removed.contains($0.id) }
                    .map { entry($0.id, number: 0, captureTime: $0.captureTime, signature: signature) })
            }
            let rest = state.pictures.filter { $0.captureTime > after?["captureTime"]?.number ?? 0 }
            let page = Array(rest.prefix(limit ?? rest.count))
            let entries: [JSONValue] = page.enumerated().map { index, picture in
                state.removed.contains(picture.id) ? ["number": .number(Double(first + index)), "removed": true]
                    : entry(picture.id, number: first + index, captureTime: picture.captureTime, signature: signature)
            }
            var reply: [String: JSONValue] = ["camera": "disposable", "isHost": false, "entries": .array(entries)]
            if limit != nil {
                reply["length"] = .number(Double(state.pictures.count))
                reply["gone"] = .array(state.removed.sorted().map(JSONValue.string))
                reply["next"] = page.count == rest.count ? .null
                    : ["captureTime": .number(page.last!.captureTime), "createdAt": 0, "number": .number(Double(first + page.count - 1))]
            }
            return .object(reply)
        }
    }
}

/// The picture bucket, whose addresses can run out, on a connection that can fail, hold a picture back or cut it short.
private final class PictureBucket: URLProtocol, @unchecked Sendable {
    struct State {
        var picture = Data()
        var refusesSignaturesUpTo = 0
        var connectionsThatFail = 0
        var cutShort = 0
        var saysLength = true
        var holds = false
        fileprivate var asked: [(picture: String, signature: Int)] = []
        fileprivate var held: [PictureBucket] = []
    }

    private static let state = Mutex(State())

    static func start(with picture: Data) { state.withLock { $0 = State(); $0.picture = picture } }
    static func change(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }
    static var asked: [(picture: String, signature: Int)] { state.withLock { $0.asked } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PictureBucket.self]
        return URLSession(configuration: configuration)
    }

    /// Answers every request held back, and holds no more.
    static func release() {
        state.withLock { $0.holds = false }
        releaseHeld()
    }

    static func releaseHeld() {
        let held = state.withLock { state in defer { state.held = [] }; return state.held }
        for request in held { request.answer() }
    }

    static func waits(for requests: Int) async throws {
        for _ in 0..<2_000 {
            if asked.count >= requests { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("the bucket was asked \(asked.count) times, not \(requests)")
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { Self.state.withLock { $0.held.removeAll { $0 === self } } }

    override func startLoading() {
        let url = request.url!
        let signature = Int(url.query()!.split(separator: "=")[1])!
        let holds = Self.state.withLock { state in
            state.asked.append((url.lastPathComponent, signature))
            if state.holds { state.held.append(self) }
            return state.holds
        }
        if !holds { answer() }
    }

    private func answer() {
        let url = request.url!, signature = Int(url.query()!.split(separator: "=")[1])!
        let (state, fails, isCut) = Self.state.withLock { state in
            let fails = state.connectionsThatFail > 0, isCut = !fails && state.cutShort > 0
            if fails { state.connectionsThatFail -= 1 }
            if isCut { state.cutShort -= 1 }
            return (state, fails, isCut)
        }
        if fails {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        let refused = signature <= state.refusesSignaturesUpTo
        let response = HTTPURLResponse(url: url, statusCode: refused ? 403 : 200, httpVersion: "HTTP/1.1",
                                       headerFields: state.saysLength && !refused ? ["Content-Length": "\(state.picture.count)"] : nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: refused ? Data() : isCut ? state.picture.prefix(state.picture.count / 2) : state.picture)
        client?.urlProtocolDidFinishLoading(self)
    }
}
