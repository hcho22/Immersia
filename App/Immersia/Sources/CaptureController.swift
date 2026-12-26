import FilmDomain
import NativeAdapters
import Observation
import UIKit

@MainActor @Observable
final class CaptureController {
    private let authorizer: any CapturePermissionAuthorizing
    private var backend: AVFoundationCaptureBackend?
    private var eventsTask: Task<Void, Never>?
    /// Changes whenever the camera is closed, so an `open` that was still awaiting never
    /// starts a session after Done, an Instant print or a privacy removal.
    private var sessionRequest = 0
    private(set) var filmID: UUID?
    private(set) var preview: CapturePreviewSource?
    /// The running lens's side. Another lens has its own flash, so the person's flash choice ends with the lens it was
    /// made on.
    private(set) var position = CapturePosition.rear {
        didSet { if position != oldValue { flash = false } }
    }
    private(set) var phase = CapturePhase.interrupted
    /// The open Film as the captures taken leave it, set in the same turn as `phase`: the store has only the saved ones.
    private var takenFilm: Film?
    private(set) var busy = false
    private(set) var controls = NativeCameraControls()
    /// The Zoom Steps the iPhone's rear camera offers, read from its camera list as the shooting screen appears, before
    /// any session starts and without asking for the camera, so the 6×6's strip keeps their room while they do not show,
    /// on the front camera or before a lens reports them. Empty before the camera list is read.
    private(set) var rearZoomSteps: [ZoomStep] = []
    private let zoomRequest = ZoomRequest()
    /// The scene is dim enough that the Disposable's fixed exposure would develop dark (`LowLightCue`).
    private(set) var isLowLight = false
    /// A permission note independent of transient camera errors, so an unavailable or interrupted camera cannot hide it.
    private(set) var microphoneUnavailable = false
    private var lowLightCue = LowLightCue()
    private var lightTask: Task<Void, Never>?
    /// Whether scene light reaches the cue: the viewfinder is live for a Camera that shows one.
    private var metersSceneLight = false
    var message: String?
    /// How many captures this controller has saved, so a screen can show "Saved" for a moment after each.
    private(set) var savedCount = 0
    /// The camera is stopped only to show an Instant print, so it starts again by itself when the last print and its
    /// question close, and the wait lasts until that restart's `open` ends. The app going inactive meanwhile (a
    /// permission prompt, Control Center) keeps it; any other stop (`suspend`, a real interruption, a failed save) ends it.
    private var resumesAfterReveal = false
    /// The person's flash choice for the running lens, on the Cameras that offer flash. It lasts while the lens does,
    /// including the Instant's stop and restart around each print, and ends with a lens switch or another Film.
    var flash = false
    var focus: Double = 0.8
    var exposure: Double = 0
    var orientation = CaptureFrameOrientation.portrait
    /// How the iPhone is held, which the shooting screen turns its words and icons to. Unlike `orientation`, it keeps
    /// following the iPhone while a clip records.
    private(set) var held = CaptureFrameOrientation.portrait
    var recordingStarted: Date?
    /// Whether the capture screen is on screen; the Journal alert cannot appear over it.
    var presented = false
    #if DEBUG
    fileprivate var heldForTesting: CaptureFrameOrientation?
    fileprivate var lensSetForTesting = false
    fileprivate var standIn: StandInCamera?
    #endif

    init(authorizer: any CapturePermissionAuthorizing) { self.authorizer = authorizer }

    /// Whether a lens is running, so `controls` are what it reports: the viewfinder is live.
    var lensIsLive: Bool {
        #if DEBUG
        if lensSetForTesting { return true }
        #endif
        return preview != nil
    }

    /// The Disposable's viewfinder advises flash in low light, only when flash is available and still off:
    /// a cue for a control the active lens lacks would advise something it cannot do.
    var showsLowLightCue: Bool { isLowLight && controls.flash && !flash }

    /// `film` with the captures of it still waiting to be saved counted, for everything the shooting screen says is left.
    /// "Saved", Development and the Journal go by the store.
    func counted(_ film: Film) -> Film {
        guard let takenFilm, takenFilm.id == film.id, takenFilm.savedCaptureCount > film.savedCaptureCount else { return film }
        return takenFilm
    }

