import FilmDomain
@testable import NativeAdapters
import XCTest

/// The scrolling zoom of the 6×6, Super 8 and 16mm: "scrolling zoom like native ios camera app", to 15x photos and 9x
/// clips on an iPhone 13 Pro, and while a clip records (the captain, 2026-12-21, ADR 0037).
final class CaptureZoomTests: XCTestCase {
    /// An iPhone's rear cameras: each lens and the factor it shows, the wide lens's native crop, and the combined camera
    /// that runs them where there is more than one.
    private struct Phone {
        let name: String
        let lenses: [(RearLens, Double)]
        var crops: [RearLens: [Double]] = [:]
        /// The limits Apple's technical specifications give for the iPhone's own Camera app.
        let photo: Double
        let movie: Double

        func rear(combined: Bool = true) -> RearLensCapabilities {
            let widest = lenses.map(\.1).min() ?? 1
            return RearLensCapabilities(
                lenses: lenses.map {
                    .init($0.0, displayFactor: $0.1, nativeCropFactors: crops[$0.0] ?? [], maximumZoomFactor: 120)
                },
                combinedCamera: combined && lenses.count > 1
                    ? .init(displayMultiplier: widest, maximumZoomFactor: 120 / widest) : nil
            )
        }
    }

    private static let half: (RearLens, Double) = (.ultraWide, 0.5)
    private static let one: (RearLens, Double) = (.wide, 1)
    private static let phones = [
        Phone(name: "11", lenses: [half, one], photo: 5, movie: 3),
        Phone(name: "SE (3rd generation)", lenses: [one], photo: 5, movie: 3),
        Phone(name: "12 Pro Max", lenses: [half, one, (.telephoto, 2.5)], photo: 12, movie: 7),
        Phone(name: "13", lenses: [half, one], photo: 5, movie: 3),
        Phone(name: "13 Pro", lenses: [half, one, (.telephoto, 3)], photo: 15, movie: 9),
        Phone(name: "14", lenses: [half, one], photo: 5, movie: 3),
        Phone(name: "15", lenses: [half, one], crops: [.wide: [2]], photo: 10, movie: 6),
        Phone(name: "15 Pro Max", lenses: [half, one, (.telephoto, 5)], crops: [.wide: [2]], photo: 25, movie: 15),
        Phone(name: "16", lenses: [half, one], crops: [.wide: [2]], photo: 10, movie: 6),
        Phone(name: "16 Pro", lenses: [half, one, (.telephoto, 5)], crops: [.wide: [2]], photo: 25, movie: 15),
        Phone(name: "16e", lenses: [one], crops: [.wide: [2]], photo: 10, movie: 6),
        Phone(name: "17", lenses: [half, one], crops: [.wide: [2]], photo: 10, movie: 6),
        Phone(name: "17 Pro", lenses: [half, one, (.telephoto, 4)], crops: [.wide: [2], .telephoto: [2]], photo: 40, movie: 15),
        Phone(name: "Air", lenses: [one], crops: [.wide: [2]], photo: 10, movie: 6),
    ]

    private func phone(_ name: String) throws -> Phone { try XCTUnwrap(Self.phones.first { $0.name == name }) }

    private func plan(_ camera: CameraID, _ rear: RearLensCapabilities, position: CapturePosition = .rear,
                      focus: FilmFocusSetting = .auto) -> CaptureSessionPlan {
        CaptureSessionPlan(
            request: CaptureSessionRequest(
                preferredPosition: position, mediaKind: [.super8HomeMovie, .cinema16mm].contains(camera) ? .movie : .photo,
                behavior: .for(camera, focusSetting: focus)
            ),
            capabilities: CaptureCapabilities(
                availablePositions: [.rear, .front], supportsLensSwitchDuringSession: true, rearLenses: rear
            )
        )
    }

    private func zoom(_ camera: CameraID, _ phone: String, focus: FilmFocusSetting = .auto,
                      combined: Bool = true) throws -> CaptureZoom {
        try XCTUnwrap(plan(camera, self.phone(phone).rear(combined: combined), focus: focus).zoom)
    }

    // MARK: How far it goes

