import CoreGraphics
import Foundation
import ImageIO
import Observation

/// The Event Album on one open page and its pictures (v2 PRD V2-FR-45): its entries, a page of them at a time as the
/// person scrolls, and each picture from its copy kept on this iPhone, or else downloaded from its read address.
///
/// A picture comes on the screen, from its copy too, only when a reply less than a minute old gives it, so a kept copy
/// never brings back one that was removed (V2-FR-51, V2-FR-53). A page left open asks for new addresses as soon as a
/// picture has to be drawn, for its neighbours in the grid too.
@MainActor @Observable
public final class AlbumPictures {
    /// Asks the server for the album's first entries, or those from a place on, at most a number of them.
    public typealias AskForPage = @MainActor (_ after: JSONValue?, _ limit: Int) async throws -> Album
    /// Asks the server for new addresses for pictures of the album.
    public typealias AskForAddresses = @MainActor (_ pictureIDs: [String]) async throws -> [PictureAddresses]

    /// The album as far as it was read, from its first entry on without a break; nil before the first reply.
    public private(set) var album: Album?

    @ObservationIgnored private let eventID: String
    @ObservationIgnored private let copies: AlbumCopies
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private let now: @MainActor () -> ContinuousClock.Instant
    @ObservationIgnored private let askForPage: AskForPage
    @ObservationIgnored private let askForAddresses: AskForAddresses

    /// The album's pictures with their newest addresses, and when those were asked for.
    @ObservationIgnored private var listed: [String: (picture: AlbumPicture, asked: ContinuousClock.Instant)] = [:]
    /// The newest reply took longer to arrive than it is good for, as the next one would on this connection: asking over
    /// and over would show nothing more and use up the person's data.
    @ObservationIgnored private var arrivedTooLate = false
    /// The question on its way to the server. There is one at a time, so no reply overtakes a newer one.
    @ObservationIgnored private var asking: Task<Void, any Error>?
    /// One screen of the grid at a time. With fewer the last of a screen could wait on a slow connection until their
    /// addresses had run out, and the album be asked for again.
    @ObservationIgnored private let line = DownloadLine(places: 24)
    /// The pictures decoded for the grid: about two screens of them.
    @ObservationIgnored private let decoded = NSCache<NSString, CGImage>()

    /// The server signs an address for 60 seconds (`READ_ADDRESS_SECONDS`) after it was asked. Counting from the asking,
    /// with 5 seconds left to begin a download, needs no clock but this iPhone's own, which may be set wrong.
    private static let replyLasts = Duration.seconds(55)
    /// The entries of a page, about three screens of the grid, and the most the server gives in one reply.
    private static let page = 60, most = 200

    /// With no shared URL cache: `AlbumCopies` alone keeps these pictures, and deletes them.
    private static let downloads: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    public convenience init(eventID: String, copies: AlbumCopies, askForPage: @escaping AskForPage,
                            askForAddresses: @escaping AskForAddresses) {
        self.init(eventID: eventID, copies: copies, session: Self.downloads, pause: .seconds(3), now: { .now },
                  askForPage: askForPage, askForAddresses: askForAddresses)
    }

    init(eventID: String, copies: AlbumCopies, session: URLSession, pause: Duration,
         now: @escaping @MainActor () -> ContinuousClock.Instant, askForPage: @escaping AskForPage,
         askForAddresses: @escaping AskForAddresses) {
        self.eventID = eventID
        self.copies = copies
        self.session = session
        self.pause = pause
        self.now = now
        self.askForPage = askForPage
        self.askForAddresses = askForAddresses
        decoded.totalCostLimit = 48 << 20
    }

    // MARK: The album, a page at a time

    /// Asks the server for the album from its first entry on, and shows what it answers.
    public func load() async throws {
        // What is on its way may have been asked for before the caller changed the album.
        while let asking { _ = try? await asking.value }
        _ = try await ask { try await self.readFromTheTop(through: 0) }
    }

    /// Reads on until the album holds this number, if it has one. It tries again for as long as the connection fails and
    /// the cell that waits for it is on the screen.
    public func reach(_ number: Int) async {
        while !Task.isCancelled, let album, album.next != nil, album.entries.count < number {
            do {
                _ = try await ask { try await self.readOn(through: number) }
            } catch ServerError.refused {
                return
            } catch {
                try? await Task.sleep(for: pause)
            }
        }
    }