    /// Whether the shutter can take a capture of `film`, or end the clip it records: nothing is taken past the captures
    /// still waiting to be saved.
    func offersShutter(for film: Film) -> Bool {
        !busy && (phase == .recordingMovie || (phase == .idle && counted(film).completionState == .open))
    }

    /// Whether the shooting screen says a save of `film` is finishing. Captures waiting behind a free shutter are counted
    /// already and say nothing; it shows only while the shutter waits for a save, or the Film's last capture does.
    /// - Parameter pending: whether the Film has a capture on disk that is not saved.
    func isFinishingSave(of film: Film, pending: Bool) -> Bool {
        counted(film).completionState != film.completionState || (pending && phase != .idle && phase != .recordingMovie)
    }

    /// Whether an exposure of `film` fires the iPhone's flash: only where its Camera offers flash, the running lens has
    /// one and the person turned it on.
    func firesFlash(for film: Film) -> Bool {
        flash && controls.flash && CaptureBehavior.for(film.camera.id, focusSetting: film.effectiveFocusSetting).offersFlash
    }

    /// The session a Film's Camera asks for: its capture behavior and the Focus control's position travel with the
    /// plan to the backend.
    static func sessionPlan(
        for film: Film, position: CapturePosition, focus: Double, capabilities: CaptureCapabilities
    ) -> CaptureSessionPlan {
        CaptureSessionPlan(request: CaptureSessionRequest(
            preferredPosition: position, mediaKind: film.camera.medium == .photo ? .photo : .movie,
            lockedMovieOrientation: film.movieOrientation,
            recordsLiveSound: film.camera.recordsLiveSound == true,
            behavior: .for(film.camera.id, focusSetting: film.effectiveFocusSetting),
            manualLensPosition: Float(focus)
        ), capabilities: capabilities)
    }

