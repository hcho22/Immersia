import CoreGraphics
import Foundation
@testable import ImmersiaServer
import Network
import Synchronization
import XCTest

/// How the revealed album's pictures reach the screen (v2 PRD V2-FR-45): from their copies on this iPhone, or from read
/// addresses that last a minute (Backend/convex/lib/storage.ts). What was slow is held by counts of what the server and
/// the bucket are asked for (Evidence/NativeApp/album-pictures-kept-128.md).
@MainActor
final class AlbumPicturesTests: XCTestCase {
    private let event = "k57event"
    private var root: URL!
    private var picture = Data()
    private var copies: AlbumCopies!
    private var clock = ContinuousClock.now
    private var albumsAsked = 0
    /// Pictures the Host has removed since.
    private var removed: Set<String> = []
    /// How long an album reply takes on this connection.
    private var replyTakes = Duration.zero
    /// What the server answers instead of the album.
    private var noAlbum: ServerError?
    /// The next answer waits on its way to this iPhone until `heldAnswer` is resumed.
    private var holdsAnswer = false
    private var heldAnswer: CheckedContinuation<Void, Never>?

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "album-copies-\(UUID().uuidString)", directoryHint: .isDirectory)
        copies = AlbumCopies(directory: root)
        await copies.keepOnly(eventIDs: [event]).value
        // A picture developed by the Disposable, 800 x 1200.
        picture = try Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../App/Immersia/Sources/Resources/Introduction/introduction-disposable.jpg"))
        PictureBucket.start(with: picture)
    }

    override func tearDown() async throws {
        PictureBucket.release()
        try? FileManager.default.removeItem(at: root)
    }

    /// An album page just opened: every reply of the server signs new addresses.
    private func page(of pictures: Int) async throws -> AlbumPictures {
        let page = closedPage(of: pictures)
        try await page.load()
        return page
    }

    /// The same before its album is asked for. What it asks lists and deletes the copies as the app does.
    private func closedPage(of pictures: Int) -> AlbumPictures {
        AlbumPictures(eventID: event, copies: copies, session: PictureBucket.session(), pause: .milliseconds(5),
                      now: { [unowned self] in clock }) { [unowned self] in
            let asked = clock
            albumsAsked += 1
            let refusal = noAlbum
            let album = try albumReply((1...pictures).map { "p\($0)" }.filter { !removed.contains($0) }, signature: albumsAsked)
            clock += replyTakes
            if holdsAnswer {
                holdsAnswer = false
                await withCheckedContinuation { heldAnswer = $0 }
            }
            if case .refused = refusal { await copies.remove(eventID: event) }
            if let refusal { throw refusal }
            await copies.list(album, eventID: event, asked: asked)
            return album
        }
    }

    private func waits(until condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition())
    }

    /// The pictures as the grid's cells ask for them, all at once, or as one opened full screen does; how many came. The
    /// cells leave the screen after ten seconds, so a picture that never comes is counted as missing.
    private func cells(_ numbers: ClosedRange<Int>, of page: AlbumPictures, covering side: Int? = 423) async -> Int {
        let tasks = numbers.map { number in Task { await page.image(of: "p\(number)", covering: side) != nil } }
        let leave = Task {
            try await Task.sleep(for: .seconds(10))
            for task in tasks { task.cancel() }
        }
        defer { leave.cancel() }
        var came = 0
        for task in tasks where await task.value { came += 1 }
        return came
    }

    private func kept(_ picture: String) -> Data? { copies.copy(of: picture, eventID: event) }

    // MARK: Opening again

    func testOpeningTheAlbumAgainDownloadsNoPictureAgain() async throws {
        let first = await cells(1...15, of: try await page(of: 50))
        XCTAssertEqual(first, 15)
        XCTAssertEqual(PictureBucket.asked.count, 15)
        let again = await cells(1...15, of: try await page(of: 50))
        XCTAssertEqual(again, 15)
        XCTAssertEqual(PictureBucket.asked.count, 15, "the second opening reads the copies")
        XCTAssertEqual(albumsAsked, 2, "each opening asks the server, which decides who sees the album")
    }

    func testTheGridDecodesAPictureAtItsCellsSizeAndFullScreenWhole() async throws {
        let page = try await page(of: 1)
        let cell = await page.image(of: "p1", covering: 423), whole = await page.image(of: "p1")
        XCTAssertEqual(cell.map { [$0.width, $0.height] }, [423, 635])
        XCTAssertEqual(whole.map { [$0.width, $0.height] }, [800, 1200])
    }

    // MARK: Addresses that run out

    func testAPageLeftOpenAsksForNewAddressesOnceForAllItsCells() async throws {
        let page = try await page(of: 50)
        clock += .seconds(65)
        let came = await cells(16...39, of: page)
        XCTAssertEqual(came, 24)
        XCTAssertEqual(albumsAsked, 2)
        XCTAssertEqual(Set(PictureBucket.asked.map(\.signature)), [2], "an address that has run out is never tried")
    }

    /// A removed picture leaves the album within a minute (V2-FR-51, V2-FR-53), so a kept copy too is drawn only while a
    /// reply that lists it is under a minute old.
    func testACopyOfAPictureRemovedSinceIsNotDrawnFromAnOldReply() async throws {
        let shown = await cells(1...4, of: try await page(of: 4))
        XCTAssertEqual(shown, 4)
        let page = try await page(of: 4)
        removed = ["p3"]
        clock += .seconds(65)
        let came = await cells(1...4, of: page)
        XCTAssertEqual(came, 3)
        XCTAssertEqual(albumsAsked, 3)
        XCTAssertNil(kept("p3"))
        XCTAssertEqual(PictureBucket.asked.count, 4, "the others are read from their copies")
    }

    /// Before the copies were kept, a picture scrolled back to was still in the web cache, with a connection or without.
    func testAPictureThePageHasShownIsBackAtOnceHoweverOldTheReply() async throws {
        let page = try await page(of: 50)
        let first = await cells(1...8, of: page)
        XCTAssertEqual(first, 8)
        clock += .seconds(65)
        noAlbum = .unreachable
        let again = await cells(1...8, of: page), whole = await cells(1...8, of: page, covering: nil)
        XCTAssertEqual([again, whole], [8, 8])
        XCTAssertEqual(PictureBucket.asked.count, 8)
    }

    /// V2-FR-51: it leaves with the reply that showing it asks for.
    func testAPictureThePageHasShownIsGoneOnceAReplyNoLongerListsIt() async throws {
        let page = try await page(of: 4)
        _ = await cells(1...4, of: page)
        removed = ["p3"]
        clock += .seconds(65)
        _ = await cells(1...4, of: page)
        try await waits { page.album?.entries.count == 3 }
        XCTAssertEqual(albumsAsked, 2)
        let came = await cells(1...4, of: page), removedOne = await page.image(of: "p3")
        XCTAssertEqual(came, 3)
        XCTAssertNil(removedOne)
        XCTAssertNil(kept("p3"))
        clock += .seconds(65)
        let later = await cells(1...4, of: page)
        XCTAssertEqual(later, 3, "nor once that reply has grown old")
    }

    /// V2-FR-53: the Host removed this person while the page was open. A picture not shown yet asks for the album again
    /// after a minute, and so does the whole page whenever a picture is saved, removed or reported.
    func testNothingThePageHasShownComesBackOnceTheServerRefusesTheAlbum() async throws {
        for asksAgain in [{ await $0.image(of: "p5", covering: 423) }, { try? await $0.load() }] as [(AlbumPictures) async -> Any?] {
            noAlbum = nil
            let page = try await page(of: 5)
            let shown = await cells(1...4, of: page)
            XCTAssertEqual(shown, 4)
            noAlbum = .refused(.removedFromEvent)
            clock += .seconds(65)
            let given = await asksAgain(page)
            XCTAssertNil(given)
            let came = await cells(1...4, of: page)
            clock += .seconds(600)
            let later = await cells(1...4, of: page)
            XCTAssertEqual([came, later], [0, 0])
            XCTAssertEqual(page.answer, .failure(.refused(.removedFromEvent)), "the page says why there is no album")
        }
    }

    // MARK: Answers that overtake each other

    /// V2-FR-51: the slower reply was signed before the picture was removed, and lists it still.
    func testAnOlderReplyThatArrivesLastBringsNoRemovedPictureBack() async throws {
        let page = closedPage(of: 4), slow = try await askSlowly(page)
        removed = ["p3"]
        try await page.load()
        heldAnswer?.resume()
        let given = try await slow.value
        XCTAssertEqual([given.entries.count, page.album?.entries.count], [3, 3])
        let picture = await page.image(of: "p3")
        XCTAssertNil(picture)
    }

    /// V2-FR-53: the slower reply was signed before the Host removed this person.
    func testAnOlderReplyThatArrivesAfterARefusalBringsNoAlbumBack() async throws {
        let page = closedPage(of: 4), slow = try await askSlowly(page)
        noAlbum = .refused(.removedFromEvent)
        _ = try? await page.load()
        heldAnswer?.resume()
        let given = try? await slow.value
        XCTAssertNil(given)
        XCTAssertNil(page.album)
        let came = await cells(1...4, of: page)
        XCTAssertEqual(came, 0)
        XCTAssertEqual(PictureBucket.asked.count, 0)
    }

    private func askSlowly(_ page: AlbumPictures) async throws -> Task<Album, any Error> {
        holdsAnswer = true
        let slow = Task { try await page.load() }
        try await waits { heldAnswer != nil }
        clock += .seconds(10)
        return slow
    }

    // MARK: A bucket that refuses, a reply that takes a minute

    func testAnAddressTheBucketRefusesIsAskedForOnceMore() async throws {
        let page = try await page(of: 50)
        PictureBucket.change { $0.refusesSignaturesUpTo = 1 }
        let came = await cells(1...8, of: page)
        XCTAssertEqual(came, 8)
        XCTAssertEqual(albumsAsked, 2)
        PictureBucket.change { $0.refusesSignaturesUpTo = .max }
        let refused = await page.image(of: "p9", covering: 423)
        XCTAssertNil(refused)
        XCTAssertEqual(albumsAsked, 3)
        XCTAssertEqual(PictureBucket.asked.filter { $0.picture == "p9" }.map(\.signature), [2, 3])
    }

    /// The largest album's reply can take over a minute on a slow connection: asking for it over and over would show no
    /// more and use up the person's data.
    func testAReplySlowerThanItsAddressesLastIsNotAskedForAgain() async throws {
        replyTakes = .seconds(64)
        let page = try await page(of: 50)
        PictureBucket.change { $0.refusesSignaturesUpTo = .max }
        let came = await cells(1...24, of: page)
        XCTAssertEqual(came, 0)
        XCTAssertEqual(albumsAsked, 1)
    }

    /// The server signs an address for 60 seconds, so one that came after 57 may still begin a download.
    func testAReplyThatTookNearlyAsLongAsItsAddressesLastIsUsed() async throws {
        replyTakes = .seconds(57)
        let page = try await page(of: 50)
        let came = await cells(1...8, of: page)
        XCTAssertEqual(came, 8)
        XCTAssertEqual(albumsAsked, 1)
    }

    /// On such a connection too the server is asked whether this person may still see what the page has shown (V2-FR-51,
    /// V2-FR-53), and a page that met one slow reply is not left blank for as long as it is open.
    func testAMinuteAfterAReplyThatCameTooLateTheAlbumIsAskedForAgain() async throws {
        replyTakes = .seconds(57)
        let page = try await page(of: 8)
        _ = await cells(1...8, of: page)
        removed = ["p3"]
        clock += .seconds(50)
        _ = await cells(1...8, of: page)
        XCTAssertEqual(albumsAsked, 1)
        clock += .seconds(10)
        _ = await cells(1...8, of: page)
        try await waits { page.album?.entries.count == 7 }
        let left = await cells(1...8, of: page)
        XCTAssertEqual(left, 7)
        XCTAssertEqual(albumsAsked, 2)
        noAlbum = .refused(.removedFromEvent)
        clock += .seconds(60)
        _ = await cells(1...8, of: page)
        try await waits { page.album == nil }
        let none = await cells(1...8, of: page)
        XCTAssertEqual(none, 0)
    }

    /// Such a reply says too little about now for a copy to come on the screen by it. The bucket's own word still counts.
    func testACopyIsNotDrawnFromAReplyThatCameTooLate() async throws {
        let shown = await cells(1...4, of: try await page(of: 4))
        XCTAssertEqual(shown, 4)
        replyTakes = .seconds(64)
        let page = try await page(of: 4)
        PictureBucket.change { $0.refusesSignaturesUpTo = .max }
        let came = await cells(1...4, of: page)
        XCTAssertEqual(came, 0)
        XCTAssertNotNil(kept("p1"))
    }

    // MARK: A connection that drops

    func testPicturesComeOnceTheConnectionIsBackWithNothingTapped() async throws {
        let page = try await page(of: 50)
        PictureBucket.change { $0.connectionsThatFail = 20 }
        let came = await cells(1...8, of: page)
        XCTAssertEqual(came, 8)
        XCTAssertEqual(PictureBucket.asked.count, 28)
        // Gone again while the album has to be asked for first.
        clock += .seconds(65)
        noAlbum = .unreachable
        let next = Task { await cells(9...16, of: page) }
        // The cells ask again every few milliseconds, so a busy Mac can find the count past any one number.
        try await waits { albumsAsked >= 4 }
        noAlbum = nil
        let more = await next.value
        XCTAssertEqual(more, 8)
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

    /// What cuts it short each time would otherwise use up the person's data for as long as the page is open.
    func testAPictureCutShortEachTimeIsGivenUp() async throws {
        let page = try await page(of: 1)
        PictureBucket.change { $0.cutShort = .max }
        let came = await cells(1...1, of: page)
        XCTAssertEqual(came, 0)
        XCTAssertEqual(PictureBucket.asked.count, 3)
    }

    /// ImageIO draws a damaged JPEG without an error, so the person would see the damage and not the picture.
    func testACopyThatIsNotWhatWasDownloadedForItsPictureIsDownloadedAgain() async throws {
        _ = await cells(1...3, of: try await page(of: 3))
        var damaged = try Data(contentsOf: copies.file("p1", eventID: event))
        damaged[damaged.count / 2] ^= 1
        try damaged.write(to: copies.file("p1", eventID: event))
        try Data(contentsOf: copies.file("p3", eventID: event)).write(to: copies.file("p2", eventID: event))
        let came = await cells(1...3, of: try await page(of: 3))
        XCTAssertEqual(came, 3)
        XCTAssertEqual(PictureBucket.asked.dropFirst(3).map(\.picture).sorted(), ["p1", "p2"])
        XCTAssertEqual([kept("p1"), kept("p2")], [picture, picture])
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
        let full = Task { await page.image(of: "p90") }
        try await PictureBucket.waits(for: 25)
        for cell in next { cell.cancel() }
        for cell in next { _ = await cell.value }
        PictureBucket.release()
        for cell in screen { _ = await cell.value }
        _ = await full.value
        XCTAssertEqual(Set(PictureBucket.asked.map(\.picture)), Set((1...24).map { "p\($0)" } + ["p90"]))
    }

    // MARK: What is kept

    /// `AlbumCopies` alone keeps and deletes these pictures. In the system's web cache they would stay when their event
    /// leaves, so this page and a save use the app's own connection, to a server on this Mac.
    func testNoPictureIsLeftInTheSystemsWebCache() async throws {
        let (server, address) = try await localServer(answering: picture)
        defer { server.cancel() }
        let page = AlbumPictures(eventID: event, copies: copies) { try albumReply(["p1"], at: address) }
        let album = try await page.load(), image = await page.image(of: "p1")
        XCTAssertNotNil(image)
        guard case .picture(let listed) = album.entries[0] else { return XCTFail("no picture") }
        let (upload, _) = try await AlbumPictures.upload(at: listed.url)
        XCTAssertEqual(upload, picture)
        for url in [listed.viewUrl, listed.url] { XCTAssertNil(URLCache.shared.cachedResponse(for: URLRequest(url: url)), url.path) }
    }

    /// Its replies may be cached for an hour.
    private func localServer(answering body: Data) async throws -> (NWListener, address: String) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { _, _, _, _ in
                let head = "HTTP/1.1 200 OK\r\nContent-Type: image/jpeg\r\nContent-Length: \(body.count)\r\nCache-Control: max-age=3600\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        await withCheckedContinuation { started in
            listener.stateUpdateHandler = { if case .ready = $0 { started.resume() } }
            listener.start(queue: .global())
        }
        return (listener, "http://127.0.0.1:\(try XCTUnwrap(listener.port).rawValue)")
    }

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

    /// Whoever left the event sees its album still (V2-FR-56), and the web cache used to give each picture back.
    func testAnAlbumThisIPhoneMayNotKeepIsDownloadedOnceWhileItsPageIsOpen() async throws {
        await copies.keepOnly(eventIDs: []).value
        let page = try await page(of: 50)
        let came = await cells(1...8, of: page), whole = await cells(1...8, of: page, covering: nil)
        XCTAssertEqual([came, whole], [8, 8])
        XCTAssertEqual(PictureBucket.asked.count, 8)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
}

