import XCTest

/// The scrolling zoom on the shooting screen: "scrolling zoom like native ios camera app", with the dial and pinch and
/// while a clip records (the captain, 2026-12-21, ADR 0037). The simulator has no camera, so the screen runs on an
/// iPhone 13 Pro's rear lenses by the app's own zoom rules (`StandInCamera`): what a real lens does is the iPhone test
/// plan's.
@MainActor final class ZoomDialWorkflowTests: HarnessTestCase {
    func testTappingAStepGoesToItsOwnZoom() {
        let app = openCamera(["--medium-format"])
        XCTAssertEqual(zoom(app), "1 times")
        app.buttons["zoom-3x"].tap()
        XCTAssertTrue(reads(app, "3 times"))
        XCTAssertTrue(app.buttons["zoom-3x"].isSelected)
        XCTAssertFalse(app.buttons["zoom-1x"].isSelected)
        app.buttons["zoom-0.5x"].tap()
        XCTAssertTrue(reads(app, "0.5 times"))
        XCTAssertFalse(dial(app).exists, "A tap opens no dial")
    }

    /// A slide along the steps opens the dial and zooms, the dial goes once the finger has lifted, the lit step reads the
    /// zoom, and a tap on it goes back to its own.
    func testSlidingTheStepsZoomsBetweenThem() {
        let app = openCamera(["--medium-format"])
        slide(app.buttons["zoom-1x"], by: -60)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2), "The dial stays a while after the lift")
        let between = zoom(app)
        snapshot(app, "Dial")
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5), "The steps come back")
        let factor = Double(between.replacingOccurrences(of: " times", with: "")) ?? 0
        // 60 points are one doubling, 2x, or 1.8x less the 8 that begin a slide where no hold began it first.
        XCTAssertTrue((1.75...2.05).contains(factor), between)
        XCTAssertEqual(zoom(app), between)
        XCTAssertTrue(app.buttons["zoom-1x"].isSelected, "Between 1x and 3x the 1x step is lit")
        snapshot(app, "Steps-between")
        app.buttons["zoom-1x"].tap()
        XCTAssertTrue(reads(app, "1 times"), "The lit step's own zoom")
    }

    /// VoiceOver finds a control under a finger by its frame. The Zoom control once lay over the whole strip and took the
    /// focus switch's and the 6×6's buttons' touches, which `isHittable` does not see.
    func testTheZoomControlLeavesTheStripsOtherControlsInReach() {
        let app = openCamera(["--medium-format"])
        app.buttons["capture-focus-mode"].coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        XCTAssertTrue(wait(app.buttons["capture-focus-mode"], value: "Manual"))
        let zoom = control(app).frame
        XCTAssertTrue(zoom.contains(app.buttons["zoom-1x"].frame), "Zoom is with its steps, at \(zoom)")
        for name in ["capture-focus-mode", "strip-focus", "strip-exposure"] {
            XCTAssertFalse(zoom.intersects(app.buttons[name].frame), "\(name) at \(app.buttons[name].frame), Zoom at \(zoom)")
        }
    }

    /// The same on the Super 8, whose focus switch shares the steps' line.
    func testTheZoomControlLeavesTheSuper8sFocusSwitchInReach() {
        let app = openCamera(["--movie", "--super8"])
        let zoom = control(app).frame
        XCTAssertTrue(zoom.contains(app.buttons["zoom-1x"].frame), "Zoom is with its steps, at \(zoom)")
        let focus = app.buttons["capture-focus-mode"].frame
        XCTAssertFalse(zoom.intersects(focus), "The switch at \(focus), Zoom at \(zoom)")
    }

    func testHoldingAStepOpensTheDialAndLeavesTheZoom() {
        let app = openCamera(["--medium-format"])
        app.buttons["zoom-3x"].press(forDuration: 0.8)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2))
        XCTAssertEqual(zoom(app), "1 times", "The hold is no tap on 3x")
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5))
    }

    /// The finger that held goes on to slide without lifting, and no part of its slide is lost: 60 points are 2x.
    func testAHoldThatSlidesZoomsBeforeItLifts() {
        for camera in [["--medium-format"], ["--movie", "--super8"]] {
            let app = openCamera(camera + Self.appsOwnStay)
            slide(app.buttons["zoom-3x"], by: -60, afterHolding: 0.8)
            XCTAssertTrue(reads(app, "2 times"), "\(camera) \(zoom(app))")
        }
    }

    func testAFingerBackOnTheOpenDialSlidesItOnThe6x6() {
        checkAFingerBackOnTheOpenDial(["--medium-format"], most: "15 times")
    }

    func testAFingerBackOnTheOpenDialSlidesItOnTheSuper8() {
        checkAFingerBackOnTheOpenDial(["--movie", "--super8"], most: "9 times")
    }

    /// The dial stays so that another slide can go on from it. Every touch after the first lands near an end of the dial,
    /// clear of the steps, so it can zoom only while the dial is open.
    private func checkAFingerBackOnTheOpenDial(_ camera: [String], most: String) {
        // Longer than a slow machine takes from one gesture to the next.
        let app = openCamera(camera + ["--zoom-dial-stay", "20"])
        let steps = app.buttons["zoom-0.5x"].frame.union(app.buttons["zoom-3x"].frame)
        slide(app.buttons["zoom-1x"], by: -60)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2))
        let opened = factor(app), open = dial(app).frame
        XCTAssertLessThan(open.minX + 0.08 * open.width, steps.minX)
        XCTAssertGreaterThan(open.minX + 0.92 * open.width, steps.maxX)
        slide(dial(app), at: 0.92, by: -60)
        // The open dial takes the touch at once: all 60 points count, and 60 are one doubling.
        XCTAssertTrue((1.95...2.1).contains(factor(app) / opened), "\(opened) then \(factor(app))")
        XCTAssertTrue(dial(app).exists)
        slide(dial(app), at: 0.08, by: 300)
        XCTAssertTrue(reads(app, "0.5 times"), zoom(app))
        XCTAssertTrue(dial(app).exists)
        slide(dial(app), at: 0.92, by: -310)
        XCTAssertTrue(reads(app, most), zoom(app))
        XCTAssertTrue(dial(app).exists)
        snapshot(app, "Dial-at-\(most)")
    }

    func testASlideReachesBothEnds() {
        let app = openCamera(["--medium-format"] + Self.appsOwnStay)
        slide(app.buttons["zoom-3x"], by: -260)
        XCTAssertTrue(reads(app, "15 times") || zoom(app) == "15 times", zoom(app))
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5))
        slide(app.buttons["zoom-0.5x"], by: 260)
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5))
        slide(app.buttons["zoom-0.5x"], by: 260)
        XCTAssertTrue(reads(app, "0.5 times"), zoom(app))
    }

    func testPinchingThePictureZooms() {
        let app = openCamera(["--medium-format"])
        let picture = app.otherElements["viewfinder"]
        let place = picture.frame
        picture.pinch(withScale: 2, velocity: 1)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2), "The dial shows how far")
        XCTAssertEqual(picture.frame, place, "The pinch zooms the picture and leaves its place")
        let near = factor(app)
        XCTAssertGreaterThan(near, 1.4)
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5))
        picture.pinch(withScale: 0.4, velocity: -1)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2))
        XCTAssertLessThan(factor(app), near)
        for _ in 0..<5 {
            if zoom(app) == "15 times" { break }
            picture.pinch(withScale: 4, velocity: 3)
        }
        XCTAssertEqual(zoom(app), "15 times")
        for _ in 0..<6 {
            if zoom(app) == "0.5 times" { break }
            picture.pinch(withScale: 0.2, velocity: -3)
        }
        XCTAssertEqual(zoom(app), "0.5 times")
        XCTAssertEqual(picture.frame, place)
    }

    /// A Super 8 clip in Auto zooms over the whole range, to 9x.
    func testTheZoomWorksWhileAClipRecords() {
        let app = openCamera(["--movie", "--super8"] + Self.appsOwnStay)
        app.buttons["capture-shutter"].tap()
        XCTAssertTrue(app.buttons["Stop recording"].waitForExistence(timeout: 5))
        app.buttons["zoom-0.5x"].tap()
        XCTAssertTrue(reads(app, "0.5 times"))
        app.buttons["zoom-3x"].tap()
        XCTAssertTrue(reads(app, "3 times"))
        slide(app.buttons["zoom-3x"], by: -200)
        XCTAssertTrue(reads(app, "9 times"), zoom(app))
        app.otherElements["viewfinder"].pinch(withScale: 0.5, velocity: -1)
        XCTAssertLessThan(factor(app), 8)
        XCTAssertTrue(app.buttons["Stop recording"].exists, "The clip still records")
    }

    /// A Super 8 clip in Fixed stays on the lens it started on, so it cannot zoom out past that lens.
    func testAFixedClipZoomsFromItsOwnLensUp() {
        let app = openCamera(["--movie", "--super8"])
        app.buttons["capture-focus-mode"].coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        XCTAssertTrue(wait(app.buttons["capture-focus-mode"], value: "Fixed"))
        XCTAssertTrue(app.buttons["zoom-0.5x"].isEnabled)
        app.buttons["capture-shutter"].tap()
        XCTAssertTrue(app.buttons["Stop recording"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["zoom-0.5x"].isEnabled)
        slide(app.buttons["zoom-1x"], by: 120)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2), "The slide is the dial's, which stops at the lens's own step")
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 5))
        XCTAssertEqual(zoom(app), "1 times")
        app.buttons["zoom-3x"].tap()
        XCTAssertTrue(reads(app, "3 times"))
        app.buttons["capture-shutter"].tap()
        XCTAssertTrue(app.buttons["Record clip"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["zoom-0.5x"].isEnabled)
        XCTAssertEqual(zoom(app), "3 times", "The clip's end keeps the zoom")
    }

    /// At the accessibility text sizes a hold still shows the Large Content Viewer, whose lift takes the step, and a slide
    /// opens the dial.
    func testAtAnAccessibilityTextSizeAHoldIsTheLargeContentViewersAndASlideTheDials() {
        let app = openCamera(["--medium-format", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        app.buttons["zoom-3x"].press(forDuration: 1)
        XCTAssertTrue(reads(app, "3 times"), "The lift takes the step, as a tap does")
        XCTAssertFalse(dial(app).exists)
        slide(app.buttons["zoom-3x"], by: -60)
        XCTAssertTrue(dial(app).waitForExistence(timeout: 2))
        XCTAssertNotEqual(zoom(app), "3 times")
        snapshot(app, "Dial-accessibility")
    }

    // MARK: Helpers

    /// The dial goes a second after the lift, as in the app, for a test that never waits for it to show.
    private static let appsOwnStay = ["--zoom-dial-stay", "app"]

    private func openCamera(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--hide-inspection-bar", "--open-film", "--stand-in-camera"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["start-film"].waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["fixture-failed"].exists)
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Private synthetic Film")).firstMatch.tap()
        let camera = app.buttons["Open Camera"]
        XCTAssertTrue(camera.waitForExistence(timeout: 10))
        tapWhole(app, camera)
        XCTAssertTrue(app.buttons["zoom-1x"].waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntilStill(app), "The shooting screen has come to rest")
        return app
    }

    private func dial(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["zoom-dial"].firstMatch }

    /// The one zoom control, which VoiceOver reads and adjusts, has this name while the dial shows or not.
    private func control(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ["zoom", "zoom-dial"])).firstMatch
    }

    private func zoom(_ app: XCUIApplication) -> String { control(app).value as? String ?? "" }

    private func factor(_ app: XCUIApplication) -> Double { Double(zoom(app).replacingOccurrences(of: " times", with: "")) ?? .nan }

    private func reads(_ app: XCUIApplication, _ value: String) -> Bool { wait(control(app), value: value) }

    private func wait(_ element: XCUIElement, value: String) -> Bool {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [expected], timeout: 5) == .completed
    }

    /// One held drag along the strip, at rest before it lifts.
    private func slide(_ element: XCUIElement, at x: CGFloat = 0.5, by points: CGFloat, afterHolding held: Double = 0.02) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        start.press(forDuration: held, thenDragTo: start.withOffset(CGVector(dx: points, dy: 0)), withVelocity: .default,
                    thenHoldForDuration: 0.2)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