    func open(film: Film, model: JournalModel) async throws {
        guard !busy else { throw JournalError.operationInProgress }
        busy = true
        updateOrientation()
        #if DEBUG
        if standIn != nil {
            startStandIn(film: film)
            busy = false
            return
        }
        #endif
        microphoneUnavailable = false
        // iOS makes the app inactive for a question about the camera or the microphone, which pauses the camera
        // (`pauseForInactiveScene`) and so ends any open that has already taken its session request: iOS 26 while the
        // question shows, iOS 27.2 just after the answer. The authorizer answers only once that has passed
        // (`PermissionQuestionActivity`), and the questions come first, so the answer leads straight on to the camera
        // starting.
        let allowed = authorizer.authorizationStatus() == .authorized ? true : await authorizer.requestAccess()
        if allowed, film.camera.recordsLiveSound == true {
            let status = authorizer.microphoneAuthorizationStatus()
            let hasMicrophone: Bool
            if status == .notDetermined { hasMicrophone = await authorizer.requestMicrophoneAccess() }
            else { hasMicrophone = status == .authorized }
            microphoneUnavailable = !hasMicrophone
        }
        let request = sessionRequest
        defer {
            busy = false
            // Whatever stopped the camera during this open owns the wait for a print now.
            if request == sessionRequest { resumesAfterReveal = false }
        }
        guard allowed else {
            throw JournalError.cameraDenied
        }
        if filmID != film.id {
            let receiver = try await model.trial.receiver(filmID: film.id)
            let next = try AVFoundationCaptureBackend(stagingDirectory: model.repository.captureStagingDirectory(filmID: film.id), committer: receiver)
            if let backend {
                try await backend.finishPendingSaves()
                await backend.shutdown()
            }
            eventsTask?.cancel()
            backend = next
            filmID = film.id
            flash = false
            #if DEBUG
            model.developedPreviews.cameraAttached(to: film)
            #endif
            read(sceneLight: next.sceneLight)
            eventsTask = Task { [weak self, weak model] in
                for await event in next.events {
                    guard !Task.isCancelled, let self, let model else { return }
                    await updatePhase(next)
                    switch event {
                    // In the turn that counts the clip on the Film, so its time never shows twice. The next clip can be
                    // recording already.
                    case .captureTaken where phase != .recordingMovie, .saveFailed where phase != .recordingMovie:
                        recordingStarted = nil
                    default: break
                    }
                    // A clip's end can bring in another camera (`CaptureZoom`), which has controls of its own. A pause
                    // keeps the controls as they are, so the flash set for an Instant lasts across its print.
                    switch event {
                    case .captureTaken, .movieClipSaved, .saveFailed: controls = await next.controls()
                    default: break
                    }
                    guard !Task.isCancelled else { return }
                    switch event {
                    case .captureTaken: break
                    case .photoSaved, .movieClipSaved:
                        message = "Saved"
                        savedCount += 1
                        model.refresh()
                        #if DEBUG
                        if let saved = model.film(film.id) { model.developedPreviews.captureSaved(saved) }
                        #endif
                        if film.camera.revealRule == .instantPerExposure {
                            model.developSavedPrint(film.id) { [weak self, weak model] text in
                                if self?.presented == true { self?.message = text } else { model?.alert = .failure(text) }
                            }
                        }
                    case .saveFailed:
                        resumesAfterReveal = false
                        message = "Capture could not finish saving. Retry before taking another capture."
                        model.refresh()
                    case .interrupted(let reason):
                        recordingStarted = nil
                        // A camera already stopped for a print is not interrupted by that stop or by the app going inactive.
                        if resumesAfterReveal && reason == .applicationInactive { break }
                        resumesAfterReveal = false
                        message = "Camera paused. Saved captures are unchanged."
                    case .interruptionEnded: message = "Camera is available. Resume when ready."
                    }
                }
            }
        }
        guard let backend else { throw NativeCaptureError.notRunning }
        try await backend.recoverPendingCaptures()
        try await model.trial.reconcile(filmID: film.id)
        model.refresh()
        await updatePhase(backend)
        guard let stored = model.film(film.id), counted(stored).completionState == .open, request == sessionRequest else { return }
        let capabilities = AVFoundationCaptureDeviceDiscoverer().capabilities()
        if !capabilities.isAvailable(position) { position = .rear }
        let plan = Self.sessionPlan(for: film, position: position, focus: focus, capabilities: capabilities)
        try await backend.start(plan: plan, film: stored)
        // A close requested during start stops the session after it on the backend's executor.
        guard request == sessionRequest else { return }
        watchSceneLight(behavior: plan.behavior)
        controls = await backend.controls()
        exposure = Double(controls.exposureBias)
        preview = await backend.previewSource()
        await updatePhase(backend)
        // The camera runs again, so a note that it was paused, left by the last close or an interruption, is over.
        message = nil
        if film.camera.recordsLiveSound == true,
           authorizer.microphoneAuthorizationStatus() != .authorized {
            microphoneUnavailable = true
        }
    }

    func shutter(film: Film) async throws {
        #if DEBUG
        if standIn != nil { return standInShutter(film: film) }
        #endif
        guard let backend, !busy else { throw NativeCaptureError.notRunning }
        busy = true
        defer { busy = false }
        if phase == .recordingMovie {
            await backend.stopMovie()
        } else if film.camera.medium == .photo {
            try await backend.capturePhoto(orientation: orientation, flash: firesFlash(for: film))
        } else {
            if film.camera.recordsLiveSound == true {
                microphoneUnavailable = authorizer.microphoneAuthorizationStatus() != .authorized
            }
            try await backend.startMovie(orientation: orientation)
            recordingStarted = Date()
        }
        await updatePhase(backend)
    }

    func switchLens(film: Film) async throws {
        guard let backend else { return }
        let request = sessionRequest
        let next: CapturePosition = position == .rear ? .front : .rear
        zoomRequest.drop()
        try await backend.switchLens(to: next)
        position = next
        if request == sessionRequest {
            watchSceneLight(behavior: .for(film.camera.id, focusSetting: film.effectiveFocusSetting))
        }
        controls = await backend.controls()
        exposure = Double(controls.exposureBias)
    }

