import Foundation

/// A developed picture waiting on the phone to upload (v2 PRD V2-FR-34, V2-FR-35): its event, exposure and capture
/// time, the developed file and its viewing copy, both kept in the queue's own folder until the server confirms them.
public struct QueuedPicture: Codable, Equatable, Sendable, Identifiable {
    public let eventID: String
    public let exposureNumber: Int
    public let captureTime: Date
    public let contentType: String
    public let queuedAt: Date
    /// What its files held as the queue took them; nil for one queued by a build that did not keep this.
    public let checksums: PictureChecksums?
    /// The version of the picture check it passed on this phone; nil for one queued by a build that did not check.
    public let check: String?

    public var id: String { Self.id(eventID: eventID, exposureNumber: exposureNumber) }

    static func id(eventID: String, exposureNumber: Int) -> String { "\(eventID)-\(exposureNumber)" }
}

/// The base64 SHA-256 of a developed picture and of its viewing copy.
public struct PictureChecksums: Codable, Equatable, Sendable {
    public let developed: String
    public let view: String?
}

/// What happened to a queued picture in one pass of the queue.
public enum UploadResult: Equatable, Sendable {
    /// The server confirmed it whole: the phone may delete the original, and the queue deletes its copy.
    case stored(QueuedPicture)
    /// The server will never take it (withdrawn or removed, its shooter removed, taken after the End Time, or the event
    /// gone): the queue deletes it, and the shooter is told (V2-FR-34).
    case refused(QueuedPicture, RefusalCode)
}

/// Sends one queued picture; `PictureUploader` behind the queue's runner in the app, a stand-in in tests.
public protocol QueuedPictureSending: Sendable {
    func send(_ picture: QueuedPicture, file: URL, view: URL?) async throws -> SendOutcome
}

