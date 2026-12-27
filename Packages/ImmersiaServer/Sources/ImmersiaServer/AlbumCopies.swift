import CryptoKit
import Foundation
import Synchronization

/// The viewing copies of the Event Albums opened on this iPhone, kept so opening an album again downloads only what is
/// missing (v2 PRD V2-FR-45).
///
/// They are other people's pictures, so a copy never outlives its reason to be here. Nothing is kept until `keepOnly`
/// says which events this iPhone may keep, and then only what the newest album reply lists, while the iPhone has space to
/// spare. An event's copies go when the event or its person leaves this iPhone, and `keepOnly` also deletes those of an
/// album last opened a week ago, and all of them while the iPhone is low on space.
/// The caller shows one only for a picture the server lists, so the server still decides who sees what. They lie where
/// iOS may delete them when the iPhone runs out of room, in no backup, and unreadable while the iPhone is locked. A
/// missing one is downloaded again.
public actor AlbumCopies {
    private let directory: URL
    private let limit: Int
    private let protection: Data.WritingOptions
    private let hasRoom: @Sendable () -> Bool
    /// The events whose albums this iPhone may keep now. Outside the actor, so a change counts for a copy already on its
    /// way to `keep`, and the newest one always stands, in whatever order the deletions run.
    private nonisolated let allowed = Mutex<Set<String>>([])
    /// Whether the iPhone had room when the newest album reply came. A picture is downloaded only from an address of such a
    /// reply, which lasts a minute, and a reading takes milliseconds, too long for one at each copy.
    private var isRoomy = false
    /// What the server's newest word on each event opened since launch lists, and when it was asked for. An event that was
    /// refused or has left lists nothing, dated then: a reply asked for before that and arriving after it changes nothing.
    private var listed: [String: (asked: ContinuousClock.Instant, pictures: Set<String>)] = [:]
    /// The bytes of every copy, or nil once some were deleted, until they are counted again.
    private var bytes: Int?
    private let fileManager = FileManager.default

    /// How long an event's copies stay once its album is no longer opened. The server is asked about an album only when
    /// it is opened, so on an iPhone with no connection nothing else would ever end them.
    private static let lasts: TimeInterval = 7 * 24 * 60 * 60

    /// - Parameters:
    ///   - directory: a folder of their own in the app's Caches.
    ///   - hasRoom: whether the iPhone has space to spare. While it has not, nothing is kept.
    public init(directory: URL, hasRoom: @escaping @Sendable () -> Bool) {
        self.init(directory: directory, limit: Self.most, protection: .completeFileProtectionUnlessOpen, hasRoom: hasRoom)
    }

    /// The most bytes all copies take, about 440 pictures: an event may hold 5,400, more than an iPhone should give to
    /// what the server keeps anyway.
    private static let most = 200_000_000

    /// With no protection unless told: a Mac holds to it as an iPhone does, so the tests of what is read back would fail
    /// while the Mac's own screen is locked.
    init(directory: URL, limit: Int = most, protection: Data.WritingOptions = [], hasRoom: @escaping @Sendable () -> Bool = { true }) {
        self.directory = directory
        self.limit = limit
        self.protection = protection
        self.hasRoom = hasRoom
    }

    // MARK: Where they lie

    /// A server's id as a file name. Anything but a plain letter, number, hyphen or underline is escaped, so no id can
    /// name a file outside the folder.
    private static func name(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: plain) ?? ""
    }

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")

    private nonisolated func folder(_ eventID: String) -> URL {
        directory.appending(path: Self.name(eventID), directoryHint: .isDirectory)
    }

    /// Where a picture's copy lies, if it is kept.
    nonisolated func file(_ pictureID: String, eventID: String) -> URL {
        folder(eventID).appending(path: Self.name(pictureID))
    }

    // MARK: Reading

    /// A picture's copy, if it is kept and is to the byte what was downloaded for that very picture. ImageIO draws a
    /// damaged JPEG without an error, so nothing after this would tell.
    nonisolated func copy(of pictureID: String, eventID: String) -> Data? {
        // Read whole: a mapped file can become unreadable under its reader when the iPhone locks.
        guard let file = try? Data(contentsOf: file(pictureID, eventID: eventID)) else { return nil }
        let copy = file.dropFirst(SHA256.byteCount)
        return file.prefix(SHA256.byteCount) == Self.checksum(of: copy, pictureID: pictureID, eventID: eventID) ? copy : nil
    }

    private static func checksum(of copy: Data, pictureID: String, eventID: String) -> Data {
        var hash = SHA256()
        hash.update(data: Data("\(eventID)/\(pictureID)/".utf8))
        hash.update(data: copy)
        return Data(hash.finalize())
    }

    // MARK: Keeping

    private func mayKeep(_ eventID: String) -> Bool { allowed.withLock { $0.contains(eventID) } }

    /// Takes in an album reply: copies of pictures it no longer lists are deleted. A reply asked for before the newest
    /// one changes nothing, so one that arrives late never brings a removed picture back.
    public func list(_ album: Album, eventID: String, asked: ContinuousClock.Instant) {
        guard mayKeep(eventID) else { return }
        if let newest = listed[eventID], newest.asked > asked { return }
        let pictures = Set(album.entries.compactMap { if case .picture(let picture) = $0 { picture.pictureId } else { nil } })
        listed[eventID] = (asked, pictures)
        let names = Set(pictures.map(Self.name)), folder = folder(eventID)
        for name in self.names(in: folder) where !names.contains(name) {
            try? fileManager.removeItem(at: folder.appending(path: name))
            bytes = nil
        }
        isRoomy = hasRoom()
        guard isRoomy else { return }
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        // When its album was last opened, which `lasts` counts from.
        try? fileManager.setAttributes([.modificationDate: Date.now], ofItemAtPath: folder.path)
        var directory = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
    }

    /// Keeps a whole viewing copy, unless its picture or its event has gone while it was on its way or there is no room
    /// for it, and says whether it did.
    @discardableResult
    func keep(_ copy: Data, of pictureID: String, eventID: String) -> Bool {
        guard isRoomy, mayKeep(eventID), listed[eventID]?.pictures.contains(pictureID) == true else { return false }
        let file = file(pictureID, eventID: eventID), whole = Self.checksum(of: copy, pictureID: pictureID, eventID: eventID) + copy
        let more = whole.count - size(file)
        guard makeRoom(for: more, in: eventID), (try? whole.write(to: file, options: protection.union(.atomic))) != nil else { return false }
        bytes? += more
        return true
    }

    /// Whether so many bytes more fit under the limit, once the albums opened longest ago have given theirs up. The one
    /// being opened never does: past the limit its further pictures are not kept, so its first screen stays quick.
    private func makeRoom(for size: Int, in eventID: String) -> Bool {
        if (bytes ?? count()) + size <= limit { return true }
        let others = names(in: directory).map { directory.appending(path: $0, directoryHint: .isDirectory) }
            .filter { $0.lastPathComponent != Self.name(eventID) }.sorted { lastOpened($0) < lastOpened($1) }
        for other in others {
            try? fileManager.removeItem(at: other)
            if count() + size <= limit { return true }
        }
        return false
    }

    private func count() -> Int {
        let folders = names(in: directory).map { directory.appending(path: $0, directoryHint: .isDirectory) }
        let files = folders.flatMap { (try? fileManager.contentsOfDirectory(at: $0, includingPropertiesForKeys: [.fileSizeKey])) ?? [] }
        let total = files.map(size).reduce(0, +)
        bytes = total
        return total
    }

    private func size(_ file: URL) -> Int { (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }

    private func lastOpened(_ folder: URL) -> Date {
        (try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    // MARK: Deleting

    /// Deletes an event's copies, and keeps no more of them until a reply asked for from now on lists its pictures.
    public func remove(eventID: String) {
        listed[eventID] = (.now, [])
        bytes = nil
        try? fileManager.removeItem(at: folder(eventID))
    }

    /// Says which events' albums this iPhone may keep from now on, and deletes every other copy, those of an album not
    /// opened for a week, and all of them while the iPhone is low on space. What it says counts at once; the deletions
    /// have ended when the task it answers has.
    @discardableResult
    public nonisolated func keepOnly(eventIDs: Set<String>, now: Date = .now) -> Task<Void, Never> {
        allowed.withLock { $0 = eventIDs }
        return Task { await deleteTheRest(now: now) }
    }

    private func deleteTheRest(now: Date) {
        let kept = hasRoom() ? allowed.withLock { Set($0.map(Self.name)) } : []
        for name in names(in: directory) {
            let folder = directory.appending(path: name, directoryHint: .isDirectory)
            // An album opened later than now shows that the iPhone's clock was set back, which would lengthen the week. The
            // minute is for one opened while this waited its turn.
            let age = now.timeIntervalSince(lastOpened(folder))
            if !kept.contains(name) || age >= Self.lasts || age < -60 { try? fileManager.removeItem(at: folder) }
        }
        for eventID in listed.keys where !kept.contains(Self.name(eventID)) { listed[eventID] = (.now, []) }
        bytes = nil
    }

    private func names(in folder: URL) -> [String] {
        (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
    }
}
