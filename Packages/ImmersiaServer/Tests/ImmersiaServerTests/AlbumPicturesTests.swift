import CoreGraphics
import Foundation
@testable import ImmersiaServer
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

    /// An album page just opened: every reply of the server signs new addresses.
    private func page(of pictures: Int) async throws -> AlbumPictures {
        let page = AlbumPictures(eventID: event, copies: copies, session: PictureBucket.session(), pause: .milliseconds(5),
                                 now: { [unowned self] in clock }) { [unowned self] in
            let asked = clock
            clock += replyTakes
            albumsAsked += 1
            let album = try albumReply((1...pictures).map { "p\($0)" }.filter { !removed.contains($0) }, signature: albumsAsked)
            await copies.list(album, eventID: event, asked: asked)
            return album
        }
        try await page.load()
        return page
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

/// What this iPhone may keep of other people's pictures (v2 PRD V2-FR-45, V2-FR-51 to V2-FR-57): only what the newest
/// album reply lists, and nothing of an event that has gone.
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

/// An album reply listing the pictures, at addresses of the given signature.
private func albumReply(_ pictures: [String], signature: Int = 1) throws -> Album {
    try JSONDecoder().decode(Album.self, from: json([
        "camera": "disposable", "isHost": false,
        "entries": pictures.enumerated().map { index, picture in
            ["number": index + 1, "removed": false, "pictureId": picture, "exposureNumber": index + 1, "shooterName": "Jo",
             "captureTime": 1_790_000_000_000, "contentType": "image/jpeg", "size": 5_000_000, "sha256": "x",
             "url": "https://bucket.example/full/\(picture)?signature=\(signature)",
             "viewUrl": "https://bucket.example/\(picture)?signature=\(signature)", "expiresAt": 1_790_000_060_000, "mine": false] as [String: Any]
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
