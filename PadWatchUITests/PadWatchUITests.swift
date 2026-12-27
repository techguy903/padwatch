import XCTest

final class PadWatchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    @discardableResult
    private func moveFocus(to element: XCUIElement, pressing button: XCUIRemote.Button, attempts: Int = 6) -> Bool {
        if element.hasFocus { return true }
        for _ in 0..<attempts {
            XCUIRemote.shared.press(button)
            if element.hasFocus { return true }
        }
        return element.hasFocus
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PadWatchUITesting"]
        app.launch()
        return app
    }

    func testColdLaunchShowsCountdownStatusAndConditions() {
        let app = launch()
        let countdown = app.descendants(matching: .any)["home.countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 10))
        XCTAssertTrue(countdown.label.contains("T-"))

        let pill = app.descendants(matching: .any)["home.statusPill"]
        XCTAssertTrue(pill.waitForExistence(timeout: 3))
        XCTAssertEqual(pill.label, "GO")

        XCTAssertTrue(app.buttons["home.watchLive"].exists)
        XCTAssertTrue(app.buttons["home.stream.launch-broadcast"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["home.stream.launch-broadcast"].label.contains("STANDBY"))

        for name in ["surface", "winds", "beach", "visibility"] {
            let updated = app.staticTexts["home.condition.\(name).updated"]
            XCTAssertTrue(updated.waitForExistence(timeout: 3), name)
            XCTAssertTrue(updated.label.contains("Last updated"), updated.label)
        }
    }

    func testDefaultFocusOpensPlayerFallbackSlate() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 10))
        XCUIRemote.shared.press(.select)
        let slate = app.descendants(matching: .any)["player.fallbackSlate"]
        XCTAssertTrue(slate.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["player.switchToBackup"].exists)
        XCTAssertTrue(app.buttons["player.backToHome"].exists)
        XCTAssertEqual(app.staticTexts["player.nowPlaying"].label, "Standing by: SpaceX Stream")
    }

    func testSwitchToBackupChangesStreamAndMenuReturnsHome() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(moveFocus(to: watchLive, pressing: .down))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.buttons["player.switchToBackup"].waitForExistence(timeout: 8))
        XCUIRemote.shared.press(.select)
        let nowPlaying = app.staticTexts["player.nowPlaying"]
        XCTAssertTrue(nowPlaying.waitForExistence(timeout: 5))
        XCTAssertEqual(nowPlaying.label, "Standing by: NASA+ Stream")

        XCUIRemote.shared.press(.up)
        let switcher = app.descendants(matching: .any)["player.switcher"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 5))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(self.waitUntilGone(switcher))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 5))
    }

    func testSwipeDownShowsHUDAndSettingsDisclaimer() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(moveFocus(to: watchLive, pressing: .down))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.descendants(matching: .any)["player.fallbackSlate"].waitForExistence(timeout: 8))
        XCUIRemote.shared.press(.down)
        let hud = app.descendants(matching: .any)["player.hud"]
        XCTAssertTrue(hud.waitForExistence(timeout: 5))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(self.waitUntilGone(hud))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 5))

        let settings = app.buttons["home.settings"]
        XCTAssertTrue(moveFocus(to: settings, pressing: .right))
        XCUIRemote.shared.press(.select)
        let disclaimer = app.staticTexts["settings.disclaimer"]
        XCTAssertTrue(disclaimer.waitForExistence(timeout: 5))
        XCTAssertTrue(disclaimer.label.contains("Unofficial"))
        XCTAssertTrue(disclaimer.label.contains("not affiliated"))
        XCTAssertTrue(app.staticTexts["settings.aboutSummary"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.secureTextFields["settings.tokenField"].exists)
        XCTAssertFalse(app.textFields["settings.catalogField"].exists)
        XCTAssertFalse(app.staticTexts["X API bearer token"].exists)
        XCTAssertFalse(app.staticTexts["Stream catalog URL"].exists)
    }
}
