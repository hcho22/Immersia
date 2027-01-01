import XCTest

/// The Rolls sheet (v2 Stage 4; V2-FR-60 to V2-FR-65), against Debug-only stand-ins for StoreKit and the server's Roll
/// functions (`DebugRollStore.swift`), so no App Store and no real service is reached: the Host buys a pack from Settings
/// and sees the balance and its history; Ask to Buy waits and the Rolls arrive once approved; a failed purchase changes
/// nothing; Load Film offers Rolls, saying so when none are on sale, and opens at no more Rolls than are left; and a
/// TestFlight install says what a test purchase costs and when the limit on them is reached. The real StoreKit path is
/// `RollShopStoreKitTests`, the server's rules are Backend/tests, and buying in Apple's sandbox is K01 to K10 of
/// Evidence/NativeApp/manual-validation.md.
@MainActor
final class RollsUITests: ScreenTestCase {
    private func app(store scenario: String) -> XCUIApplication {
        let app = XCUIApplication.pastIntroduction()
        app.launchArguments += ["-ImmersiaDebugHosting", "signedIn", "-ImmersiaDebugGroupFilm", "open",
                                "-ImmersiaDebugRollStore", scenario, "-KeyboardAutocorrection", "NO"]
        return app
    }

    /// Opens the Rolls sheet from Settings, two taps from the Journal.
    private func openRolls(_ app: XCUIApplication) {
        app.buttons["Settings"].tap()
        let rolls = app.buttons["account-rolls"]
        XCTAssertTrue(rolls.exists(within: 10), "Settings shows the signed-in Host's Rolls")
        tapWhole(app, rolls)
        XCTAssertTrue(balance(app).exists(within: 10), "The Rolls sheet shows the balance")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func balance(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts["rolls-balance"]
    }

    private func waitForBalance(_ rolls: Int, _ app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        let label = "\(rolls) Rolls in your balance"
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if balance(app).label == label { return true }
            RunLoop.current.run(until: .now.addingTimeInterval(0.2))
        }
        return false
    }

    func testTheHostBuysAPackAndSeesTheBalanceAndItsHistory() throws {
        let app = app(store: "onSale")
        app.launch()
        openRolls(app)
        XCTAssertTrue(waitForBalance(3, app), "Everyone's free Rolls are in the balance")
        let pack = app.buttons["rolls-pack-debug.rolls.small"]
        XCTAssertTrue(pack.exists(within: 10))
        XCTAssertEqual(pack.label, "Buy 5 Rolls for $0.01", "The pack's size is the server's and its price the App Store's")
        keep(app, "Rolls-on-sale")
        try audit(app, name: "Rolls-on-sale", for: JournalFlowTests.auditTypes)
        tapWhole(app, pack)
        XCTAssertTrue(waitForBalance(8, app), "The purchase adds its Rolls once the server confirms it")
        let notice = app.descendants(matching: .any)["rolls-notice"]
        XCTAssertTrue(notice.exists(within: 5))
        XCTAssertTrue(notice.label.contains("5 Rolls added to your balance."))
        XCTAssertTrue(app.staticTexts["Bought"].exists(within: 5), "The history shows the purchase")
        keep(app, "Rolls-bought")
    }

    func testAskToBuyWaitsAndTheRollsArriveOnceApproved() {
        let app = app(store: "pending")
        app.launch()
        openRolls(app)
        XCTAssertTrue(waitForBalance(3, app))
        tapWhole(app, app.buttons["rolls-pack-debug.rolls.large"])
        let pending = app.descendants(matching: .any)["rolls-pending"]
        XCTAssertTrue(pending.exists(within: 5), "A purchase waiting for approval says so")
        XCTAssertTrue(pending.label.contains("once the purchase is approved"))
        keep(app, "Rolls-pending")
        XCTAssertTrue(waitForBalance(28, app, timeout: 15), "The Rolls arrive once the purchase is approved")
        XCTAssertTrue(pending.isGone(within: 5))
    }

    func testAFailedPurchaseChangesNothing() {
        let app = app(store: "fail")
        app.launch()
        openRolls(app)
        XCTAssertTrue(waitForBalance(3, app))
        tapWhole(app, app.buttons["rolls-pack-debug.rolls.small"])
        let notice = app.descendants(matching: .any)["rolls-notice"]
        XCTAssertTrue(notice.exists(within: 5))
        XCTAssertTrue(notice.label.contains("The purchase did not finish. Your balance is unchanged"))
        XCTAssertTrue(waitForBalance(3, app))
        keep(app, "Rolls-failed")
    }

    func testLoadFilmOffersRollsAndSaysWhenNoneAreOnSale() {
        let app = app(store: "notOnSale")
        app.launch()
        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        let buy = app.buttons["buy-rolls"]
        XCTAssertTrue(buy.exists(within: 10), "Load Film offers to buy Rolls (section 7)")
        tapWhole(app, buy)
        XCTAssertTrue(app.descendants(matching: .any)["rolls-not-on-sale"].exists(within: 10),
                      "Before the pricing decision nothing is on sale, and the sheet says so")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'rolls-pack-'")).firstMatch.exists)
        keep(app, "Rolls-not-on-sale")
        app.buttons["rolls-done"].tap()
        XCTAssertTrue(app.buttons["group-load"].exists(within: 5), "Done goes back to Load Film")
    }

