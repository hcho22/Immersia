import FilmDomain
import Foundation

/// The captures of one Roll or Movie Film developed before the person taps Develop Film (ADR 0038). They wait, sealed, in
/// the Film's folder of unfinished work, outside the store's tables and out of backups, for Development to take each in
/// place of developing that capture. Nothing depends on one: a capture whose file is missing, or is not what its name
/// says, develops as if it had never been prepared.
///
/// The name is the whole record, so a file and its record cannot part: the capture's number, its origin (what it was
/// developed from, and by what) and the SHA-256 of the bytes that were decoded whole.
public struct PreparedCaptures {
    static let folder = "Prepared"
    private let directory: URL

    public init(rootURL: URL, filmID: UUID) {
        directory = rootURL.appendingPathComponent("Work/\(filmID)/\(Self.folder)", isDirectory: true)
    }

    /// The origin of each capture prepared, by its number.
    public func origins() throws -> [Int: String] {
        try files().reduce(into: [:]) { $0[$1.sequenceNumber] = $1.origin }
    }

    /// Decodes a developed capture whole, as every developed file is before its hash is recorded, and moves it in under the
    /// hash of the bytes decoded. A capture has one prepared file, so an earlier one goes.
    public func keep(_ developed: URL, sequenceNumber: Int, origin: String, camera: CameraPackage) async throws {
        let verification = camera.medium == .photo ? try VerifiedMedia.photo(at: developed)
            : try await VerifiedMedia.movie(at: developed, allowsAudio: camera.recordsLiveSound == true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try remove(sequenceNumber: sequenceNumber)
        try FileManager.default.moveItem(at: developed, to: directory.appendingPathComponent(
            "\(sequenceNumber)-\(origin)-\(verification.sha256).\(developed.pathExtension)"))
    }

    /// The prepared capture of this origin and the proof of its whole decode, or nil where there is none or its bytes are
    /// not the ones that were decoded.
    public func take(sequenceNumber: Int, origin: String) -> (data: Data, verification: VerifiedMedia)? {
        guard let file = try? files().first(where: { $0.sequenceNumber == sequenceNumber && $0.origin == origin }),
              let data = try? Data(contentsOf: file.url), Checksum.sha256Hex(data) == file.sha256 else { return nil }
        return (data, .decodedWhenPrepared(kind: file.url.pathExtension == "mov" ? .movie : .photo, sha256: file.sha256))
    }

    public func remove(sequenceNumber: Int) throws {
        for file in try files() where file.sequenceNumber == sequenceNumber {
            try FileManager.default.removeItemIfPresent(at: file.url)
        }
    }

    public func removeAll() throws { try FileManager.default.removeItemIfPresent(at: directory) }

    /// Removes what is prepared for every Film, but for a folder that cannot be removed.
    public static func removeAll(rootURL: URL) {
        let work = try? FileManager.default.contentsOfDirectoryIfPresent(at: rootURL.appendingPathComponent("Work"))
        for film in work ?? [] { try? FileManager.default.removeItemIfPresent(at: film.appendingPathComponent(folder)) }
    }

    private func files() throws -> [(url: URL, sequenceNumber: Int, origin: String, sha256: String)] {
        try FileManager.default.contentsOfDirectoryIfPresent(at: directory).compactMap { url in
            let parts = url.deletingPathExtension().lastPathComponent.split(separator: "-")
            guard parts.count == 3, let sequenceNumber = Int(parts[0]) else { return nil }
            return (url, sequenceNumber, String(parts[1]), String(parts[2]))
        }
    }
}