    /// Asks the server a question once none is on its way, and says whether it did: where one was, it waits for that one
    /// instead, which may have brought what the caller needs.
    private func ask(_ question: @escaping @MainActor () async throws -> Void) async throws -> Bool {
        if let asking {
            try await asking.value
            return false
        }
        let task = Task {
            defer { asking = nil }
            try await question()
        }
        asking = task
        try await task.value
        return true
    }

    /// The next page. An album that has grown since the last one has a late picture, perhaps on a page read before, which
    /// would leave every number after it one short (V2-FR-41): then it is all read again, and shown at once.
    private func readOn(through number: Int) async throws {
        guard var album, let next = album.next else { return }
        let page = try await page(after: next, limit: number - album.entries.count)
        guard page.length == album.length else {
            return try await readFromTheTop(through: album.entries.count + page.entries.count)
        }
        album.append(page)
        show(album)
    }

    /// The album from its first entry through a number, or as far as it was read. What is read past the first page stays
    /// where the album has not grown.
    ///
    /// It keeps the length the first page gave, so an album that grows while this reads is read again with the next page,
    /// and never over and over here.
    private func readFromTheTop(through number: Int) async throws {
        var album = try await page(after: nil, limit: Self.page)
        if let read = self.album, read.length == album.length, read.entries.count > album.entries.count {
            album.entries += read.entries.dropFirst(album.entries.count)
            album.next = read.next
        }
        let wanted = max(number, self.album?.entries.count ?? 0)
        while let next = album.next, album.entries.count < wanted {
            album.append(try await page(after: next, limit: wanted - album.entries.count))
        }
        show(album)
    }

    private func page(after place: JSONValue?, limit: Int) async throws -> Album {
        let asked = now()
        let page = try await askForPage(place, min(max(limit, Self.page), Self.most))
        arrivedTooLate = !isFresh(asked)
        // A server from before the pages does not say which pictures have gone.
        if page.isWhole { listed = [:] }
        for case .picture(let picture) in page.entries { listed[picture.pictureId] = (picture, asked) }
        return page
    }

    /// Shows the album, with a gap for every picture that has left it since its page was read.
    private func show(_ album: Album) {
        var album = album
        album.gone.formUnion(self.album?.gone ?? [])
        for picture in album.gone { listed[picture] = nil }
        for (index, entry) in album.entries.enumerated() {
            if case .picture(let picture) = entry, album.gone.contains(picture.pictureId) { album.entries[index] = .gap(number: entry.number) }
        }
        self.album = album
    }

    // MARK: Saving

    /// The picture with addresses that have time left to begin a download; nil when it has left the album, or no reply
    /// comes in time. The person asked for it, so a slow reply before does not stop it from asking.
    public func current(_ pictureID: String) async throws -> AlbumPicture? {
        arrivedTooLate = false
        return try await current(pictureID, asking: { [pictureID] })
    }

    /// The album's first picture that is not among these, on a page not read yet too, with addresses that have time left
    /// to begin a download; nil when none is left. It asks for the addresses of the next few with it.
    public func next(notAmong saved: Set<String>) async throws -> AlbumPicture? {
        while let album {
            let left = album.entries.lazy.compactMap { if case .picture(let picture) = $0, !saved.contains(picture.pictureId) { picture.pictureId } else { nil } }
            if let first = left.first {
                arrivedTooLate = false
                if let picture = try await current(first, asking: { Array(left.prefix(20)) }) { return picture }
                guard listed[first] == nil else { throw ServerError.unreachable }
            } else if album.next != nil {
                _ = try await ask { try await self.readOn(through: album.entries.count + Self.most) }
            } else {
                return nil
            }
        }
        return nil
    }

    /// The picture, whole, or decoded only as large as covers a square of `side` pixels, as the grid's cells show it. It
    /// tries again for as long as the connection fails and its view is on the screen, and is nil when that view leaves or
    /// the server no longer gives the picture.
    public func image(of pictureID: String, covering side: Int? = nil) async -> CGImage? {
        while !Task.isCancelled {
            do {
                guard try await address(of: pictureID, withItsNeighbours: side != nil) != nil else { return nil }
                if let image = await kept(pictureID, covering: side) { return image }
                guard let copy = try await download(pictureID, inLine: side != nil) else { return nil }
                guard let image = await Self.decode(covering: side, { copy.data }) else { return nil }
                if copy.isWhole { await copies.keep(copy.data, of: pictureID, eventID: eventID) }
                hold(image, of: pictureID, covering: side)
                return image
            } catch {
                try? await Task.sleep(for: pause)
            }
        }
        return nil
    }