    /// A Host with 1 Roll left was offered 3, with Load Film off (found 2026-12-30). The number starts at what the balance
    /// allows and follows it, as when Rolls are bought from here, until the Host sets one.
    func testLoadFilmOpensAtNoMoreRollsThanAreLeftAndFollowsTheBalanceUntilTheHostChooses() {
        let app = app(store: "onSale")
        app.launch()
        openLoadFilm(app, title: "Garden Party")
        XCTAssertTrue(rollsToSetAside(3, app).exists(within: 10), "Everyone's 3 free Rolls")
        stepRolls("Decrement", app)
        XCTAssertTrue(rollsToSetAside(2, app).exists(within: 5))
        let load = app.buttons["group-load"]
        tapWhole(app, load)
        let confirm = app.buttons.matching(identifier: "confirm-group-load").firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        confirm.tap()
        let event = app.staticTexts["group-event-title"]
        XCTAssertTrue(event.exists(within: 10), "The first event opens, with 1 Roll left in the balance")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(event.waitForNonExistence(timeout: 10))

        openLoadFilm(app, title: "Brunch")
        XCTAssertTrue(rollsToSetAside(1, app).exists(within: 10), "One Roll is left, so Load Film opens at one")
        scrollUpUntilWhole(app, app.buttons["buy-rolls"])
        keep(app, "Load-Film-1-Roll-left")
        scrollUpUntilWhole(app, load)
        XCTAssertTrue(load.isEnabled, "The event can be loaded as it opens")
        keep(app, "Load-Film-1-Roll-left-button")

        buySmallPack(app)
        XCTAssertTrue(rollsToSetAside(3, app).exists(within: 5), "6 Rolls are left now, so the number is 3 again")
        stepRolls("Increment", app)
        XCTAssertTrue(rollsToSetAside(4, app).exists(within: 5))
        buySmallPack(app)
        XCTAssertTrue(rollsToSetAside(4, app).exists(within: 5), "The Host's own number stays")
    }

    /// One failed read of the balance left a Host who had Rolls at "0 Rolls. Buy Rolls", with Load Film off until they left
    /// the screen (found 2027-01-01).
    func testLoadFilmComesOnByItselfAfterTheBalanceCouldNotBeRead() {
        let app = app(store: "onSale")
        app.launchArguments += ["-ImmersiaDebugFailedBalanceReads", "1"]
        app.launch()
        openLoadFilm(app, title: "Garden Party")
        let load = app.buttons["group-load"]
        scrollUpUntilWhole(app, load)
        let comesOn = expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: load)
        XCTAssertEqual(XCTWaiter.wait(for: [comesOn], timeout: 15), .completed, "The balance is read again with the screen open")
        XCTAssertFalse(app.descendants(matching: .any)["group-load-problem"].exists)
        keep(app, "Load-Film-after-a-failed-read")
    }

    /// The packs are read again after each purchase, so one that no longer fits goes at once.
    func testATestFlightInstallSaysAppleChargesNothingAndWhenTheLimitIsReached() throws {
        let app = app(store: "testFlight")
        app.launch()
        openRolls(app)
        XCTAssertTrue(waitForBalance(173, app))
        let small = app.buttons["rolls-pack-debug.rolls.small"], large = app.buttons["rolls-pack-debug.rolls.large"]
        XCTAssertTrue(large.exists(within: 10))
        let noCharge = app.staticTexts["rolls-no-charge"]
        XCTAssertTrue(noCharge.exists)
        keep(app, "Rolls-TestFlight")
        try audit(app, name: "Rolls-TestFlight", for: JournalFlowTests.auditTypes)
        tapWhole(app, large)
        XCTAssertTrue(waitForBalance(198, app))
        XCTAssertTrue(large.isGone(within: 5), "25 Rolls no longer fit in the 5 left")
        XCTAssertTrue(small.exists)
        tapWhole(app, small)
        XCTAssertTrue(waitForBalance(203, app))
        let limit = app.descendants(matching: .any)["rolls-test-limit"]
        XCTAssertTrue(limit.exists(within: 5), "No pack fits, and the screen says why without being opened again")
        XCTAssertTrue(limit.label.contains("200 Rolls"), limit.label)
        XCTAssertFalse(noCharge.exists, "Nothing is left to buy")
        keep(app, "Rolls-test-limit-reached")
        try audit(app, name: "Rolls-test-limit-reached", for: JournalFlowTests.auditTypes)
    }

    private func openLoadFilm(_ app: XCUIApplication, title: String) {
        openCameraCatalog(app)
        tapWhole(app, app.buttons["group-film"])
        let field = app.textFields["group-title"]
        XCTAssertTrue(field.exists(within: 10))
        field.tap()
        field.typeText(title + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    private func rollsToSetAside(_ rolls: Int, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(rolls) \(rolls == 1 ? "Roll" : "Rolls"), one for each guest")).firstMatch
    }

    private func stepRolls(_ step: String, _ app: XCUIApplication) {
        let button = app.buttons["group-rolls-\(step)"]
        XCTAssertTrue(button.exists(within: 5))
        tapWhole(app, button)
    }

    private func buySmallPack(_ app: XCUIApplication) {
        let buy = app.buttons["buy-rolls"]
        scrollUp(app, by: -200) { buy.isHittable }
        buy.tap()
        tapWhole(app, app.buttons["rolls-pack-debug.rolls.small"])
        XCTAssertTrue(app.descendants(matching: .any)["rolls-notice"].exists(within: 10))
        let done = app.buttons["rolls-done"]
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
    }
}
