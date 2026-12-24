import FilmDomain
import Foundation

/// How the Film's selected focus mode configures the active lens. `fixed` holds one lens position; `manual` leaves focus
/// to the person; `deviceDefault` is continuous autofocus.
public enum FocusBehavior: Equatable, Sendable {
    case deviceDefault, fixed, manual
}

/// How a Camera sets exposure. `fixed` is one exposure value for every scene too dim for it, while a brighter scene
/// takes the phone's automatic exposure (`FixedExposure.holds`, the Disposable),
/// `manualBias` lets the person bias the phone's automatic exposure (the 6×6) and `automatic` is the phone's.
public enum ExposureBehavior: Equatable, Sendable {
    case automatic, fixed, manualBias
}

/// The shape a viewfinder frames, which is the shape the exposure develops to.
public enum ViewfinderShape: Equatable, Sendable {
    case square, threeByTwo, fourByThree

    /// Width over height of the viewfinder box: its portrait shape, in every hold, since the shooting screen never turns.
    /// Held on its side, the box is the landscape shape a photo taken that way saves in.
    public var aspectRatio: Double {
        switch self {
        case .square: 1
        case .threeByTwo: 2.0 / 3
        case .fourByThree: 3.0 / 4
        }
    }

    /// Whether the phone's 4:3 capture is cropped to this shape on screen. The 4:3 viewfinder shows it whole.
    public var cropsCapture: Bool { self != .fourByThree }
}

/// A Camera's capture behavior in the viewfinder and on the lens, set by PRD 2.1 FR-04 and section 6.
/// Everything here is exposure guidance or lens configuration; none of it previews the developed look.
public struct CaptureBehavior: Equatable, Sendable {
    public let focus: FocusBehavior
    public let exposure: ExposureBehavior
    public let viewfinder: ViewfinderShape
    /// The rear camera zooms on the 6×6, Super 8 and 16mm: the iPhone's reported lens steps, and every zoom between and
    /// past them (`CaptureZoom`).
    public let offersZoomSteps: Bool
    /// The shutter bar offers the iPhone's flash, on a lens that has one: the Disposable and the Instant.
    public let offersFlash: Bool
    /// The viewfinder shows a cue advising flash when the scene is too dim for the fixed exposure: the Disposable only,
    /// since the Instant keeps the phone's automatic exposure.
    public let showsLowLightCue: Bool

    public var offersManualFocus: Bool { focus == .manual }
    public var offersExposureBias: Bool { exposure == .manualBias }

    public init(
        focus: FocusBehavior = .deviceDefault, exposure: ExposureBehavior = .automatic,
        viewfinder: ViewfinderShape = .fourByThree, offersZoomSteps: Bool = false,
        offersFlash: Bool = false, showsLowLightCue: Bool = false
    ) {
        self.focus = focus
        self.exposure = exposure
        self.viewfinder = viewfinder
        self.offersZoomSteps = offersZoomSteps
        self.offersFlash = offersFlash
        self.showsLowLightCue = showsLowLightCue
    }

    public static let deviceDefault = CaptureBehavior()

    public static func `for`(_ camera: CameraID, focusSetting: FilmFocusSetting = .auto) -> CaptureBehavior {
        let focus: FocusBehavior = switch focusSetting {
        case .auto: .deviceDefault
        case .fixed: .fixed
        case .manual: .manual
        }
        return switch camera {
        case .disposable1990s:
            CaptureBehavior(focus: focus, exposure: .fixed, viewfinder: .threeByTwo,
                            offersFlash: true, showsLowLightCue: true)
        case .instant1970s:
            CaptureBehavior(focus: focus, viewfinder: .square, offersFlash: true)
        case .mediumFormat6x6:
            CaptureBehavior(focus: focus, exposure: .manualBias, viewfinder: .square, offersZoomSteps: true)
        case .super8HomeMovie:
            CaptureBehavior(focus: focus, offersZoomSteps: true)
        case .cinema16mm:
            CaptureBehavior(focus: focus, offersZoomSteps: true)
        }
    }

    /// The exposure bias a lens takes when it becomes the session's camera, or nil where it keeps its own. Only the 6×6
    /// biases its exposure: as it zooms to another lens, that lens takes the person's bias from the lens it replaces, within its own
    /// range, as their Focus position goes with them, and it keeps its own where none is carried. Every other Camera's
    /// lens returns to the unbiased automatic default.
    public func lensExposureBias(carrying bias: Float?, within range: ClosedRange<Float>) -> Float? {
        guard exposure == .manualBias else { return 0 }
        return bias.map { min(max($0, range.lowerBound), range.upperBound) }
    }

    /// Only the front viewfinder is mirrored, for every Camera; the rear viewfinder shows the scene the normal way
    /// (the captain, 2026-10-16: the 6×6's waist-level reversal is gone). Saved captures are never mirrored.
    public func isViewfinderMirrored(position: CapturePosition) -> Bool {
        position == .front
    }
}

