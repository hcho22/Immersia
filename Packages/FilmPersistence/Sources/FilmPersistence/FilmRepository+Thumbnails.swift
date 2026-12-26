import FilmDomain
import Foundation
import RenderCore

/// The thumbnails kept of revealed prints, so that showing a Film does not make every whole print again. Each is a
/// private picture: it is made only of a revealed print and goes with it, through the deletions owed in the transaction
/// that discards or deletes the print. A saved edit removes the one before it.
extension FilmRepository {
    /// Part of every kept thumbnail's name. Raise it with any change to how a saved edit prints or to the thumbnail
    /// itself, so that none made before the change shows after it.
    private static let thumbnailEdition = 1

    /// The folder that holds what is kept for one print.
    func thumbnailPath(filmID: UUID, sequence: Int) -> String { "Thumbnails/\(filmID)/\(sequence)" }

    /// Where the print's thumbnail is kept for the edits saved to it now, whether it is there yet or not. A sealed,
    /// discarded or deleted print, one whose master is gone and one whose saved edits are refused all throw, as making
    /// the print does, so a kept thumbnail shows only where the print itself would. The name carries the saved edits, so
    /// one made before an edit can never show after it.
    public func thumbnailFile(filmID: UUID, sequence: Int) throws -> URL {
        let recipe = try darkroomRecipe(filmID: filmID, sequence: sequence)
        let film = try film(id: filmID)
        try NativePhotoRenderer.validate(recipe, camera: film.camera, process: film.printProcess)
        guard try assetExists(filmID: filmID, sequenceNumber: sequence, kind: .master) else {
            throw PersistenceError.missingVerifiedMaster
        }
        let edits = try Checksum.sha256Hex(database.value(filmID: filmID, key: "recipe-\(sequence)") ?? Data())
        return rootURL.appendingPathComponent(thumbnailPath(filmID: filmID, sequence: sequence), isDirectory: true)
            .appendingPathComponent("\(Self.thumbnailEdition)-\(edits.prefix(16)).jpg")
    }

    /// Keeps a thumbnail in `file`, the name its print had when it was made, in place of any kept before. The transaction
    /// is what a discard, a deletion and an edit also take, so a thumbnail never lands behind one of them.
    public func keepThumbnail(_ data: Data, in file: URL, filmID: UUID, sequence: Int) throws {
        try database.withTransaction {
            guard try thumbnailFile(filmID: filmID, sequence: sequence) == file else { return }
            let folder = file.deletingLastPathComponent()
            try fileManager.removeItemIfPresent(at: folder)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            // Not flushed to the disk, since captures wait for this transaction: a power loss can leave the file cut short,
            // and one that is not whole is made again.
            try data.write(to: file, options: .atomic)
        }
    }
}
