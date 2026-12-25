import CoreGraphics
import FilmDomain
import Foundation

/// The captain's drawings of the five Cameras (his design sheet, 2026-12-24), as steps a canvas can draw. His code is
/// kept unchanged in `Probes/CameraDrawings/cameras.js`, the source of truth: the shapes and the brush below are its
/// functions in Swift, and `CameraDrawingTests` holds every point to it. A shape changes only from a new file of his.
struct CameraDrawing {
    /// His palette, by the names it has there.
    enum Ink: String, CaseIterable {
        case ink, saddle, umber, clay, sand, paper, gold, coral

        var hex: UInt32 {
            switch self {
            case .ink: 0x1C130B
            case .saddle: 0x5D3A19
            case .umber: 0x745E4A
            case .clay: 0xB97D50
            case .sand: 0xE6CFAE
            case .paper: 0xF4EFE8
            case .gold: 0xE2AB58
            case .coral: 0xD9653B
            }
        }
    }

    /// Closed runs of points, or the round ends of brush strokes, filled together by the nonzero rule: a brush line round
    /// a smooth shape is an outer run and an inner one the other way round, which leaves the shape open between them.
    struct Outline: Equatable {
        struct Dot: Equatable {
            var center: CGPoint
            var radius: CGFloat
        }

        var runs: [[CGPoint]] = []
        var dots: [Dot] = []

        var path: CGPath {
            let path = CGMutablePath()
            for run in runs {
                path.addLines(between: run)
                path.closeSubpath()
            }
            for dot in dots {
                path.addEllipse(in: CGRect(x: dot.center.x - dot.radius, y: dot.center.y - dot.radius,
                                           width: dot.radius * 2, height: dot.radius * 2))
            }
            return path
        }
    }

    enum Step {
        case fill(Outline, Ink)
        /// What follows, up to its `unclip`, shows only inside the outline.
        case clip(Outline)
        case unclip
    }

    /// The Camera, back to front.
    let steps: [Step]
    /// The Disposable's flash, over the Camera and outside its light edge.
    let flash: [Step]

    /// `redrawing` picks one of the hand's redrawings of the same lines; 1 is the drawing at rest.
    init(_ camera: CameraID, pose: CameraPose = CameraPose(), redrawing: Int = 1) {
        var brush = Brush(redrawing: redrawing)
        switch camera {
        case .disposable1990s: brush.disposable(pose)
        case .instant1970s: brush.instant(pose)
        case .mediumFormat6x6: brush.mediumFormat(pose)
        case .super8HomeMovie: brush.super8(pose)
        case .cinema16mm: brush.cinema(pose)
        }
        steps = brush.steps
        brush.steps = []
        if pose.flash > 0 { brush.flash(pose.flash) }
        flash = brush.steps
    }

    /// The box each Camera fills in the drawing's own units, its lines included and its flash left out.
    static func box(_ camera: CameraID) -> CGRect {
        switch camera {
        case .disposable1990s: CGRect(x: -130, y: -94, width: 260, height: 172)
        case .instant1970s: CGRect(x: -134, y: -112, width: 268, height: 300)
        case .mediumFormat6x6: CGRect(x: -124, y: -176, width: 276, height: 280)
        case .super8HomeMovie: CGRect(x: -140, y: -98, width: 274, height: 266)
        case .cinema16mm: CGRect(x: -160, y: -140, width: 300, height: 252)
        }
    }
}

/// What a Camera's moving parts are doing. The defaults are the drawing at rest.
struct CameraPose: Equatable {
    /// How far a shutter button is pressed.
    var press = 0.0
    /// The Disposable's flash, from 0 for none to 1 for full, and how far its film wheel is wound.
    var flash = 0.0
    var wind = 0.0
    /// How far out of the Instant its print is.
    var print = 0.45
    /// How far the 6×6's lens is closed, from 0 to 1.
    var shut = 0.0
    /// The turn of the 6×6's crank, the Super 8's film wheel or the 16mm's crank, in radians, and of the 16mm's key.
    var turn = 0.0
    var key = 0.0
    /// Whether the Super 8 is filming: its trigger pulled and its light on.
    var filming = false

    /// A Camera's action (the captain, 2026-12-24): 15 drawings at 12 a second, as his film is drawn, and then the
    /// drawing at rest. The Disposable's flash fires and its film winds on, the Instant's print slides out, the 6×6's
    /// lens closes and opens and its crank turns, the Super 8's film wheel spins, and the 16mm's crank turns.
    static let actionLength = 15
    static let drawingsPerSecond = 12.0

