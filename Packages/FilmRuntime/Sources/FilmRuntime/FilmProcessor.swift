import AVFoundation
import FilmDomain
import FilmPersistence
import Foundation
import RenderCore
import NativeAdapters
import MediaCatalog
import Synchronization

/// Development, or a developed Movie's rebuild, that stopped as the app left the screen: stopped by
/// `FilmProcessor.suspendProcessing`, or failing while the app was away from the screen. It is thrown whatever the work
/// ended with, except a full iPhone (`OutOfSpace`): iOS takes an app's graphics and video work away once it leaves the
/// screen, so a clip being written then fails, as the stop reaches it or before, and that failure is the stop's, not a
/// fault of the Film. Nothing is lost: every capture and every Developed Clip already saved stays, and the next
/// Development goes on from them.
public struct DevelopmentSuspended: Error, Equatable {
    public init() {}
}

/// A Development that made and showed its result, but did not remove the originals the person chose to remove after it:
/// their verification or removal failed. The developed Film is whole, and its originals stay in Immersia.
public struct OriginalsNotRemoved: Error {
    public let underlying: Error

    public init(underlying: Error) {
        self.underlying = underlying
    }
}

/// The system's or the Film store's report that the iPhone is full.
public enum OutOfSpace {
    /// Whether the error, or one it carries, reports a full iPhone.
    public static func reported(by error: Error) -> Bool {
        switch error {
        case PersistenceError.outOfSpace: return true
        case let NativeRenderError.writerFailed(underlying?), let NativeRenderError.invalidMovie(underlying?):
            return reported(by: underlying)
        case is NativeRenderError, is PersistenceError: return false
        default: break
        }
        let error = error as NSError
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileWriteOutOfSpaceError), (NSPOSIXErrorDomain, Int(ENOSPC)),
             (NSPOSIXErrorDomain, Int(EDQUOT)), (AVFoundationErrorDomain, AVError.Code.diskFull.rawValue):
            return true
        default:
            return error.underlyingErrors.contains(where: reported(by:))
        }
    }
}