    /// The 12 Pro Max shows 12.5x and 7.5x where Apple gives 12x and 7x; every other iPhone matches exactly.
    func testEveryIPhoneZoomsAsFarAsItsOwnCameraApp() throws {
        for phone in Self.phones {
            for focus in [FilmFocusSetting.auto, .fixed] {
                let photo = try XCTUnwrap(plan(.mediumFormat6x6, phone.rear(), focus: focus).zoom).range(during: .idle)
                let movie = try XCTUnwrap(plan(.super8HomeMovie, phone.rear(), focus: focus).zoom).range(during: .idle)
                let allowance = phone.name == "12 Pro Max" ? 0.5 : 0
                XCTAssertEqual(photo.upperBound, phone.photo, accuracy: allowance, "\(phone.name) photos, \(focus)")
                XCTAssertEqual(movie.upperBound, phone.movie, accuracy: allowance, "\(phone.name) movies, \(focus)")
                XCTAssertEqual(photo.lowerBound, phone.lenses[0].1, "\(phone.name)")
                XCTAssertEqual(movie.lowerBound, phone.lenses[0].1, "\(phone.name)")
            }
        }
    }

    func testTheRangeNeverPassesWhatTheIPhoneReports() throws {
        let short = RearLensCapabilities(
            lenses: [.init(.ultraWide, displayFactor: 0.5, maximumZoomFactor: 16), .init(.wide, displayFactor: 1, maximumZoomFactor: 4)],
            combinedCamera: .init(displayMultiplier: 0.5, maximumZoomFactor: 7)
        )
        XCTAssertEqual(plan(.mediumFormat6x6, short).zoom?.range(during: .idle).upperBound, 3.5, "The combined camera's 7")
        XCTAssertEqual(plan(.mediumFormat6x6, short, focus: .manual).zoom?.range(during: .idle).upperBound, 4, "The wide lens's 4")
    }

    func testAZoomPastEitherEndStopsThere() throws {
        let start = try zoom(.mediumFormat6x6, "13 Pro")
        XCTAssertEqual(start.zoomed(to: 100, during: .idle).factor, 15)
        XCTAssertEqual(start.zoomed(to: 0.1, during: .idle).factor, 0.5)
    }

    func testOnlyTheRearCameraOfTheThreeCamerasZooms() throws {
        let rear = try phone("13 Pro").rear()
        for camera in [CameraID.mediumFormat6x6, .super8HomeMovie, .cinema16mm] {
            XCTAssertEqual(plan(camera, rear).zoom?.factor, 1, "\(camera) starts at 1x")
            XCTAssertNil(plan(camera, rear, position: .front).zoom, "\(camera)'s front camera")
            XCTAssertEqual(plan(camera, rear, position: .front).zoomDecision(during: .idle), .notOffered)
        }
        for camera in [CameraID.disposable1990s, .instant1970s] {
            XCTAssertNil(plan(camera, rear).zoom, "\(camera)")
            XCTAssertEqual(plan(camera, rear).zoomDecision(during: .idle), .notOffered)
        }
    }

    // MARK: Which camera runs

    /// In Auto the combined camera runs the whole range, so no zoom changes the session's camera. Its own factor of 1 is
    /// the ultra wide lens's 0.5x.
    func testAutoFocusStaysOnTheCombinedCamera() throws {
        let start = try zoom(.mediumFormat6x6, "13 Pro")
        for (factor, device) in [(0.5, 1.0), (1, 2), (1.7, 3.4), (3, 6), (15, 30)] {
            let zoomed = start.zoomed(to: factor, during: .idle)
            XCTAssertEqual(zoomed.camera, .combined, "\(factor)x")
            XCTAssertEqual(zoomed.deviceZoomFactor, device, accuracy: 1e-9, "\(factor)x")
        }
    }

    /// The 6×6's Manual and the Super 8's Fixed hold the focus, which the combined camera does not on iOS 26.
    func testAHeldFocusRunsTheLongestLensNotPastTheZoom() throws {
        for (camera, focus) in [(CameraID.mediumFormat6x6, FilmFocusSetting.manual), (.super8HomeMovie, .fixed)] {
            let start = try zoom(camera, "13 Pro", focus: focus)
            for (factor, lens, device) in [(0.5, RearLens.ultraWide, 1.0), (0.9, .ultraWide, 1.8), (1, .wide, 1), (2.9, .wide, 2.9),
                                           (3, .telephoto, 1), (9, .telephoto, 3)] {
                let zoomed = start.zoomed(to: factor, during: .idle)
                XCTAssertEqual(zoomed.camera, .lens(lens), "\(camera) at \(factor)x")
                XCTAssertEqual(zoomed.deviceZoomFactor, device, accuracy: 1e-9, "\(camera) at \(factor)x")
            }
        }
    }