    static func acting(_ camera: CameraID, drawing: Int) -> CameraPose {
        var pose = CameraPose()
        guard (0..<actionLength).contains(drawing) else { return pose }
        let step = Double(drawing), turned = min(1, max(0, (step - 1) / 12))
        func easedOut(_ part: Double) -> Double { 1 - pow(1 - min(1, max(0, part)), 2.4) }
        switch camera {
        case .disposable1990s:
            pose.press = drawing < 4 ? 6 : 0
            pose.flash = [2: 0.75, 3: 1, 4: 0.9, 5: 0.55][drawing] ?? 0
            pose.wind = (7..<14).contains(drawing) ? Double(drawing % 3) * 3 - 3 : 0
        case .instant1970s:
            pose.press = drawing < 3 ? 8 : 0
            pose.print = 0.02 + 0.43 * easedOut((step - 2) / 11)
        case .mediumFormat6x6:
            pose.shut = [1: 0.5, 2: 1, 3: 1, 4: 0.5][drawing] ?? 0
            pose.turn = 2 * .pi * easedOut((step - 4) / 10)
        case .super8HomeMovie:
            pose.filming = (1..<14).contains(drawing)
            pose.turn = 2 * .pi * 4 / 3 * turned
        case .cinema16mm:
            pose.turn = 2 * .pi * turned
            pose.key = .pi * turned
        }
        return pose
    }

    /// The Camera's hop as its action starts, in degrees about the middle of its base.
    static func tilt(drawing: Int) -> Double {
        let hop = [0, -3, 2.5, -2, 1.5, -1, 0.6]
        return hop.indices.contains(drawing) ? hop[drawing] : 0
    }

    /// The redrawing of the lines an action's drawing uses: a new one four times a second, as in his film.
    static func redrawing(drawing: Int) -> Int { 1 + (drawing / 3) % 4 }
}

/// His ink engine: outlines that waver like a hand's, filled flat and gone round with a brush whose width follows the
/// light. Coordinates round to a tenth of a unit, as his do.
private struct Brush {
    var steps: [CameraDrawing.Step] = []
    private let redrawing: Double
    /// Counts the shapes drawn, so each wavers in its own way; the order of the shapes is part of the drawing.
    private var drawn = 0

    init(redrawing: Int) { self.redrawing = Double(redrawing) }

    /// A point a line passes through, smoothly or, at a corner, sharply.
    struct Point {
        var x: Double
        var y: Double
        var corner = false
    }

    private typealias Vector = SIMD2<Double>

    private static func hash(_ n: Double) -> Double {
        let s = sin(n * 127.1 + 311.7) * 43758.5453
        return s - s.rounded(.down)
    }

    private static func noise(_ t: Double) -> Double {
        let i = t.rounded(.down), f = t - i, u = f * f * (3 - 2 * f)
        return hash(i) * (1 - u) + hash(i + 1) * u
    }

    private static func tenth(_ n: Double) -> Double { (n * 10 + 0.5).rounded(.down) / 10 }
    private static func length(_ v: Vector) -> Double { hypot(v.x, v.y) }
    private static func points(_ run: [Vector]) -> [CGPoint] { run.map { CGPoint(x: tenth($0.x), y: tenth($0.y)) } }

    private mutating func nextSeed() -> Double {
        defer { drawn += 1 }
        return redrawing * 17 + Double(drawn)
    }

