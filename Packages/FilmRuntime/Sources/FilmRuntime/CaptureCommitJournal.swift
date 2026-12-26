import FilmDomain
import FilmPersistence
import Foundation

struct PendingCaptureCommit: Codable, Sendable {
    let captureID: String
    let filmID: UUID
    let camera: CameraPackage
    let access: FilmAccess
    let expectedSequence: Int
    let kind: CaptureKind
    let savedAt: Date
    let sourceSHA256: String
}

struct CaptureCommitJournal {
    let root: URL

    func pending(filmID: UUID) throws -> [PendingCaptureCommit] {
        try FileManager.default.contentsOfDirectoryIfPresent(at: directory(filmID))
            .filter { $0.pathExtension == "json" }
            .map { url in
                let operation = try JSONDecoder().decode(PendingCaptureCommit.self, from: Data(contentsOf: url))
                guard operation.filmID == filmID, validID(operation.captureID),
                      url.resolvingSymlinksInPath().path == manifest(operation).resolvingSymlinksInPath().path else {
                    throw PersistenceError.invalidAssetPath
                }
                return operation
            }.sorted { $0.expectedSequence < $1.expectedSequence }
    }

    /// Keeps a copy of a capture and the record that saves it after a stop. `checkedSHA256` is the hash of the bytes that
    /// passed the complete check where the capture was handed over; a capture without one is checked here.
    func prepare(film: Film, access: FilmAccess, source: URL, kind: CaptureKind, savedAt: Date,
                 checkedSHA256: String?) async throws -> PendingCaptureCommit {
        let id = source.lastPathComponent
        guard validID(id) else { throw PersistenceError.invalidAssetPath }
        let sha256: String
        if let checkedSHA256 { sha256 = checkedSHA256 }
        else { sha256 = try await Self.verify(source, kind: kind, camera: film.camera).sha256 }
        var proposed = film
        let sequence: Int
        switch kind {
        case .photo: sequence = try proposed.recordSavedPhoto(at: savedAt).sequenceNumber
        case let .movieClip(seconds, orientation):
            sequence = try proposed.recordSavedMovieClip(durationSeconds: seconds, orientation: orientation, at: savedAt).sequenceNumber
        }
        let operation = PendingCaptureCommit(captureID: id, filmID: film.id, camera: film.camera,
            access: access, expectedSequence: sequence, kind: kind, savedAt: savedAt, sourceSHA256: sha256)
        var directory = directory(film.id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var resources = URLResourceValues(); resources.isExcludedFromBackup = false
        try directory.setResourceValues(resources)
        let copy = media(operation)
        do {
            // A stop before the record below leaves a copy, whole or not, that no record names.
            try FileManager.default.removeItemIfPresent(at: copy)
            try FileManager.default.copyItem(at: source, to: copy)
            _ = try provedCopy(operation)
            try synchronize(copy)
        } catch {
            try? FileManager.default.removeItemIfPresent(at: copy)
            throw error
        }
        try JSONEncoder().encode(operation).write(to: manifest(operation), options: .atomic)
        try synchronize(manifest(operation))
        return operation
    }

    /// The copy `prepare` kept, proved to hold the bytes that passed the complete check.
    func provedCopy(_ operation: PendingCaptureCommit) throws -> URL {
        let copy = media(operation)
        guard try Checksum.sha256Hex(contentsOf: copy) == operation.sourceSHA256 else {
            throw PersistenceError.mediaChangedDuringVerification
        }
        return copy
    }

    func finish(_ operation: PendingCaptureCommit) throws {
        try FileManager.default.removeItemIfPresent(at: media(operation))
        try FileManager.default.removeItem(at: manifest(operation))
    }

    private func directory(_ id: UUID) -> URL { root.appendingPathComponent("Staging/\(id)/Commit") }
    private func manifest(_ operation: PendingCaptureCommit) -> URL {
        directory(operation.filmID).appendingPathComponent("\(operation.captureID).json")
    }
    private func media(_ operation: PendingCaptureCommit) -> URL {
        directory(operation.filmID).appendingPathComponent(operation.captureID)
    }
    private func validID(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".." && URL(fileURLWithPath: value).lastPathComponent == value
    }
    private func synchronize(_ url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.synchronize()
    }
    private static func verify(_ url: URL, kind: CaptureKind, camera: CameraPackage) async throws -> VerifiedMedia {
        switch kind {
        case .photo: return try VerifiedMedia.photo(at: url)
        case let .movieClip(seconds, _):
            let verification = try await VerifiedMedia.movie(at: url, allowsAudio: camera.recordsLiveSound == true)
            guard verification.durationSeconds == seconds else { throw PersistenceError.invalidMedia }
            return verification
        }
    }
}
