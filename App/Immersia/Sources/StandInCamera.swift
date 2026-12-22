#if DEBUG
import FilmDomain
import NativeAdapters

/// A rear camera for the simulator, which has none: it answers as `AVFoundationCaptureBackend` does for the lenses it is
/// given, by the same zoom rules (`CaptureZoom`), and takes no picture. Clips it records are not saved.
struct StandInCamera {
    let lenses: RearLensCapabilities
    private var zoom: CaptureZoom?

    init(lenses: RearLensCapabilities) { self.lenses = lenses }

    /// An iPhone 13 Pro's: 0.5x, 1x and 3x.
    static let threeLenses = StandInCamera(lenses: RearLensCapabilities(
        lenses: [.init(.ultraWide, displayFactor: 0.5, maximumZoomFactor: 120), .init(.wide, displayFactor: 1, maximumZoomFactor: 120),
                 .init(.telephoto, displayFactor: 3, maximumZoomFactor: 120)],
        combinedCamera: .init(displayMultiplier: 0.5, maximumZoomFactor: 240)
    ))

    mutating func start(film: Film) {
        zoom = CaptureSessionPlan(
            request: CaptureSessionRequest(
                preferredPosition: .rear, mediaKind: film.camera.medium == .movie ? .movie : .photo,
                behavior: .for(film.camera.id, focusSetting: film.effectiveFocusSetting)
            ),
            capabilities: CaptureCapabilities(
                availablePositions: [.rear], supportsLensSwitchDuringSession: false, rearLenses: lenses
            )
        ).zoom
    }

    mutating func zoom(to factor: Double, during phase: CapturePhase) { zoom = zoom?.zoomed(to: factor, during: phase) }

    mutating func hold(focus: FilmFocusSetting, during phase: CapturePhase) {
        zoom = zoom?.holdingFocus(focus != .auto, during: phase)
    }

    mutating func clipEnded() { zoom = zoom.map { $0.zoomed(to: $0.factor, during: .idle) } }

    var controls: NativeCameraControls {
        var controls = NativeCameraControls()
        controls.zoomSteps = zoom == nil ? [] : lenses.zoomSteps
        controls.captureZoom = zoom
        controls.supportsFocusPoint = true
        controls.fixedFocus = true
        controls.manualFocus = true
        controls.minimumExposureBias = -3
        controls.maximumExposureBias = 3
        return controls
    }
}
#endif
