@testable import Immersia
import NativeAdapters
import XCTest

/// How a slide, a pinch and VoiceOver zoom: "scrolling zoom like native ios camera app", with the dial and pinch (the
/// captain, 2026-12-21, ADR 0037). An iPhone 13 Pro's photos: 0.5x, 1x and 3x lenses, to 15x.
@MainActor
final class ZoomDialTests: XCTestCase {
    private let steps = [ZoomStep(lens: .ultraWide, displayFactor: 0.5), ZoomStep(lens: .wide, displayFactor: 1),
                         ZoomStep(lens: .telephoto, displayFactor: 3)]
    private let range = CaptureZoomRange(0.5, 15)
    private var marks: [Double] { ZoomScale.marks(steps, in: range) }

    private func slid(from start: Double, by points: Double) -> Double {
        ZoomScale.slid(from: start, by: points, in: range, marks: marks)
    }

    /// The ruler is even for each doubling, 60 points each, and sliding left zooms in.
    func testASlideOfOneDoublingDoublesTheZoomWhereverItStarts() {
        XCTAssertEqual(slid(from: 1.2, by: -60), 2.4, accuracy: 0.001)
        XCTAssertEqual(slid(from: 6, by: -60), 12, accuracy: 0.001)
        XCTAssertEqual(slid(from: 6, by: 60), 3, accuracy: 0.001)
        XCTAssertEqual(slid(from: 1.2, by: 30), 0.8485, accuracy: 0.001)
    }

    func testASlideStopsAtTheEndsAndHoldsOnALens() {
        XCTAssertEqual(slid(from: 1, by: -900), 15)
        XCTAssertEqual(slid(from: 1, by: 900), 0.5)
        // 3x is 95.1 points from 1x.
        XCTAssertEqual(slid(from: 1, by: -93), 3)
        XCTAssertEqual(slid(from: 1, by: -98), 3)
        XCTAssertEqual(slid(from: 1, by: -100), 3.1748, accuracy: 0.001)
    }

    func testTheRulerNumbersEachLensAndTheFarEnd() {
        XCTAssertEqual(marks, [0.5, 1, 3, 15])
        XCTAssertEqual(ZoomScale.marks(steps, in: CaptureZoomRange(1, 9)), [1, 3, 9], "A Fixed clip on the 1x lens")
    }

    func testTheIPhoneTicksAtEachLensAndEachEnd() {
        func ticks(_ old: Double, _ new: Double) -> Bool { ZoomScale.reaches(aMarkOf: marks, from: old, to: new) }
        XCTAssertTrue(ticks(0.9, 1.1), "Past 1x")
        XCTAssertTrue(ticks(3.2, 3), "Onto 3x from above")
        XCTAssertTrue(ticks(14.8, 15), "The far end")
        XCTAssertFalse(ticks(3, 3.2), "Off 3x")
        XCTAssertFalse(ticks(1.2, 2.8))
        XCTAssertFalse(ticks(15, 15))
    }

    func testAPinchMultipliesTheZoomItStartedAt() {
        XCTAssertEqual(ZoomScale.pinched(from: 2, by: 1.7, in: range), 3.4, accuracy: 0.001)
        XCTAssertEqual(ZoomScale.pinched(from: 2, by: 100, in: range), 15)
        XCTAssertEqual(ZoomScale.pinched(from: 2, by: 0, in: range), 0.5)
    }

    func testVoiceOverStepsGrowWithTheZoom() {
        func up(_ zoom: Double) -> Double { ZoomScale.stepped(from: zoom, up: true, in: range) }
        func down(_ zoom: Double) -> Double { ZoomScale.stepped(from: zoom, up: false, in: range) }
        for (zoom, next) in [(0.5, 0.6), (1, 1.1), (1.74, 1.8), (2.9, 3), (3, 3.5), (9.5, 10), (10, 11), (15, 15)] {
            XCTAssertEqual(up(zoom), next, accuracy: 1e-9, "Up from \(zoom)")
        }
        for (zoom, next) in [(15.0, 14.0), (11, 10), (10, 9.5), (3.5, 3), (3, 2.9), (1.74, 1.7), (0.6, 0.5), (0.5, 0.5)] {
            XCTAssertEqual(down(zoom), next, accuracy: 1e-9, "Down from \(zoom)")
        }
    }

    /// The dial stays a second after the lift, and another slide within it goes on from the zoom it has.
    func testTheDialStaysASecondAfterTheFingerLifts() async throws {
        let hold = ZoomDialHold()
        XCTAssertNil(hold.slid(by: -60, in: range, marks: marks), "Nothing is slid before a finger takes it")
        hold.take(at: 1.2)
        XCTAssertTrue(hold.isOpen)
        XCTAssertEqual(try XCTUnwrap(hold.slid(by: -60, in: range, marks: marks)), 2.4, accuracy: 0.001)
        hold.letGo()
        XCTAssertTrue(hold.isOpen)
        XCTAssertFalse(hold.isHeld)
        try await Task.sleep(for: .milliseconds(500))
        hold.take(at: 2.4)
        try await Task.sleep(for: .milliseconds(1_000))
        XCTAssertTrue(hold.isOpen, "Taken again before it closed")
        hold.letGo()
        try await Task.sleep(for: .milliseconds(1_500))
        XCTAssertFalse(hold.isOpen)
    }

    /// A slide under way as the shutter is pressed goes on once the capture has saved, also when the save's end is heard
    /// before the camera's refusal: the request was lost then, and the steps kept showing a zoom the camera did not have.
    func testAZoomHeldUpByASaveIsReachedWhenTheSaveEnds() async throws {
        for endIsHeardFirst in [true, false] {
            let request = ZoomRequest()
            var asked: [Double] = []
            var saving = true
            request.ask(for: 2.4, carryOut: { factor in
                asked.append(factor)
                guard saving else { return .allowed }
                if endIsHeardFirst { saving = false; request.askAgain() }
                return .blockedDuring(.savingPhoto)
            }, failure: { XCTFail($0) })
            try await Task.sleep(for: .milliseconds(100))
            if !endIsHeardFirst {
                XCTAssertEqual(request.wanted, 2.4, "Kept while the capture saves")
                XCTAssertEqual(asked, [2.4], "Asked once while the capture saves")
                saving = false
                request.askAgain()
                try await Task.sleep(for: .milliseconds(100))
            }
            XCTAssertEqual(asked, [2.4, 2.4], "The end heard first: \(endIsHeardFirst)")
            XCTAssertNil(request.wanted)
        }
    }

    /// A quick finger's first move lost all it went past the 8 points that begin a slide, so the zoom fell behind it.
    func testASlideCountsAllOfAQuickFingersFirstMove() {
        for (to, slide) in [(160.0, 52.0), (40, -52)] {
            let recognizer = MovedZoomSlide()
            recognizer.finger = CGPoint(x: 100, y: 20)
            recognizer.touchesBegan([], with: UIEvent())
            recognizer.finger.x = to
            recognizer.touchesMoved([], with: UIEvent())
            XCTAssertEqual(recognizer.slide, slide, "To \(to) in one move")
        }
    }
}

/// The slide's recognizer under a finger the test places, since a `UITouch` cannot be made.
private final class MovedZoomSlide: ZoomSlideRecognizer {
    var finger = CGPoint.zero
    override var numberOfTouches: Int { 1 }
    override func location(in view: UIView?) -> CGPoint { finger }
}
