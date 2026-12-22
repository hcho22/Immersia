import NativeAdapters
import SwiftUI
import UIKit

/// How a slide, a pinch and VoiceOver turn into a Capture Zoom, and where the Zoom Dial's ruler has its marks.
enum ZoomScale {
    /// The ruler is even for each doubling, as the iPhone's Camera app has it: from 1x to 2x is as far as from 4x to 8x.
    static let pointsPerDoubling = 60.0
    static let ticksPerDoubling = 10
    /// How near a lens or an end a slide stops on it, which a finger could not otherwise do.
    private static let holds = 3.0

    static func points(from start: Double, to zoom: Double) -> Double { log2(zoom / start) * pointsPerDoubling }

    /// The Zoom Steps and the ends of the range, which the ruler numbers and a slide holds and ticks at.
    static func marks(_ steps: [ZoomStep], in range: CaptureZoomRange) -> [Double] {
        let lenses = steps.map(\.displayFactor).filter { $0 >= range.lowerBound && $0 <= range.upperBound }
        return lenses + [range.lowerBound, range.upperBound].filter { end in !lenses.contains { abs($0 - end) < 0.05 } }
    }

    /// The zoom once the ruler has followed a finger `points` to the right from `start`: to the left zooms in.
    static func slid(from start: Double, by points: Double, in range: CaptureZoomRange, marks: [Double]) -> Double {
        let zoom = range.clamped(start * pow(2, -points / pointsPerDoubling))
        return marks.first { abs(Self.points(from: $0, to: zoom)) <= holds } ?? zoom
    }

    static func pinched(from start: Double, by magnification: Double, in range: CaptureZoomRange) -> Double {
        range.clamped(start * max(magnification, 0.01))
    }

    /// Whether going from `old` to `new` reaches or passes a mark, where the iPhone ticks.
    static func reaches(aMarkOf marks: [Double], from old: Double, to new: Double) -> Bool {
        marks.contains { (old < $0 && new >= $0) || (old > $0 && new <= $0) }
    }

    /// VoiceOver's next zoom up or down: tenths to 3x, halves to 10x and whole numbers from there.
    static func stepped(from zoom: Double, up: Bool, in range: CaptureZoomRange) -> Double {
        let coarser: (Double) -> Bool = up ? { zoom + 0.001 >= $0 } : { zoom - 0.001 > $0 }
        let perStep = coarser(10) ? 1.0 : coarser(3) ? 0.5 : 0.1
        let place = zoom / perStep
        let next = up ? (place + 0.01).rounded(.down) + 1 : (place - 0.01).rounded(.up) - 1
        return range.clamped((next * perStep * 10).rounded() / 10)
    }
}

/// Whether the Zoom Dial shows, and the slide or pinch that holds it. It stays a second after the finger lifts, as the
/// iPhone's Camera app keeps its dial, so another slide can go on from there.
@MainActor @Observable
final class ZoomDialHold {
    #if DEBUG
    /// The screen tests' harness lengthens it: XCTest first looks for an element about a second after it is asked to wait.
    static var staysAfterLift = Duration.seconds(1)
    #else
    static let staysAfterLift = Duration.seconds(1)
    #endif
    private(set) var isOpen = false
    @ObservationIgnored private var start: Double?
    @ObservationIgnored private var closing: Task<Void, Never>?

    var isHeld: Bool { start != nil }

    func take(at zoom: Double) {
        closing?.cancel()
        start = zoom
        isOpen = true
    }

    func slid(by points: Double, in range: CaptureZoomRange, marks: [Double]) -> Double? {
        start.map { ZoomScale.slid(from: $0, by: points, in: range, marks: marks) }
    }

    func pinched(by magnification: Double, in range: CaptureZoomRange) -> Double? {
        start.map { ZoomScale.pinched(from: $0, by: magnification, in: range) }
    }

    func letGo() {
        guard isHeld else { return }
        start = nil
        closing = Task { [weak self] in
            try? await Task.sleep(for: Self.staysAfterLift)
            guard !Task.isCancelled else { return }
            self?.isOpen = false
        }
    }

    func close() {
        closing?.cancel()
        start = nil
        isOpen = false
    }
}

/// The Zoom Dial: the zoom over a ruler that slides under a fixed white mark, as the Darkroom's `StraightenDial` does. It
/// fills the control strip and takes no size of its own, so the strip and the Viewfinder area stay as they are. With the
/// iPhone on its side the ruler stays in place and its numbers turn, the zoom in a gap at the ruler's middle.
struct ZoomDial: View {
    @Environment(\.heldTurn) private var turn
    let zoom: Double
    let range: CaptureZoomRange
    let steps: [ZoomStep]

    private var marks: [Double] { ZoomScale.marks(steps, in: range) }

    var body: some View {
        ZStack {
            Canvas { context, size in draw(in: context, size: size) }
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                           .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }
            Text(ZoomText.shown(zoom))
                .font(.orbit(size: 13, weight: .bold, relativeTo: .caption)).monospacedDigit()
                .foregroundStyle(.white).lineLimit(1).fixedSize()
                .rotationEffect(turn.angle)
                .offset(y: turn.isSideways ? 0 : -10)
        }
        // The largest ordinary text size, as Straighten's angle: the strip is no taller at the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Orbit.surface, in: RoundedRectangle(cornerRadius: 32))
        .contentShape(RoundedRectangle(cornerRadius: 32))
        .sensoryFeedback(.selection, trigger: zoom) { old, new in ZoomScale.reaches(aMarkOf: marks, from: old, to: new) }
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        // Upright the ruler is under the zoom; sideways it is level with it, clear of the turned number.
        let line = turn.isSideways ? middle.y : middle.y + 13
        let gap = turn.isSideways ? 16.0 : 0
        func x(of zoom: Double) -> CGFloat { middle.x + ZoomScale.points(from: self.zoom, to: zoom) }