/// The phone's upload queue (V2-FR-35): every developed event picture waits here, on disk, until the server confirms it,
/// so a crash, a closed app, a restart or a lost connection never loses one (V2-FR-34). Each picture is a folder holding
/// its manifest, its developed file and its viewing copy, written whole before the picture counts as queued. Pictures
/// go in capture order, and one that fails stays for the next pass; nothing is ever deleted unconfirmed except by
/// `remove`, which Withdraw Before Reveal, a removal, a deleted event or a server refusal calls.
///
/// The server confirms whatever arrives whole, and on its word the original goes, so a copy that is no longer what was
/// queued is never sent: the picture is developed again from its original and queued in its place. The same goes for a
/// picture that has not passed the check the queue asks for (`init`), such as one queued before the app was updated.
public actor UploadQueue {
    private let directory: URL
    private let check: String?
    private let fileManager = FileManager.default
    private let now: @Sendable () -> ContinuousClock.Instant
    /// The pictures that passes have on their way: since when, and in how many copies.
    private var onTheirWay: [String: (since: ContinuousClock.Instant, copies: Int)] = [:]
    /// The pictures the server has answered for and `run`'s caller has still to deal with. They wait for nothing more, but
    /// are kept until it has: Development takes up any picture that has an original and is not in the queue, so the original
    /// has to go first.
    private var answered: Set<String> = []
    /// The pictures whose copy is no longer what was queued. Each still counts as waiting, or its shooter would read that
    /// every picture is sent, but `contains` leaves it out, which has Development make it again.
    private var changed: Set<String> = []
    /// How long the last picture the server confirmed was on its way.
    private var lastTook: Duration = .zero

    /// - Parameter check: the version of the picture check every picture must have passed to be sent. Without one the queue
    ///   asks for none.
    public init(directory: URL, check: String? = nil) throws {
        try self.init(directory: directory, check: check, now: { .now })
    }

    init(directory: URL, check: String? = nil, now: @escaping @Sendable () -> ContinuousClock.Instant) throws {
        self.directory = directory
        self.check = check
        self.now = now
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func folder(_ id: String) -> URL { directory.appending(path: id, directoryHint: .isDirectory) }
    private func manifest(_ id: String) -> URL { folder(id).appending(path: "picture.json") }
    private func file(_ id: String) -> URL { folder(id).appending(path: "developed.jpg") }
    private func view(_ id: String) -> URL { folder(id).appending(path: "view.jpg") }

    /// Queues a developed picture and its viewing copy, copying both in, with the version of the check it passed. Queuing
    /// the same exposure again keeps the first, unless that has changed since or did not pass the check asked for.
    public func enqueue(eventID: String, exposureNumber: Int, captureTime: Date, developed: Data, view viewData: Data?,
                        contentType: String = "image/jpeg", check: String? = nil) throws {
        let id = QueuedPicture.id(eventID: eventID, exposureNumber: exposureNumber)
        if contains(eventID: eventID, exposureNumber: exposureNumber) { return }
        let staging = directory.appending(path: ".staging-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            try developed.write(to: staging.appending(path: "developed.jpg"), options: .atomic)
            if let viewData { try viewData.write(to: staging.appending(path: "view.jpg"), options: .atomic) }
            let picture = QueuedPicture(eventID: eventID, exposureNumber: exposureNumber, captureTime: captureTime,
                                        contentType: contentType, queuedAt: .now,
                                        checksums: PictureChecksums(developed: PictureUploader.sha256(of: developed),
                                                                    view: viewData.map(PictureUploader.sha256(of:))),
                                        check: check)
            try JSONEncoder().encode(picture).write(to: staging.appending(path: "picture.json"), options: .atomic)
            // The folder appears whole or not at all.
            try? fileManager.removeItem(at: folder(id))
            try fileManager.moveItem(at: staging, to: folder(id))
            changed.remove(id)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    /// Whether an exposure is queued, with a copy not known to have changed and that passed the check asked for.
    public func contains(eventID: String, exposureNumber: Int) -> Bool {
        let id = QueuedPicture.id(eventID: eventID, exposureNumber: exposureNumber)
        guard isUnchanged(id) else { return false }
        return check == nil || read(id)?.check == check
    }

    private func isUnchanged(_ id: String) -> Bool { fileManager.fileExists(atPath: manifest(id).path) && !changed.contains(id) }
    private func read(_ id: String) -> QueuedPicture? {
        (try? Data(contentsOf: manifest(id))).flatMap { try? JSONDecoder().decode(QueuedPicture.self, from: $0) }
    }

    /// Every picture that waits to be sent, or one event's, in capture order.
    public func pending(eventID: String? = nil) -> [QueuedPicture] {
        queued(eventID: eventID).filter { !answered.contains($0.id) }
    }

    /// Those, and the ones the server has answered for and `each` has still to deal with. A folder left half-written by a
    /// crash is cleared, and so is one whose manifest no longer says what it holds, for Development to make again.
    private func queued(eventID: String?) -> [QueuedPicture] {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        var pictures: [QueuedPicture] = []
        for name in names {
            if name.hasPrefix(".staging-") {
                try? fileManager.removeItem(at: directory.appending(path: name))
                continue
            }
            guard let data = try? Data(contentsOf: manifest(name)) else { continue }
            guard let picture = try? JSONDecoder().decode(QueuedPicture.self, from: data) else {
                try? removeFolder(name)
                continue
            }
            if eventID == nil || picture.eventID == eventID { pictures.append(picture) }
        }
        return pictures.sorted { ($0.captureTime, $0.exposureNumber) < ($1.captureTime, $1.exposureNumber) }
    }

    /// The developed file of a queued picture, for the shooter's own Instant print view.
    public func developedFile(of picture: QueuedPicture) -> URL { file(picture.id) }

    /// Deletes a queued picture, which then never uploads.
    public func remove(_ picture: QueuedPicture) throws {
        try removeFolder(picture.id)
    }

    /// Deletes every queued picture of an event, or up to an exposure: Withdraw Before Reveal, the guest removed, the
    /// event deleted (V2-FR-50, V2-FR-53, V2-FR-55).
    @discardableResult
    public func removeAll(eventID: String, throughExposure: Int = .max) throws -> [QueuedPicture] {
        let removed = queued(eventID: eventID).filter { $0.exposureNumber <= throughExposure }
        for picture in removed { try removeFolder(picture.id) }
        return removed
    }

    private func removeFolder(_ id: String) throws {
        do { try fileManager.removeItem(at: folder(id)) } catch CocoaError.fileNoSuchFile {}
        changed.remove(id)
    }

    /// One pass: sends every picture queued as it begins, or one event's, in capture order. A stored or refused picture
    /// leaves the queue; a failure leaves it for the next pass, and the pass goes on with the rest unless the server could
    /// not be reached, when it stops. `each` is told of every result as it comes, once however many copies of the picture
    /// went.
    ///
    /// Pictures queued later are for the next pass.
    ///
    /// Passes may run side by side, since leaving the app begins one beside the one that runs. They share the queue: each
    /// goes round what another has on its way, and ends only once that has arrived or failed too.
    public func run(using sender: some QueuedPictureSending, eventID: String? = nil,
                    each: @Sendable (UploadResult) async -> Void = { _ in }) async -> [UploadResult] {
        var results: [UploadResult] = []
        var left = pending(eventID: eventID)
        while !Task.isCancelled {
            left.removeAll { answered.contains($0.id) || !isUnchanged($0.id) || (check != nil && $0.check != check) }
            guard !left.isEmpty else { break }
            guard let index = next(of: left) else {
                try? await Task.sleep(for: .milliseconds(100))
                continue
            }
            let picture = left.remove(at: index)
            let begun = now()
            onTheirWay[picture.id] = (begun, (onTheirWay[picture.id]?.copies ?? 0) + 1)
            let viewFile = view(picture.id)
            do {
                let outcome = try await sender.send(picture, file: file(picture.id),
                                                    view: fileManager.fileExists(atPath: viewFile.path) ? viewFile : nil)
                // Of two copies, the first to arrive is the one that counts.
                guard onTheirWay.removeValue(forKey: picture.id) != nil else { continue }
                answered.insert(picture.id)
                let result: UploadResult
                switch outcome {
                case .stored:
                    lastTook = now() - begun
                    result = .stored(picture)
                case .refused(let code):
                    result = .refused(picture, code)
                }
                await each(result)
                try? removeFolder(picture.id)
                answered.remove(picture.id)
                results.append(result)
            } catch let error as PictureUploader.UploadError where error == .server(.unreachable) {
                copyFailed(picture.id)
                break
            } catch let error as PictureUploader.UploadError where error == .notAsQueued || error == .unreadableFile {
                copyFailed(picture.id)
                changed.insert(picture.id)
            } catch {
                copyFailed(picture.id)
            }
        }
        return results
    }

    /// The picture a pass sends next: the first that no pass has on its way, else one whose connection hangs, which goes
    /// once more over another. None while two are on their way: more would each go slower, and be lost together when iOS
    /// stops the app.
    ///
    /// A connection hangs once its picture takes 15 seconds and twice as long as the one before it. How many bytes have
    /// left cannot tell: URLSession reports a picture in two or three steps, up to half a minute apart on a slow
    /// connection that moves.
    private func next(of left: [QueuedPicture]) -> Int? {
        let hanging = onTheirWay.filter { now() - $0.value.since >= max(.seconds(15), lastTook * 2) }
        guard onTheirWay.count - hanging.count < 2 else { return nil }
        return left.firstIndex { onTheirWay[$0.id] == nil } ?? left.firstIndex { hanging[$0.id] != nil }
    }

    private func copyFailed(_ id: String) {
        guard let picture = onTheirWay[id] else { return }
        onTheirWay[id] = picture.copies > 1 ? (picture.since, picture.copies - 1) : nil
    }
}