    func testWithoutACombinedCameraAutoFocusChangesLensesToo() throws {
        let start = try zoom(.super8HomeMovie, "13 Pro", combined: false)
        XCTAssertEqual(start.camera, .lens(.wide))
        XCTAssertEqual(start.zoomed(to: 4, during: .idle).camera, .lens(.telephoto))
        XCTAssertEqual(try zoom(.mediumFormat6x6, "SE (3rd generation)").zoomed(to: 5, during: .idle).camera, .lens(.wide))
    }

    func testChangingTheFocusKeepsTheZoom() throws {
        let auto = try zoom(.mediumFormat6x6, "13 Pro").zoomed(to: 3.4, during: .idle)
        let manual = auto.holdingFocus(true, during: .idle)
        XCTAssertEqual(manual.camera, .lens(.telephoto))
        XCTAssertEqual(manual.factor, 3.4)
        XCTAssertEqual(manual.holdingFocus(false, during: .idle).camera, .combined)
    }

    // MARK: While a clip records

    func testTheZoomChangesBetweenExposuresAndWhileAClipRecords() throws {
        let plan = try plan(.super8HomeMovie, phone("13 Pro").rear())
        for phase in [CapturePhase.idle, .recordingMovie] { XCTAssertEqual(plan.zoomDecision(during: phase), .allowed) }
        for phase in [CapturePhase.savingPhoto, .savingMovieClip, .interrupted] {
            XCTAssertEqual(plan.zoomDecision(during: phase), .blockedDuring(phase), "\(phase)")
        }
    }

    func testAnAutoClipZoomsTheWholeRange() throws {
        let start = try zoom(.super8HomeMovie, "13 Pro")
        XCTAssertEqual(start.range(during: .recordingMovie), CaptureZoomRange(0.5, 9))
        XCTAssertEqual(start.zoomed(to: 9, during: .recordingMovie).camera, .combined)
    }

    /// A change of camera would end the recording, so a Fixed clip stays on its lens, from that lens's own step upward.
    func testAFixedClipStaysOnTheLensItStartedOn() throws {
        let start = try zoom(.super8HomeMovie, "13 Pro", focus: .fixed)
        XCTAssertEqual(start.range(during: .recordingMovie), CaptureZoomRange(1, 9))
        let far = start.zoomed(to: 5, during: .recordingMovie)
        XCTAssertEqual(far.camera, .lens(.wide))
        XCTAssertEqual(far.deviceZoomFactor, 5)
        XCTAssertEqual(start.zoomed(to: 0.5, during: .recordingMovie).factor, 1)
        XCTAssertEqual(far.zoomed(to: far.factor, during: .idle).camera, .lens(.telephoto), "The clip ended")
    }

    func testAFocusChangedDuringAClipTakesItsCameraOnlyOnceTheClipEnds() throws {
        let auto = try zoom(.super8HomeMovie, "13 Pro").zoomed(to: 0.6, during: .idle)
        let fixed = auto.holdingFocus(true, during: .recordingMovie)
        XCTAssertEqual(fixed.camera, .combined)
        XCTAssertEqual(fixed.factor, 0.6)
        XCTAssertEqual(fixed.zoomed(to: fixed.factor, during: .idle).camera, .lens(.ultraWide))
    }

    // MARK: What it reads

    func testAZoomReadsAsTheCameraAppWritesIt() {
        for (factor, shown) in [(0.5, "0.5x"), (1, "1x"), (1.74, "1.7x"), (2.96, "2.9x"), (2.9999999, "3x"), (2.5, "2.5x"),
                                (9.97, "9.9x"), (10.4, "10x"), (14.9, "14x"), (15, "15x")] {
            XCTAssertEqual(ZoomText.shown(factor), shown, "\(factor)")
        }
        XCTAssertEqual(ZoomText.spoken(1.7), "1.7 times")
    }

    /// The step at or below the zoom is the lit one.
    func testTheLitStepIsTheOneTheZoomHasReached() throws {
        let start = try zoom(.mediumFormat6x6, "13 Pro")
        for (factor, lit) in [(0.5, "0.5x"), (0.9, "0.5x"), (1, "1x"), (2.9, "1x"), (3, "3x"), (15, "3x")] {
            XCTAssertEqual(start.zoomed(to: factor, during: .idle).step?.label, lit, "\(factor)")
        }
    }
}
