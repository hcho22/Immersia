import Foundation

/// A rear lens of the iPhone, from the widest to the longest.
public enum RearLens: Int, Codable, Equatable, Comparable, Sendable {
    case ultraWide, wide, telephoto

    public static func < (lhs: RearLens, rhs: RearLens) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One zoom step offered on a rear camera that supports lens zoom. A step is a whole lens, or a native crop of a lens that
/// the camera API reports as a step (the sensor crops some iPhones offer, such as 2x of the wide lens), and it is labeled
/// the way the iPhone's own Camera app labels it. The app never offers a step the iPhone does not report; the Zoom Dial and
/// a pinch reach every zoom between and past them (`CaptureZoom`).
public struct ZoomStep: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let lens: RearLens
    /// The zoom factor of `lens` itself: 1 where the step is the whole lens, above 1 where it is a native sensor crop.
    public let lensZoomFactor: Double
    /// The factor as the iPhone's Camera app labels it, where its wide lens is 1: 0.5, 1, 2, 2.5, 3, 5, 8.
    public let displayFactor: Double

    public var id: Double { displayFactor }

    /// Whether the step crops the sensor of its lens instead of using the whole lens.
    public var isSensorCrop: Bool { lensZoomFactor > 1 }

    /// "0.5x", "1x", "2.5x": a whole number without its decimal.
    public var label: String { ZoomText.shown(displayFactor) }

    /// What VoiceOver says: "0.5 times", since "x" is read as a letter.
    public var spokenLabel: String { ZoomText.spoken(displayFactor) }

    public init(lens: RearLens, lensZoomFactor: Double = 1, displayFactor: Double) {
        self.lens = lens
        self.lensZoomFactor = lensZoomFactor
        self.displayFactor = displayFactor
    }
}

/// How a zoom reads, the way the iPhone's Camera app writes it: tenths below 10x, whole numbers from there.
public enum ZoomText {
    /// "0.5x", "1.7x", "15x".
    public static func shown(_ factor: Double) -> String { "\(number(factor))x" }

    /// What VoiceOver says: "1.7 times", since "x" is read as a letter.
    public static func spoken(_ factor: Double) -> String { "\(number(factor)) times" }

    /// Rounded down, so a zoom just short of a lens never reads as that lens's own step.
    public static func number(_ factor: Double) -> String {
        // A factor worked out from a lens's own, such as 2.9999999, is that lens's step.
        let factor = factor + 0.001
        if factor >= 10 { return String(Int(factor)) }
        let tenths = (factor * 10).rounded(.down) / 10
        return tenths.rounded() == tenths ? String(Int(tenths)) : String(format: "%.1f", tenths)
    }
}

/// The rear lenses an iPhone reports and their native crops: the facts the zoom steps derive from.
/// The camera API fills this in at run time (`AVFoundationCaptureDeviceDiscoverer`); a test injects it.
public struct RearLensCapabilities: Codable, Equatable, Sendable {
    public struct Lens: Codable, Equatable, Sendable {
        public let lens: RearLens
        /// The factor the iPhone's Camera app labels this lens with, where its wide lens is 1: 0.5 for an ultra wide
        /// lens, 3 or 5 for a telephoto lens.
        public let displayFactor: Double
        /// The zoom factors of this lens, above 1, at which the camera API reports native resolution: the sensor crops
        /// some iPhones offer (2x of the wide lens). Empty where the API reports none.
        public let nativeCropFactors: [Double]
        /// The largest zoom factor this lens takes, or nil where it was not read.
        public let maximumZoomFactor: Double?

        public init(_ lens: RearLens, displayFactor: Double, nativeCropFactors: [Double] = [], maximumZoomFactor: Double? = nil) {
            self.lens = lens
            self.displayFactor = displayFactor
            self.nativeCropFactors = nativeCropFactors
            self.maximumZoomFactor = maximumZoomFactor
        }
    }

    /// The camera that runs every rear lens as one (triple, dual wide or dual) and changes between them as it zooms.
    public struct CombinedCamera: Codable, Equatable, Sendable {
        /// What its own zoom factor of 1 shows as in the Camera app: 0.5 where its widest lens is an ultra wide one.
        public let displayMultiplier: Double
        public let maximumZoomFactor: Double
        /// The native crops of its lenses, in its own zoom factors. A lens it runs reports its crops only here.
        public let nativeCropFactors: [Double]

        /// The largest factor it shows.
        var reach: Double { displayMultiplier * maximumZoomFactor }

        public init(displayMultiplier: Double, maximumZoomFactor: Double, nativeCropFactors: [Double] = []) {
            self.displayMultiplier = displayMultiplier
            self.maximumZoomFactor = maximumZoomFactor
            self.nativeCropFactors = nativeCropFactors
        }
    }

    /// The phone's rear lenses, widest first.
    public let lenses: [Lens]
    /// Nil on an iPhone with one rear lens, and on a movie Camera where it cannot record the movie size.
    public let combinedCamera: CombinedCamera?

    public init(lenses: [Lens], combinedCamera: CombinedCamera? = nil) {
        self.lenses = lenses
        self.combinedCamera = combinedCamera
    }

    /// The largest factor `lens` shows.
    func reach(of lens: RearLens) -> Double {
        lenses.first { $0.lens == lens }.map { $0.displayFactor * ($0.maximumZoomFactor ?? .infinity) } ?? .infinity
    }

    /// The largest factor the longest lens shows.
    var lensReach: Double { lenses.max { $0.displayFactor < $1.displayFactor }.map { reach(of: $0.lens) } ?? .infinity }

    /// One wide lens, as every iPhone has at least.
    public static let wideOnly = RearLensCapabilities(lenses: [Lens(.wide, displayFactor: 1)])

    /// Two steps within a tenth of each other are one step.
    private static let sameStep = 0.05

    /// The zoom steps this iPhone offers, narrowest field of view last: each lens, and each native crop of a lens, labeled
    /// by the factor it shows, that is not already a lens's step (a 2x telephoto lens and a 2x crop of the wide lens are
    /// one step, the lens). An iPhone with one rear lens and no reported crop has its 1x alone, which the zoom goes past.
    public var zoomSteps: [ZoomStep] {
        var steps = lenses.map { ZoomStep(lens: $0.lens, displayFactor: $0.displayFactor) }
        func offer(_ lens: Lens, croppedBy factor: Double) {
            let display = (lens.displayFactor * factor * 10).rounded() / 10
            guard factor > 1, !steps.contains(where: { abs($0.displayFactor - display) < Self.sameStep }) else { return }
            steps.append(ZoomStep(lens: lens.lens, lensZoomFactor: factor, displayFactor: display))
        }
        for lens in lenses {
            for factor in lens.nativeCropFactors { offer(lens, croppedBy: factor) }
        }
        if let combinedCamera {
            for factor in combinedCamera.nativeCropFactors {
                let display = factor * combinedCamera.displayMultiplier
                guard let lens = lenses.filter({ $0.displayFactor <= display }).max(by: { $0.displayFactor < $1.displayFactor })
                else { continue }
                offer(lens, croppedBy: display / lens.displayFactor)
            }
        }
        steps.sort { $0.displayFactor < $1.displayFactor }
        return steps
    }

    /// The step a session starts on: the wide lens as a whole, which is 1x on every iPhone.
    public var restingStep: ZoomStep? {
        zoomSteps.first { $0.lens == .wide && !$0.isSensorCrop }
    }
}
