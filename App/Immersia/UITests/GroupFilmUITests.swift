import XCTest

/// Group Films in the full app (v2 Stage 2), against the Debug-only stand-in for the server's event functions
/// (`DebugGroupFilms.swift`), so no real service is reached: the Host loads a Group Film and gets its link and QR code at
/// once; a guest opens the link and joins with only a name and one tap, never asked to sign in; and the revealed album
/// shows its pictures in order with a numbered gap, each with its shooter's name in its details. The server's own rules
/// are held by Backend/tests; the whole event on real iPhones is section S of Evidence/NativeApp/manual-validation.md.
@MainActor
final class GroupFilmUITests: ScreenTestCase {
    private func app(hosting: String, scenario: String = "open", link: String? = nil) -> XCUIApplication {
        // Joining and Load Film ask once to allow "Your Film is ready"; declining blocks nothing (V2-FR-70).
        addUIInterruptionMonitor(withDescription: "Notifications") { alert in
            guard alert.buttons["Don’t Allow"].exists else { return false }
            alert.buttons["Don’t Allow"].tap()
            return true
        }
        let app = XCUIApplication.pastIntroduction()
        app.launchArguments += ["-ImmersiaDebugHosting", hosting, "-ImmersiaDebugGroupFilm", scenario,
                                "-KeyboardAutocorrection", "NO"]
        if let link { app.launchArguments += ["-ImmersiaDebugJoinLink", link] }
        return app
    }

    /// Support blocked this person (V2-FR-58): a link, an event they are in, hosting and the Account each say so, with the
    /// number to quote, and the Account can still be left or deleted.
    func testABlockedPersonIsToldWhereverTheyWouldHostJoinOrOpenAnEvent() {
        let app = app(hosting: "blocked", scenario: "blocked", link: "https://join.immersia.test/j/OpenEventCodeForTests0")
        app.launch()
        let number = app.staticTexts["block-number"]
        XCTAssertTrue(number.exists(within: 10), "The link says the person is blocked")
        XCTAssertEqual(number.label, "Block number K 7 M W 4 Q X D")
        XCTAssertFalse(app.buttons["join-take-roll"].exists)
        keep(app, "Blocked-link")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(number.isGone(within: 5))

        let event = app.buttons["journal-group-film"]
        XCTAssertTrue(event.exists(within: 5), "The event stays in the Film Library")
        tapWhole(app, event)
        XCTAssertTrue(number.exists(within: 10))
        XCTAssertTrue(app.descendants(matching: .any)["blocked-waiting"].exists(within: 10), "What waits stays on the iPhone")
        XCTAssertFalse(app.buttons["group-open-camera"].exists)
        keep(app, "Blocked-event")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(number.isGone(within: 5))

        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        XCTAssertTrue(number.exists(within: 10), "Hosting says so in place of Load Film")
        XCTAssertFalse(app.textFields["group-title"].exists)
        keep(app, "Blocked-hosting")
        app.terminate()

        app.launchArguments.removeLast(2)
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(number.exists(within: 10), "Settings says the Account is closed")
        XCTAssertTrue(app.buttons["delete-account"].exists)
        XCTAssertFalse(app.buttons["account-rolls"].exists)
        scrollUpUntilWhole(app, app.buttons["sign-out"])
        keep(app, "Blocked-settings")
    }

