import XCTest

@MainActor
extension XCTestCase {
    /// Opens the app as a fresh install with no Films does, on the introduction (PRD 2.1 FR-02): on an empty Journal, the
    /// argument stands over any record an earlier launch left, and the app writes its own record beneath it.
    func launchFirst(_ arguments: [String] = []) -> XCUIApplication {
        let journal = XCUIApplication.shippingGate()
        launchWithEmptyJournal(journal)
        journal.terminate()
        let app = XCUIApplication()
        app.launchArguments += ["-ImmersiaIntroductionSeen", "NO", "-ImmersiaDebugTestingUnlock", "NO"] + arguments
        app.launch()
        return app
    }
}

/// The introduction a first launch shows (the captain's choice of 2026-12-13, "One slow frame"; PRD 2.1 FR-02).
@MainActor
final class IntroductionUITests: ScreenTestCase {
    /// A launch after an introduction's, without its argument: it reads what the app itself wrote.
    private func later(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ImmersiaDebugTestingUnlock", "NO"] + arguments
        return app
    }

    private func assertIntroduction(_ app: XCUIApplication, _ message: String) {
        XCTAssertTrue(app.staticTexts["Your journal begins here."].exists(within: 15), message)
        XCTAssertFalse(app.buttons["start-film"].exists, message)
    }