    func updateFocusSetting(for film: Film) async throws {
        #if DEBUG
        if standIn != nil { return standInFocus(for: film) }
        #endif
        guard let backend else { return }
        let phase = await backend.phase
        guard phase == .idle || phase == .recordingMovie else { return }
        defer { Task { controls = await backend.controls() } }
        try await backend.setFocusBehavior(.for(film.camera.id, focusSetting: film.effectiveFocusSetting))
    }

    func focus(at point: CGPoint, for film: Film) async throws -> FocusPointDecision {
        let behavior = CaptureBehavior.for(film.camera.id, focusSetting: film.effectiveFocusSetting)
        return try await backend?.focus(at: point, alsoExpose: behavior.exposure == .automatic) ?? .unsupported
    }

    /// How far the rear camera is zoomed, as the person last asked, or nil where there is no zoom.
    var zoom: Double? { controls.captureZoom.map { zoomRequest.wanted ?? $0.factor } }

    /// How far it can go now: while a clip records in Fixed, only as far as its lens does.
    var zoomRange: CaptureZoomRange? { controls.captureZoom?.range(during: phase) }

    /// The Zoom Step the zoom has reached.
    var litZoomStep: ZoomStep? {
        guard let zoom else { return nil }
        return controls.zoomSteps.last { $0.displayFactor <= zoom }
    }

    /// Whether the zoom can be asked for. It can while a capture saves, and is reached once the capture has, so a slide
    /// under way as the shutter is pressed goes on.
    var zoomIsAvailable: Bool { lensIsLive && phase != .interrupted && controls.captureZoom != nil }

    /// Zooms the 6×6, Super 8 or 16mm rear camera, as near `factor` as its range allows, also while a clip records.
    func zoom(to factor: Double, failure: @escaping @MainActor (String) -> Void) {
        guard zoomIsAvailable, let zoomRange else { return }
        zoomRequest.ask(for: zoomRange.clamped(factor), carryOut: { [weak self] factor in
            try await self?.carryOutZoom(to: factor) ?? .notOffered
        }, failure: failure)
    }

    private func carryOutZoom(to factor: Double) async throws -> ZoomDecision {
        #if DEBUG
        if standIn != nil { return standInZoom(to: factor) }
        #endif
        guard let backend else { return .notOffered }
        let decision = try await backend.zoom(to: factor)
        controls = await backend.controls()
        exposure = Double(controls.exposureBias)
        return decision
    }

    /// The one reader of a backend's scene light. Readings reach the cue only while `metersSceneLight`.
    private func read(sceneLight readings: AsyncStream<Double>) {
        lightTask?.cancel()
        lightTask = Task { [weak self] in
            for await sceneEV100 in readings {
                guard !Task.isCancelled, let self else { return }
                guard self.metersSceneLight else { continue }
                self.lowLightCue.update(sceneEV100: sceneEV100)
                self.isLowLight = self.lowLightCue.isShowing
            }
        }
    }

    /// Starts the low-light cue afresh for a live viewfinder, for Cameras that show one.
    private func watchSceneLight(behavior: CaptureBehavior) {
        stopWatchingSceneLight()
        metersSceneLight = behavior.showsLowLightCue
    }

    private func stopWatchingSceneLight() {
        metersSceneLight = false
        lowLightCue = LowLightCue()
        isLowLight = false
    }

    func setFocus() async throws { try await backend?.setManualFocus(Float(focus)) }
    func setExposure() async throws { try await backend?.setExposureBias(Float(exposure)) }

    /// Whether a shooting screen's session is under way: between `beginShootingSession` and `endShootingSession`.
    private(set) var shootingSessionActive = false

    /// Starts a shooting screen's session for `filmID`: the iPhone's hold is read and followed, and the window held
    /// portrait. Another Film's screen starts with the flash off here, before its camera opens, so it never shows the last
    /// Film's choice. Only once, however often the screen appears behind the prints and questions it shows.
    func beginShootingSession(filmID: UUID) {
        guard !shootingSessionActive else { return }
        shootingSessionActive = true
        if filmID != self.filmID { flash = false }
        rearZoomSteps = AVFoundationCaptureDeviceDiscoverer().capabilities().rearLenses.zoomSteps
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        updateOrientation()
        presented = true
        InterfaceOrientationLock.hold(.portrait)
    }

