@testable import Immersia
import FilmDomain
import XCTest

/// The five drawn Cameras: "i want to replace the generic buttons of each camera for immersia with animated camera images
/// from the link" (the captain, 2026-12-24), at rest as his design sheet draws them, moving once when tapped.
final class CameraDrawingTests: XCTestCase {
    private struct Fixture: Decodable {
        struct Drawing: Decodable {
            let camera: CameraID
            let seed: Int
            let steps: [String]
        }

        let palette: [String: String]
        let drawings: [Drawing]
    }

    /// What his own code draws, written by `Probes/CameraDrawings/make_fixtures.js`.
    private func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "CameraDrawings", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    func testThePaletteIsHis() throws {
        let palette = try fixture().palette
        XCTAssertEqual(palette.count, CameraDrawing.Ink.allCases.count)
        for ink in CameraDrawing.Ink.allCases {
            XCTAssertEqual(String(format: "#%06x", ink.hex), palette[ink.rawValue]?.lowercased(), ink.rawValue)
        }
    }

    /// Every outline, in his order, his colors and his points. He rounds each to a tenth of a unit, about a thirtieth of a
    /// point on the dial, and a number on the edge may round the other way.
    func testEveryCameraAtRestHasHisShapes() throws {
        let drawings = try fixture().drawings
        XCTAssertEqual(Set(drawings.map(\.camera)), Set(CameraCatalog.all.map(\.id)))
        for drawing in drawings {
            let name = "\(drawing.camera.rawValue), redrawing \(drawing.seed)"
            let steps = CameraDrawing(drawing.camera, redrawing: drawing.seed).steps
            XCTAssertEqual(steps.count, drawing.steps.count, name)
            for (index, (step, his)) in zip(steps, drawing.steps).enumerated() {
                let words = his.split(separator: " ", maxSplits: 1).map(String.init)
                let expected = words.count > 1 ? Self.outline(words[1]) : CameraDrawing.Outline()
                switch step {
                case let .fill(outline, ink):
                    XCTAssertEqual(ink.rawValue, words[0], "\(name), step \(index)")
                    assertSame(outline, expected, "\(name), step \(index)")
                case let .clip(outline):
                    XCTAssertEqual(words[0], "clip", "\(name), step \(index)")
                    assertSame(outline, expected, "\(name), step \(index)")
                case .unclip: XCTAssertEqual(words[0], "pop", "\(name), step \(index)")
                }
            }
        }
    }

    /// "When tapped. The camera does its own action once, for about a second." Nothing moves before a tap, an action shows
    /// its drawings in order and stops at rest by itself, and a tap during it starts it again.
    @MainActor func testAnActionPlaysOnceForAboutASecondAndStopsAtRest() async throws {
        let action = CameraAction(), clock = ContinuousClock()
        XCTAssertNil(action.drawing, "Nothing moves when the screen opens")
        action.play()
        XCTAssertEqual(action.drawing, 0)
        while let drawing = action.drawing, drawing < 5 { try await clock.sleep(for: .milliseconds(5)) }
        XCTAssertNotNil(action.drawing)
        action.play()
        XCTAssertEqual(action.drawing, 0, "Tapped again")
        let start = clock.now
        var shown: [Int] = []
        while let drawing = action.drawing, start.duration(to: clock.now) < .seconds(10) {
            if shown.last != drawing { shown.append(drawing) }
            try await clock.sleep(for: .milliseconds(5))
        }
        let length = start.duration(to: clock.now)
        XCTAssertNil(action.drawing, "It ends on the drawing at rest")
        XCTAssertEqual(shown, shown.sorted(), "Once, in order")
        XCTAssertGreaterThan(shown.count, 5, "\(shown)")
        // 15 drawings at 12 a second.
        XCTAssertGreaterThanOrEqual(length, .milliseconds(1_250))
        XCTAssertLessThan(length, .seconds(2), "A second from a machine that stops for a moment is allowed for")
        try await clock.sleep(for: .milliseconds(300))
        XCTAssertNil(action.drawing, "The first tap's action does not go on under the second's")
    }

    /// Each Camera moves in its own way, and its moving parts are back where they rest by the action's last drawing, so
    /// the drawing at rest that follows is no jump.
    func testEachCamerasActionMovesItAndEndsWhereItRests() {
        for camera in CameraCatalog.all.map(\.id) {
            func points(_ pose: CameraPose) -> [CGPoint] {
                let drawing = CameraDrawing(camera, pose: pose)
                return (drawing.steps + drawing.flash).flatMap { step -> [CGPoint] in
                    guard case let .fill(outline, _) = step else { return [] }
                    return outline.runs.flatMap { $0 } + outline.dots.map(\.center)
                }
            }
            let rest = points(CameraPose())
            let moving = (0..<CameraPose.actionLength).filter { points(.acting(camera, drawing: $0)) != rest }
            XCTAssertGreaterThanOrEqual(moving.count, 5, "\(camera.rawValue) moves in \(moving)")
            // Point by point to the nearest, since the Super 8's wheel and the 16mm's key end a part of a turn on, where
            // they look as they did.
            let last = points(.acting(camera, drawing: CameraPose.actionLength - 1))
            let jump = last.map { point in rest.map { hypot($0.x - point.x, $0.y - point.y) }.min() ?? .infinity }.max() ?? .infinity
            XCTAssertLessThan(jump, 3, "\(camera.rawValue) ends \(jump) units from rest")
            XCTAssertEqual(CameraPose.tilt(drawing: CameraPose.actionLength - 1), 0, "\(camera.rawValue)")
        }
    }

    private func assertSame(_ outline: CameraDrawing.Outline, _ his: CameraDrawing.Outline, _ name: String) {
        XCTAssertEqual(outline.runs.map(\.count), his.runs.map(\.count), name)
        XCTAssertEqual(outline.dots.count, his.dots.count, name)
        let ours = outline.runs.flatMap { $0 } + outline.dots.map(\.center)
        let theirs = his.runs.flatMap { $0 } + his.dots.map(\.center)
        let furthest = zip(ours, theirs).map { max(abs($0.x - $1.x), abs($0.y - $1.y)) }.max() ?? 0
        XCTAssertLessThan(furthest, 0.11, name)
        for (dot, his) in zip(outline.dots, his.dots) { XCTAssertEqual(dot.radius, his.radius, accuracy: 0.11, name) }
    }

    /// His path text: "M x y L x y ... Z" for a run, and "M x y a r r 0 1 0 2r 0 ..." for a dot, which starts at its left.
    private static func outline(_ path: String) -> CameraDrawing.Outline {
        var outline = CameraDrawing.Outline()
        for part in path.split(separator: "M") {
            let arc = part.firstIndex(of: "a")
            let numbers = part[..<(arc ?? part.endIndex)].split { "LZ ,".contains($0) }.compactMap { Double($0) }
            if let arc, let radius = part[part.index(after: arc)...].split(whereSeparator: { " ,".contains($0) }).first.flatMap({ Double($0) }) {
                outline.dots.append(.init(center: CGPoint(x: numbers[0] + radius, y: numbers[1]), radius: radius))
            } else {
                outline.runs.append(stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) })
            }
        }
        return outline
    }
}