    private func assertJournal(_ app: XCUIApplication, _ message: String) {
        XCTAssertTrue(app.buttons["start-film"].exists(within: 15), message)
        XCTAssertFalse(app.staticTexts["Your journal begins here."].exists, message)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testAFirstLaunchShowsTheIntroductionOnceAndSkipOpensTheFilmJournal() {
        var app = launchFirst()
        assertIntroduction(app, "A first launch with no Films opens the introduction")
        // Left halfway by closing the app, it does not come back.
        app.terminate()
        app = later()
        app.launch()
        assertJournal(app, "A second launch opens the Film Journal")
        app.terminate()

        app = launchFirst()
        assertIntroduction(app, "A first launch with no Films opens the introduction")
        app.buttons["introduction-leave"].tap()
        assertJournal(app, "Skip opens the Film Journal")
        XCTAssertTrue(app.staticTexts["Your Journal begins here"].exists, "Nothing was added to the Journal")
    }

    func testThePracticePictureDevelopsOnItsOwnAndLeadsToTheLastCameraSeen() {
        let app = launchFirst()
        assertIntroduction(app, "A first launch with no Films opens the introduction")
        app.buttons["introduction-begin"].tap()
        XCTAssertTrue(app.staticTexts["Every exposure is intentional."].exists(within: 5))
        XCTAssertTrue(app.staticTexts["A sample scene. Your camera is off."].exists)
        app.buttons["introduction-shutter"].tap()
        XCTAssertTrue(app.staticTexts["Your picture is sealed"].exists(within: 5))
        app.buttons["introduction-develop"].tap()
        let developing = app.staticTexts["introduction-developing"]
        XCTAssertTrue(developing.exists(within: 3))
        XCTAssertFalse(app.buttons["introduction-leave"].exists, "Development is waited for")
        let print = app.images["introduction-print"]
        XCTAssertTrue(print.waitForExistence(timeout: 15), "The print shows by itself")
        XCTAssertEqual(print.label, "Your practice picture, 6×6 in color")
        keep(app, "Introduction-print")

        let superEight = app.buttons["introduction-super-8"]
        superEight.tap()
        XCTAssertTrue(superEight.isSelected)
        XCTAssertEqual(print.label, "Your practice picture, Super 8")
        app.buttons["introduction-choose"].tap()
        XCTAssertTrue(app.navigationBars["Choose a Camera"].exists(within: 10))
        XCTAssertTrue(app.buttons["camera-super8HomeMovie"].isSelected, "It opens on the Camera of the last look")
        app.buttons["Cancel"].tap()
        assertJournal(app, "The Film Journal is under the catalog")
        XCTAssertTrue(app.staticTexts["Your Journal begins here"].exists(within: 5), "The practice picture is no Film")

        openCameraCatalog(app)
        XCTAssertTrue(app.buttons["camera-disposable1990s"].isSelected, "Start a Film still opens on the Disposable")
    }

    /// Each step the person acts on, held to the checks the Journal's screens pass.
    func testEachStepPassesTheAccessibilityAudit() throws {
        let app = launchFirst()
        for (step, words, action) in [("opening", "Your journal begins here.", "introduction-begin"),
                                      ("practice", "Every exposure is intentional.", "introduction-shutter"),
                                      ("sealed", "Your picture is sealed", "introduction-develop"),
                                      ("print", "6×6 in color", "introduction-choose")] {
            XCTAssertTrue(app.staticTexts[words].waitForExistence(timeout: 20), step)
            // The print comes up over 1.2 seconds, and the other steps fade in.
            Thread.sleep(forTimeInterval: 1.5)
            try audit(app, name: "Introduction-\(step)", for: JournalFlowTests.auditTypes)
            app.buttons[action].tap()
        }
    }

    func testAnIPhoneWithAFilmNeverShowsItAndSettingsShowsItAgain() {
        let monitor = addUIInterruptionMonitor(withDescription: "Camera request") { alert in
            // iOS 27 can report the button twice, one inside the other.
            let allow = alert.buttons["Allow"].firstMatch
            guard allow.exists else { return false }
            allow.tap()
            return true
        }
        defer { removeUIInterruptionMonitor(monitor) }
        let unlocked = XCUIApplication.pastIntroduction()
        unlocked.launchArguments += ["-ImmersiaDebugTestingUnlock", "YES", "-KeyboardAutocorrection", "NO"]
        launchWithEmptyJournal(unlocked)
        let title = "Introduction Film"
        defer { deleteFilm(titled: title, XCUIApplication.pastIntroduction()) }
        openCameraCatalog(unlocked)
        chooseCamera("disposable1990s", unlocked)
        enterFilmTitle(title, unlocked)
        tapWhole(unlocked, unlocked.buttons["load-film"])
        // The monitor runs only on an interaction made while the request is showing, which can appear late.
        let actions = unlocked.buttons["Film actions"]
        for _ in 0..<20 where !actions.exists {
            unlocked.navigationBars.firstMatch.tap()
            _ = actions.waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(actions.exists, "The Film is loaded")
        unlocked.terminate()

        let app = later(["-ImmersiaIntroductionSeen", "NO"])
        app.launch()
        assertJournal(app, "An iPhone that has a Film opens the Film Journal")
        let film = app.buttons["journal-film"]
        XCTAssertTrue(film.exists)
        let before = film.label

        app.buttons["Settings"].tap()
        let again = app.buttons["show-introduction"]
        tapWhole(app, again)
        assertIntroduction(app, "Settings shows the introduction again")
        XCTAssertTrue(app.navigationBars["Settings"].isGone(within: 5))
        app.buttons["introduction-leave"].tap()
        assertJournal(app, "Skip opens the Film Journal")
        XCTAssertEqual(app.buttons.matching(identifier: "journal-film").count, 1)
        XCTAssertEqual(film.label, before, "The Film is as it was")
    }

    func testALaunchFromAJoinLinkOpensTheJoinConfirmationInstead() {
        let server = ["-ImmersiaDebugHosting", "signedOut", "-ImmersiaDebugGroupFilm", "none"]
        var app = launchFirst(server + ["-ImmersiaDebugJoinLink", "https://join.immersia.test/j/OpenEventCodeForTests0"])
        XCTAssertTrue(app.staticTexts["join-title"].exists(within: 15), "The link opens the Join Confirmation")
        app.buttons["Cancel"].tap()
        assertJournal(app, "The Film Journal is under the Join Confirmation")
        app.terminate()
        app = later(server)
        app.launch()
        assertJournal(app, "The launch after a join link opens the Film Journal")
    }

    /// The captain, 2026-12-13: "too wordy". Load Film keeps each Camera's look and reveal line in full.
    func testChooseACameraSaysOneLineAboutEachCamera() {
        let app = XCUIApplication.shippingGate()
        app.launch()
        openCameraCatalog(app)
        for (camera, line) in [("disposable1990s", "1990s disposable camera"), ("instant1970s", "1970s instant camera"),
                               ("mediumFormat6x6", "Borderless square picture"), ("super8HomeMovie", "1960s home-movie camera"),
                               ("cinema16mm", "Visible grain and soft dark edges")] {
            app.buttons["camera-\(camera)"].tap()
            XCTAssertEqual(app.staticTexts["camera-line"].label, line)
        }
        app.buttons["camera-mediumFormat6x6"].tap()
        let reveal = app.staticTexts["Sealed until Development"]
        XCTAssertFalse(reveal.exists, "No line about when the pictures show")
        app.buttons["choose-camera"].tap()
        XCTAssertTrue(reveal.exists(within: 10), "Load Film still says it")
        XCTAssertTrue(app.staticTexts["Color: natural, warm color, very fine grain and gentle contrast"].exists)
    }
}
