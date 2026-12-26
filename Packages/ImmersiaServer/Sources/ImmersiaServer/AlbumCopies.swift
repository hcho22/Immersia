import Foundation

/// The viewing copies of the Event Albums opened on this iPhone, kept so opening an album again downloads only what is
/// missing (v2 PRD V2-FR-45).
///
/// They are other people's pictures, so a copy never outlives its reason to be here: one goes with the first reply that
/// says its picture has left the album, and an event's go when the event or its person leaves this iPhone. The caller shows
/// one only for a picture a fresh reply lists, so the server still decides who sees what. They lie where iOS may delete
/// them when the iPhone runs out of room, and in no backup; a missing one is downloaded again.
public actor AlbumCopies {
    private let directory: URL
    /// What the album replies of each event opened since launch list, the pictures they say have gone, and when the newest
    /// that held a whole album was asked for.
    private var listed: [String: (pictures: Set<String>, gone: Set<String>, whole: ContinuousClock.Instant?)] = [:]
    private let fileManager = FileManager.default

    /// - Parameter directory: a folder of their own in the app's Caches.
    public init(directory: URL) {
        self.directory = directory
    }

    private nonisolated func folder(_ eventID: String) -> URL {
        directory.appending(path: eventID, directoryHint: .isDirectory)
    }

    /// Where a picture's copy lies, if it is kept.
    nonisolated func file(_ pictureID: String, eventID: String) -> URL {
        folder(eventID).appending(path: pictureID)
    }

    /// Takes in an album reply: the copies of pictures it says have gone are deleted, and where it holds the whole album
    /// those of every picture it does not list, since a server from before the pages does not say which have gone. A
    /// picture that has gone never comes back, and a whole album asked for before the newest one changes nothing, so a
    /// reply that arrives late never brings a removed picture back.
    public func list(_ album: Album, eventID: String, asked: ContinuousClock.Instant) {
        var known = listed[eventID] ?? ([], [], nil)
        if album.isWhole, let whole = known.whole, whole > asked { return }
        let pictures = Set(album.entries.compactMap { if case .picture(let picture) = $0 { picture.pictureId } else { nil } })
        known.gone.formUnion(album.gone)
        if album.isWhole { known = (pictures, known.gone, asked) } else { known.pictures.formUnion(pictures) }
        known.pictures.subtract(known.gone)
        listed[eventID] = known
        for name in names(in: folder(eventID)) where album.isWhole ? !known.pictures.contains(name) : known.gone.contains(name) {
            try? fileManager.removeItem(at: file(name, eventID: eventID))
        }
        try? fileManager.createDirectory(at: folder(eventID), withIntermediateDirectories: true)
        var directory = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
    }

    /// Keeps a whole viewing copy, unless its picture or its event has gone while it was on its way. With no room for it
    /// the picture shows all the same, and is downloaded again next time.
    func keep(_ copy: Data, of pictureID: String, eventID: String) {
        guard listed[eventID]?.pictures.contains(pictureID) == true else { return }
        try? copy.write(to: file(pictureID, eventID: eventID), options: .atomic)
    }

    /// Deletes the copies of pictures the server no longer gives, and keeps no more of them.
    public func remove(_ pictures: Set<String>, eventID: String) {
        listed[eventID]?.pictures.subtract(pictures)
        listed[eventID]?.gone.formUnion(pictures)
        for picture in pictures { try? fileManager.removeItem(at: file(picture, eventID: eventID)) }
    }

    /// Deletes an event's copies, and keeps no more of them until a new reply lists the event's pictures.
    public func remove(eventID: String) {
        listed[eventID] = nil
        try? fileManager.removeItem(at: folder(eventID))
    }

    /// Deletes the copies of every event but these.
    public func keepOnly(eventIDs: Set<String>) {
        for eventID in Set(names(in: directory)).union(listed.keys).subtracting(eventIDs) { remove(eventID: eventID) }
    }

    /// Deletes the oldest copies past `limit` bytes, about 1,000 of them: an event may hold 5,400 pictures, more than an
    /// iPhone should give to what the server keeps anyway.
    public func trim(to limit: Int = 500_000_000) {
        let copies = names(in: directory).flatMap { event in names(in: folder(event)).map { file($0, eventID: event) } }
            .compactMap { file -> (file: URL, size: Int, kept: Date)? in
                guard let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                      let size = values.fileSize, let kept = values.contentModificationDate else { return nil }
                return (file, size, kept)
            }
        var total = 0
        for copy in copies.sorted(by: { $0.kept > $1.kept }) {
            total += copy.size
            if total > limit { try? fileManager.removeItem(at: copy.file) }
        }
    }

    private func names(in folder: URL) -> [String] {
        (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
    }
}
