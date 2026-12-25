import FilmDomain
import Foundation

public enum NativeCaptureError: Error, Equatable, Sendable {
    case notRunning
    case busy
    case interrupted
    case wrongMediaKind
    case invalidDuration
    case invalidMedia
    case unsupportedConnection
    case configurationFailed
    case noPendingSave
    case pendingRecoveryRequired
}

public protocol CaptureSaveCommitting: Sendable {
    func commit(_ event: CaptureSaveEvent) async throws
}

/// The one capture the camera is taking, the captures taken before it that wait to be saved, and what they leave of the
/// Film. `Evidence/NativeApp/shutter-ready-126.md` has the states a capture goes through.
struct CaptureOperationCoordinator {
    /// How many captures can wait to be saved before the shutter waits for one of them.
    static let waitingLimit = 10

    private var operation: (id: UUID, phase: CapturePhase)?
    private(set) var isInterrupted = false
    /// The open Film with every capture taken on it, those still waiting to be saved included, so the captures waiting
    /// can never pass its capacity.
    private(set) var film: Film?
    /// In the order taken, the one being saved first.
    private(set) var waiting: [PendingCaptureRecord] = []
    /// A capture could not be taken or saved. The shutter waits until recovery has gone through what is on disk, so
    /// nothing is taken after a capture that is still to be settled.
    private(set) var needsRecovery = false

    var operationID: UUID? { operation?.id }

    var phase: CapturePhase {
        if let operation { return operation.phase }
        if isInterrupted { return .interrupted }
        guard holdsShutter else { return .idle }
        return film?.camera.medium == .movie ? .savingMovieClip : .savingPhoto
    }

    /// An Instant's print is made from its saved capture, so its shutter waits for each one.
    private var holdsShutter: Bool {
        needsRecovery || waiting.count >= (film?.camera.revealRule == .instantPerExposure ? 1 : Self.waitingLimit)
    }

    /// `film` as the store has it. A capture can be saved after it was read, so it never replaces one with more captures.
    mutating func load(_ film: Film) {
        if let taken = self.film, taken.savedCaptureCount > film.savedCaptureCount { return }
        self.film = film
    }

    mutating func begin(_ media: CaptureMediaKind) throws -> UUID {
        try requireIdle()
        guard let film else { throw NativeCaptureError.notRunning }
        guard film.completionState == .open else { throw FilmDomainError.captureAlreadyComplete }
        let id = UUID()
        operation = (id, media == .photo ? .savingPhoto : .recordingMovie)
        return id
    }

    func requireIdle() throws {
        guard !isInterrupted else { throw NativeCaptureError.interrupted }
        guard operation == nil, !holdsShutter else { throw NativeCaptureError.busy }
    }

    mutating func stopRecording() {
        if operation?.phase == .recordingMovie { operation?.phase = .savingMovieClip }
    }

    mutating func interrupt() {
        isInterrupted = true
        stopRecording()
    }

    mutating func resumeSession() { isInterrupted = false }

    /// The capture is on disk beside its record and takes its place on the Film. `seconds` is a clip's length.
    mutating func take(_ record: PendingCaptureRecord, seconds: TimeInterval?) throws {
        guard operationID == record.id else { return }
        if let seconds, let orientation = record.orientation {
            _ = try film?.recordSavedMovieClip(durationSeconds: seconds, orientation: orientation, at: record.createdAt)
        } else {
            _ = try film?.recordSavedPhoto(at: record.createdAt)
        }
        // Behind a save that failed, recovery saves it from disk in its turn.
        if !needsRecovery { waiting.append(record) }
        finish(id: record.id)
    }

    mutating func finish(id: UUID) {
        if operationID == id { operation = nil }
    }

    mutating func captureFailed(id: UUID) {
        guard operationID == id else { return }
        operation = nil
        needsRecovery = true
    }

    mutating func saved(id: UUID) { waiting.removeAll { $0.id == id } }

    /// Nothing taken after a capture that could not be saved overtakes it: recovery saves them all from disk, in order.
    mutating func saveFailed() {
        waiting = []
        needsRecovery = true
    }

    /// Everything on disk is saved, so what the store has of the Film is all there is.
    mutating func recovered() {
        film = nil
        waiting = []
        needsRecovery = false
    }
}