    private func kept(_ pictureID: String, covering side: Int?) async -> CGImage? {
        if side != nil, let image = decoded.object(forKey: pictureID as NSString) { return image }
        let file = copies.file(pictureID, eventID: eventID)
        guard let image = await Self.decode(covering: side, { try Data(contentsOf: file, options: .mappedIfSafe) }) else { return nil }
        hold(image, of: pictureID, covering: side)
        return image
    }

    private func hold(_ image: CGImage, of pictureID: String, covering side: Int?) {
        guard side != nil else { return }
        decoded.setObject(image, forKey: pictureID as NSString, cost: image.bytesPerRow * image.height)
    }

    // MARK: Downloading

    /// The picture's bytes, and whether the server said how long they are and all of them came: ImageIO draws half a JPEG
    /// without a word, so nothing else tells. Nil when the server refuses the picture; throws when the connection fails.
    ///
    /// A picture in the grid waits its turn; one opened full screen does not wait behind the grid's.
    private func download(_ pictureID: String, inLine: Bool) async throws -> (data: Data, isWhole: Bool)? {
        if inLine { try await line.enter() }
        defer { if inLine { line.leave() } }
        var refused: URL?
        while let url = try await address(of: pictureID, withItsNeighbours: inLine, after: refused) {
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
            if length >= 0, length != data.count { throw URLError(.networkConnectionLost) }
            return (data, length >= 0)
        }
        return nil
    }

    private func isFresh(_ asked: ContinuousClock.Instant) -> Bool { asked.duration(to: now()) < Self.replyLasts }

    /// The address of the picture's viewing copy; nil when there is none. Throws when the server could not be reached.
    private func address(of pictureID: String, withItsNeighbours: Bool, after refused: URL? = nil) async throws -> URL? {
        do {
            return try await current(pictureID, after: refused) { withItsNeighbours ? self.neighbours(of: pictureID) : [pictureID] }?.viewUrl
        } catch ServerError.unreachable {
            throw ServerError.unreachable
        } catch {
            return nil
        }
    }

    /// The picture with fresh addresses, asked for first where the newest have run out or were refused; nil when there
    /// are none.
    private func current(_ pictureID: String, after refused: URL? = nil, asking pictureIDs: () -> [String]) async throws -> AlbumPicture? {
        while !arrivedTooLate, let known = listed[pictureID], !isFresh(known.asked) || known.picture.viewUrl == refused {
            let pictureIDs = pictureIDs()
            if try await ask({ try await self.renewAddresses(of: pictureIDs) }) { break }
        }
        guard let known = listed[pictureID], isFresh(known.asked), known.picture.viewUrl != refused else { return nil }
        return known.picture
    }

    private func renewAddresses(of pictureIDs: [String]) async throws {
        let asked = now()
        let answer: [PictureAddresses]
        do {
            answer = try await askForAddresses(pictureIDs)
        } catch ServerError.failed {
            // A server from before the pages gives new addresses only with the album, which it gives whole.
            return try await readFromTheTop(through: 0)
        }
        arrivedTooLate = !isFresh(asked)
        for new in answer {
            listed[new.pictureId]?.picture.url = new.url
            listed[new.pictureId]?.picture.viewUrl = new.viewUrl
            listed[new.pictureId]?.asked = asked
        }
        let gone = Set(pictureIDs).subtracting(answer.map(\.pictureId))
        guard !gone.isEmpty, var album else { return }
        album.gone.formUnion(gone)
        show(album)
    }

    /// The pictures the grid shows around this one: a page of them, so scrolling either way asks once for each.
    private func neighbours(of pictureID: String) -> [String] {
        guard let album, let index = album.entries.firstIndex(where: { if case .picture(let picture) = $0 { picture.pictureId == pictureID } else { false } })
        else { return [pictureID] }
        return album.entries.dropFirst(index / Self.page * Self.page).prefix(Self.page)
            .compactMap { if case .picture(let picture) = $0 { picture.pictureId } else { nil } }
    }

    // MARK: Decoding

    @concurrent
    private static func decode(covering side: Int?, _ read: @Sendable () throws -> Data) async -> CGImage? {
        guard let data = try? read(), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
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