/// The lens position a fixed-focus Camera holds (0 is closest, 1 furthest). Provisional: the phone's lens
/// position is not calibrated in meters, so this far-leaning value (the 6×6 focus control's resting value)
/// needs the physical-phone check in `Evidence/NativeApp/manual-validation.md`.
public enum FixedFocus {
    public static let lensPosition: Float = 0.8
}

/// The exposure value the Disposable holds in a scene too dim for it, expressed so that every phone lens meets it.
///
/// A phone lens has a fixed aperture, so "fixed exposure" is a fixed light value: the lens holds the lowest
/// ISO its active format offers and the duration that gives `referenceEV100`. A Fun Saver-class camera
/// (1/100 s, f/10, ISO 800) sits near 10.3 and leaves the rest to the color negative's highlight latitude, which a
/// sensor does not have: full sun, near EV 15, held at this value fills the sensor and loses the sky. So a scene at this
/// value or brighter takes the phone's automatic exposure instead (`holds`, ADR 0036), and the held value keeps dim
/// scenes dark. Provisional pending DEC-04 and the physical-phone feel check.
public struct FixedExposure: Equatable, Sendable {
    public static let referenceEV100 = 12.0

    public let duration: Double
    public let iso: Float

    /// Whether a capture holds this exposure, from the scene's light value as the viewfinder's automatic exposure reads
    /// it. Without a usable reading it does not: an automatic exposure can be printed darker later, while a sky the
    /// sensor lost cannot be brought back.
    public static func holds(sceneEV100: Double) -> Bool {
        sceneEV100.isFinite && sceneEV100 < referenceEV100
    }

    /// The value the lens actually gets once the duration is limited to what its format allows.
    public func equivalentEV100(aperture: Double) -> Double {
        SceneLight.ev100(aperture: aperture, duration: duration, iso: iso)
    }

    public static func settings(
        aperture: Double, isoRange: ClosedRange<Float>, durationRange: ClosedRange<Double>
    ) -> FixedExposure {
        let iso = isoRange.lowerBound
        let ideal = aperture * aperture * 100 / (Double(iso) * pow(2, referenceEV100))
        return FixedExposure(
            duration: min(max(ideal, durationRange.lowerBound), durationRange.upperBound), iso: iso
        )
    }
}

public enum SceneLight {
    /// The light value (EV at ISO 100) a phone's automatic exposure settled on, which is the scene's
    /// brightness: the lower it is, the dimmer the scene.
    public static func ev100(aperture: Double, duration: Double, iso: Float) -> Double {
        guard aperture > 0, duration > 0, iso > 0 else { return .nan }
        return log2(aperture * aperture / duration) - log2(Double(iso) / 100)
    }

    /// One look at the phone's automatic exposure: the light value it implies and whether it is still moving to another.
    public struct Reading: Equatable, Sendable {
        public let ev100: Double
        public let isMoving: Bool

        public init(ev100: Double, isMoving: Bool) {
            self.ev100 = ev100
            self.isMoving = isMoving
        }
    }

    /// The longest a capture waits for the automatic exposure to settle, and how often it looks. A person feels a
    /// longer wait as a shutter that did not fire.
    public static let longestWait = Duration.milliseconds(500)
    public static let lookInterval = Duration.milliseconds(20)

    /// The light value the automatic exposure settles on: the first reading that is not moving or, once `longestWait`
    /// has passed, the reading as it then stands.
    public static func settledEV100(
        isolation: isolated (any Actor)? = #isolation,
        pausing pause: (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        reading read: () -> Reading
    ) async -> Double {
        var waited = Duration.zero
        var reading = read()
        while reading.isMoving, waited < longestWait {
            await pause(lookInterval)
            waited += lookInterval
            reading = read()
        }
        return reading.ev100
    }
}

/// The viewfinder's low-light cue for the fixed exposure. The scene's brightness comes from the phone's
/// automatic exposure on the viewfinder, so the viewfinder itself is never darkened or brightened to
/// preview how the exposure will develop.
///
/// The cue shows once the scene is two stops or more below the fixed exposure, where an exposure develops
/// visibly dark (an overcast day sits at one stop or less, a room lit by a window at four or more), and
/// hides only when the scene is back within one and a half stops so it does not flicker at the threshold.
public struct LowLightCue: Equatable, Sendable {
    public static let showsAtStopsBelow = 2.0
    public static let hidesWithinStopsBelow = 1.5

    public private(set) var isShowing = false

    public init() {}

    /// Returns whether the cue shows for this reading. A reading that is not a number keeps the last state.
    @discardableResult
    public mutating func update(sceneEV100: Double, fixedEV100: Double = FixedExposure.referenceEV100) -> Bool {
        guard sceneEV100.isFinite else { return isShowing }
        let stopsBelow = fixedEV100 - sceneEV100
        if isShowing {
            if stopsBelow <= Self.hidesWithinStopsBelow { isShowing = false }
        } else if stopsBelow >= Self.showsAtStopsBelow {
            isShowing = true
        }
        return isShowing
    }
}