    /// The wavering line through `points`, in runs that part at the corners.
    private static func trace(_ points: [Point], closed: Bool, seed: Double) -> [[Vector]] {
        let count = points.count
        func at(_ i: Int) -> Point { closed ? points[(i + count) % count] : points[max(0, min(count - 1, i))] }
        func tangent(_ i: Int) -> Vector {
            guard !at(i).corner else { return .zero }
            return Vector((at(i + 1).x - at(i - 1).x) / 5.4, (at(i + 1).y - at(i - 1).y) / 5.4)
        }
        var runs: [[Vector]] = [], run: [Vector] = []
        for i in 0..<(closed ? count : count - 1) {
            let p = Vector(at(i).x, at(i).y), q = Vector(at(i + 1).x, at(i + 1).y)
            let c1 = p + tangent(i), c2 = q - tangent(i + 1)
            let pieces = max(6, min(34, Int((length(q - p) / 9).rounded(.up))))
            if at(i).corner, run.count > 1 {
                runs.append(run)
                run = []
            }
            for k in (run.isEmpty ? 0 : 1)...pieces {
                let t = Double(k) / Double(pieces), m = 1 - t
                let a = m * m * m, b = 3 * m * m * t, c = 3 * m * t * t, d = t * t * t
                run.append(Vector(a * p.x + b * c1.x + c * c2.x + d * q.x, a * p.y + b * c1.y + c * c2.y + d * q.y))
            }
        }
        if !run.isEmpty { runs.append(run) }
        if closed, !points[0].corner, runs.count > 1 {
            let last = runs.removeLast()
            runs[0] = last + runs[0].dropFirst()
        }
        return runs.map { run in
            run.map { point in
                var moved = point
                moved.x += (noise(moved.y / 38 + seed * 7.3 + moved.x / 90) - 0.5) * 2.2
                // From the x just moved, as his code reads it.
                moved.y += (noise(moved.x / 38 + seed * 3.1 + 50 + moved.y / 90) - 0.5) * 2.2
                return moved
            }
        }
    }

    /// Fills one brush stroke along `run` and returns the round ends it needs: none where it closes on itself or tapers.
    /// `side` says which side of the line the light falls on, or 0 for a line that has no inside.
    private mutating func stroke(_ run: [Vector], width: Double, seed: Double, side: Double, taper: Double, loop: Bool,
                                 _ ink: CameraDrawing.Ink) -> [CameraDrawing.Outline.Dot] {
        let count = run.count
        var total = 0.0
        for i in 1..<count { total += Self.length(run[i] - run[i - 1]) }
        if total == 0 { total = 1 }
        var left: [Vector] = [], right: [Vector] = [], along = 0.0, first = 0.0, last = 0.0
        for i in 0..<count {
            let before = run[i > 0 ? i - 1 : loop ? count - 2 : 0], after = run[i < count - 1 ? i + 1 : loop ? 1 : count - 1]
            if i > 0 { along += Self.length(run[i] - run[i - 1]) }
            var direction = after - before
            let length = Self.length(direction)
            direction /= length == 0 ? 1 : length
            let normal = Vector(direction.y, -direction.x)
            let lit = side == 0 ? 0.3 : max(0, (normal.x * 0.55 + normal.y * 0.83) * side)
            var breadth = width * (0.56 + 0.42 * lit + 0.34 * Self.noise(along / 46 + seed * 11.7))
            if taper > 0 { breadth *= pow(sin(.pi * min(1, max(0, 0.06 + 0.9 * along / total))), taper) }
            if i == 0 { first = breadth }
            last = breadth
            left.append(run[i] + normal * breadth / 2)
            right.append(run[i] - normal * breadth / 2)
        }
        right.reverse()
        let runs = loop ? [Self.points(left), Self.points(right)] : [Self.points(left) + Self.points(right)]
        steps.append(.fill(CameraDrawing.Outline(runs: runs), ink))
        guard !loop, taper == 0 else { return [] }
        return [(run[0], first), (run[count - 1], last)].map { point, breadth in
            let radius = Self.tenth(breadth / 2)
            return .init(center: CGPoint(x: Self.tenth(point.x - radius) + radius, y: Self.tenth(point.y)), radius: radius)
        }
    }

    /// A closed shape: its fill, what is drawn inside it, and a brush line of `line` units round it, or none at 0.
    private mutating func shape(_ points: [Point], _ fill: CameraDrawing.Ink, line: Double = 7,
                                inside: ((inout Brush) -> Void)? = nil) {
        let seed = nextSeed(), runs = Self.trace(points, closed: true, seed: seed), all = runs.flatMap { $0 }
        let outline = CameraDrawing.Outline(runs: [Self.points(all)])
        steps.append(.fill(outline, fill))
        if let inside {
            let kept = drawn
            steps.append(.clip(outline))
            inside(&self)
            steps.append(.unclip)
            drawn = kept + 40
        }
        guard line > 0 else { return }
        var area = 0.0
        for (i, p) in all.enumerated() {
            let q = all[(i + 1) % all.count]
            area += p.x * q.y - q.x * p.y
        }
        let smooth = !points.contains(where: \.corner)
        var ends: [CameraDrawing.Outline.Dot] = []
        for (i, run) in runs.enumerated() {
            ends += stroke(run, width: line, seed: seed + Double(i) * 3, side: area > 0 ? 1 : -1, taper: 0, loop: smooth, .ink)
        }
        if !ends.isEmpty { steps.append(.fill(CameraDrawing.Outline(dots: ends), .ink)) }
    }

