import XCTest

@MainActor
final class JournalFlowTests: ScreenTestCase {
    func testCatalogBrowsingDoesNotLoadFilmAndSettingsDiscloseRestore() throws {
        let app = XCUIApplication.shippingGate()
        launchWithEmptyJournal(app)
        try app.performAccessibilityAudit(for: Self.auditTypes)
        openCameraCatalog(app)
        XCTAssertTrue(app.navigationBars["Choose a Camera"].waitForExistence(timeout: 5))
        let cameraNames = [
            "disposable1990s": "Disposable",
            "instant1970s": "Instant",
            "mediumFormat6x6": "6×6",
            "super8HomeMovie": "Super 8",
            "cinema16mm": "16mm"
        ]
        for (id, name) in cameraNames {
            let row = app.buttons["camera-\(id)"]
            XCTAssertTrue(row.exists)
            XCTAssertTrue(row.label.contains(name), row.label)
            for oldName in ["1990s Disposable", "1970s Instant", "6×6 Medium Format", "1960s Super 8 Home Movie", "16mm Cinema"] {
                XCTAssertFalse(row.label.contains(oldName), row.label)
            }
        }
        let camera = app.buttons["camera-super8HomeMovie"]
        chooseCamera("super8HomeMovie", app)
        // Audit only once the outgoing camera row has left the tree, after the push (Evidence/NativeApp/push-audit-055.md).
        XCTAssertTrue(camera.waitForNonExistence(timeout: 5))
        // Assert the load screen's own capacity element; a bare capacity query also matched the
        // outgoing camera row mid-push (Evidence/NativeApp/qa13-measurement-049.md).
        XCTAssertTrue(app.staticTexts["Capacity, 3 minutes 20 seconds of film"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1960s home-movie camera")).firstMatch.exists)
        try audit(app, name: "Super8-load-default", for: Self.auditTypes)
        retainScreenshot(name: "Super8-load-default")
        // The Form is lazy and its Camera description is long enough that the command is below the first screen.
        scrollUp(app, until: app.buttons["load-film"])
        XCTAssertTrue(app.buttons["load-film"].exists)
        goBack(app, from: "Super 8", to: "Choose a Camera")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Your Journal begins here"].exists)
        app.buttons["Settings"].tap()
        // Storage and backup opens in place to its full words (A04).
        let storage = app.buttons["settings-Storage and backup"]
        for _ in 0..<6 where !storage.isHittable { app.swipeUp() }
        storage.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Restoring an older backup")).firstMatch.exists(within: 5))
        app.buttons["Done"].tap()
        app.buttons["Archive"].tap()
        XCTAssertTrue(app.staticTexts["No archived Films"].exists)
    }

    /// Every Camera's Load screen at the smallest text size, where the Film title field's text is shortest: 19 points,
    /// which the hit-region check reported as too small to tap until the field's frame became at least 44 points tall
    /// (Evidence/NativeApp/title-field-hit-area-056.md). Each audit waits until the tapped Camera row has left the
    /// tree, after the push, so the outgoing catalog is not audited. One test per Camera: all five in one test took
    /// 1 minute 24 seconds on CI and ran past the 3-minute allowance when the runner slowed to about half speed
    /// (run 37627486582), which the allowance counts as a failure (Evidence/NativeApp/ci-flakes-057.md).
    func testExtraSmallLoadScreenAuditDisposable() throws { try auditExtraSmallLoadScreen(id: "disposable1990s", name: "Disposable") }
    func testExtraSmallLoadScreenAuditInstant() throws { try auditExtraSmallLoadScreen(id: "instant1970s", name: "Instant") }
    func testExtraSmallLoadScreenAudit6x6() throws { try auditExtraSmallLoadScreen(id: "mediumFormat6x6", name: "6×6") }
    func testExtraSmallLoadScreenAuditSuper8() throws { try auditExtraSmallLoadScreen(id: "super8HomeMovie", name: "Super 8") }
    func testExtraSmallLoadScreenAudit16mm() throws { try auditExtraSmallLoadScreen(id: "cinema16mm", name: "16mm") }

    private func auditExtraSmallLoadScreen(id: String, name: String) throws {
        let app = XCUIApplication.shippingGate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXS"]
        app.launch()
        openCameraCatalog(app)
        let camera = app.buttons["camera-\(id)"]
        chooseCamera(id, app)
        XCTAssertTrue(camera.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars[name].exists)
        let field = app.textFields["film-title"]
        scrollUp(app, until: field)
        XCTAssertTrue(field.isHittable)
        try audit(app, name: "\(name)-load-extra-small", for: Self.auditTypes)
        retainScreenshot(name: "\(name)-load-extra-small")
        // The Journal's bar stays in the tree under the catalog sheet on smaller iPhones, so go back from this bar.
        goBack(app, from: name, to: "Choose a Camera")
    }

    func testLargestDynamicTypeCatalogAndLandscapeSettings() throws {
        let app = XCUIApplication.shippingGate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["start-film"].waitForExistence(timeout: 10))
        openCameraCatalog(app)
        XCTAssertTrue(app.navigationBars["Choose a Camera"].waitForExistence(timeout: 5))
        // Through `audit`, which runs the clipped-text check after the others: it shrinks the text in place, which swaps
        // the Cameras' column for the dial and back, and the contrast check run in the same pass on CI flagged the column
        // mid-swap (run 44932061664, Evidence/NativeApp/orbit-083.md).
        try audit(app, name: "Catalog-accessibility-largest", for: Self.auditTypes)
        retainScreenshot(name: "Catalog-accessibility-largest")
        let camera = app.buttons["camera-cinema16mm"]
        chooseCamera("cinema16mm", app)
        // The tap can return before the push ends, or even starts, while the outgoing camera rows are still in the tree
        // with sliding or zero-size frames. An audit that began then reported four "Hit area is too small" findings
        // without elements, so the audit waits until the camera row has left the tree (Evidence/NativeApp/push-audit-055.md).
        XCTAssertTrue(camera.waitForNonExistence(timeout: 5))
        // The load screen exposes its capacity as one "Capacity, 2 minutes 47 seconds of film" element. A bare
        // capacity query also matched the outgoing camera row mid-push, so it passed or failed with timing
        // (Evidence/NativeApp/qa13-measurement-049.md).
        XCTAssertTrue(app.staticTexts["Capacity, 2 minutes 47 seconds of film"].exists)
        try app.performAccessibilityAudit(for: Self.auditTypes)
        retainScreenshot(name: "16mm-load-accessibility-largest")
        // The two audits below, 16mm-title-accessibility-largest and 16mm-command-accessibility-largest, are taken with
        // the list scrolled down, so they leave out the clipped-text check: it shrinks and regrows the text in place, the
        // list jumps near its top, and the check then reported clipping with no element on a screen where nothing is
        // clipped. The audits at rest at the top of a screen keep it. ContentSizeTests still measures every text on this
        // screen at the largest size, never clipped (testSixteenMillimeterLoadScreenTextAtAccessibilityExtraExtraExtraLarge,
        // and testSuperEightLoadScreenTextAtAccessibilityExtraExtraExtraLarge for the rows the 16mm shares)
        // (Evidence/NativeApp/largest-text-load-audits-077.md).
        let scrolledAuditTypes = Self.auditTypes.subtracting(.textClipped)
        let title = app.staticTexts["film-title-heading"]
        scrollUpUntilWhole(app, title)
        XCTAssertTrue(title.isHittable)
        try audit(app, name: "16mm-title-accessibility-largest", for: scrolledAuditTypes)
        retainScreenshot(name: "16mm-title-accessibility-largest")
        let load = app.buttons["load-film"]
        // Until the whole command shows, not a sliver of it: a list that stopped short of the end had already passed the
        // gap the short drags below look for, and each one took it further away
        // (Evidence/NativeApp/largest-text-command-scroll-088.md).
        scrollUpUntilWhole(app, load)
        // At the end of the screen the text above Load Film can sit half under the navigation bar, where the contrast
        // check measures it against the bar. The screen moves back down in short drags, each shorter than the gap
        // between two rows, until the first text showing below the bar starts at or below the bar's bottom edge.
        let barBottom = app.navigationBars["16mm"].frame.maxY
        let windowBottom = app.windows.firstMatch.frame.maxY
        // The tops of the text and controls showing below the bar.
        func tops(_ element: XCUIElementSnapshot) -> [CGFloat] {
            let own = [.staticText, .button, .textField].contains(element.elementType) && element.frame.maxY > barBottom
                && element.frame.minY < windowBottom ? [element.frame.minY] : []
            return own + element.children.flatMap(tops)
        }
        let firstRowClearsBar = {
            ((try? app.snapshot()).map(tops) ?? []).min().map { $0 >= barBottom } ?? false
        }
        scrollUp(app, by: -30, until: firstRowClearsBar)
        XCTAssertTrue(firstRowClearsBar(), "Text still sat under the 16mm navigation bar")
        XCTAssertTrue(load.isHittable)
        try audit(app, name: "16mm-command-accessibility-largest", for: scrolledAuditTypes)
        retainScreenshot(name: "16mm-command-accessibility-largest")
        goBack(app, from: "16mm", to: "Choose a Camera")
        app.buttons["Cancel"].tap()
        app.buttons["Settings"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit(for: Self.auditTypes)
        retainScreenshot(name: "Settings-landscape-accessibility-largest")
    }

    /// Settings and the subscription screen each link to the privacy policy and the terms, which Apple asks of an app that
    /// sells a subscription (App Review guidelines 3.1.2 and 5.1.1).
    func testSettingsAndTheSubscriptionScreenLinkToThePrivacyPolicyAndTheTerms() {
        let app = XCUIApplication.shippingGate()
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for page in ["Privacy policy", "Terms of use"] {
            scrollUpUntilWhole(app, pageLink(page, app))
            XCTAssertTrue(pageLink(page, app).isHittable, "Settings links to the \(page)")
        }
        let subscription = app.buttons["Subscription"]
        scrollUpUntilWhole(app, subscription)
        tapWhole(app, subscription)
        XCTAssertTrue(app.navigationBars["Subscription"].waitForExistence(timeout: 5))
        for page in ["Privacy policy", "Terms of use"] {
            scrollUpUntilWhole(app, pageLink(page, app))
            XCTAssertTrue(pageLink(page, app).isHittable, "The subscription screen links to the \(page)")
            XCTAssertGreaterThanOrEqual(pageLink(page, app).frame.height, 44, "The link to the \(page) takes a tap over 44 points")
        }
        retainScreenshot(name: "Subscription-legal-links")
    }

    /// At an accessibility text size a press on Start a Film longer than about 0.15 s brings up the Large Content Viewer,
    /// and lifting the finger over the button opens the catalog, as lifting it over a UIKit control acts on that control
    /// (Evidence/NativeApp/large-content-viewer-lift-090.md, which also has the CI run where a tap read late did nothing).
    func testStartAFilmHeldAtAnAccessibilitySizeOpensTheCatalogOnLift() throws {
        let app = XCUIApplication.shippingGate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL"]
        launchWithEmptyJournal(app)
        app.buttons["start-film"].press(forDuration: 1)
        XCTAssertTrue(app.navigationBars["Choose a Camera"].waitForExistence(timeout: 30),
                      "The Camera catalog did not open when the finger lifted from a 1-second press on Start a Film")
    }

    func testDeniedCameraAtLoadFilmLoadsNothingAndPointsToSettings() throws {
        let app = XCUIApplication.shippingGate()
        app.resetAuthorizationStatus(for: .camera)
        launchWithEmptyJournal(app)
        openCameraCatalog(app)
        XCTAssertTrue(app.navigationBars["Choose a Camera"].waitForExistence(timeout: 5))
        chooseCamera("disposable1990s", app)
        let load = app.buttons["load-film"]
        scrollUpUntilWhole(app, load)

        // Answer the actual system Camera request as a person declining it. Without this
        // monitor, XCTest's own alert handling would allow access.
        var declined = false
        let monitor = addUIInterruptionMonitor(withDescription: "Camera access request") { alert in
            let deny = alert.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Don")).firstMatch
            guard alert.label.localizedCaseInsensitiveContains("Camera"), deny.exists else { return false }
            deny.tap()
            declined = true
            return true
        }
        defer { removeUIInterruptionMonitor(monitor) }
        load.tap()
        let denied = app.staticTexts["Camera access is off. No Film was loaded. Allow Camera in iPhone Settings."]
        // The monitor runs only on an interaction made while the request is showing, which can appear late.
        for _ in 0..<20 where !denied.exists {
            app.navigationBars.firstMatch.tap()
            _ = denied.waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(denied.exists)
        XCTAssertTrue(declined, "Load Film must ask for Camera access")
        retainScreenshot(name: "Load-camera-denied")
        XCTAssertFalse(app.alerts.firstMatch.exists)

        goBack(app, from: "Disposable", to: "Choose a Camera")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Your Journal begins here"].waitForExistence(timeout: 5))
        app.buttons["Settings"].tap()
        // Form rows combine the label and value into one accessibility element.
        let camera = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Camera, ")).firstMatch
        for _ in 0..<8 where !camera.exists { app.swipeUp() }
        XCTAssertEqual(camera.label, "Camera, Off", "Settings reports the declined Camera access")
        retainScreenshot(name: "Settings-camera-denied")
    }

    /// Every audit type except Dynamic Type, for every audit. Xcode's Dynamic Type check grows the text in place and
    /// flagged correctly resizing text from run to run: rows of the lazy Load Film Form, scrolled or not
    /// (Evidence/NativeApp/qa13-audit-exceptions-052.md), and later the 16mm Load screen at its top and the empty
    /// Journal (Evidence/NativeApp/scroll-indicator-drag-053.md). `ContentSizeTests` instead measures every text
    /// element on the audited screens at all twelve sizes.
    static let auditTypes = XCUIAccessibilityAuditType.all.subtracting(.dynamicType)

    private func retainScreenshot(name: String) {
        let attachment = XCTAttachment(image: XCUIScreen.main.uprightScreenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