    func testAHostLoadsAGroupFilmAndGetsItsLinkAndQRCodeAtOnce() {
        let app = app(hosting: "signedIn")
        app.launch()
        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        let title = app.textFields["group-title"]
        XCTAssertTrue(title.exists(within: 10), "A signed-in Host goes straight to Load Film")
        title.tap()
        title.typeText("Garden Party")
        XCTAssertTrue(app.buttons["group-camera-6x6"].exists)
        XCTAssertTrue(app.buttons["group-camera-instant"].exists)
        keep(app, "GroupFilm-load")
        let load = app.buttons["group-load"]
        scrollUpUntilWhole(app, load)
        tapWhole(app, load)
        let confirm = app.buttons.matching(identifier: "confirm-group-load").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'cannot change after Load Film'")).firstMatch.exists)
        XCTAssertTrue(says("Each picture is checked on your iPhone for nudity before it is sent.", in: app), "The Host is told of the check (V2-FR-13)")
        keep(app, "GroupFilm-load-confirm")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["group-event-title"].exists(within: 10), "Load Film opens the event's page")
        XCTAssertTrue(app.images["group-qr"].exists(within: 5), "The QR code shows at once")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'https://join.immersia.test/j/'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["group-roll-counts"].exists(within: 5))
        keep(app, "GroupFilm-host-page")
    }

    /// The TestFlight report of 2026-12-31: Load Film stayed off. The End Time's picker showed an allowed time while the
    /// app held one past the 7 days, or before the opening.
    func testLoadFilmStaysOnWhenTheOpeningMoves() {
        let app = app(hosting: "signedIn")
        openLoadFilm(app, title: "NYE2026")
        let load = app.buttons["group-load"], later = app.switches["group-starts-later"]
        scrollUpUntilWhole(app, later)
        XCTAssertTrue(load.isEnabled)
        flip(later)
        XCTAssertTrue(app.datePickers["group-start-time"].exists(within: 5))
        XCTAssertTrue(load.isEnabled, "Load Film stays on once the event opens later")
        flip(later)
        XCTAssertTrue(app.datePickers["group-start-time"].isGone(within: 5))
        scrollUpUntilWhole(app, load)
        keep(app, "GroupFilm-open-later-on-and-off")
        XCTAssertTrue(load.isEnabled, "Load Film stays on once the event opens at once again")
        flip(later)
        pick(daysFromNow: 10, in: app.datePickers["group-start-time"], under: "Group Film", app)
        scrollUpUntilWhole(app, load)
        keep(app, "GroupFilm-start-time-moved")
        XCTAssertTrue(load.isEnabled, "Load Film stays on once the Start Time is after the End Time that was set")
    }

    /// The same report: Preview opened an empty sheet for every Camera (V2-FR-10).
    func testEachCamerasPreviewShowsItsPictures() {
        let app = app(hosting: "signedIn")
        openLoadFilm(app)
        for (camera, pictures) in [("Disposable", ["Disposable"]), ("6×6", ["6×6 in color", "6×6 in black and white"]), ("Instant", ["Instant"])] {
            app.buttons["Camera Preview of the \(camera)"].tap()
            XCTAssertTrue(app.navigationBars[camera].exists(within: 10))
            for picture in pictures { XCTAssertTrue(app.images[picture].exists(within: 10), "\(camera)'s Preview shows \(picture)") }
            keep(app, "GroupFilm-preview-\(camera)")
            app.buttons["Done"].tap()
            XCTAssertTrue(app.navigationBars[camera].isGone(within: 5))
        }
    }

    /// The Times has Load Film's limit (V2-FR-12): it offers no End Time more than 7 days after the opening, which the
    /// server refuses.
    func testTheTimesOfferNoEndTimeMoreThan7DaysAfterTheOpening() {
        let app = app(hosting: "signedIn")
        openLoadFilm(app, title: "NYE2026")
        openTheTimes(app)
        let picker = app.datePickers["group-times-end"]
        picker.buttons.element(boundBy: 1).tap()
        let last = day(7, app), next = day(8, app)
        XCTAssertTrue(last.exists)
        keep(app, "GroupFilm-times-end-calendar")
        XCTAssertTrue(last.isEnabled, "7 days after the opening is allowed")
        XCTAssertFalse(next.isEnabled, "8 days after the opening is not")
    }

    /// In The Times too the End Time goes with a Start Time moved past it, so what the Host saves is what they read.
    func testTheTimesSaveAStartTimeMovedPastTheEndTime() {
        let app = app(hosting: "signedIn")
        openLoadFilm(app, title: "NYE2026")
        let later = app.switches["group-starts-later"]
        scrollUpUntilWhole(app, later)
        flip(later)
        openTheTimes(app)
        pick(daysFromNow: 10, in: app.datePickers["group-times-start"], under: "The Times", app)
        keep(app, "GroupFilm-times-start-moved")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["The Times"].isGone(within: 10), "The server takes the times on the screen")
    }

    /// Opens Load Film for a Group Film as a signed-in Host, and types the title, closing the keyboard after it.
    private func openLoadFilm(_ app: XCUIApplication, title: String? = nil) {
        app.launch()
        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        let field = app.textFields["group-title"]
        XCTAssertTrue(field.exists(within: 10), "A signed-in Host goes straight to Load Film")
        guard let title else { return }
        field.tap()
        field.typeText(title + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.isGone(within: 5))
    }

    /// Loads the Film as it is set and opens The Times from the event's page.
    private func openTheTimes(_ app: XCUIApplication) {
        tapWhole(app, app.buttons["group-load"])
        let confirm = app.buttons.matching(identifier: "confirm-group-load").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["group-event-title"].exists(within: 10))
        let change = app.buttons["Change the Times"]
        scrollUp(app) { change.exists }
        tapWhole(app, change)
        XCTAssertTrue(app.navigationBars["The Times"].exists(within: 10))
    }

    private func flip(_ toggle: XCUIElement) {
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.flipSwitch() : toggle.flipSwitch()
    }

    /// Picks the day in the picker's calendar, then closes the calendar with a tap on the title of the screen's bar,
    /// which does nothing itself.
    private func pick(daysFromNow days: Int, in picker: XCUIElement, under bar: String, _ app: XCUIApplication) {
        picker.buttons.element(boundBy: 1).tap()
        let wanted = day(days, app)
        XCTAssertTrue(wanted.exists)
        wanted.tap()
        app.navigationBars[bar].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(wanted.isGone(within: 5), "The calendar closes")
    }

    /// A day of the calendar that is open, turned to the day's month.
    private func day(_ days: Int, _ app: XCUIApplication) -> XCUIElement {
        let names = DateFormatter()
        names.locale = Locale(identifier: "en_US")
        names.dateFormat = "EEEE, MMMM d"
        let date = names.string(from: Calendar.current.date(byAdding: .day, value: days, to: .now)!)
        // "Friday, January 1" also begins "Friday, January 15".
        let day = app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*\(date)(\\D.*)?")).firstMatch
        if !day.exists(within: 2) { app.buttons.matching(NSPredicate(format: "label ==[c] 'Next Month'")).firstMatch.tap() }
        _ = day.exists(within: 5)
        return day
    }

    /// The view-only web album's switch (v2 Stage 3, V2-FR-47): absent before the reveal, off after it until the Host
    /// turns it on, and it says that anyone with the link can then see the pictures.
    func testTheHostSwitchesTheWebAlbumOnAfterTheRevealAndOffAgain() {
        let app = app(hosting: "signedIn")
        app.launch()
        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        let title = app.textFields["group-title"]
        XCTAssertTrue(title.exists(within: 10))
        title.tap()
        title.typeText("Garden Party")
        let load = app.buttons["group-load"]
        scrollUpUntilWhole(app, load)
        tapWhole(app, load)
        let confirm = app.buttons.matching(identifier: "confirm-group-load").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["group-event-title"].exists(within: 10))
        XCTAssertFalse(app.switches["group-web-album"].exists, "Before the reveal there is no album to share")
        // Ending early reveals the album at once (V2-FR-40).
        let end = app.buttons["group-end-early"]
        scrollUpUntilWhole(app, end)
        tapWhole(app, end)
        let confirmEnd = app.buttons.matching(identifier: "confirm-end-early").firstMatch
        XCTAssertTrue(confirmEnd.exists(within: 5))
        confirmEnd.tap()
        let webAlbum = app.switches["group-web-album"]
        scrollUp(app) { webAlbum.exists }
        XCTAssertTrue(webAlbum.exists(within: 10), "After the reveal the Host can share the album on the web")
        scrollUpUntilWhole(app, webAlbum)
        XCTAssertEqual(webAlbum.value as? String, "0", "Off unless the Host turns it on")
        let note = app.staticTexts["group-web-album-note"]
        XCTAssertTrue(note.label.hasPrefix("Off: the pictures are seen only by the people who joined."), note.label)
        webAlbum.switches.firstMatch.exists ? webAlbum.switches.firstMatch.flipSwitch() : webAlbum.flipSwitch()
        let on = NSPredicate(format: "label BEGINSWITH %@", "Anyone with the event's link can see and save the pictures on the web")
        XCTAssertTrue(app.staticTexts.matching(on).firstMatch.exists(within: 10), "The switch says who can see the album")
        XCTAssertEqual(webAlbum.value as? String, "1")
        keep(app, "GroupFilm-web-album-on")
        webAlbum.switches.firstMatch.exists ? webAlbum.switches.firstMatch.flipSwitch() : webAlbum.flipSwitch()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Off: the pictures are seen only")).firstMatch.exists(within: 10))
        XCTAssertEqual(webAlbum.value as? String, "0")
    }

    func testAGuestJoinsByTheLinkWithANameAndOneTapAndIsNeverAskedToSignIn() {
        let app = app(hosting: "signedOut", link: "https://join.immersia.test/j/OpenEventCodeForTests0")
        app.launch()
        XCTAssertTrue(app.staticTexts["join-title"].exists(within: 15), "The link opens the Join Confirmation")
        XCTAssertTrue(app.staticTexts["Hosted by Maya"].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Disposable, 27 exposures'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Every picture stays sealed'")).firstMatch.exists)
        XCTAssertTrue(says("Each picture is checked on your iPhone for nudity before it is sent.", in: app), "A guest is told of the check before joining")
        XCTAssertFalse(app.staticTexts["Sign in to host"].exists)
        keep(app, "GroupFilm-join-confirmation")
        let name = app.textFields["join-name"]
        name.tap()
        name.typeText("Jo")
        app.buttons["join-take-roll"].tap()
        XCTAssertTrue(app.staticTexts["group-event-title"].exists(within: 10), "Joining opens the event's page")
        XCTAssertTrue(app.staticTexts["27 of 27 exposures left"].exists(within: 5))
        XCTAssertTrue(app.buttons["group-open-camera"].exists)
        XCTAssertFalse(app.staticTexts["Hosting needs an Account"].exists)
        keep(app, "GroupFilm-guest-page")
    }

    /// Every picture also keeps to a square of its own whatever its shape, with its number and its tap area on it
    /// (Evidence/NativeApp/album-squares-162.md): picture 4 is upright, and 1 and 2 are wide.
    func testTheRevealedAlbumShowsEveryPictureInOrderWithANumberedGap() throws {
        let app = app(hosting: "signedOut", scenario: "revealed")
        app.launch()
        let row = app.buttons.matching(identifier: "journal-group-film").element(boundBy: 0)
        XCTAssertTrue(row.exists(within: 10))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sam’s Birthday' OR label BEGINSWITH \"Sam's Birthday\"")).firstMatch.tap()
        // The squares are measured, and the page moves until its push has ended (Evidence/NativeApp/push-audit-055.md).
        XCTAssertTrue(row.waitForNonExistence(timeout: 10), "The event's page covers the Journal")
        let pictures = app.buttons.matching(identifier: "group-album-picture")
        XCTAssertTrue(pictures.firstMatch.exists(within: 10))
        XCTAssertEqual(pictures.count, 3)
        XCTAssertTrue(app.descendants(matching: .any)["group-album-gap"].exists)
        let squares = try assertEachPictureIsOnItsOwnSquare(pictures, of: app)
        keep(app, "GroupFilm-album")
        // The corner of picture 1 that picture 2 reaches past its square's side and picture 4 past its top.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: squares[0].maxX - 4, dy: squares[0].maxY - 4)).tap()
        XCTAssertTrue(app.navigationBars["Picture 1"].exists(within: 5), "A tap on picture 1's square opens picture 1")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["group-picture-name"].isGone(within: 5))
        app.buttons["Picture 2, by Jo"].tap()
        XCTAssertTrue(app.staticTexts["group-picture-name"].exists(within: 5))
        XCTAssertTrue(app.buttons["group-picture-remove"].exists, "A guest removes their own picture")
        keep(app, "GroupFilm-picture")
    }

    /// Two pictures are taken and the check holds one of them back (V2-FR-75, ADR 0041): the event's page says so to the
    /// person who took it, in the words the captain approved, and shows no picture before the reveal.
    func testAPictureHeldBackIsToldToThePersonWhoTookItAndNotShownBeforeTheReveal() {
        let app = app(hosting: "signedOut", scenario: "held")
        app.launch()
        openGroupFilm(app)
        let note = app.descendants(matching: .any)["group-held-note"].firstMatch
        XCTAssertTrue(note.exists(within: 30))
        XCTAssertTrue(note.label.contains("One picture was held back from the album. The check on this iPhone found it may show nudity. "
            + "The check can be wrong, so you can see and save the picture here after the reveal."), note.label)
        let count = app.staticTexts["group-upload-count"]
        scrollUp(app, until: count)
        XCTAssertTrue(app.staticTexts["1 sent, 1 held back"].exists(within: 10), count.label)
        XCTAssertFalse(app.images["group-held-picture"].exists, "Nobody sees a picture before the reveal")
        XCTAssertFalse(app.staticTexts["Held back"].exists)
        keep(app, "GroupFilm-held")
    }

    /// After the reveal the person who took a picture held back sees it below the album, saves it to Photos and deletes it
    /// (V2-FR-75). The album itself has no more pictures than the server has.
    func testAPictureHeldBackCanBeSeenSavedAndDeletedAfterTheReveal() {
        let app = app(hosting: "signedOut", scenario: "revealed-held")
        app.launch()
        openGroupFilm(app)
        let picture = app.images["group-held-picture"], save = app.buttons["group-held-save"], delete = app.buttons["group-held-delete"]
        XCTAssertEqual(app.buttons.matching(identifier: "group-album-picture").count, 3, "The album is the server's")
        XCTAssertTrue(picture.exists(within: 30))
        scrollUpUntilWhole(app, delete)
        XCTAssertTrue(app.staticTexts["Only you can see this picture. It is on this iPhone alone and is not in the album."].exists)
        XCTAssertTrue(app.staticTexts["It goes from this iPhone when the album ends."].exists)
        keep(app, "GroupFilm-held-after-the-reveal")
        tapWhole(app, save)
        // iOS asks the first time whether pictures may be added.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(app.buttons["Saved to Photos, held picture"].exists(within: 20))
        tapWhole(app, delete)
        let confirm = app.buttons.matching(identifier: "confirm-delete-held").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        keep(app, "GroupFilm-held-delete")
        confirm.tap()
        XCTAssertTrue(picture.isGone(within: 10))
        XCTAssertTrue(app.staticTexts["Held back"].isGone(within: 5), "Nothing is left to hold")
        XCTAssertEqual(app.buttons.matching(identifier: "group-album-picture").count, 3, "The album keeps its pictures")
    }

    /// Of several pictures held back, what is true of each is said once, above them, and each has its own two buttons. With
    /// one left it is said beside the picture, as for one alone.
    func testWhatIsTrueOfSeveralPicturesHeldBackIsSaidOnce() {
        let app = app(hosting: "signedOut", scenario: "revealed-two-held")
        app.launch()
        openGroupFilm(app)
        let pictures = app.images.matching(identifier: "group-held-picture"), delete = app.buttons["Delete, held picture 2 of 2"]
        XCTAssertTrue(pictures.element(boundBy: 1).exists(within: 30))
        scrollUpUntilWhole(app, delete)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Only you can see")).count, 1)
        XCTAssertTrue(app.staticTexts["Only you can see these pictures. They are on this iPhone alone and are not in the album."].exists)
        XCTAssertTrue(app.buttons["Save to Photos, held picture 1 of 2"].exists)
        keep(app, "GroupFilm-two-held-after-the-reveal")
        tapWhole(app, delete)
        let confirm = app.buttons.matching(identifier: "confirm-delete-held").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Only you can see this picture. It is on this iPhone alone and is not in the album."].exists(within: 10))
        XCTAssertEqual(pictures.count, 1)
    }

    /// The model's license asks that its notice comes with the app, where a person can read it.
    func testTheCheckModelsLicenseIsInSettings() {
        let app = app(hosting: "signedOut")
        app.launch()
        app.buttons["Settings"].tap()
        let row = app.buttons["settings-Licenses"]
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
        scrollUpUntilWhole(app, row)
        tapWhole(app, row)
        let license = app.staticTexts["picture-check-license"]
        XCTAssertTrue(license.exists(within: 5))
        XCTAssertTrue(license.label.contains("Redistribution and use in source and binary forms"), license.label)
        XCTAssertTrue(license.label.contains("Yahoo"), license.label)
        keep(app, "Settings-licenses")
    }

    private func says(_ words: String, in app: XCUIApplication) -> Bool {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.exists
    }

    /// Opens the one Group Film in the Journal, and waits until its page covers it.
    private func openGroupFilm(_ app: XCUIApplication) {
        let row = app.buttons.matching(identifier: "journal-group-film").firstMatch
        XCTAssertTrue(row.exists(within: 15))
        row.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10), "The event's page covers the Journal")
    }

    /// The album as drawn: the pictures' squares are as large as each other and inside the window, each shows its own
    /// picture out to its corners with its number standing out from it, and the space between them is empty. Returns the
    /// squares.
    private func assertEachPictureIsOnItsOwnSquare(_ pictures: XCUIElementQuery, of app: XCUIApplication) throws -> [CGRect] {
        // The pictures come one after another, and on iOS 26.5 a button's frame is its number's alone until its own has,
        // narrower than the grid's narrowest column (104 points). So squares and screen are read again, together, until
        // all have.
        func read() throws -> (squares: [CGRect], screen: Drawn) {
            (pictures.allElementsBoundByIndex.map(\.frame), try Drawn(app.screenshot()))
        }
        var (squares, screen) = try read()
        for _ in 0..<20 where squares.contains(where: { $0.width < 104 || screen.brightness(at: CGPoint(x: $0.midX, y: $0.midY)) < 300 }) {
            Thread.sleep(forTimeInterval: 0.25)
            (squares, screen) = try read()
        }
        let window = app.frame, side = squares[0].width
        for (number, square) in zip([1, 2, 4], squares) {
            XCTAssertEqual(square.width, side, accuracy: 1, "Picture \(number)")
            XCTAssertEqual(square.height, side, accuracy: 1, "Picture \(number)")
            XCTAssertTrue(window.contains(square), "Picture \(number) is at \(square)")
            let picture = CGPoint(x: square.midX, y: square.midY), inside = square.insetBy(dx: 3, dy: 3)
            XCTAssertGreaterThan(screen.brightness(at: picture), 300, "Picture \(number) has come")
            for corner in [CGPoint(x: inside.minX, y: inside.minY), CGPoint(x: inside.maxX, y: inside.minY), CGPoint(x: inside.maxX, y: inside.maxY)] {
                XCTAssertLessThan(screen.difference(corner, picture), 30, "Picture \(number) at \(corner)")
            }
            for outside in [CGPoint(x: square.maxX + 3, y: square.midY), CGPoint(x: square.midX, y: square.maxY + 3)] {
                XCTAssertLessThan(screen.brightness(at: outside), 60, "Nothing beside picture \(number) at \(outside)")
            }
            let digits = (0..<20).flatMap { x in (4..<18).map { CGPoint(x: square.minX + CGFloat(x), y: square.maxY - CGFloat($0)) } }
            XCTAssertGreaterThan(digits.map { screen.difference($0, picture) }.max() ?? 0, 200, "Picture \(number)'s number can be read")
        }
        return squares
    }

    /// The colours on the screen, read at points of the window.
    private struct Drawn {
        private let pixels: [UInt8], width: Int, height: Int, scale: CGFloat

        init(_ screenshot: XCUIScreenshot) throws {
            let image = try XCTUnwrap(screenshot.image.cgImage)
            let width = image.width, height = image.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            try XCTUnwrap(context).draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            (self.pixels, self.width, self.height, scale) = (pixels, width, height, screenshot.image.scale)
        }

        private func color(at point: CGPoint) -> [Int] {
            let x = min(max(Int(point.x * scale), 0), width - 1), y = min(max(Int(point.y * scale), 0), height - 1)
            return (0..<3).map { Int(pixels[(y * width + x) * 4 + $0]) }
        }

        /// From 0 for black to 765 for white.
        func brightness(at point: CGPoint) -> Int { color(at: point).reduce(0, +) }

        /// From 0 for the same colour to 765 for black against white.
        func difference(_ one: CGPoint, _ other: CGPoint) -> Int { zip(color(at: one), color(at: other)).map { abs($0 - $1) }.reduce(0, +) }
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