/// What this iPhone may keep of other people's pictures (v2 PRD V2-FR-45, V2-FR-51 to V2-FR-57): only what the newest
/// album reply lists, nothing of an event that has gone, for a week, and never more than its share of the space.
final class AlbumCopiesTests: XCTestCase {
    private var root: URL!
    private var copies: AlbumCopies!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "album-copies-\(UUID().uuidString)", directoryHint: .isDirectory)
        copies = AlbumCopies(directory: root)
        await copies.keepOnly(eventIDs: ["wedding", "party"]).value
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    /// An event's album opened, with every picture downloaded.
    private func keep(_ pictures: [String], of event: String) async throws {
        await copies.list(try albumReply(pictures), eventID: event, asked: .now)
        for picture in pictures { await copies.keep(Data(repeating: 1, count: 1_000), of: picture, eventID: event) }
    }

    private func files(_ event: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: event).path)) ?? [])
    }

    private func lastOpened(_ event: String, daysAgo: Double) throws {
        try FileManager.default.setAttributes([.modificationDate: Date.now - daysAgo * 86_400], ofItemAtPath: root.appending(path: event).path)
    }

    func testACopyGoesWithTheFirstReplyThatNoLongerListsItsPicture() async throws {
        let start = ContinuousClock.now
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

    /// The Host removed this person (V2-FR-53) while a slower reply, signed before that, was on its way.
    func testAReplyAskedForBeforeARefusalKeepsNothing() async throws {
        try await keep(["p1"], of: "wedding")
        let asked = ContinuousClock.now
        await copies.remove(eventID: "wedding")
        await copies.list(try albumReply(["p1"]), eventID: "wedding", asked: asked)
        let kept = await copies.keep(Data([1]), of: "p1", eventID: "wedding")
        XCTAssertFalse(kept)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(files("wedding"), ["p1"], "a reply asked for since counts")
    }

    func testAnEventsCopiesGoWithItAndNoneIsKeptUntilTheServerListsThemAgain() async throws {
        try await keep(["p1"], of: "wedding")
        try await keep(["p1"], of: "party")
        let asked = ContinuousClock.now
        await copies.keepOnly(eventIDs: ["party"]).value
        await copies.keep(Data([1]), of: "p1", eventID: "wedding")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["party"])
        XCTAssertEqual(files("party"), ["p1"])
        // The person is back in the event before a slower reply, asked for before they left, has come.
        await copies.keepOnly(eventIDs: ["wedding", "party"]).value
        await copies.list(try albumReply(["p1"]), eventID: "wedding", asked: asked)
        await copies.keep(Data([1]), of: "p1", eventID: "wedding")
        XCTAssertEqual(files("wedding"), [])
        // After a launch, with nothing listed yet, as a stop before the deletion leaves it.
        await AlbumCopies(directory: root).keepOnly(eventIDs: []).value
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    /// Leaving an event and a picture still on its way run at the same time, in any order.
    func testNothingIsKeptOfAnEventThisIPhoneDoesNotSayItMayKeep() async throws {
        copies = AlbumCopies(directory: root)
        try await keep(["p1"], of: "wedding")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path), "nothing is said yet")
        await copies.keepOnly(eventIDs: ["wedding"]).value
        try await keep(["p1"], of: "wedding")
        try await keep(["p1"], of: "party")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["wedding"])
        let deletion = copies.keepOnly(eventIDs: [])
        let isKept = await copies.keep(Data([1]), of: "p1", eventID: "wedding")
        XCTAssertFalse(isKept, "it counts before the deletion has run")
        await deletion.value
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    /// With no connection nothing tells this iPhone that a picture was removed, or its person.
    func testAnEventsCopiesGoAWeekAfterItsAlbumWasLastOpened() async throws {
        try await keep(["p1"], of: "wedding")
        try await keep(["p1"], of: "party")
        try lastOpened("wedding", daysAgo: 6.9)
        await copies.keepOnly(eventIDs: ["wedding", "party"]).value
        XCTAssertEqual([files("wedding"), files("party")], [["p1"], ["p1"]])
        try lastOpened("wedding", daysAgo: 7.1)
        await copies.keepOnly(eventIDs: ["wedding", "party"]).value
        XCTAssertEqual([files("wedding"), files("party")], [[], ["p1"]])
        // Opened just after this began, as another task may do.
        try lastOpened("party", daysAgo: -30 / 86_400)
        await copies.keepOnly(eventIDs: ["wedding", "party"]).value
        XCTAssertEqual(files("party"), ["p1"])
        // The iPhone's clock was set back a day after the album was opened, which would make the week eight days.
        await copies.keepOnly(eventIDs: ["wedding", "party"], now: .now - 86_400).value
        XCTAssertEqual(files("party"), [])
    }

    func testTheyNeverTakeMoreThanTheirShareOfTheSpace() async throws {
        copies = AlbumCopies(directory: root, limit: 5_500)
        await copies.keepOnly(eventIDs: ["wedding", "party", "picnic"]).value
        try await keep(["p1", "p2"], of: "wedding")
        try await keep(["p1", "p2"], of: "party")
        try lastOpened("wedding", daysAgo: 1)
        try lastOpened("party", daysAgo: 2)
        try await keep(["p1", "p2"], of: "picnic")
        XCTAssertEqual([files("wedding"), files("party"), files("picnic")], [["p1", "p2"], [], ["p1", "p2"]],
                       "the album opened longest ago gives way whole")
        try await keep((1...9).map { "p\($0)" }, of: "picnic")
        XCTAssertEqual([files("wedding"), files("picnic")], [[], ["p1", "p2", "p3", "p4", "p5"]],
                       "the album being opened keeps its first pictures")
    }

    /// A capture or its Development may need the space (DEC-12).
    func testNothingIsKeptWhileTheIPhoneIsLowOnSpace() async throws {
        let hasRoom = Mutex(true)
        copies = AlbumCopies(directory: root) { hasRoom.withLock { $0 } }
        await copies.keepOnly(eventIDs: ["wedding"]).value
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(files("wedding"), ["p1"])
        // It runs out while the album is open; the next reply comes within a minute.
        hasRoom.withLock { $0 = false }
        try await keep(["p1", "p2"], of: "wedding")
        XCTAssertEqual(files("wedding"), ["p1"])
        await copies.keepOnly(eventIDs: ["wedding"]).value
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
        hasRoom.withLock { $0 = true }
        await copies.keepOnly(eventIDs: ["wedding"]).value
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(files("wedding"), ["p1"])
    }

    /// The ids come from the server, and the copies' folder lies beside the app's other files.
    func testNoIDReachesAFileOutsideItsEventsFolder() async throws {
        let app = root!
        root = app.appending(path: "AlbumCopies", directoryHint: .isDirectory)
        defer { root = app }
        copies = AlbumCopies(directory: root)
        await copies.keepOnly(eventIDs: ["..", "wedding"]).value
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data([7]).write(to: app.appending(path: "film"))
        try await keep(["../../film", "a/b"], of: "wedding")
        try await keep(["film"], of: "..")
        XCTAssertEqual(copies.copy(of: "../../film", eventID: "wedding"), Data(repeating: 1, count: 1_000))
        XCTAssertEqual(files("wedding").count, 2)
        await copies.remove(eventID: "..")
        XCTAssertEqual(try Data(contentsOf: app.appending(path: "film")), Data([7]))
        XCTAssertEqual(files("wedding").count, 2)
    }

    /// The initializer the app uses, whose copies this test does not read: a Mac with a locked screen would refuse it.
    /// GitHub's Macs are virtual machines that give every file the default protection, whatever its writer asks for, so
    /// the test skips there and holds on a Mac of one's own.
    func testACopyCannotBeReadWhileTheIPhoneIsLocked() async throws {
        let control = FileManager.default.temporaryDirectory.appending(path: "protection-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: control) }
        try Data([1]).write(to: control, options: [.completeFileProtectionUnlessOpen, .atomic])
        let recorded = protection(of: control)
        try XCTSkipUnless(recorded == .completeUnlessOpen, "This Mac recorded \(recorded?.rawValue ?? "no protection") for a file written to be shut while locked")
        copies = AlbumCopies(directory: root, hasRoom: { true })
        await copies.keepOnly(eventIDs: ["wedding"]).value
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(protection(of: root.appending(path: "wedding/p1")), .completeUnlessOpen)
    }

    private func protection(of file: URL) -> FileProtectionType? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.protectionKey] as? FileProtectionType
    }

    func testTheCopiesAreInNoBackup() async throws {
        try await keep(["p1"], of: "wedding")
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}

/// An album reply listing the pictures, at addresses of the given signature.
private func albumReply(_ pictures: [String], signature: Int = 1, at bucket: String = "https://bucket.example") throws -> Album {
    try JSONDecoder().decode(Album.self, from: json([
        "camera": "disposable", "isHost": false,
        "entries": pictures.enumerated().map { index, picture in
            ["number": index + 1, "removed": false, "pictureId": picture, "exposureNumber": index + 1, "shooterName": "Jo",
             "captureTime": 1_790_000_000_000, "contentType": "image/jpeg", "size": 5_000_000, "sha256": "x",
             "url": "\(bucket)/full/\(picture)?signature=\(signature)",
             "viewUrl": "\(bucket)/\(picture)?signature=\(signature)", "expiresAt": 1_790_000_060_000, "mine": false] as [String: Any]
        },
    ]))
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
