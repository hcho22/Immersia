import SwiftUI
import UIKit
import XCTest
@testable import Immersia

/// Lifting the finger that brought up the Large Content Viewer acts on the button under it, as a tap there does, and on
/// no other (Evidence/NativeApp/large-content-viewer-lift-091.md). Every button's lift follows the same viewer gesture, so
/// a button laid out unseen under the finger, as the 6×6's closed slider and its Close button lie under the shooting
/// screen's strip, or scrolled out of sight there, as the Darkroom's 4:3 crop shape lies under the crop orientation
/// button, must not act. A hosted test cannot hold a finger, so it hands every lift in the window the point the finger lifted at, as
/// the viewer's gesture does.
@MainActor
final class LargeContentViewerLiftTests: XCTestCase {
    func testALiftActsOnlyForTheEnabledButtonInSightUnderTheFinger() async throws {
        let record = LiftRecord()
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LiftArrangement(record: record))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        let lifts = try await settledLifts(in: window)

        for point in [LiftArrangement.stacked, LiftArrangement.below] {
            record.acted = []
            for lift in lifts { lift.lifted(at: lift.convert(point, from: window)) }
            XCTAssertEqual(record.acted, [point == LiftArrangement.stacked ? "shown" : "below"],
                           "The lift at \(point) acts for the one enabled button in sight there")
        }
    }

    /// The lifts in the window, once at least two lie under each point, the shown and the disabled button's at `stacked`
    /// and the scrolled-away and the lower button's at `below`: SwiftUI places them after the window first lays out.
    private func settledLifts(in window: UIWindow) async throws -> [LargeContentViewerLiftView] {
        for _ in 0..<100 {
            let lifts = Self.lifts(in: window)
            let under = { (point: CGPoint) in lifts.filter { $0.convert($0.bounds, to: window).contains(point) }.count }
            if under(LiftArrangement.stacked) >= 2, under(LiftArrangement.below) >= 2 { return lifts }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw LiftsDidNotAppear()
    }

    private static func lifts(in view: UIView) -> [LargeContentViewerLiftView] {
        ((view as? LargeContentViewerLiftView).map { [$0] } ?? []) + view.subviews.flatMap { lifts(in: $0) }
    }
}

@MainActor
private final class LiftRecord {
    var acted: [String] = []
}

/// The two ways a button can be under the finger and out of sight, at fixed places from the window's top left: at
/// `stacked`, a shown button over one laid out at no opacity, as the strip lies over the closed slider, and one
/// disabled; at `below`, a button under a scroll view whose second row, scrolled out of sight, lies over it.
private struct LiftArrangement: View {
    let record: LiftRecord
    static let stacked = CGPoint(x: 100, y: 50)
    static let below = CGPoint(x: 100, y: 250)

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                button("shown")
                button("unseen").opacity(0)
                button("disabled").disabled(true)
            }
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(width: 200, height: 100)
                    button("scrolled away")
                }
            }
            .frame(width: 200, height: 100)
            button("below")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
    }

    private func button(_ name: String) -> some View {
        Button(name) { }
            .frame(width: 200, height: 100)
            .largeContentViewer { record.acted.append(name) }
    }
}

private struct LiftsDidNotAppear: Error {}
