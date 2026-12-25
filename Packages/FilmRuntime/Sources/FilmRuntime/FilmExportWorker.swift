import FilmDomain
import FilmPersistence
import Foundation
import ImageIO
import NativeAdapters
import RenderCore
import UniformTypeIdentifiers

public enum FilmExportError: Error, Equatable {
    case nothingToExport
    case needsPermission
    case permissionDenied
    case writeFailed(String)
    case missingReceipt
    /// Cancelled after some items reached Photos; those copies stay there.
    case interrupted(saved: Int, total: Int)
}

enum FilmExportWorker {
    static func export<Authorizer: PhotoLibraryAuthorizing, Writer: PhotoLibraryWriting>(
        root: URL, filmID: UUID, sequences: [Int], originals: Bool,
        coordinator: PhotoExportCoordinator<Authorizer, Writer>
    ) async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.film(id: filmID)
        let soundChoice = try repository.movieSoundChoice(filmID: filmID)
        let allowsAudio = originals ? film.camera.recordsLiveSound == true : soundChoice != .silent
        let selected = Array(Set(sequences)).sorted()
        guard !selected.isEmpty else { throw FilmExportError.nothingToExport }
        // Validate the entire requested selection before creating any external copy.
        for sequence in selected {
            guard film.captures.contains(where: { $0.sequenceNumber == sequence && $0.revealState == .revealed }) else {
                throw PersistenceError.mediaNotRevealed
            }
            // A print whose saved recipe cannot be printed, one outside the Darkroom's limits, stops the export here.
            if !originals && film.camera.medium == .photo {
                try NativePhotoRenderer.validate(repository.darkroomRecipe(filmID: filmID, sequence: sequence), camera: film.camera,
                    process: repository.photoPrintProcess(filmID: filmID))
            }
        }
        var work = root.appendingPathComponent("Work/\(filmID)/Export-\(UUID())")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        var resources = URLResourceValues(); resources.isExcludedFromBackup = true
        try work.setResourceValues(resources)
        defer { try? FileManager.default.removeItem(at: work) }
        let items = film.camera.medium == .movie && !originals ? [0] : selected
        var saved = 0
        do {
            for sequence in items {
                try Task.checkCancellation()
                let kind: StoredAsset.Kind = originals ? .source : (film.camera.medium == .movie ? .movie : .master)
                if originals, case .exported = try repository.originalDisposition(filmID: filmID, sequenceNumber: sequence) {
                    continue
                }
                let asset = try repository.revealedAsset(filmID: filmID, sequenceNumber: sequence, kind: kind)
                try await verify(asset.url, against: asset, film: film, allowsAudio: allowsAudio)
                let extensionName: String
                if film.camera.medium == .movie { extensionName = "mov" }
                else if originals {
                    guard let image = CGImageSourceCreateWithURL(asset.url as CFURL, nil),
                          let type = CGImageSourceGetType(image), let suffix = UTType(type as String)?.preferredFilenameExtension else {
                        throw PersistenceError.invalidMedia
                    }
                    extensionName = suffix
                } else { extensionName = "jpg" }
                let file = work.appendingPathComponent("\(sequence).\(extensionName)")
                if !originals && film.camera.medium == .photo {
                    let recipe = try repository.darkroomRecipe(filmID: filmID, sequence: sequence)
                    let data = try NativePhotoRenderer.print(master: Data(contentsOf: asset.url), recipe: recipe, camera: film.camera,
                        process: repository.photoPrintProcess(filmID: filmID))
                    try data.write(to: file, options: .atomic)
                    // An unedited print is the stored master's own bytes; an edited one is new, and nothing has decoded it yet.
                    if recipe == .original { try await verify(file, against: asset, film: film, allowsAudio: allowsAudio) }
                    else { _ = try VerifiedMedia.photo(at: file) }
                } else {
                    try FileManager.default.copyItem(at: asset.url, to: file)
                    try await verify(file, against: asset, film: film, allowsAudio: allowsAudio)
                }
                if originals { try repository.chooseOriginalExport(filmID: filmID, sequenceNumber: sequence, export: true) }
                try Task.checkCancellation()
                let outcome = await coordinator.export(PhotoExportRequest(fileURL: file, mediaKind: film.camera.medium == .photo ? .photo : .movie))
                switch outcome {
                case let .exported(receipt):
                    saved += 1
                    guard let identifier = receipt.localIdentifier, !identifier.isEmpty else { throw FilmExportError.missingReceipt }
                    if originals {
                        try repository.recordSuccessfulOriginalExport(filmID: filmID, sequenceNumber: sequence,
                            sourceSHA256: asset.record.sha256, photosIdentifier: identifier)
                    }
                case .needsPermission: throw FilmExportError.needsPermission
                case .permissionDenied: throw FilmExportError.permissionDenied
                case let .writeFailed(message): throw FilmExportError.writeFailed(message)
                }
            }
        } catch is CancellationError where saved > 0 {
            throw FilmExportError.interrupted(saved: saved, total: items.count)
        }
        if originals { try await DevelopmentWorker.cleanup(root: root, filmID: filmID) }
    }

    /// Requires that `file`, the stored media or a copy of it, holds the bytes `asset`'s record names and that they decode
    /// whole. A developed result's record is itself the proof of a whole decode (`StoredMediaAsset.matchesRecord`), so
    /// only one that no longer matches it is decoded, to refuse the export with what is wrong. An original always is.
    private static func verify(_ file: URL, against asset: StoredMediaAsset, film: Film, allowsAudio: Bool) async throws {
        if asset.record.kind != .source, try asset.matchesRecord(file) { return }
        let verification = film.camera.medium == .photo
            ? try VerifiedMedia.photo(at: file)
            : try await VerifiedMedia.movie(at: file, allowsAudio: allowsAudio)
        guard verification.sha256 == asset.record.sha256 else { throw PersistenceError.mediaChangedDuringVerification }
    }
}
