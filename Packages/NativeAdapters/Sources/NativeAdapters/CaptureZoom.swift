import Foundation

/// How far a rear camera zooms, in the factors the iPhone's Camera app shows, where the wide lens is 1.
public struct CaptureZoomRange: Equatable, Sendable {
    public let lowerBound: Double
    public let upperBound: Double

    public init(_ lowerBound: Double, _ upperBound: Double) {
        self.lowerBound = lowerBound
        self.upperBound = max(lowerBound, upperBound)
    }

    public func clamped(_ zoom: Double) -> Double { min(max(zoom, lowerBound), upperBound) }

    /// How far past the longest Zoom Step a photo and a movie go, and where a movie stops at the latest. These are the
    /// limits Apple publishes for its own Camera app: 15x photos and 9x movies with a 3x lens, 25x and 15x with a 5x one.
    static let photoReach = 5.0
    static let movieReach = 3.0
    static let movieLimit = 15.0
}

/// The Capture Zoom of a rear camera that zooms: which camera of the iPhone runs, how far it is zoomed, and where a
/// further zoom would take it. The camera backend carries out what this decides, so the rules are one value a test can read.
///
/// In Auto the iPhone's combined rear camera runs the whole range and changes lenses itself, without a pause. A focus
/// that is held (the 6×6's Manual, the Super 8's Fixed) runs one lens at a time, since a combined camera holds no focus
/// position on iOS 26, and so does an iPhone without a combined camera, or with one that cannot record the movie size.
public struct CaptureZoom: Equatable, Sendable {
    public enum Camera: Equatable, Sendable {
        case combined
        case lens(RearLens)
    }

    public let mediaKind: CaptureMediaKind
    public let lenses: RearLensCapabilities
    /// Whether the person's focus setting holds the lens at one position.
    public let holdsFocus: Bool
    /// The camera that runs.
    public let camera: Camera
    /// How far it is zoomed, as the Camera app shows it.
    public let factor: Double

    /// The zoom a session starts on: 1x.
    public init(mediaKind: CaptureMediaKind, lenses: RearLensCapabilities, holdsFocus: Bool) {
        self.mediaKind = mediaKind
        self.lenses = lenses
        self.holdsFocus = holdsFocus
        factor = 1
        camera = Self.camera(for: 1, lenses: lenses, holdsFocus: holdsFocus)
    }

    private init(_ zoom: CaptureZoom, lenses: RearLensCapabilities? = nil, holdsFocus: Bool? = nil, camera: Camera? = nil,
                 factor: Double? = nil) {
        mediaKind = zoom.mediaKind
        self.lenses = lenses ?? zoom.lenses
        self.holdsFocus = holdsFocus ?? zoom.holdsFocus
        self.camera = camera ?? zoom.camera
        self.factor = factor ?? zoom.factor
    }

    /// The Zoom Step it has reached: the longest one not past it.
    public var step: ZoomStep? { lenses.zoomSteps.last { $0.displayFactor <= factor } }

    /// The zoom factor `camera` itself is set to for `factor`.
    public var deviceZoomFactor: Double { factor / unit }

    /// The whole range, from the widest step to `photoReach` or `movieReach` times the longest, never past what the
    /// iPhone reports. While a clip records on one lens it is what that lens alone reaches, from its own step upward,
    /// since a change of camera would end the recording.
    public func range(during phase: CapturePhase) -> CaptureZoomRange {
        let steps = lenses.zoomSteps.map(\.displayFactor)
        guard let widest = steps.first, let longest = steps.last else { return CaptureZoomRange(1, 1) }
        let reach = switch mediaKind {
        case .photo: longest * CaptureZoomRange.photoReach
        case .movie: min(longest * CaptureZoomRange.movieReach, CaptureZoomRange.movieLimit)
        }
        if phase == .recordingMovie, case .lens(let lens) = camera {
            return CaptureZoomRange(unit, min(reach, lenses.reach(of: lens)))
        }
        return CaptureZoomRange(widest, min(reach, holdsFocus ? lenses.lensReach : lenses.combinedCamera?.reach ?? lenses.lensReach))
    }

    /// Zoomed to `factor`, or as near as the range allows. A clip that is recording keeps its camera.
    public func zoomed(to factor: Double, during phase: CapturePhase) -> CaptureZoom {
        let factor = range(during: phase).clamped(factor)
        let next = phase == .recordingMovie ? camera : Self.camera(for: factor, lenses: lenses, holdsFocus: holdsFocus)
        return CaptureZoom(self, camera: next, factor: factor)
    }

    /// After the focus setting changed. The camera that suits it takes over at once, or, while a clip records, once the
    /// clip ends and `zoomed` is asked again.
    public func holdingFocus(_ holdsFocus: Bool, during phase: CapturePhase) -> CaptureZoom {
        let changed = CaptureZoom(self, holdsFocus: holdsFocus)
        return changed.zoomed(to: factor, during: phase)
    }

    /// With the lenses read again, which a change of camera calls for, since a lens's native crops follow its format.
    public func reading(_ lenses: RearLensCapabilities) -> CaptureZoom { CaptureZoom(self, lenses: lenses) }

    /// What the running camera's own factor of 1 shows as.
    private var unit: Double {
        switch camera {
        case .combined: lenses.combinedCamera?.displayMultiplier ?? 1
        case .lens(let lens): lenses.lenses.first { $0.lens == lens }?.displayFactor ?? 1
        }
    }

    private static func camera(for factor: Double, lenses: RearLensCapabilities, holdsFocus: Bool) -> Camera {
        if !holdsFocus, lenses.combinedCamera != nil { return .combined }
        // The longest lens not past the zoom, so a lens takes over exactly at its own step.
        return .lens(lenses.lenses.filter { $0.displayFactor <= factor }.max { $0.displayFactor < $1.displayFactor }?.lens
            ?? lenses.lenses.min { $0.displayFactor < $1.displayFactor }?.lens ?? .wide)
    }
}
