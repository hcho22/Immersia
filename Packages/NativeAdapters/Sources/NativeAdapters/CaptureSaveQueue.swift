import FilmDomain
import Foundation

/// What happens to a capture between the camera handing it over and its Film keeping it.
///
/// The shutter comes back once a capture is flushed beside its recovery record, which is all that recovery needs to save
/// it after a stop. Its complete check and its commit follow behind the shutter, one capture at a time and strictly in the
/// order taken, and only the commit reports it saved. The first save that fails stops those behind it.
/// `Evidence/NativeApp/shutter-ready-126.md` has the states and what a stop at each of them leaves.
///
/// It is not `Sendable`: the actor that runs the camera owns it, and its `async` methods run on that actor.
final class CaptureSaveQueue {
    private(set) var operations = CaptureOperationCoordinator()
    /// Saved captures whose staged file could not be removed. Recovery finds each one saved already and removes it.
    private(set) var retainedCommittedFiles: [CaptureSaveEvent] = []
    private(set) var isCancelled = false
    private(set) var isRecovering = false
    private var isSaving = false
    private let files: CapturedMediaFiles
    private let committer: any CaptureSaveCommitting

    init(files: CapturedMediaFiles, committer: any CaptureSaveCommitting) {
        self.files = files
        self.committer = committer
    }

    // MARK: The camera's side

    func load(_ film: Film) { operations.load(film) }
    func stopRecording() { operations.stopRecording() }
    func interrupt() { operations.interrupt() }
    func resumeSession() { operations.resumeSession() }
    func finish(id: UUID) { operations.finish(id: id) }
    func captureFailed(id: UUID) { operations.captureFailed(id: id) }

    func requireReady() throws {
        guard !isCancelled else { throw NativeCaptureError.notRunning }
        try operations.requireIdle()
        guard !isRecovering, try !hasCapturesToRecover() else { throw NativeCaptureError.pendingRecoveryRequired }
    }

    /// Whether anything on disk is not one of the captures waiting here.
    func hasCapturesToRecover() throws -> Bool {
        let waiting = Set(operations.waiting.map(\.id))
        return try operations.needsRecovery || files.pendingRecords().contains { !waiting.contains($0.id) }
    }

    /// Opens a capture and flushes its recovery record. A clip can use what the captures before it leave of the Film.
    func begin(
        _ media: CaptureMediaKind, orientation: ClipOrientation? = nil, allowsAudio: Bool = false, at date: Date = Date()
    ) throws -> PendingCaptureRecord {
        let id = try operations.begin(media)
        // Recovery goes by this time, so it follows the last capture waiting even where the iPhone's clock was set back.
        let afterTheLast = operations.waiting.last.map { $0.createdAt.addingTimeInterval(0.001) }
        let record = PendingCaptureRecord(
            id: id, mediaKind: media, createdAt: max(date, afterTheLast ?? .distantPast), orientation: orientation,
            remainingFrames: operations.film?.remainingMovieFrames, allowsAudio: allowsAudio
        )
        do { try files.prepare(record) }
        catch { operations.finish(id: id); throw error }
        return record
    }

    /// Removes what a capture that never reached the camera left.
    func abandon(_ record: PendingCaptureRecord) {
        try? files.removeUncommitted(id: record.id)
        operations.finish(id: record.id)
    }

    func movieDestination(_ record: PendingCaptureRecord) -> URL { files.movieDestination(id: record.id) }

    func photoTaken(_ data: Data, for record: PendingCaptureRecord) throws {
        _ = try files.savePhoto(data, id: record.id)
        try operations.take(record, seconds: nil)
    }

    func clipTaken(_ record: PendingCaptureRecord, isolation: isolated (any Actor)? = #isolation) async throws {
        let seconds = try await files.flushClip(record)
        guard !isCancelled else { return operations.finish(id: record.id) }
        try operations.take(record, seconds: seconds)
    }

    // MARK: Behind the shutter

    /// Saves the captures waiting until none is left or one fails. A second call while one runs returns at once: the
    /// first also saves what is taken meanwhile.
    func saveWaiting(isolation: isolated (any Actor)? = #isolation, report: (CaptureSaveEvent) -> Void) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        while !isCancelled, let record = operations.waiting.first {
            do {
                guard let event = try await files.savedEvent(for: record) else { throw NativeCaptureError.noPendingSave }
                guard !isCancelled else { return }
                try await committer.commit(event)
                do { try files.removeCommittedFile(for: event) }
                catch { retainedCommittedFiles.append(event) }
                operations.saved(id: record.id)
                report(event)
            } catch {
                guard !isCancelled else { return }
                operations.saveFailed()
                report(.saveFailed("persistenceFailed; staged capture retained"))
            }
        }
    }

    /// Saves what is on disk and not waiting here: what a stop left, and everything from a save that failed on.
    func recover(isolation: isolated (any Actor)? = #isolation, report: (CaptureSaveEvent) -> Void) async throws {
        guard !isCancelled, !isRecovering, operations.operationID == nil else { throw NativeCaptureError.busy }
        guard try hasCapturesToRecover() else { return }
        try await settled()
        isRecovering = true
        defer { isRecovering = false }
        try await files.recover { event in
            guard !isCancelled else { throw CancellationError() }
            try await committer.commit(event)
        } saved: { report($0) }
        operations.recovered()
    }

    /// Waits for every capture taken to be saved, then recovers whatever is still on disk.
    func finishAll(isolation: isolated (any Actor)? = #isolation, report: (CaptureSaveEvent) -> Void) async throws {
        try await settled()
        try await recover(report: report)
    }

    /// Only Delete Film cancels: nothing more is committed, and once the save in progress ends every staged file goes.
    func cancel(isolation: isolated (any Actor)? = #isolation) async throws {
        isCancelled = true
        try await settled()
        for record in try files.pendingRecords() { try files.removeUncommitted(id: record.id) }
    }

    /// Waits until no capture is being taken or recovered and none waits to be saved, for up to 30 seconds after the last
    /// one ended. A cancelled queue leaves its captures waiting.
    private func settled(isolation: isolated (any Actor)? = #isolation) async throws {
        var waiting = operations.waiting.count
        var deadline = ContinuousClock.now + .seconds(30)
        while operations.operationID != nil || isSaving || isRecovering || (!isCancelled && !operations.waiting.isEmpty) {
            if operations.waiting.count != waiting {
                waiting = operations.waiting.count
                deadline = .now + .seconds(30)
            }
            guard ContinuousClock.now < deadline else { throw NativeCaptureError.busy }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
