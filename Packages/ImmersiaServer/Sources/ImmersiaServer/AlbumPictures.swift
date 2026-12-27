import CoreGraphics
import Foundation
import ImageIO
import Observation

/// The Event Album on one open page and its pictures (v2 PRD V2-FR-45): each from its copy kept on this iPhone, or else
/// downloaded from its read address.
///
/// A picture first comes on the screen, from its copy too, only when an album reply less than a minute old lists it, so a
/// kept copy never brings back one that was removed (V2-FR-51, V2-FR-53). A page left open asks for the album again as
/// soon as a picture has to be drawn, once for all that wait. A picture this page has shown is there again at once while
/// the newest answer lists it, and becomes a gap when the next one does not. A refusal is an answer that lists none.
@MainActor @Observable
public final class AlbumPictures {
    /// The server's newest answer: the album, or why this person may not see it; nil before the first.
    public private(set) var answer: Result<Album, ServerError>?
    /// The album, where the newest answer gave it.
    public var album: Album? { try? answer?.get() }

    @ObservationIgnored private let eventID: String
    @ObservationIgnored private let copies: AlbumCopies
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private let now: @MainActor () -> ContinuousClock.Instant
    @ObservationIgnored private let ask: @MainActor () async throws -> Album

    /// The pictures of the newest answer, none after a refusal. Nothing else brings a picture on the screen.
    @ObservationIgnored private var listed: [String: AlbumPicture] = [:]
    /// When the newest answer was asked for.
    @ObservationIgnored private var asked: ContinuousClock.Instant?
    /// When the album is asked for again: once the newest answer's addresses have run out, or, where they had before it
    /// came, as long after it came. On such a connection the next would come too late as well, and one after another would
    /// show nothing more and use up the person's data.
    @ObservationIgnored private var asksAgain: ContinuousClock.Instant?
    @ObservationIgnored private var refreshing: Task<Void, any Error>?
    /// One screen of the grid at a time. With fewer the last of a screen could wait on a slow connection until their
    /// addresses had run out, and the album be asked for again.
    @ObservationIgnored private let line = DownloadLine(places: 24)
    /// The pictures decoded for the grid: about two screens of them.
    @ObservationIgnored private let decoded = NSCache<NSString, CGImage>()
    /// The pictures that have come on the screen since the page was opened.
    @ObservationIgnored private var shown: Set<String> = []
    /// The viewing copies this iPhone may not keep, or had no room for, while the page is open: about six screens of them.
    @ObservationIgnored private let passing = NSCache<NSString, NSData>()

    /// The server signs an address for 60 seconds (`READ_ADDRESS_SECONDS`) after it was asked. Counting from the asking,
    /// with 5 seconds left to begin a download, needs no clock but this iPhone's own, which may be set wrong.
    private static let replyLasts = Duration.seconds(55)

    /// With no web cache: `AlbumCopies` alone keeps these pictures, and deletes them.
    private static let downloads: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    /// - Parameter ask: asks the server for the album.
    public convenience init(eventID: String, copies: AlbumCopies, ask: @escaping @MainActor () async throws -> Album) {
        self.init(eventID: eventID, copies: copies, session: Self.downloads, pause: .seconds(3), now: { .now }, ask: ask)
    }

    init(eventID: String, copies: AlbumCopies, session: URLSession, pause: Duration,
         now: @escaping @MainActor () -> ContinuousClock.Instant, ask: @escaping @MainActor () async throws -> Album) {
        self.eventID = eventID
        self.copies = copies
        self.session = session
        self.pause = pause
        self.now = now
        self.ask = ask
        decoded.totalCostLimit = 48 << 20
        passing.totalCostLimit = 64 << 20
    }

    /// A picture of an album as uploaded, for saving to Photos, with nothing of it left in a web cache.
    public static func upload(at url: URL) async throws -> (Data, URLResponse) { try await downloads.data(from: url) }

    /// Asks the server for the album, takes in what it answers, and gives the newest answer.
    @discardableResult
    public func load() async throws -> Album {
        let started = now()
        let came: Result<Album, ServerError>
        do {
            came = .success(try await ask())
        } catch ServerError.refused(let reason) {
            came = .failure(.refused(reason))
        }
        // One asked for before the newest changes nothing: it may list a picture removed since, or an album refused since.
        if let answer, let asked, asked > started { return try answer.get() }
        asked = started
        asksAgain = (isFresh ? started : now()) + Self.replyLasts
        answer = came
        listed = Dictionary((album?.entries ?? []).compactMap {
            if case .picture(let picture) = $0 { (picture.pictureId, picture) } else { nil }
        }, uniquingKeysWith: { $1 })
        return try came.get()
    }

