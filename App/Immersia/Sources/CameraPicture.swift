import FilmDomain
import SwiftUI

/// A Camera's action on Choose a Camera (the captain, 2026-12-24): a tap plays it once and it ends on the drawing at
/// rest. It counts drawings on a clock of its own rather than as a SwiftUI animation, so the screen is never mid-animation
/// and Choose works at once.
@MainActor
@Observable
final class CameraAction {
    /// The drawing of the action now showing, or nil at rest.
    private(set) var drawing: Int?
    @ObservationIgnored private var run: Task<Void, Never>?

    /// Plays the action from its start, also while one is playing.
    func play() {
        run?.cancel()
        drawing = 0
        let clock = ContinuousClock(), start = clock.now
        run = Task { [weak self] in
            var next = 1
            while true {
                try? await clock.sleep(until: start + .seconds(Double(next) / CameraPose.drawingsPerSecond))
                guard !Task.isCancelled else { return }
                // A drawing whose time has passed is skipped, so a busy phone still ends the action on time.
                next = max(next, Int(start.duration(to: clock.now) / .seconds(1) * CameraPose.drawingsPerSecond))
                guard next < CameraPose.actionLength else {
                    self?.drawing = nil
                    return
                }
                self?.drawing = next
                next += 1
            }
        }
    }
}

/// A Camera's drawing, as large as fits `size`, with the thin light edge that keeps its dark parts apart from the black
/// ground. Its action reaches past `size`, over what is beside it, and takes no room or touches.
struct CameraPicture: View {
    let camera: CameraID
    let size: CGSize
    var edge: CGFloat
    var scale: CGFloat = 1
    /// Where the drawing stands in the room it leaves: `.bottom`, `.center` or `.leading`.
    var alignment: Alignment = .bottom
    /// The action this picture plays, where it is the one that acts.
    var action: CameraAction?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The room round the picture for the Disposable's flash.
    private static let reach: CGFloat = 40

    var body: some View {
        let drawing = reduceMotion ? nil : action?.drawing
        Canvas { context, _ in draw(drawing, in: &context) }
            .frame(width: size.width + Self.reach * 2, height: size.height + Self.reach * 2)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func draw(_ drawing: Int?, in context: inout GraphicsContext) {
        let shown = drawing.map {
            CameraDrawing(camera, pose: .acting(camera, drawing: $0), redrawing: CameraPose.redrawing(drawing: $0))
        } ?? CameraDrawing(camera)
        let box = CameraDrawing.box(camera)
        let unit = min(size.width / box.width, size.height / box.height) * scale
        let below = alignment.vertical == .center ? (size.height - box.height * unit) / 2 : 0
        let middle = alignment.horizontal == .leading ? box.width * unit / 2 : size.width / 2
        context.translateBy(x: Self.reach + middle, y: Self.reach + size.height - below)
        context.rotate(by: .degrees(drawing.map(CameraPose.tilt) ?? 0))
        context.scaleBy(x: unit, y: unit)
        context.translateBy(x: -box.midX, y: -box.maxY)
        outline(shown.steps, width: edge / unit, in: context)
        fill(shown.steps, in: context)
        fill(shown.flash, in: context)
    }

    /// The light edge: every outer shape widened by `width` and filled in one color, under the drawing itself. What a
    /// clip holds is inside a shape already.
    private func outline(_ steps: [CameraDrawing.Step], width: CGFloat, in context: GraphicsContext) {
        let light = GraphicsContext.Shading.color(Color(hex: CameraDrawing.Ink.paper.hex))
        var clips = 0
        for step in steps {
            switch step {
            case .clip: clips += 1
            case .unclip: clips -= 1
            case let .fill(outline, _):
                guard clips == 0 else { continue }
                let path = Path(outline.path)
                context.stroke(path, with: light, style: StrokeStyle(lineWidth: width * 2, lineCap: .round, lineJoin: .round))
                context.fill(path, with: light)
            }
        }
    }

    private func fill(_ steps: [CameraDrawing.Step], in context: GraphicsContext) {
        var layers = [context]
        for step in steps {
            switch step {
            case let .fill(outline, ink):
                layers[layers.count - 1].fill(Path(outline.path), with: .color(Color(hex: ink.hex)))
            case let .clip(outline):
                var inside = layers[layers.count - 1]
                inside.clip(to: Path(outline.path))
                layers.append(inside)
            case .unclip: layers.removeLast()
            }
        }
    }
}
