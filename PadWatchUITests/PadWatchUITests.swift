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
    private func moveFocus(to element: XCUIElement, pressing button: XCUIRemote.Button, attempts: Int = 10) -> Bool {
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

    private func assertPreviewFits1080pSafeArea(_ preview: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, 0)
        XCTAssertGreaterThan(window.height, 0)
        XCTAssertGreaterThanOrEqual(preview.frame.minX, 88)
        XCTAssertGreaterThanOrEqual(preview.frame.minY, 58)
        XCTAssertLessThanOrEqual(preview.frame.maxX, window.maxX - 88)
        XCTAssertLessThanOrEqual(preview.frame.maxY, window.maxY - 58)
        let readout = app.descendants(matching: .any)["home.conditionsReadout"]
        if readout.exists {
            XCTAssertFalse(preview.frame.intersects(readout.frame))
        }
        let watchLive = app.buttons["home.watchLive"]
        if watchLive.exists {
            XCTAssertFalse(preview.frame.intersects(watchLive.frame))
        }
    }

    func testColdLaunchShowsCountdownStatusAndConditions() {
        let app = launch()
        let countdown = app.descendants(matching: .any)["home.countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 10))
        XCTAssertTrue(countdown.label.contains("T-"))

        let pill = app.descendants(matching: .any)["home.statusPill"]
        XCTAssertTrue(pill.waitForExistence(timeout: 3))
        XCTAssertEqual(pill.label, "NEXT LAUNCH")

        XCTAssertTrue(app.buttons["home.watchLive"].exists)
        XCTAssertTrue(app.buttons["home.stream.launch-broadcast"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["home.stream.launch-broadcast"].label.contains("STANDBY"))
        XCTAssertTrue(app.descendants(matching: .any)["home.brandMark"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["home.standbyBackground"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["home.conditionsReadout"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.staticTexts["home.conditionsReadout"].label.contains("mph")
                || app.descendants(matching: .any)["home.conditionsReadout"].label.contains("mph")
        )

        let conditionsHeading = app.descendants(matching: .any)["home.conditionsHeading"]
        XCTAssertTrue(conditionsHeading.waitForExistence(timeout: 3))
        XCTAssertTrue(conditionsHeading.isHittable)
        XCTAssertTrue(
            conditionsHeading.label.contains("Launch Weather Conditions"),
            conditionsHeading.label
        )
        XCTAssertFalse(conditionsHeading.label.contains("Starbase Conditions"))
        XCTAssertTrue(app.staticTexts["Upcoming Launches"].exists)
        let upcomingCards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "home.upcoming."))
        XCTAssertGreaterThanOrEqual(upcomingCards.count, 1)
        let firstUpcoming = upcomingCards.element(boundBy: 0)
        XCTAssertTrue(firstUpcoming.waitForExistence(timeout: 3))
        let upcomingLabel = firstUpcoming.label
        XCTAssertTrue(upcomingLabel.contains(","), upcomingLabel)
        XCTAssertTrue(
            upcomingLabel.contains("AM") || upcomingLabel.contains("PM"),
            upcomingLabel
        )
        XCTAssertFalse(upcomingLabel.contains("FRI "), upcomingLabel)
        XCTAssertFalse(upcomingLabel.contains("JAN "), upcomingLabel)
        let zoneFormatter = DateFormatter()
        zoneFormatter.locale = Locale(identifier: "en_US_POSIX")
        zoneFormatter.timeZone = .autoupdatingCurrent
        zoneFormatter.dateFormat = "zzz"
        let zone = zoneFormatter.string(from: Date())
        if !zone.isEmpty {
            XCTAssertTrue(upcomingLabel.contains(zone), "\(upcomingLabel) missing \(zone)")
        }
        XCTAssertLessThanOrEqual(firstUpcoming.frame.maxX, app.windows.firstMatch.frame.maxX - 40)
        let summaries = app.descendants(matching: .any).matching(NSPredicate(format: "identifier ENDSWITH %@", ".summary"))
        XCTAssertGreaterThanOrEqual(summaries.count, 1)
        XCTAssertTrue(
            app.staticTexts["Space Force Starshield satellites"].waitForExistence(timeout: 3)
                || summaries.element(boundBy: 0).label.contains("Starshield")
        )
        XCTAssertGreaterThanOrEqual(summaries.count, 2)
        let firstSummary = summaries.element(boundBy: 0).label
        let secondSummary = summaries.element(boundBy: 1).label
        XCTAssertEqual(firstSummary, "Space Force Starshield satellites")
        XCTAssertEqual(secondSummary, "Space Force Starshield satellites")
        XCTAssertTrue(app.staticTexts["USSF-494"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["USSF-xxx (\"R-10\")"].waitForExistence(timeout: 3))
        let upcomingLabels = upcomingCards.allElementsBoundByIndex.map(\.label)
        XCTAssertGreaterThanOrEqual(Set(upcomingLabels).count, 2, upcomingLabels.joined(separator: " | "))
        XCTAssertTrue(app.descendants(matching: .any)["home.conditions"].waitForExistence(timeout: 3))
        for name in ["surface", "winds", "beach", "visibility"] {
            let tile = app.descendants(matching: .any)["home.condition.\(name)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 3), name)
            XCTAssertTrue(tile.isHittable, name)
            let updated = app.staticTexts["home.condition.\(name).updated"]
            if updated.exists {
                XCTAssertTrue(updated.label.contains("Last updated"), updated.label)
            }
        }

        let screenHeight = app.windows.firstMatch.frame.height
        XCTAssertGreaterThan(screenHeight, 0)
        XCTAssertLessThanOrEqual(conditionsHeading.frame.maxY, screenHeight - 40)
        for name in ["surface", "winds", "beach", "visibility"] {
            let tile = app.descendants(matching: .any)["home.condition.\(name)"]
            XCTAssertLessThanOrEqual(tile.frame.maxY, screenHeight - 20, name)
        }
    }

    func testDefaultFocusOpensSpaceXStandbyModal() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 10))
        XCUIRemote.shared.press(.select)
        let modal = app.descendants(matching: .any)["home.standbyModal"]
        XCTAssertTrue(modal.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Broadcast hasn't started yet"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["home.watchNASA"].exists)
        XCTAssertTrue(app.buttons["home.backHome"].exists)
        XCTAssertFalse(app.staticTexts["1080p HLS"].exists)
    }

    func testWatchNASAFromStandbyOpensPlayerAndMenuReturnsHome() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(moveFocus(to: watchLive, pressing: .down))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.buttons["home.watchNASA"].waitForExistence(timeout: 8))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.descendants(matching: .any)["player.video"].waitForExistence(timeout: 8))

        XCUIRemote.shared.press(.up)
        let switcher = app.descendants(matching: .any)["player.switcher"]
        if switcher.waitForExistence(timeout: 5) {
            XCUIRemote.shared.press(.menu)
            XCTAssertTrue(self.waitUntilGone(switcher))
        }
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 5))
    }

    func testSwipeDownShowsHUDAndSettingsDisclaimer() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(moveFocus(to: watchLive, pressing: .down))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.buttons["home.watchNASA"].waitForExistence(timeout: 8))
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.descendants(matching: .any)["player.video"].waitForExistence(timeout: 8))
        XCUIRemote.shared.press(.down)
        let hud = app.descendants(matching: .any)["player.hud"]
        XCTAssertTrue(hud.waitForExistence(timeout: 5))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(self.waitUntilGone(hud))
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.buttons["home.watchLive"].waitForExistence(timeout: 5))

        let settings = app.buttons["home.settings"]
        XCTAssertTrue(moveFocus(to: settings, pressing: .up) || moveFocus(to: settings, pressing: .right))
        XCUIRemote.shared.press(.select)
        let disclaimer = app.staticTexts["settings.disclaimer"]
        XCTAssertTrue(disclaimer.waitForExistence(timeout: 5))
        XCTAssertTrue(disclaimer.label.contains("Unofficial"))
        XCTAssertTrue(disclaimer.label.contains("not affiliated"))
        let summary = app.descendants(matching: .any)["settings.aboutSummary"]
        if !summary.waitForExistence(timeout: 2) {
            XCUIRemote.shared.press(.down)
        }
        XCTAssertTrue(summary.waitForExistence(timeout: 3))
        XCTAssertFalse(app.secureTextFields["settings.tokenField"].exists)
        XCTAssertFalse(app.textFields["settings.catalogField"].exists)
        XCTAssertFalse(app.staticTexts["X API bearer token"].exists)
        XCTAssertFalse(app.staticTexts["Stream catalog URL"].exists)
    }

    func testAboutSheetShowsSupportQRFooterWithoutClipping() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))

        let settings = app.buttons["home.settings"]
        XCTAssertTrue(moveFocus(to: settings, pressing: .up) || moveFocus(to: settings, pressing: .right))
        XCUIRemote.shared.press(.select)

        let disclaimer = app.staticTexts["settings.disclaimer"]
        XCTAssertTrue(disclaimer.waitForExistence(timeout: 5))
        XCTAssertTrue(disclaimer.label.contains("Unofficial"))
        XCTAssertTrue(disclaimer.label.contains("not affiliated"))
        XCTAssertTrue(app.descendants(matching: .any)["settings.aboutSummary"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["See launch weather conditions, winds, pad airspace, and visibility at a glance."].waitForExistence(timeout: 3))

        let footer = app.descendants(matching: .any)["settings.supportFooter"]
        XCTAssertTrue(footer.waitForExistence(timeout: 5))
        XCTAssertFalse(footer.hasFocus)

        let title = app.staticTexts["settings.supportTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertEqual(title.label, "Support & Feedback")
        XCTAssertFalse(title.hasFocus)

        let caption = app.staticTexts["settings.supportCaption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 3))
        XCTAssertEqual(caption.label, "Scan or visit liftoff.alexraybeard.com/support")
        XCTAssertFalse(caption.hasFocus)

        let qr = app.descendants(matching: .any)["settings.supportQR"]
        XCTAssertTrue(qr.waitForExistence(timeout: 3))
        XCTAssertFalse(qr.hasFocus)
        XCTAssertFalse(app.buttons["Support & Feedback"].exists)
        XCTAssertFalse(app.buttons["settings.supportQR"].exists)

        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, 0)
        XCTAssertGreaterThan(window.height, 0)
        XCTAssertGreaterThanOrEqual(qr.frame.width, 90)
        XCTAssertGreaterThanOrEqual(qr.frame.height, 90)
        XCTAssertGreaterThanOrEqual(qr.frame.minX, 0)
        XCTAssertGreaterThanOrEqual(qr.frame.minY, 0)
        XCTAssertLessThanOrEqual(qr.frame.maxX, window.maxX)
        XCTAssertLessThanOrEqual(qr.frame.maxY, window.maxY)
        XCTAssertGreaterThanOrEqual(footer.frame.minX, 0)
        XCTAssertGreaterThanOrEqual(footer.frame.minY, 0)
        XCTAssertLessThanOrEqual(footer.frame.maxX, window.maxX)
        XCTAssertLessThanOrEqual(footer.frame.maxY, window.maxY)
        XCTAssertLessThanOrEqual(title.frame.maxY, window.maxY)
        XCTAssertLessThanOrEqual(caption.frame.maxY, window.maxY)
        XCTAssertGreaterThan(title.frame.minX, qr.frame.maxX - 1)
        XCTAssertGreaterThan(caption.frame.minX, qr.frame.maxX - 1)
        XCTAssertGreaterThan(footer.frame.minY, disclaimer.frame.maxY)
        XCTAssertGreaterThan(footer.frame.minY, window.height * 0.55)
        XCTAssertGreaterThan(qr.frame.minY, app.staticTexts["See launch weather conditions, winds, pad airspace, and visibility at a glance."].frame.maxY)
    }

    func testNASAPlusFocusPreviewShowsUntruncatedProgramDetail() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(moveFocus(to: app.buttons["home.stream.nasa-plus"], pressing: .up)
            || moveFocus(to: app.buttons["home.stream.nasa-plus"], pressing: .right))
        let preview = app.descendants(matching: .any)["home.nasaPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(
            preview.label.contains("Now playing:")
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Now playing:")).firstMatch.waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            preview.label.contains("U.S. Spacewalk 102")
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Now playing: U.S. Spacewalk 102")).firstMatch.exists
        )
        XCTAssertTrue(
            preview.label.contains("ISS Exterior Maintenance")
                || app.staticTexts["ISS Exterior Maintenance · Started 42 min ago"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            preview.label.contains("Up next:")
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Up next:")).firstMatch.waitForExistence(timeout: 3)
        )
        XCTAssertFalse(app.staticTexts["NOW PLAYING ON NASA+"].exists)
        XCTAssertFalse(app.staticTexts["1080p HLS"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["home.standbyBackground"].exists)
        assertPreviewFits1080pSafeArea(preview, in: app)
        XCTAssertEqual(preview.frame.width, 540, accuracy: 8)
        XCTAssertFalse(app.descendants(matching: .any)["home.spaceXPreview"].exists)
    }

    func testSpaceXFocusPreviewShowsStandbyCopyInsideSafeArea() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))
        XCTAssertTrue(
            moveFocus(to: app.buttons["home.stream.launch-broadcast"], pressing: .up)
                || moveFocus(to: app.buttons["home.stream.launch-broadcast"], pressing: .left)
        )
        let preview = app.descendants(matching: .any)["home.spaceXPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(
            preview.label.contains("Standing by")
                || app.staticTexts["Standing by"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            preview.label.contains("Next up:")
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Next up:")).firstMatch.waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            preview.label.contains("Orbital Test Flight")
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Orbital Test Flight")).firstMatch.exists
        )
        XCTAssertTrue(
            preview.label.contains("Press Select for standby info")
                || app.staticTexts["Press Select for standby info"].waitForExistence(timeout: 3)
        )
        XCTAssertFalse(app.descendants(matching: .any)["home.nasaPreview"].exists)
        XCTAssertFalse(app.staticTexts["1080p HLS"].exists)
        assertPreviewFits1080pSafeArea(preview, in: app)
        XCTAssertEqual(preview.frame.width, 540, accuracy: 8)
    }

    func testUtilityFocusShowsCaptionBelowFixedCircularButtons() {
        let app = launch()
        let watchLive = app.buttons["home.watchLive"]
        XCTAssertTrue(watchLive.waitForExistence(timeout: 10))

        let brand = app.descendants(matching: .any)["home.brandMark"]
        XCTAssertTrue(brand.waitForExistence(timeout: 3))
        let brandFrame = brand.frame
        let refresh = app.buttons["home.refresh"]
        let about = app.buttons["home.settings"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 3))
        XCTAssertTrue(about.waitForExistence(timeout: 3))
        let refreshFrame = refresh.frame
        let aboutFrame = about.frame

        XCTAssertTrue(
            moveFocus(to: refresh, pressing: .up)
                || moveFocus(to: refresh, pressing: .right)
        )
        let refreshCaption = app.descendants(matching: .any)["home.refresh.caption"]
        XCTAssertTrue(refreshCaption.waitForExistence(timeout: 3))
        XCTAssertEqual(refreshCaption.label, "Refresh")
        let readout = app.descendants(matching: .any)["home.conditionsReadout"]
        XCTAssertTrue(readout.waitForExistence(timeout: 3))
        XCTAssertTrue(readout.label.contains("°F") || readout.label.contains("mph"), readout.label)
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(readout.waitForExistence(timeout: 3))
        XCTAssertTrue(
            readout.label.contains("°F") || readout.label.contains("mph") || readout.label.contains("Hwy 4"),
            readout.label
        )
        XCTAssertEqual(refresh.frame.width, refreshFrame.width, accuracy: 1.5)
        XCTAssertEqual(refresh.frame.height, refreshFrame.height, accuracy: 1.5)
        XCTAssertEqual(brand.frame.origin.x, brandFrame.origin.x, accuracy: 1.5)
        XCTAssertGreaterThan(refreshCaption.frame.minY, refresh.frame.maxY - 1)

        XCTAssertTrue(moveFocus(to: about, pressing: .right))
        let aboutCaption = app.descendants(matching: .any)["home.settings.caption"]
        XCTAssertTrue(aboutCaption.waitForExistence(timeout: 3))
        XCTAssertEqual(aboutCaption.label, "About")
        XCTAssertEqual(about.frame.width, aboutFrame.width, accuracy: 1.5)
        XCTAssertEqual(about.frame.height, aboutFrame.height, accuracy: 1.5)
        XCTAssertEqual(refresh.frame.origin.x, refreshFrame.origin.x, accuracy: 1.5)
        XCTAssertGreaterThan(aboutCaption.frame.minY, about.frame.maxY - 1)
    }
}
