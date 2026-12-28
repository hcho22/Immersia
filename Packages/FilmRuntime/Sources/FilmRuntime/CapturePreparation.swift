import CryptoKit
import FilmDomain
import FilmPersistence
import Foundation
import MachO
import RenderCore

/// Develops saved captures of a Roll or Movie Film before the person taps Develop Film (ADR 0038), through Development's
/// own code and with the treatment Development will assign, and keeps each for Development to take (`PreparedCaptures`).
/// It only reads the Film and its store: Development still begins at the tap, and until then the Film is as it was saved.
enum CapturePreparation {
    /// Prepares the first saved capture of the Film that is not prepared yet. Returns false once there is none, and for a
    /// Film that is not prepared: an Instant Film, a Roll taken in a Group Film, or a Film whose Development has begun.
    ///
    /// - Parameter hasLeft: whether the app has left the screen since this was called, if only for a moment.
    static func prepareNext(root: URL, filmID: UUID, hasLeft: () -> Bool) async throws -> Bool {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.film(id: filmID)
        guard film.camera.revealRule != .instantPerExposure, film.developmentState == .notStarted,
              try !repository.filmAccess(filmID: filmID).isGroupRoll else { return false }
        let run = DevelopmentRun(film: film)
        let prepared = PreparedCaptures(rootURL: root, filmID: filmID)
        let origins = try prepared.origins()
        for capture in film.captures {
            let treatment = DevelopmentRun.plannedAssignment(film: film, sequenceNumber: capture.sequenceNumber)
            guard let source = try repository.mediaAsset(filmID: filmID, sequenceNumber: capture.sequenceNumber, kind: .source),
                  let origin = origin(of: source, treatment: treatment, run: run) else { return false }
            guard origins[capture.sequenceNumber] != origin else { continue }
            try await prepare(source, film: film, treatment: treatment, run: run, origin: origin, in: prepared, root: root,
                              hasLeft: hasLeft)
            return true
        }
        return false
    }

    private static func prepare(_ source: StoredMediaAsset, film: Film, treatment: TreatmentAssignment, run: DevelopmentRun,
                                origin: String, in prepared: PreparedCaptures, root: URL, hasLeft: () -> Bool) async throws {
        guard run.rendersAssignedTreatment(treatment) else { throw PersistenceError.treatmentConflict }
        let work = try DevelopmentWorker.makeWork(root: root, filmID: film.id)
        defer { try? FileManager.default.removeItem(at: work) }
        let output = work.appendingPathComponent(film.camera.medium == .photo ? "developed.jpg" : "developed.mov")
        try Task.checkCancellation()
        // A photo is finished once started, since its render cannot be stopped; a clip stops at its next frame.
        if film.camera.medium == .photo {
            try CaptureDevelopment.master(source: source.url, film: film, treatment: treatment, run: run).write(to: output)
        } else {
            try await CaptureDevelopment.clip(source: source.url, destination: output, film: film, treatment: treatment, run: run)
        }
        // iOS refuses graphics work away from the screen, so nothing rendered across a leave is kept. Any other stop
        // keeps a photo it finds finished.
        guard !hasLeft() else { throw CancellationError() }
        try await prepared.keep(output, sequenceNumber: treatment.sequenceNumber, origin: origin, camera: film.camera)
    }

    /// What decides a capture's developed file, as one name: its source, its treatment and the renderer. Development takes
    /// a prepared capture only where the name it works out at the tap is the same.
    static func origin(of source: StoredMediaAsset, treatment: TreatmentAssignment, run: DevelopmentRun,
                       renderer: String? = renderer) -> String? {
        guard let renderer else { return nil }
        let parts = [source.record.sha256, String(treatment.seed), run.treatmentVersion(of: treatment), renderer]
        return SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The renderer this app develops with: the build of the binary that holds it, the app's version, and the system,
    /// whose Core Image and video encoder do the rendering. Nil, and nothing is prepared, where the binary names no build.
    static let renderer: String? = {
        var image = Dl_info()
        guard dladdr(unsafeBitCast(NativePhotoRenderer.self as Any.Type, to: UnsafeRawPointer.self), &image) != 0,
              let base = image.dli_fbase else { return nil }
        var command = UnsafeRawPointer(base) + MemoryLayout<mach_header_64>.size
        for _ in 0..<base.assumingMemoryBound(to: mach_header_64.self).pointee.ncmds {
            let load = command.loadUnaligned(as: load_command.self)
            if load.cmd == LC_UUID {
                let build = UUID(uuid: command.loadUnaligned(as: uuid_command.self).uuid)
                let version = Bundle.main.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String ?? ""
                return "\(build) \(version) \(ProcessInfo.processInfo.operatingSystemVersionString)"
            }
            command += Int(load.cmdsize)
        }
        return nil
    }()
}