    /// Ends the shooting screen's session exactly once, however the screen left: the camera stops, the hold is no longer
    /// read, and the window turns back to how the iPhone is held.
    func endShootingSession() {
        guard shootingSessionActive else { return }
        shootingSessionActive = false
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
        presented = false
        suspend()
        InterfaceOrientationLock.release(turningTo: InterfaceOrientationLock.mask(held: held))
    }

    /// Stops the camera while an Instant print shows. Unlike `suspend`, it is meant to end: `printsClosed`.
    func pauseForReveal() {
        suspend()
        resumesAfterReveal = true
    }

    /// Whether the camera starts again now that the last print and its question are closed: only if `allowingRestart`
    /// and nothing else stopped it meanwhile. Otherwise the wait ends here; a restart keeps it until its `open` ends, so
    /// Resume Camera stays hidden while the camera starts.
    func printsClosed(allowingRestart: Bool) -> Bool {
        resumesAfterReveal = allowingRestart && resumesAfterReveal && presented && message?.contains("Retry") != true
        return resumesAfterReveal
    }

    /// Whether the capture screen offers Resume Camera: only while the Film is open, and then when the camera stopped
    /// for anything but an Instant print, the screen shows an error or a save needs a retry. A save can fail while the
    /// next clip records, which ends first.
    func offersResume(for film: Film, showingError: Bool) -> Bool {
        film.completionState == .open && phase != .recordingMovie
            && ((phase == .interrupted && !resumesAfterReveal) || showingError || message?.contains("Retry") == true)
    }

    /// The app went inactive (Control Center, a call, a permission prompt). A camera stopped only for an Instant print
    /// stays stopped and still starts again when the prints close; a running or starting camera is suspended.
    func pauseForInactiveScene() {
        if resumesAfterReveal && !busy { return }
        suspend()
    }

    func suspend() {
        resumesAfterReveal = false
        sessionRequest += 1
        preview = nil
        stopWatchingSceneLight()
        Task { await backend?.suspend(); await updatePhase(backend) }
    }

    func finishSaves(filmID: UUID) async throws {
        guard self.filmID == filmID else { return }
        sessionRequest += 1
        preview = nil
        stopWatchingSceneLight()
        try await backend?.finishPendingSaves()
        await updatePhase(backend)
    }

    func cancelForPrivacy(filmID: UUID) async throws {
        guard self.filmID == filmID else { return }
        sessionRequest += 1
        preview = nil
        stopWatchingSceneLight()
        try await backend?.cancelForPrivacy()
        eventsTask?.cancel()
        eventsTask = nil
        lightTask?.cancel()
        lightTask = nil
        backend = nil
        self.filmID = nil
        phase = .interrupted
        takenFilm = nil
        message = nil
        microphoneUnavailable = false
        recordingStarted = nil
    }

    /// A clip keeps the orientation it started in; every other capture uses how the iPhone is held now. The shooting
    /// screen's words and icons follow `held`, also while a clip records; its preview stays upright in the portrait
    /// interface it holds.
    func updateOrientation() {
        guard let reading = heldReading else { return }
        held = reading
        if phase != .recordingMovie { orientation = reading }
    }

    private var heldReading: CaptureFrameOrientation? {
        #if DEBUG
        if let heldForTesting { return heldForTesting }
        #endif
        return CaptureFrameOrientation(device: UIDevice.current.orientation)
    }

    private func updatePhase(_ backend: AVFoundationCaptureBackend?) async {
        let progress = await backend?.progress()
        phase = progress?.phase ?? .interrupted
        takenFilm = progress?.film
        updateOrientation()
        if phase == .interrupted { zoomRequest.drop() } else { zoomRequest.askAgain() }
    }
}

/// The zoom the person last asked for and the camera has not yet reached. A slide asks far faster than a camera changes
/// lenses, so only the newest request is carried out, one at a time, and one a save under way holds up is asked for again.
@MainActor @Observable
final class ZoomRequest {
    private(set) var wanted: Double?
    private var carryOut: @MainActor (Double) async throws -> ZoomDecision = { _ in .notOffered }
    private var failure: @MainActor (String) -> Void = { _ in }
    private var isAsking = false
    private var asksAgain = false