        let numbers = marks.map { mark in
            let text = context.resolve(Text(ZoomText.number(mark)).font(.orbit(size: 11, weight: .semibold, relativeTo: .caption2))
                .foregroundStyle(Orbit.body))
            let size = text.measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
            return (x: x(of: mark), text: text, clear: (turn.isSideways ? size.height : size.width) / 2 + 4)
        }
        for number in numbers where abs(number.x - middle.x) >= gap {
            var turned = context
            turned.translateBy(x: number.x, y: line)
            turned.rotate(by: turn.angle)
            turned.draw(number.text, at: .zero)
        }
        let ticks = ZoomScale.ticksPerDoubling
        let first = Int((log2(range.lowerBound) * Double(ticks)).rounded(.up))
        let last = Int((log2(range.upperBound) * Double(ticks)).rounded(.down))
        for tick in first...max(first, last) {
            let x = x(of: pow(2, Double(tick) / Double(ticks)))
            guard x > -1, x < size.width + 1, abs(x - middle.x) >= gap,
                  !numbers.contains(where: { abs($0.x - x) < $0.clear }) else { continue }
            context.fill(Path(CGRect(x: x - 0.5, y: line - 4, width: 1, height: 8)), with: .color(Orbit.disabledMark))
        }
        // Sideways the zoom itself stands on the ruler and marks it: a mark at the end of the turned number reads as a minus.
        guard !turn.isSideways else { return }
        // The fixed mark ends above the ruler's line, so a number under it stays whole.
        context.fill(Path(roundedRect: CGRect(x: middle.x - 1, y: middle.y + 1, width: 2, height: 4), cornerRadius: 1),
                     with: .color(.white))
    }
}

/// Opens the Zoom Dial and follows the finger that did: from the Zoom Steps once it slides sideways or holds still, and
/// from the open dial at once. A gesture of UIKit's, so one recognizer decides between the slide, a tap on a step, the
/// screen's own scrolling and the Large Content Viewer, and says when a call or an alert takes the touch away.
struct ZoomSlideGesture: UIGestureRecognizerRepresentable {
    /// Whether a finger that rests on the control opens the dial. Not at the accessibility text sizes, where that shows the
    /// Large Content Viewer.
    var opensOnHold = false
    /// Whether the dial is open under the finger, so a touch takes it without sliding first.
    var takesAtOnce = false
    let began: @MainActor () -> Void
    let slid: @MainActor (Double) -> Void
    let ended: @MainActor () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> ZoomSlideRecognizer {
        let recognizer = ZoomSlideRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    /// The steps under the slide are buttons, whose own touch would otherwise keep the slide from ever beginning. Scrolling
    /// is the exception: the finger does one or the other.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { !(other is UIPanGestureRecognizer) }
    }

    func updateUIGestureRecognizer(_ recognizer: ZoomSlideRecognizer, context: Context) {
        recognizer.opensOnHold = opensOnHold
        recognizer.takesAtOnce = takesAtOnce
    }

    func handleUIGestureRecognizerAction(_ recognizer: ZoomSlideRecognizer, context: Context) {
        switch recognizer.state {
        case .began:
            began()
            if recognizer.slide != 0 { slid(recognizer.slide) }
        case .changed: slid(recognizer.slide)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

class ZoomSlideRecognizer: UIGestureRecognizer {
    static let slideBegins: CGFloat = 8
    static let holdBegins = Duration.milliseconds(350)

    var opensOnHold = false
    var takesAtOnce = false
    /// How far the finger has gone to the right past the 8 points that begin a slide, or since a hold or a touch on the open
    /// dial took it. A quick finger's first move can be far longer than the 8 points, and all the rest of it counts.
    private(set) var slide = 0.0
    private var touched = CGPoint.zero
    private var origin: CGFloat = 0
    private var holding: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard numberOfTouches == 1, state == .possible else {
            if state == .possible { state = .failed }
            return
        }
        touched = location(in: nil)
        if takesAtOnce { return begin() }
        guard opensOnHold else { return }
        holding = Task { [weak self] in
            try? await Task.sleep(for: Self.holdBegins)
            guard !Task.isCancelled, let self, state == .possible else { return }
            begin()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        let finger = location(in: nil)
        switch state {
        case .possible:
            let across = abs(finger.x - touched.x), along = abs(finger.y - touched.y)
            if across >= Self.slideBegins, across > along {
                begin(from: touched.x + (finger.x > touched.x ? Self.slideBegins : -Self.slideBegins))
            } else if along >= Self.slideBegins { state = .failed }
        case .began, .changed:
            slide = finger.x - origin
            state = .changed
        default: break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        state = state == .possible ? .failed : .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        super.reset()
        holding?.cancel()
        holding = nil
        slide = 0
    }

    private func begin(from start: CGFloat? = nil) {
        holding?.cancel()
        let finger = location(in: nil).x
        origin = start ?? finger
        slide = finger - origin
        state = .began
    }
}
