import XCTest

/// The low-storage warning as a person meets it (DEC-12): on the Load Film screen above Load Film, and on the loaded
/// Film's screen above Open Camera. A launch argument sets the free-space reading, since a test cannot fill a disk:
/// just under 2 GB (1,999,999,999 bytes) shows the warning, and exactly 2 GB, just over, and a reading that fails
/// show none. The warning stops nothing: the Film still loads. The Film screen's other readings, its warning before
/// Development and its largest text size are covered on synthetic Films by the populated Journal harness.
@MainActor
final class LowStorageUITests: ScreenTestCase {
    static let captureWarning = "This iPhone has less than 2 GB free, so a capture may not save. A capture that does not save uses no exposures or time, and saved captures are unchanged. Free space in iPhone Settings."

    func testLoadFilmWarnsJustUnderTwoGigabytes() throws {
        let app = launch(freeSpace: "1999999999")
        openDisposableLoadScreen(app)
        // The Camera's rows at rest, which the end of the Form puts under the navigation bar (`AuditException`).
        retainScreenshot(app, name: "Load-low-storage-top")
        // The end of the Form, where the warning and the command it comes before are on screen together.
        let warning = app.staticTexts["low-storage-warning"], load = app.buttons["load-film"]
        scrollUpUntilWhole(app, load)
        XCTAssertEqual(warning.label, Self.captureWarning)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(warning.frame), "The whole warning is on screen with Load Film")
        XCTAssertTrue(load.isHittable)
        XCTAssertTrue(load.isEnabled, "The warning stops nothing")
        XCTAssertLessThanOrEqual(warning.frame.maxY, load.frame.minY, "The warning comes before Load Film")
        retainScreenshot(app, name: "Load-low-storage")
        try audit(app, name: "Load-low-storage", for: JournalFlowTests.auditTypes)
    }

    /// The contrast exceptions stay narrow against the real auditor: at the same low-storage pose, with that audit's
    /// entries withheld, the audit fails, reporting the element the navigation bar fades there and nothing but the
    /// withheld entries. If the auditor stops flagging that element, re-examine the entries.
    func testAuditStillReportsContrastFindingsOutsideItsExceptions() throws {
        let app = launch(freeSpace: "1999999999")
        openDisposableLoadScreen(app)
        scrollUpUntilWhole(app, app.buttons["load-film"])
        let withheld = AuditException.accepted.filter { $0.audit != "Load-low-storage" }
        let entries = Set(AuditException.accepted.filter { $0.audit == "Load-low-storage" }.map(\.label))
        var reported: [String] = []
        XCTExpectFailure("A finding outside the exceptions must fail the audit") {
            reported = (try? audit(app, name: "Load-low-storage", for: .contrast, exceptions: withheld)) ?? []
        }
        XCTAssertTrue(reported.contains(Self.fadedByTheBar), "\(reported)")
        XCTAssertTrue(Set(reported).isSubset(of: entries), "Only the withheld entries are reported: \(reported)")
    }

    /// The element the navigation bar fades at the low-storage pose on every iPhone, which iOS 27 changed: iOS 26's
    /// scroll-edge blur fades the reveal chip, and iOS 27's band blurs the Camera's name above it, while on a 402-point
    /// iPhone it covers only the chip's top and leaves the rest at full contrast
    /// (Evidence/NativeApp/low-storage-audit-ios27-094.md).
    private static var fadedByTheBar: String {
        if #available(iOS 27, *) { return "Disposable" }
        return "Sealed until Development"
    }

    func testLoadFilmShowsNoWarningAtExactlyTwoGigabytes() throws { assertNoWarningOnLoadFilm(freeSpace: "2000000000") }
    func testLoadFilmShowsNoWarningJustOverTwoGigabytes() throws { assertNoWarningOnLoadFilm(freeSpace: "2000000001") }
    func testLoadFilmShowsNoWarningWhenTheReadingFails() throws { assertNoWarningOnLoadFilm(freeSpace: "unreadable") }

    /// At the largest text size the warning is taller than the screen's free room, so each control is reached by
    /// scrolling and none is hidden or clipped.
    func testLoadFilmWarningAtTheLargestTextSizeHidesNoControl() throws {
        let app = launch(freeSpace: "1999999999", size: "UICTContentSizeCategoryAccessibilityXXXL")
        openDisposableLoadScreen(app)
        let warning = app.staticTexts["low-storage-warning"]
        // The warning is audited once its top has reached the navigation bar and it fills the screen, a pose it sets
        // alone. Where it first scrolls into view depends on the Camera's rows above it: with the phone feedback's
        // longer Disposable rows that pose left the Film title half under the bar, where the auditor reported clipped
        // text with no element in every run (Evidence/NativeApp/low-storage-warning-062.md).
        scrollUp(app, until: warning)
        let bar = app.navigationBars["Disposable"]
        scrollUp(app, by: 100) { warning.frame.minY <= bar.frame.maxY }
        XCTAssertEqual(warning.label, Self.captureWarning)
        retainScreenshot(app, name: "Load-low-storage-accessibility-largest")
        try audit(app, name: "Load-low-storage-accessibility-largest", for: JournalFlowTests.auditTypes)
        let load = app.buttons["load-film"]
        scrollUp(app, until: load)
        XCTAssertTrue(load.isHittable)
        XCTAssertTrue(load.isEnabled)
        retainScreenshot(app, name: "Load-low-storage-command-accessibility-largest")
        try audit(app, name: "Load-low-storage-command-accessibility-largest", for: JournalFlowTests.auditTypes)
    }

    /// Loading while the warning shows still loads the Film, and its screen warns again above Open Camera.
    func testLoadingStillWorksAndTheFilmScreenWarnsBeforeOpenCamera() throws {
        try withLoadedDisposable(size: nil) { app, open, warning in
            XCTAssertTrue(warning.isHittable, "The warning is visible without scrolling")
            XCTAssertTrue(open.isHittable)
            XCTAssertTrue(open.isEnabled, "The warning stops nothing")
            XCTAssertLessThanOrEqual(warning.frame.maxY, open.frame.minY, "The warning comes before Open Camera")
            retainScreenshot(app, name: "Film-low-storage")
            try audit(app, name: "Film-low-storage", for: JournalFlowTests.auditTypes)
        }
    }

    /// At the largest text size the Film screen's warning fills the first screen, and Open Camera is reached by
    /// scrolling past it.
    func testFilmScreenWarningAtTheLargestTextSizeHidesNoControl() throws {
        try withLoadedDisposable(size: "UICTContentSizeCategoryAccessibilityXXXL") { app, open, warning in
            scrollUp(app, until: warning)
            retainScreenshot(app, name: "Film-low-storage-accessibility-largest")
            try audit(app, name: "Film-low-storage-accessibility-largest", for: JournalFlowTests.auditTypes)
            scrollUp(app, until: open)
            XCTAssertTrue(open.isHittable)
            XCTAssertTrue(open.isEnabled, "The warning stops nothing")
            XCTAssertLessThanOrEqual(warning.frame.maxY, open.frame.minY, "The warning comes before Open Camera")
            retainScreenshot(app, name: "Film-low-storage-command-accessibility-largest")
            try audit(app, name: "Film-low-storage-command-accessibility-largest", for: JournalFlowTests.auditTypes)
        }
    }

    /// Loads a Disposable Film with free space reading just under 2 GB, hands `check` its screen's Open Camera and
    /// warning, and deletes the Film afterwards.
    private func withLoadedDisposable(size: String?,
                                      _ check: (XCUIApplication, XCUIElement, XCUIElement) throws -> Void) throws {
        let app = configured(freeSpace: "1999999999", size: size, unlocked: true)
        // An earlier test can leave Camera declined, so Load Film asks afresh and a person allows it.
        app.resetAuthorizationStatus(for: .camera)
        let monitor = addUIInterruptionMonitor(withDescription: "Camera access request") { alert in
            let allow = alert.buttons["Allow"].firstMatch
            guard alert.label.localizedCaseInsensitiveContains("Camera"), allow.exists else { return false }
            allow.tap()
            return true
        }
        defer { removeUIInterruptionMonitor(monitor) }
        launchWithEmptyJournal(app)
        openDisposableLoadScreen(app)
        // Loads with the title Load Film suggests, so no keyboard covers the screen on a small iPhone.
        let field = app.textFields["film-title"]
        scrollUp(app, until: field)
        let title = try XCTUnwrap(field.value as? String)
        let load = app.buttons["load-film"]
        scrollUp(app, until: load)
        XCTAssertTrue(app.staticTexts["low-storage-warning"].exists)
        defer { deleteFilm(titled: title, app) }
        tapWhole(app, load)
        // The new Film opens on top of the Journal. The monitor runs only on an interaction made while the request is
        // showing, which can appear late.
        let actions = app.buttons["Film actions"]
        for _ in 0..<20 {
            if actions.exists { break }
            app.navigationBars.firstMatch.tap()
            _ = actions.waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(actions.exists, "The Film loads while the warning shows")
        XCTAssertTrue(load.waitForNonExistence(timeout: 5), "The Load screen closed")
        let warning = app.staticTexts["low-storage-warning"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertEqual(warning.label, Self.captureWarning)
        try check(app, app.buttons["Open Camera"], warning)
    }

    private func assertNoWarningOnLoadFilm(freeSpace: String) {
        let app = launch(freeSpace: freeSpace)
        openDisposableLoadScreen(app)
        let load = app.buttons["load-film"]
        // The warning's row sits just above Load Film, so the whole Form has been laid out once Load Film is reached.
        scrollUp(app, until: load)
        XCTAssertTrue(load.isHittable)
        XCTAssertFalse(app.staticTexts["low-storage-warning"].exists, "No warning with \(freeSpace) free")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2 GB")).firstMatch.exists)
    }

    private func launch(freeSpace: String, size: String? = nil) -> XCUIApplication {
        let app = configured(freeSpace: freeSpace, size: size)
        app.launch()
        return app
    }

    /// The app with its free-space reading set, behind the shipping gate unless a test loads a Film with the unlock.
    private func configured(freeSpace: String, size: String? = nil, unlocked: Bool = false) -> XCUIApplication {
        let app = unlocked ? XCUIApplication.pastIntroduction() : XCUIApplication.shippingGate()
        if unlocked { app.launchArguments += ["-ImmersiaDebugTestingUnlock", "YES"] }
        app.launchArguments += ["-ImmersiaDebugFreeSpace", freeSpace]
        if let size { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        return app
    }

    private func openDisposableLoadScreen(_ app: XCUIApplication) {
        openCameraCatalog(app)
        let camera = app.buttons["camera-disposable1990s"]
        chooseCamera("disposable1990s", app)
        // The screen is checked only once the tapped row has left the tree, after the push
        // (Evidence/NativeApp/push-audit-055.md).
        XCTAssertTrue(camera.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Disposable"].exists)
    }

    /// Keeps the screen as it is. Each audited pose is kept before its audit, whose text-resizing checks leave a
    /// scrolled list somewhere else.
    private func retainScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