    func ask(
        for factor: Double, carryOut: @escaping @MainActor (Double) async throws -> ZoomDecision,
        failure: @escaping @MainActor (String) -> Void
    ) {
        wanted = factor
        self.carryOut = carryOut
        self.failure = failure
        askAgain()
    }

    func drop() { wanted = nil }

    /// Called as the capture phase changes. The save's end can be heard here before the refusal the save caused, so one
    /// heard while the camera is being asked is kept for after its answer.
    func askAgain() {
        guard wanted != nil else { return }
        guard !isAsking else { asksAgain = true; return }
        isAsking = true
        Task {
            defer { isAsking = false }
            while let wanted {
                asksAgain = false
                do {
                    if case .blockedDuring(let phase) = try await carryOut(wanted), phase != .interrupted {
                        if asksAgain { continue }
                        return
                    }
                } catch {
                    self.wanted = nil
                    if let message = FailureCopy.message(for: error) { failure(message) }
                }
                if self.wanted == wanted { self.wanted = nil }
            }
        }
    }
}

extension CaptureFrameOrientation {
    /// Face-up, face-down and unknown keep the last held orientation.
    init?(device: UIDeviceOrientation) {
        switch device {
        case .portrait: self = .portrait
        case .portraitUpsideDown: self = .portraitUpsideDown
        case .landscapeLeft: self = .landscapeLeft
        case .landscapeRight: self = .landscapeRight
        default: return nil
        }
    }
}

#if DEBUG
extension CaptureController {
    /// Hosted tests cannot turn the iPhone, so they set how it is held.
    func hold(forTesting held: CaptureFrameOrientation) {
        heldForTesting = held
        updateOrientation()
    }

    /// Hosted tests have no camera, so they set the phase a backend would report and the Film with every capture taken.
    func setForTesting(phase: CapturePhase, taken: Film? = nil) {
        self.phase = phase
        takenFilm = taken
    }

    /// Hosted tests have no camera, so they set what a running lens would report.
    func setForTesting(controls: NativeCameraControls, sceneEV100: Double? = nil) {
        self.controls = controls
        lensSetForTesting = true
        if let sceneEV100 {
            lowLightCue.update(sceneEV100: sceneEV100)
            isLowLight = lowLightCue.isShowing
        }
    }

    /// Runs `camera` in place of the iPhone's, for the simulator, which has none.
    func setForTesting(standIn camera: StandInCamera) { standIn = camera }

    fileprivate func startStandIn(film: Film) {
        standIn?.start(film: film)
        lensSetForTesting = true
        phase = .idle
        message = nil
        readStandIn()
    }

    fileprivate func standInShutter(film: Film) {
        guard film.camera.medium == .movie else { return }
        phase = phase == .recordingMovie ? .idle : .recordingMovie
        recordingStarted = phase == .recordingMovie ? Date() : nil
        if phase == .idle { standIn?.clipEnded() }
        readStandIn()
    }

    fileprivate func standInFocus(for film: Film) {
        standIn?.hold(focus: film.effectiveFocusSetting, during: phase)
        readStandIn()
    }

    fileprivate func standInZoom(to factor: Double) -> ZoomDecision {
        standIn?.zoom(to: factor, during: phase)
        readStandIn()
        return .allowed
    }

    private func readStandIn() { if let standIn { controls = standIn.controls } }

    /// Hosted tests cannot switch lenses, so they set the side a switch would leave running.
    func setForTesting(position: CapturePosition) { self.position = position }

    /// Hosted tests have no camera list, so they set the Zoom Steps an iPhone's rear camera would offer.
    func setForTesting(rearZoomSteps: [ZoomStep]) { self.rearZoomSteps = rearZoomSteps }

    /// Stands in for attaching a backend's scene light.
    func attachForTesting(sceneLight: AsyncStream<Double>) { read(sceneLight: sceneLight) }

    /// Stands in for a session starting on a Camera with this behavior.
    func startForTesting(behavior: CaptureBehavior) { watchSceneLight(behavior: behavior) }
}
#endif