    /// The picture, whole, or decoded only as large as covers a square of `side` pixels, as the grid's cells show it. It
    /// tries again for as long as the connection fails and its view is on the screen, and is nil when that view leaves or
    /// the server no longer gives the picture.
    public func image(of pictureID: String, covering side: Int? = nil) async -> CGImage? {
        if !isFresh, shown.contains(pictureID), listed[pictureID] != nil, let image = await kept(pictureID, covering: side) {
            Task { try? await address(of: pictureID) }
            return image
        }
        var cutShort = 0
        while !Task.isCancelled {
            do {
                guard try await address(of: pictureID) != nil else { return nil }
                if isFresh, let image = await kept(pictureID, covering: side) { return image }
                guard let copy = try await download(pictureID, inLine: side != nil) else { return nil }
                guard let image = await Self.decode(covering: side, { copy.data }) else { return nil }
                if copy.isWhole, await !copies.keep(copy.data, of: pictureID, eventID: eventID) {
                    passing.setObject(copy.data as NSData, forKey: pictureID as NSString, cost: copy.data.count)
                }
                hold(image, of: pictureID, covering: side)
                return image
            } catch {
                // What cuts a picture short each time would have the page download it for as long as it is open.
                if error is CutShort { cutShort += 1 }
                if cutShort == 3 { return nil }
                try? await Task.sleep(for: pause)
            }
        }
        return nil
    }

    private func kept(_ pictureID: String, covering side: Int?) async -> CGImage? {
        if side != nil, let image = decoded.object(forKey: pictureID as NSString) {
            shown.insert(pictureID)
            return image
        }
        let copies = copies, eventID = eventID, passing = passing.object(forKey: pictureID as NSString) as Data?
        guard let image = await Self.decode(covering: side, { passing ?? copies.copy(of: pictureID, eventID: eventID) }) else { return nil }
        hold(image, of: pictureID, covering: side)
        return image
    }

    private func hold(_ image: CGImage, of pictureID: String, covering side: Int?) {
        shown.insert(pictureID)
        guard side != nil else { return }
        decoded.setObject(image, forKey: pictureID as NSString, cost: image.bytesPerRow * image.height)
    }

    // MARK: Downloading

    /// The server said how long a picture is, and the connection ended in good order before all of it had come.
    private struct CutShort: Error {}

    /// The picture's bytes, and whether the server said how long they are and all of them came: ImageIO draws half a JPEG
    /// without a word, so nothing else tells. Nil when the server refuses the picture; throws when the connection fails.
    ///
    /// A picture in the grid waits its turn; one opened full screen does not wait behind the grid's.
    private func download(_ pictureID: String, inLine: Bool) async throws -> (data: Data, isWhole: Bool)? {
        if inLine { try await line.enter() }
        defer { if inLine { line.leave() } }
        var refused: URL?
        while let url = try await address(of: pictureID, after: refused) {
            let (data, response) = try await session.data(from: url)
            // The Debug stand-in's pictures are files, whose replies carry no status.
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            if status == 403, refused == nil {
                refused = url
                continue
            }
            if status >= 500 { throw URLError(.badServerResponse) }
            guard status == 200 else { return nil }
            let length = response.expectedContentLength
            if length >= 0, length != data.count { throw CutShort() }
            return (data, length >= 0)
        }
        return nil
    }

    private var isFresh: Bool { asked.map { $0.duration(to: now()) < Self.replyLasts } ?? false }

    /// The picture's address in the newest answer, asked for first where that has run out or its address was refused; nil
    /// when there is none. An address of an answer that came too late is given all the same, once, since it may have a few
    /// seconds left. Throws when the server could not be reached.
    @discardableResult
    private func address(of pictureID: String, after refused: URL? = nil) async throws -> URL? {
        let isRefused = refused != nil && listed[pictureID]?.viewUrl == refused
        if isFresh ? isRefused : asksAgain.map({ $0 <= now() }) ?? true {
            let refresh = refreshing ?? Task {
                defer { refreshing = nil }
                try await load()
            }
            refreshing = refresh
            do {
                try await refresh.value
            } catch ServerError.unreachable {
                throw ServerError.unreachable
            } catch {
                return nil
            }
        }
        guard let url = listed[pictureID]?.viewUrl, url != refused else { return nil }
        return url
    }

    // MARK: Decoding

    @concurrent
    private static func decode(covering side: Int?, _ read: @Sendable () -> Data?) async -> CGImage? {
        guard let data = read(), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if let side, let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? Double, let height = properties[kCGImagePropertyPixelHeight] as? Double {
            options[kCGImageSourceThumbnailMaxPixelSize] = (Double(side) * max(width, height) / min(width, height)).rounded(.up)
        }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// A number of downloads at a time, first asked first. A cell that leaves the screen leaves the line.
@MainActor
private final class DownloadLine {
    private var free: Int
    private var waiting: [(id: UUID, turn: CheckedContinuation<Void, any Error>)] = []

    init(places: Int) {
        free = places
    }

    /// Returns when the caller's turn comes; throws when it was cancelled while it waited.
    func enter() async throws {
        if free > 0 {
            free -= 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting.append((id, $0)) }
        } onCancel: {
            Task { @MainActor in self.drop(id) }
        }
    }

    private func drop(_ id: UUID) {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: index).turn.resume(throwing: CancellationError())
    }

    func leave() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().turn.resume() }
    }
}