public actor FilmProcessor {
    private let root: URL
    private let repository: FilmRepository
    private let developmentObserver: DevelopmentObserver?
    /// Exports are not suspendable: a write may already be in Photos and cannot be recalled.
    private struct Job {
        let task: Task<Void, Error>
        let suspendable: Bool
        /// Set when `suspendProcessing` stopped the job.
        let suspension = Suspension()
    }
    private final class Suspension {
        var requested = false
    }
    private var jobs: [UUID: Job] = [:]
    private var removing: Set<UUID> = []
    /// The capture being prepared, one at a time (`prepareNextCapture`).
    private var preparation: (filmID: UUID, task: Task<Bool, Never>)?
    /// The removal of originals a stop or a failure left behind (`finishRemovingOriginals`).
    private var originalRemovals: Task<Void, Never>?
    /// Films whose originals could not be removed since launch. Their media does not change by itself, and trying again
    /// can decode a whole Movie, so they wait for the next launch.
    private var unremovableOriginals: Set<UUID> = []
    /// Whether the app is away from the screen, from `appLeftTheScreen` until `appReturnedToTheScreen`, and how many
    /// times it has left.
    private let away = Mutex((now: false, departures: 0))

    public init(root: URL, developmentObserver: DevelopmentObserver? = nil) throws {
        self.root = root
        self.repository = try FilmRepository(rootURL: root)
        self.developmentObserver = developmentObserver
    }

    public func develop(filmID: UUID) async throws {
        guard !removing.contains(filmID) else { throw PersistenceError.filmNotFound }
        if let job = jobs[filmID] { return try await outcome(of: job) }
        let job = startDevelopment(filmID: filmID)
        defer { clear(job, filmID: filmID) }
        try await outcome(of: job)
    }

    /// Starts a Film's Development, or its Movie's rebuild, as the job that holds the Film.
    private func startDevelopment(filmID: UUID) -> Job {
        let root = self.root
        let observer = developmentObserver
        // The capture being prepared is one this Development needs, so it waits for it; another Film's gives way.
        let preparing = preparation?.filmID == filmID ? preparation?.task : nil
        if preparing == nil { preparation?.task.cancel() }
        let job = Job(task: Task.detached {
            try await DevelopmentWorker.run(root: root, filmID: filmID, observer: observer, preparing: preparing)
        }, suspendable: true)
        jobs[filmID] = job
        return job
    }

    /// Prepares the next saved capture of a Roll or Movie Film, so Develop Film has less to do (`CapturePreparation`), and
    /// returns whether it did. It returns false once none is left, while other work on Films runs, away from the screen,
    /// and where the capture could not be prepared, which Development then develops itself. Cancelling the caller stops it.
    /// It works at low priority only for a caller of low priority, since Swift lifts work to its caller's.
    public func prepareNextCapture(filmID: UUID) async -> Bool {
        guard preparation == nil, jobs.isEmpty, removing.isEmpty, !Task.isCancelled else { return false }
        let start = away.withLock { $0 }
        guard !start.now else { return false }
        let root = self.root
        let task = Task.detached(priority: .utility) {
            let hasLeft = { self.away.withLock { $0.departures } != start.departures }
            return (try? await CapturePreparation.prepareNext(root: root, filmID: filmID, hasLeft: hasLeft)) ?? false
        }
        preparation = (filmID, task)
        defer { preparation = nil }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    /// Gives the space of every prepared capture back to the iPhone, and stops the one being prepared. Development
    /// develops each of them as if it had never been prepared, also one already running.
    public func removePreparedCaptures() async {
        let preparing = preparation?.task
        preparing?.cancel()
        _ = await preparing?.value
        PreparedCaptures.removeAll(rootURL: root)
    }

    /// Records at once, before `suspendProcessing` can reach the processor, that the app has left the screen. Until
    /// `appReturnedToTheScreen`, a Development's failure is the stop's (`DevelopmentSuspended`), whatever it was doing.
    public nonisolated func appLeftTheScreen() { away.withLock { $0 = (true, $0.departures + 1) } }

    /// Records that the app is active on the screen again, so a Development's failure is its own once more.
    public nonisolated func appReturnedToTheScreen() { away.withLock { $0.now = false } }

    /// Stops Development and Movie work before the app is suspended. Exports keep running. Each stopped job's callers
    /// get `DevelopmentSuspended`.
    public func suspendProcessing() async {
        let active = jobs.values.filter(\.suspendable)
        for job in active { stop(job) }
        originalRemovals?.cancel()
        let preparing = preparation?.task
        preparing?.cancel()
        for job in active { _ = await job.task.result }
        await originalRemovals?.value
        _ = await preparing?.value
    }

    private func stop(_ job: Job) {
        job.suspension.requested = true
        job.task.cancel()
    }

    /// Ends a job's hold on its Film, unless another job holds it by now: a discard stops the running job, and starts the
    /// Movie's rebuild before the stopped job's own caller hears of the stop.
    private func clear(_ job: Job, filmID: UUID) {
        if jobs[filmID]?.task == job.task { jobs[filmID] = nil }
    }

    /// A job's outcome for its callers, with a failure that is the stop's reported as `DevelopmentSuspended`.
    private func outcome(of job: Job) async throws {
        do { try await job.task.value }
        catch let error where isTheStop(error, stopped: job.suspension.requested) { throw DevelopmentSuspended() }
    }

    /// Whether a Development's failure is the stop's: once `suspendProcessing` has stopped it (`stopped`), or arriving
    /// while the app is away from the screen. iOS takes an app's video encoder and decoder and refuses its graphics work
    /// as it leaves, so the work can fail before the stop reaches it. A full iPhone is never the stop's, and a
    /// cancellation the stop did not make is a deletion's or a discard's.
    private func isTheStop(_ error: Error, stopped: Bool) -> Bool {
        guard !OutOfSpace.reported(by: error) else { return false }
        return stopped || (!(error is CancellationError) && away.withLock { $0.now })
    }

    /// Discards a revealed capture, and returns once it is gone from the iPhone (PRD FR-16): its original, its developed
    /// file, every Movie that holds it and the Film's unfinished work, whose job is stopped first. Where that leaves a
    /// Movie to make again, its rebuild has started and is returned, so the person waits for the removal alone. It is a
    /// Development like any other: it holds the Film, `suspendProcessing` stops it, and so does the next discard.
    @discardableResult
    public func discard(filmID: UUID, sequence: Int) async throws -> Task<Void, Error>? {
        guard !removing.contains(filmID) else { throw PersistenceError.operationInProgress }
        removing.insert(filmID)
        defer { removing.remove(filmID) }
        if let job = jobs[filmID] { job.task.cancel(); _ = await job.task.result }
        jobs[filmID] = nil
        let film = try repository.discardRevealedCapture(filmID: filmID, sequenceNumber: sequence)
        try removeWork(filmID: filmID)
        guard film.canPlaybackDevelopedMovie else { return nil }
        let job = startDevelopment(filmID: filmID)
        // `suspendProcessing` has already stopped what ran as the app left, so it does not come for this one.
        if away.withLock({ $0.now }) { stop(job) }
        return Task {
            defer { clear(job, filmID: filmID) }
            try await outcome(of: job)
        }
    }

    public func deleteFilm(filmID: UUID) async throws {
        guard !removing.contains(filmID) else { throw PersistenceError.operationInProgress }
        removing.insert(filmID)
        defer { removing.remove(filmID) }
        // First, since a Development can be waiting for it.
        let preparing = preparation?.filmID == filmID ? preparation?.task : nil
        preparing?.cancel()
        if let job = jobs[filmID] { job.task.cancel(); _ = await job.task.result }
        jobs[filmID] = nil
        _ = await preparing?.value
        try repository.deleteFilm(filmID: filmID)
        try removeWork(filmID: filmID)
    }

    /// The print with its saved edits, or with `recipe`. Every print waits its turn here, so one with its saved edits,
    /// which only a view asks for, is not made once that view has gone. One with a `recipe` always is: `saveRecipe` must
    /// finish once started.
    public func photo(filmID: UUID, sequence: Int, recipe: DarkroomRecipe? = nil) throws -> Data {
        if recipe == nil { try Task.checkCancellation() }
        let film = try repository.film(id: filmID)
        let master = try repository.revealedAsset(filmID: filmID, sequenceNumber: sequence, kind: .master)
        let selected = try recipe ?? repository.darkroomRecipe(filmID: filmID, sequence: sequence)
        return try NativePhotoRenderer.print(master: Data(contentsOf: master.url), recipe: selected, camera: film.camera,
            process: repository.photoPrintProcess(filmID: filmID))
    }

    public func saveRecipe(filmID: UUID, sequence: Int, recipe: DarkroomRecipe) throws -> Data {
        let rendered = try photo(filmID: filmID, sequence: sequence, recipe: recipe)
        try repository.saveDarkroomRecipe(filmID: filmID, sequence: sequence, recipe: recipe)
        return rendered
    }

    /// The print `photo` makes, for a view a person will likely want it in next. Nil for an edited print: making one keeps
    /// the turn and a whole print's memory as long as a person's own does, and the Darkroom would wait behind it, where an
    /// unedited one is only read. Nil too while a Development, an export or a removal runs.
    public func photoAhead(filmID: UUID, sequence: Int) throws -> Data? {
        guard jobs.isEmpty, removing.isEmpty,
              try repository.darkroomRecipe(filmID: filmID, sequence: sequence) == .original else { return nil }
        return try photo(filmID: filmID, sequence: sequence)
    }

    public func cleanupSources(filmID: UUID) async throws {
        try await DevelopmentWorker.cleanup(root: root, filmID: filmID)
    }

    /// Finishes every removal of originals that a stop, an app exit or a failure cut off, so no original the person chose
    /// to remove stays because of it. `suspendProcessing` stops it, and the next call goes on from there. It says
    /// nothing: a removal that fails keeps its originals, as it did the first time.
    public func finishRemovingOriginals() async {
        if let originalRemovals, !originalRemovals.isCancelled { return }
        let stopped = originalRemovals
        let removals = Task(priority: .utility) {
            await stopped?.value
            for filmID in (try? repository.filmsHoldingDecidedOriginals()) ?? [] {
                guard !Task.isCancelled else { return }
                // A Development removes its own Film's originals when it ends.
                guard jobs[filmID] == nil, !removing.contains(filmID), !unremovableOriginals.contains(filmID) else { continue }
                do { try await DevelopmentWorker.cleanup(root: root, filmID: filmID) }
                catch { if !isTheStop(error, stopped: Task.isCancelled) { unremovableOriginals.insert(filmID) } }
            }
        }
        originalRemovals = removals
        await removals.value
        if originalRemovals == removals { originalRemovals = nil }
    }

    /// Changes a developed Movie's sound choice without changing its Developed Clips or their captured audio.
    public func selectMovieSound(
        filmID: UUID, choice: MovieSoundChoice, assetID: String?, catalog: BundleMediaCatalog?
    ) async throws {
        guard (choice == .soundtrack) == (assetID != nil) else { throw PersistenceError.invalidMedia }
        guard !removing.contains(filmID), jobs[filmID] == nil else { throw PersistenceError.operationInProgress }
        let root = self.root
        let observer = developmentObserver
        let job = Task.detached {
            let asset: VerifiedCatalogAsset?
            if let assetID {
                guard let catalog else { throw PersistenceError.invalidMedia }
                asset = try catalog.resolve(id: assetID)
            } else { asset = nil }
            let verification: VerifiedMedia?
            if let asset { verification = try await VerifiedMedia.audio(at: asset.url) }
            else { verification = nil }
            try Task.checkCancellation()
            let repository = try FilmRepository(rootURL: root)
            try repository.selectMovieSoundChoice(filmID: filmID, choice: choice, asset: asset, verification: verification)
            try Task.checkCancellation()
            try await DevelopmentWorker.run(root: root, filmID: filmID, observer: observer)
        }
        let movieJob = Job(task: job, suspendable: true)
        jobs[filmID] = movieJob
        defer { clear(movieJob, filmID: filmID) }
        try await outcome(of: movieJob)
    }

    /// Photos permission is settled before the export starts, so its prompt never interrupts a write.
    public func export<Authorizer: PhotoLibraryAuthorizing, Writer: PhotoLibraryWriting>(
        filmID: UUID, sequences: [Int], originals: Bool,
        coordinator: PhotoExportCoordinator<Authorizer, Writer>
    ) async throws {
        switch await coordinator.resolveAccess() {
        case .authorized, .limited: break
        case .notDetermined: throw FilmExportError.needsPermission
        case .denied, .restricted: throw FilmExportError.permissionDenied
        }
        guard !removing.contains(filmID), jobs[filmID] == nil else { throw PersistenceError.operationInProgress }
        let root = self.root
        let job = Job(task: Task.detached {
            try await FilmExportWorker.export(root: root, filmID: filmID, sequences: sequences,
                originals: originals, coordinator: coordinator)
        }, suspendable: false)
        jobs[filmID] = job
        defer { clear(job, filmID: filmID) }
        try await job.task.value
    }

    private func removeWork(filmID: UUID) throws {
        try FileManager.default.removeItemIfPresent(at: root.appendingPathComponent("Work/\(filmID)"))
    }
}

/// One capture developed from its source, as Development renders it: the Film's Camera, Film Stock and Movie orientation,
/// and the capture's assigned seed in its treatment version. Development and an event Roll's per-picture Development
/// (`EventPictureDevelopment`, v2) are its callers in Release; a Debug build's preview of a saved capture calls it too
/// (`PreviewDevelopment`), so both the event picture and the preview are what Development makes.
enum CaptureDevelopment {
    /// Core Image autoreleases the decoded picture. A photo Roll develops without once suspending, so without a pool here
    /// every photo's picture stays in memory until the last one is done (`DevelopmentMemoryTests`).
    static func master(source: URL, film: Film, treatment: TreatmentAssignment, run: DevelopmentRun) throws -> Data {
        try autoreleasepool {
            try NativePhotoRenderer.develop(source: source, camera: film.camera, seed: treatment.seed, filmStock: film.filmStock,
                                            treatmentVersion: run.treatmentVersion(of: treatment))
        }
    }

    static func clip(source: URL, destination: URL, film: Film, treatment: TreatmentAssignment,
                     run: DevelopmentRun) async throws {
        guard let orientation = film.movieOrientation else { throw FilmDomainError.wrongCameraMedium }
        try await NativeMovieRenderer.developClip(source: source, destination: destination, camera: film.camera,
            filmStock: film.filmStock, seed: treatment.seed, orientation: orientation,
            treatmentVersion: run.treatmentVersion(of: treatment))
    }
}

enum DevelopmentWorker {
    /// - Parameter preparing: the Film's capture being prepared as Development starts, which it waits for in its turn
    ///   rather than develop it a second time.
    static func run(root: URL, filmID: UUID, observer: DevelopmentObserver? = nil, preparing: Task<Bool, Never>? = nil) async throws {
        let repository = try FilmRepository(rootURL: root)
        if let observer {
            try await observer(filmID, .beforeBegin)
            try Task.checkCancellation()
        }
        let run = try repository.beginDevelopment(filmID: filmID)
        if let observer {
            try await observer(filmID, .afterAssignments)
            try Task.checkCancellation()
        }
        let film = try repository.film(id: filmID)
        let wasDeveloped = film.developmentState == .developed
        let audioSelection = try repository.movieAudioSelection(filmID: filmID)
        let work = try makeWork(root: root, filmID: filmID)
        defer { try? FileManager.default.removeItem(at: work) }
        let prepared = PreparedCaptures(rootURL: root, filmID: filmID)
        var preparing = preparing
        var evidence: [VerifiedMedia] = []
        var clips: [StoredMediaAsset] = []
        for capture in film.captures where !capture.isDiscarded {
            // An Instant print is revealed in the transaction that proves its stored master, so a revealed one is finished;
            // checking it again would make each print wait for every one before it.
            if film.camera.revealRule == .instantPerExposure, capture.revealState == .revealed { continue }
            try Task.checkCancellation()
            guard let treatment = run.assignments[capture.sequenceNumber] else { throw PersistenceError.treatmentConflict }
            let kind: StoredAsset.Kind = film.camera.medium == .photo ? .master : .clip
            var taken: VerifiedMedia?
            if try repository.mediaAsset(filmID: filmID, sequenceNumber: capture.sequenceNumber, kind: kind) == nil {
                guard run.rendersAssignedTreatment(treatment) else { throw PersistenceError.treatmentConflict }
                guard let source = try repository.mediaAsset(filmID: filmID, sequenceNumber: capture.sequenceNumber, kind: .source) else {
                    throw PersistenceError.captureNotFound
                }
                let origin = CapturePreparation.origin(of: source, treatment: treatment, run: run)
                let take = { origin.flatMap { prepared.take(sequenceNumber: capture.sequenceNumber, origin: $0) } }
                var ready = take()
                if ready == nil, let running = preparing {
                    preparing = nil
                    _ = await running.value
                    try Task.checkCancellation()
                    ready = take()
                }
                if let ready {
                    taken = ready.verification
                    if kind == .master {
                        try repository.writeDevelopedMaster(filmID: filmID, sequenceNumber: capture.sequenceNumber, data: ready.data)
                    } else {
                        try repository.writeDevelopedClip(filmID: filmID, sequenceNumber: capture.sequenceNumber, data: ready.data)
                    }
                    try? prepared.remove(sequenceNumber: capture.sequenceNumber)
                } else if kind == .master {
                    let data = try CaptureDevelopment.master(source: source.url, film: film, treatment: treatment, run: run)
                    if let observer {
                        try await observer(filmID, .afterRendering(sequence: capture.sequenceNumber))
                        try Task.checkCancellation()
                    }
                    try Task.checkCancellation()
                    try autoreleasepool {
                        try repository.writeDevelopedMaster(filmID: filmID, sequenceNumber: capture.sequenceNumber, data: data)
                    }
                } else {
                    let output = work.appendingPathComponent("\(capture.sequenceNumber).mov")
                    try await CaptureDevelopment.clip(source: source.url, destination: output, film: film, treatment: treatment,
                                                      run: run)
                    if let observer {
                        try await observer(filmID, .afterRendering(sequence: capture.sequenceNumber))
                        try Task.checkCancellation()
                    }
                    try Task.checkCancellation()
                    _ = try await VerifiedMedia.movie(at: output, allowsAudio: film.camera.recordsLiveSound == true)
                    try repository.writeDevelopedClip(filmID: filmID, sequenceNumber: capture.sequenceNumber, data: Data(contentsOf: output))
                }
                if let observer {
                    try await observer(filmID, .afterPersistence(sequence: capture.sequenceNumber))
                    try Task.checkCancellation()
                }
            }
            guard let asset = try repository.mediaAsset(filmID: filmID, sequenceNumber: capture.sequenceNumber, kind: kind) else {
                throw PersistenceError.missingVerifiedMaster
            }
            let verification: VerifiedMedia
            if let taken { verification = taken }
            else if kind == .master { verification = try VerifiedMedia.photo(at: asset.url) }
            else { verification = try await VerifiedMedia.developedClip(asset, of: film) }
            if kind == .clip { clips.append(asset) }
            evidence.append(verification)
            if film.camera.revealRule == .instantPerExposure {
                if let observer {
                    try await observer(filmID, .beforeRevealOrCleanup(.instantReveal(sequence: capture.sequenceNumber)))
                    try Task.checkCancellation()
                }
                try repository.finishVerifiedDevelopment(filmID: filmID, verifiedMedia: [verification], instantSequence: capture.sequenceNumber)
            }
        }
        if film.camera.medium == .movie {
            guard !clips.isEmpty else { return }
            let output = work.appendingPathComponent("assembled.mov")
            let soundtrack = try repository.retainedSoundtrack(filmID: filmID)
            if let soundtrack { _ = try await VerifiedMedia.audio(at: soundtrack.url) }
            let soundChoice = try repository.movieSoundChoice(filmID: filmID)
            guard soundChoice != .recordedSound || film.camera.recordsLiveSound == true else { throw PersistenceError.invalidMedia }
            let includeRecordedSound = soundChoice == .recordedSound
            let selectedSoundtrack = soundChoice == .soundtrack
            try await NativeMovieRenderer.assemble(clips: clips.map(\.url), destination: output, soundtrack: soundtrack?.url,
                                                   includeRecordedSound: includeRecordedSound)
            let allowsAudio = selectedSoundtrack || includeRecordedSound
            let verification = wasDeveloped
                ? try await VerifiedMedia.assembledMovie(at: output, from: clips, proofs: evidence, allowsAudio: allowsAudio)
                : try await VerifiedMedia.movie(at: output, allowsAudio: allowsAudio)
            try Task.checkCancellation()
            try repository.writeAssembledMovie(filmID: filmID, data: Data(contentsOf: output),
                clipSequenceNumbers: film.captures.filter { !$0.isDiscarded }.map(\.sequenceNumber), verification: verification,
                soundtrackRevision: audioSelection?.revision)
            evidence.append(verification)
        }
        if film.camera.revealRule != .instantPerExposure {
            if let observer {
                try await observer(filmID, .beforeRevealOrCleanup(.filmReveal))
                try Task.checkCancellation()
            }
            try repository.finishVerifiedDevelopment(filmID: filmID, verifiedMedia: evidence)
            try? prepared.removeAll()
        }
        if let observer {
            try await observer(filmID, .beforeRevealOrCleanup(.sourceCleanup))
            try Task.checkCancellation()
        }
        // Originals go only after a decode of each clip and the Movie (PRD 2.1 FR-08), which only a first Development has
        // just made.
        do { try await cleanup(root: root, filmID: filmID, verified: wasDeveloped ? [] : evidence) }
        catch let error where !(error is CancellationError) { throw OriginalsNotRemoved(underlying: error) }
    }

    /// A folder of its own for one piece of unfinished work, out of backups. `FilmRepository.recover` clears what a stopped
    /// app leaves.
    static func makeWork(root: URL, filmID: UUID) throws -> URL {
        var work = root.appendingPathComponent("Work/\(filmID)/\(UUID())")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        var resources = URLResourceValues()
        resources.isExcludedFromBackup = true
        try work.setResourceValues(resources)
        return work
    }

    /// Removes the originals the person chose to remove from a Film's revealed captures: a photo's on its own, and a Movie
    /// Film's all together, since the Movie stands behind every one of them.
    ///
    /// - Parameter verified: what the caller has just verified. A print, clip or Movie among it, known by the hash its
    ///   record keeps, is not decoded again; the removal still hashes the stored file.
    static func cleanup(root: URL, filmID: UUID, verified: [VerifiedMedia] = []) async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.film(id: filmID)
        let sequences = try film.captures.filter { $0.revealState == .revealed }.map(\.sequenceNumber).filter {
            guard let choice = try repository.originalDisposition(filmID: filmID, sequenceNumber: $0) else { return false }
            return try choice != .exportRequested
                && repository.mediaAsset(filmID: filmID, sequenceNumber: $0, kind: .source) != nil
        }
        guard film.camera.medium == .movie else {
            for sequence in sequences {
                try Task.checkCancellation()
                let master = try repository.revealedAsset(filmID: filmID, sequenceNumber: sequence, kind: .master)
                let proof = try verified.first { $0.kind == .photo && $0.sha256 == master.record.sha256 }
                    ?? VerifiedMedia.photo(at: master.url)
                try repository.cleanupSourceAfterVerifiedMaster(filmID: filmID, sequenceNumber: sequence, verifiedMedia: [proof])
            }
            return
        }
        guard !sequences.isEmpty else { return }
        let movieAllowsAudio = try repository.movieSoundChoice(filmID: filmID) != .silent
        var evidence = verified
        for (sequence, kind) in [(0, StoredAsset.Kind.movie)] + sequences.map({ ($0, .clip) }) {
            let asset = try repository.revealedAsset(filmID: filmID, sequenceNumber: sequence, kind: kind)
            guard !evidence.contains(where: { $0.kind == .movie && $0.sha256 == asset.record.sha256 }) else { continue }
            evidence.append(try await VerifiedMedia.movie(at: asset.url,
                allowsAudio: kind == .movie ? movieAllowsAudio : film.camera.recordsLiveSound == true))
        }
        try Task.checkCancellation()
        try repository.cleanupSourcesAfterVerifiedMasters(filmID: filmID, sequenceNumbers: sequences, verifiedMedia: evidence)
    }
}
