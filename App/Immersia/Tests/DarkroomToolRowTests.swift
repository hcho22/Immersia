import RenderCore
import SwiftUI
import UIKit
import XCTest
@testable import Immersia

/// Each Darkroom tool's name under its round button reads as its own word, with space between it and its neighbours, at
/// every text size on every iPhone width, for a color print's six tools and a black-and-white print's five. From the
/// extra large text size the names had run together, "ExposureContrastFiltration" on an iPhone 17 Pro. The test draws
/// the row as the band holds it, at each width in turn, and reads the names' ink in the picture.
@MainActor
final class DarkroomToolRowTests: XCTestCase {
    /// Every width an iPhone that runs iOS 26 has, in points: 320 is Display Zoom on the 375-point iPhones, 440 the
    /// largest Pro Max.
    private static let screenWidths: [CGFloat] = [320, 375, 390, 393, 402, 414, 420, 428, 430, 440]
    /// The least space between two names that reads as space between words, not between letters: about two word spaces
    /// at the names' size. The names that ran together were about a point apart.
    private static let leastSpace: CGFloat = 5
    /// How far past each end of the row the picture reaches, where no name may be drawn.
    private static let margin: CGFloat = 4

    func testEveryToolNameStandsApartFromItsNeighboursAtEveryTextSizeOnEveryIPhone() async throws {
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 500, height: 300)
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        for process in [PhotoPrintProcess.color, .silverGelatin] {
            let tools = DarkroomView.PrintTool.offered(for: process)
            for screenWidth in Self.screenWidths {
                let width = screenWidth - 2 * (Orbit.gutter + DarkroomLayout<EmptyView, EmptyView, EmptyView>.contentInset)
                let slot = width / CGFloat(tools.count)
                for size in DynamicTypeSize.allCases {
                    let place = "\(process) at \(Int(screenWidth)) points, \(size)"
                    let row = RowFrame()
                    // A new identity each time, so the row is laid out from its first layout, as when the Darkroom opens.
                    host.rootView = AnyView(ToolRowStage(tools: tools, width: width, row: row)
                        .environment(\.dynamicTypeSize, size).id(UUID()))
                    let picture = try await settledPicture(of: window, row: row, width: width, place: place)
                    let ink = picture.inkColumnsUnderTheButtons
                    let failures = testRun?.totalFailureCount ?? 0
                    for (index, tool) in tools.enumerated() {
                        let middle = Self.margin + slot * (CGFloat(index) + 0.5)
                        XCTAssertTrue(picture.hasInk(ink, within: middle - 3...middle + 3),
                                      "\(place): \(tool.rawValue) is drawn under its button")
                        guard index + 1 < tools.count else { continue }
                        XCTAssertGreaterThanOrEqual(picture.longestSpace(ink, from: middle, to: middle + slot),
                                                    Self.leastSpace,
                                                    "\(place): space between \(tool.rawValue) and \(tools[index + 1].rawValue)")
                    }
                    XCTAssertFalse(picture.hasInk(ink, within: 0...Self.margin - 0.5),
                                   "\(place): the first name stays inside the row")
                    XCTAssertFalse(picture.hasInk(ink, within: Self.margin + width + 0.5...width + 2 * Self.margin),
                                   "\(place): the last name stays inside the row")
                    if (testRun?.totalFailureCount ?? 0) > failures {
                        let attachment = XCTAttachment(image: picture.image)
                        attachment.name = place
                        attachment.lifetime = .keepAlways
                        add(attachment)
                    }
                }
            }
        }
    }

    /// The picture of the row and `margin` past each end, once the row is laid out at `width` and two pictures 20 ms
    /// apart are alike.
    private func settledPicture(of window: UIWindow, row: RowFrame, width: CGFloat,
                                place: String) async throws -> RowPicture {
        var last: RowPicture?
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(20))
            guard let frame = row.frame, abs(frame.width - width) < 0.5 else { continue }
            let picture = RowPicture(window: window, frame: frame.insetBy(dx: -Self.margin, dy: 0))
            if picture == last { return picture }
            last = picture
        }
        throw RowDidNotSettle(place: place)
    }
}

/// Where the row lies in the window, as it reports it.
@MainActor
private final class RowFrame {
    var frame: CGRect?
}

/// The tool row at the width the band gives it, inside the band's inset, on the band's ground, with Exposure chosen as
/// when the Darkroom opens.
private struct ToolRowStage: View {
    let tools: [DarkroomView.PrintTool]
    let width: CGFloat
    let row: RowFrame

    var body: some View {
        DarkroomToolRow(tools: tools, selection: .constant(.exposure))
            .frame(width: width)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { row.frame = $0 }
            .padding(.horizontal, DarkroomLayout<EmptyView, EmptyView, EmptyView>.contentInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(hex: 0x0F0F0F))
            .ignoresSafeArea()
    }
}

/// A part of the window as drawn, two pixels a point, as gray levels a pixel at a time, top to bottom.
private struct RowPicture: Equatable {
    static let scale: CGFloat = 2
    let image: UIImage
    let width: Int
    let height: Int
    let levels: [UInt8]

    @MainActor
    init(window: UIWindow, frame: CGRect) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = Self.scale
        format.opaque = true
        // `layer.render(in:)` draws the whole window, the widest rows included, which run past the simulator's screen.
        image = UIGraphicsImageRenderer(bounds: frame, format: format).image { context in
            window.layer.render(in: context.cgContext)
        }
        let width = Int((frame.width * Self.scale).rounded())
        let height = Int((frame.height * Self.scale).rounded())
        var levels = [UInt8](repeating: 0, count: width * height)
        let cgImage = image.cgImage
        levels.withUnsafeMutableBytes { bytes in
            let gray = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                 bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                 bitmapInfo: CGImageAlphaInfo.none.rawValue)
            if let cgImage { gray?.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height)) }
        }
        self.width = width
        self.height = height
        self.levels = levels
    }

    static func == (left: RowPicture, right: RowPicture) -> Bool {
        left.width == right.width && left.height == right.height && left.levels == right.levels
    }

    /// For each column of the names' part of the row, under the 44-point buttons and the 6 points under them, whether a
    /// name's stroke is there: a pixel well above the band's ground (0F), as the names' gray (A1) and white are.
    var inkColumnsUnderTheButtons: [Bool] {
        let top = Int(50 * Self.scale)
        return (0..<width).map { column in (top..<height).contains { levels[$0 * width + column] > 0x40 } }
    }

    /// Whether any column between two points across the picture has ink.
    func hasInk(_ ink: [Bool], within points: ClosedRange<CGFloat>) -> Bool {
        let first = max(0, Int((points.lowerBound * Self.scale).rounded(.down)))
        let last = min(width - 1, Int((points.upperBound * Self.scale).rounded(.up)))
        return first <= last && (first...last).contains { ink[$0] }
    }

    /// The longest run of columns without ink between two points across the picture, in points.
    func longestSpace(_ ink: [Bool], from start: CGFloat, to end: CGFloat) -> CGFloat {
        var longest = 0, run = 0
        for column in Int(start * Self.scale)..<min(width, Int(end * Self.scale)) {
            run = ink[column] ? 0 : run + 1
            longest = max(longest, run)
        }
        return CGFloat(longest) / Self.scale
    }
}

private struct RowDidNotSettle: Error, CustomStringConvertible {
    let place: String
    var description: String { "The tool row did not come to rest at \(place)" }
}