    /// An open brush line, tapered at both ends unless it turns a corner or `taper` is 0.
    private mutating func line(_ points: [Point], _ width: Double, _ ink: CameraDrawing.Ink = .ink, taper: Double = 0.5) {
        let seed = nextSeed(), runs = Self.trace(points, closed: false, seed: seed)
        var ends: [CameraDrawing.Outline.Dot] = []
        for (i, run) in runs.enumerated() {
            ends += stroke(run, width: width, seed: seed + Double(i) * 5, side: 0, taper: runs.count == 1 ? taper : 0,
                           loop: false, ink)
        }
        if !ends.isEmpty { steps.append(.fill(CameraDrawing.Outline(dots: ends), ink)) }
    }

    private mutating func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ width: Double,
                               _ ink: CameraDrawing.Ink = .ink, taper: Double = 0.5) {
        line([Point(x: x1, y: y1), Point(x: x2, y: y2)], width, ink, taper: taper)
    }

    private mutating func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ fill: CameraDrawing.Ink,
                               line: Double = 7) {
        shape((0..<12).map { i in
            let angle = Double(i) / 12 * 2 * Double.pi
            return Point(x: x + rx * cos(angle), y: y + ry * sin(angle))
        }, fill, line: line)
    }

    private mutating func polygon(_ corners: [(Double, Double)], _ fill: CameraDrawing.Ink, line: Double = 7,
                                  inside: ((inout Brush) -> Void)? = nil) {
        shape(corners.map { Point(x: $0.0, y: $0.1, corner: true) }, fill, line: line, inside: inside)
    }

    private mutating func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: CameraDrawing.Ink,
                              line: Double = 7, inside: ((inout Brush) -> Void)? = nil) {
        polygon([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], fill, line: line, inside: inside)
    }

    private mutating func roundedBox(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double,
                                     _ fill: CameraDrawing.Ink, line: Double = 7, inside: ((inout Brush) -> Void)? = nil) {
        let c = r * 0.29
        shape([
            Point(x: x + r, y: y, corner: true), Point(x: x + w - r, y: y, corner: true), Point(x: x + w - c, y: y + c),
            Point(x: x + w, y: y + r, corner: true), Point(x: x + w, y: y + h - r, corner: true), Point(x: x + w - c, y: y + h - c),
            Point(x: x + w - r, y: y + h, corner: true), Point(x: x + r, y: y + h, corner: true), Point(x: x + c, y: y + h - c),
            Point(x: x, y: y + h - r, corner: true), Point(x: x, y: y + r, corner: true), Point(x: x + c, y: y + c),
        ], fill, line: line, inside: inside)
    }

    private mutating func lens(_ x: Double, _ y: Double, _ r: Double, _ ring: CameraDrawing.Ink) {
        oval(x, y, r, r, .ink, line: 6)
        oval(x, y, r * 0.78, r * 0.78, ring, line: 4)
        oval(x, y, r * 0.52, r * 0.52, .ink, line: 0)
        shape([Point(x: x - r * 0.34, y: y - r * 0.06), Point(x: x - r * 0.18, y: y - r * 0.36),
               Point(x: x + r * 0.06, y: y - r * 0.34), Point(x: x - r * 0.14, y: y - r * 0.14)], .gold, line: 0)
    }

    // MARK: - The five Cameras

    mutating func disposable(_ pose: CameraPose) {
        roundedBox(-122, -66, 244, 138, 14, .coral, line: 9) {
            $0.box(-130, 26, 260, 60, .saddle, line: 0)
            $0.polygon([(-130, 26), (-130, -4), (130, 12), (130, 30)], .gold, line: 0)
        }
        line(-120, -3, 120, 12, 5, taper: 0.05)
        line(-120, 27, 120, 29, 5, taper: 0.05)
        roundedBox(-104, -52, 66, 42, 6, .paper, line: 7) {
            for x in stride(from: -96.0, to: -38, by: 13) { $0.line(x, -56, x, -8, 3.5, .umber, taper: 0) }
        }
        roundedBox(36, -54, 48, 30, 5, .ink, line: 6)
        polygon([(44, -48), (60, -48), (50, -32), (42, -32)], .sand, line: 0)
        lens(8, 24, 36, .sand)
        oval(98, -78 + pose.press, 15, 9, .gold, line: 6)
        oval(-106, -72, 18, 9, .umber, line: 6)
        for i in [-8.0, 0, 8] { line(-106 + i + pose.wind, -80, -106 + i + pose.wind, -64, 3, taper: 0) }
    }

    mutating func instant(_ pose: CameraPose) {
        polygon([(-108, 98), (108, 98), (126, 126), (-126, 126)], .umber, line: 8)
        polygon([(-76, 104), (76, 104), (84, 104 + 176 * pose.print), (-84, 104 + 176 * pose.print)], .paper, line: 7)
        shape([Point(x: -112, y: 98, corner: true), Point(x: -104, y: -40, corner: true), Point(x: -70, y: -96),
               Point(x: -40, y: -104, corner: true), Point(x: 48, y: -104, corner: true), Point(x: 74, y: -96),
               Point(x: 104, y: -40, corner: true), Point(x: 112, y: 98, corner: true)], .sand, line: 9) {
            $0.shape([Point(x: 60, y: -120, corner: true), Point(x: 130, y: -120, corner: true),
                      Point(x: 130, y: 110, corner: true), Point(x: 76, y: 110, corner: true), Point(x: 84, y: 10)], .umber, line: 0)
        }
        line(-105, -38, 105, -38, 6, taper: 0.05)
        lens(-4, 22, 48, .saddle)
        roundedBox(-72, -88, 74, 36, 6, .gold, line: 6)
        for x in stride(from: -60.0, to: 0, by: 15) { line(x, -86, x, -54, 3.5, taper: 0) }
        roundedBox(26, -86, 38, 32, 6, .ink, line: 6)
        oval(84, -6 + pose.press * 0.6, 13, 13, .coral, line: 6)
        box(-86, 80, 172, 12, .ink, line: 3)
    }

    mutating func mediumFormat(_ pose: CameraPose) {
        polygon([(-64, -78), (-84, -168), (84, -168), (64, -78)], .umber, line: 8) {
            $0.polygon([(-40, -78), (-52, -150), (52, -150), (40, -78)], .ink, line: 0)
        }
        polygon([(-64, -78), (-84, -168), (-52, -150), (-40, -78)], .saddle, line: 6)
        box(-92, -80, 184, 176, .umber, line: 9) {
            $0.box(-100, -56, 200, 128, .ink, line: 0)
            $0.polygon([(60, -90), (100, -90), (100, 110), (70, 110)], .saddle, line: 0)
        }
        line(-90, -56, 90, -56, 5, .sand, taper: 0.05)
        line(-90, 74, 90, 74, 5, .sand, taper: 0.05)
        oval(0, 8, 70, 70, .umber, line: 8)
        for i in 0..<22 {
            let angle = Double(i) / 22 * 6.283
            line(60 * cos(angle), 8 + 60 * sin(angle), 70 * cos(angle), 8 + 70 * sin(angle), 5, taper: 0)
        }
        lens(0, 8, 54, .sand)
        if pose.shut > 0 {
            oval(0, 8, 28, 28, .gold, line: 0)
            oval(0, 8, 28 - 20 * pose.shut, 28 - 20 * pose.shut, .ink, line: 0)
        }
        let reach = cos(pose.turn)
        roundedBox(92, -18, 20, 44, 4, .sand, line: 6)
        line([Point(x: 112, y: 4, corner: true), Point(x: 132, y: 4, corner: true),
              Point(x: 132, y: 4 + 36 * reach, corner: true)], 9, taper: 0)
        oval(132, 4 + 42 * reach, 10, 10, .sand, line: 5)
        oval(-104, -34, 12, 20, .sand, line: 6)
    }

    mutating func super8(_ pose: CameraPose) {
        shape([Point(x: -6, y: 44, corner: true), Point(x: 46, y: 44, corner: true), Point(x: 58, y: 100),
               Point(x: 66, y: 154, corner: true), Point(x: 14, y: 160, corner: true), Point(x: 0, y: 100)], .ink, line: 8)
        for y in [74.0, 96, 118] { line(14, y, 50, y - 3, 4, .umber, taper: 0.1) }
        let pull = pose.filming ? 7.0 : 0
        polygon([(-28 + pull, 46), (-12 + pull, 46), (-14 + pull, 78), (-26 + pull, 70)], .coral, line: 6)
        roundedBox(-62, -62, 172, 112, 18, .sand, line: 9) { $0.box(-70, 14, 200, 50, .umber, line: 0) }
        line(-60, 14, 108, 14, 5, taper: 0.05)
        oval(38, -22, 25, 25, .paper, line: 6)
        oval(38, -22, 6, 6, .ink, line: 0)
        for i in 0..<3 {
            let angle = Double(i) * 2.09 + 0.5 + pose.turn
            oval(38 + 15 * cos(angle), -22 + 15 * sin(angle), 5, 5, .ink, line: 0)
        }
        box(-104, -44, 44, 72, .umber, line: 8)
        box(-132, -52, 30, 88, .ink, line: 7)
        line(-124, -46, -124, 28, 5, .umber, taper: 0.1)
        line(-93, -40, -93, 24, 4)
        line(-80, -40, -80, 24, 4)
        roundedBox(-30, -88, 118, 26, 8, .saddle, line: 7)
        roundedBox(88, -90, 36, 32, 6, .ink, line: 6)
        oval(-40, -40, pose.filming ? 12 : 8, pose.filming ? 12 : 8, pose.filming ? .gold : .coral, line: 4)
    }

    mutating func cinema(_ pose: CameraPose) {
        func turned(_ x: Double, _ y: Double, about cx: Double, _ cy: Double, by angle: Double, corner: Bool) -> Point {
            Point(x: cx + (x - cx) * cos(angle) - (y - cy) * sin(angle), y: cy + (x - cx) * sin(angle) + (y - cy) * cos(angle),
                  corner: corner)
        }
        shape([Point(x: -34, y: -104, corner: true), Point(x: -20, y: -132), Point(x: 70, y: -132),
               Point(x: 84, y: -104, corner: true), Point(x: 66, y: -104, corner: true), Point(x: 58, y: -116),
               Point(x: -10, y: -116), Point(x: -18, y: -104, corner: true)], .ink, line: 6)
        shape([Point(x: -70, y: -100, corner: true), Point(x: 74, y: -100, corner: true), Point(x: 112, y: -76),
               Point(x: 118, y: 0), Point(x: 112, y: 88), Point(x: 74, y: 104, corner: true),
               Point(x: -70, y: 104, corner: true)], .saddle, line: 9) {
            $0.shape([Point(x: 74, y: -110, corner: true), Point(x: 130, y: -110, corner: true),
                      Point(x: 130, y: 120, corner: true), Point(x: 20, y: 120, corner: true), Point(x: 88, y: 60)], .ink, line: 0)
        }
        oval(30, 4, 58, 58, .umber, line: 7)
        line([turned(-6, 4, about: 30, 4, by: pose.key, corner: false),
              turned(66, 4, about: 30, 4, by: pose.key, corner: false)], 6, taper: 0.1)
        oval(30, 4, 14, 14, .sand, line: 5)
        oval(88, 62, 12, 12, .sand, line: 5)
        line([turned(88, 62, about: 88, 62, by: pose.turn, corner: true),
              turned(118, 80, about: 88, 62, by: pose.turn, corner: true),
              turned(132, 66, about: 88, 62, by: pose.turn, corner: true)], 9, .sand, taper: 0)
        box(-88, -64, 22, 140, .umber, line: 7)
        box(-128, -58, 42, 34, .sand, line: 7)
        box(-152, -16, 66, 44, .ink, line: 7)
        box(-116, 36, 30, 30, .sand, line: 7)
        line(-134, -12, -134, 24, 5, .gold, taper: 0.1)
        line(-116, -52, -116, -28, 4)
        box(-60, -118, 100, 18, .umber, line: 6)
        oval(-44, 82, 8, 8, .coral, line: 4)
    }

    /// The flash of his film, from the middle of the Disposable's flash window.
    mutating func flash(_ size: Double) {
        let (x, y) = (-71.0, -31.0)
        let points = (0..<20).map { i in
            let angle = Double(i) / 20 * 6.283 + 0.1
            let reach = (i % 2 == 1 ? 42 : 88 + 46 * Self.hash(Double(i) * 3)) * size
            return (x + reach * cos(angle), y + reach * sin(angle))
        }
        polygon(points, .gold, line: 6)
        polygon(points.map { (x + ($0.0 - x) * 0.58, y + ($0.1 - y) * 0.58) }, .paper, line: 0)
    }
}
