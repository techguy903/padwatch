import XCTest
@testable import PadWatchCore

final class HomeLayoutMetricsTests: XCTestCase {
    func test1080pMatchesTheFixedPointPolishPass() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 1080,
            safeAreaTop: 60,
            safeAreaLeading: 90,
            safeAreaBottom: 60,
            safeAreaTrailing: 90
        )

        XCTAssertEqual(metrics.scale, 1.0, accuracy: 0.001)
        XCTAssertEqual(metrics.horizontalMargin, 90, accuracy: 0.001)
        XCTAssertEqual(metrics.verticalMargin, 60, accuracy: 0.001)
        XCTAssertEqual(metrics.contentLeadingInset, 0, accuracy: 0.001)
        XCTAssertEqual(metrics.contentTopInset, 0, accuracy: 0.001)
        XCTAssertEqual(metrics.contentWidth, 1740, accuracy: 0.001)
        XCTAssertEqual(metrics.countdownFontSize, 72, accuracy: 0.05)
        XCTAssertEqual(metrics.brandFontSize, 36, accuracy: 0.05)
        XCTAssertEqual(metrics.launchNameFontSize, 28, accuracy: 0.05)
        XCTAssertEqual(metrics.watchLiveMinWidth, 220, accuracy: 0.05)
        XCTAssertEqual(metrics.watchLiveMinHeight, 56, accuracy: 0.05)
        XCTAssertEqual(metrics.refreshMinWidth, 32, accuracy: 0.05)
        XCTAssertEqual(metrics.streamMinWidth, 148, accuracy: 0.05)
        XCTAssertEqual(metrics.streamMinHeight, 44, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionCardMinHeight, 150, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionCardPadding, 12, accuracy: 0.05)
        XCTAssertEqual(metrics.homeBlockSpacing, 36, accuracy: 0.05)
        XCTAssertEqual(metrics.heroTopGap, 152, accuracy: 0.05)
        XCTAssertEqual(metrics.brandMarkSize, 56, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionsReadoutFontSize, 24, accuracy: 0.05)
        XCTAssertEqual(metrics.utilityCaptionFontSize, 19, accuracy: 0.05)
        XCTAssertEqual(metrics.tileTitleFontSize, 22, accuracy: 0.05)
        XCTAssertEqual(metrics.tileValueFontSize, 32, accuracy: 0.05)
        XCTAssertEqual(metrics.tileLineFontSize, 24, accuracy: 0.05)
        XCTAssertEqual(metrics.tileFreshnessFontSize, 19, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionColumnCount, 4)
        XCTAssertEqual(metrics.upcomingColumnCount, 2)
        XCTAssertEqual(metrics.upcomingCardMinHeight, 142, accuracy: 0.05)
        XCTAssertTrue(metrics.fitsCurrentHomeWithoutScrolling)
        XCTAssertFalse(metrics.prefersVerticalScrolling)
        XCTAssertLessThanOrEqual(metrics.estimatedCurrentHomeHeight, 1020)
    }

    func test4KLogicalCanvasMatching1080pPointsKeepsTheSameHomeMetrics() {
        // tvOS commonly reports a 1920×1080 point canvas even when the panel is 4K.
        let hd = HomeLayoutMetrics.reference1080p
        let fourKPoints = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 1080,
            safeAreaTop: 60,
            safeAreaLeading: 90,
            safeAreaBottom: 60,
            safeAreaTrailing: 90
        )
        XCTAssertEqual(hd, fourKPoints)
    }

    func test4KNativePointCanvasScalesTypeSpacingAndCards() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 3840,
            screenHeight: 2160,
            safeAreaTop: 120,
            safeAreaLeading: 180,
            safeAreaBottom: 120,
            safeAreaTrailing: 180
        )

        XCTAssertEqual(metrics.scale, 2.0, accuracy: 0.001)
        XCTAssertEqual(metrics.horizontalMargin, 180, accuracy: 0.001)
        XCTAssertEqual(metrics.verticalMargin, 120, accuracy: 0.001)
        XCTAssertEqual(metrics.countdownFontSize, 144, accuracy: 0.05)
        XCTAssertEqual(metrics.watchLiveMinWidth, 440, accuracy: 0.05)
        XCTAssertEqual(metrics.streamMinHeight, 88, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionCardMinHeight, 300, accuracy: 0.05)
        XCTAssertEqual(metrics.tileValueFontSize, 64, accuracy: 0.05)
        XCTAssertEqual(metrics.conditionColumnCount, 4)
        XCTAssertEqual(metrics.upcomingColumnCount, 2)
        XCTAssertGreaterThan(metrics.contentWidth, 3000)
        XCTAssertTrue(metrics.fitsCurrentHomeWithoutScrolling)
    }

    func testCompact720pEquivalentShrinksTypeAndKeepsContentInsideTheViewport() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1280,
            screenHeight: 720,
            safeAreaTop: 40,
            safeAreaLeading: 60,
            safeAreaBottom: 40,
            safeAreaTrailing: 60
        )

        XCTAssertEqual(metrics.scale, 1280.0 / 1920.0, accuracy: 0.001)
        XCTAssertLessThan(metrics.countdownFontSize, 72)
        XCTAssertGreaterThan(metrics.countdownFontSize, 40)
        XCTAssertLessThan(metrics.watchLiveMinWidth, 220)
        XCTAssertLessThan(metrics.conditionCardMinHeight, 150)
        XCTAssertGreaterThanOrEqual(metrics.horizontalMargin, 60)
        XCTAssertGreaterThanOrEqual(metrics.verticalMargin, 40)
        XCTAssertGreaterThan(metrics.contentWidth, 0)
        XCTAssertGreaterThan(metrics.contentHeight, 0)
        XCTAssertTrue((1...4).contains(metrics.conditionColumnCount))
        XCTAssertTrue((1...2).contains(metrics.upcomingColumnCount))
        XCTAssertTrue(metrics.fitsCurrentHomeWithoutScrolling)
    }

    func testMissingSafeAreaStillAppliesScaledOverscanInsets() {
        let metrics = HomeLayoutMetrics.make(screenWidth: 1920, screenHeight: 1080)

        XCTAssertEqual(metrics.horizontalMargin, 90, accuracy: 0.001)
        XCTAssertEqual(metrics.verticalMargin, 60, accuracy: 0.001)
        XCTAssertEqual(metrics.contentLeadingInset, 90, accuracy: 0.001)
        XCTAssertEqual(metrics.contentTrailingInset, 90, accuracy: 0.001)
        XCTAssertEqual(metrics.contentTopInset, 60, accuracy: 0.001)
        XCTAssertEqual(metrics.contentBottomInset, 60, accuracy: 0.001)
    }

    func testReportedSafeAreaLargerThanOverscanWins() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 1080,
            safeAreaTop: 80,
            safeAreaLeading: 110,
            safeAreaBottom: 80,
            safeAreaTrailing: 110
        )

        XCTAssertEqual(metrics.horizontalMargin, 110, accuracy: 0.001)
        XCTAssertEqual(metrics.verticalMargin, 80, accuracy: 0.001)
        XCTAssertEqual(metrics.contentLeadingInset, 0, accuracy: 0.001)
        XCTAssertEqual(metrics.contentWidth, 1700, accuracy: 0.001)
    }

    func testCompactWidthSizeClassDropsTheConditionGridToTwoColumns() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 1080,
            safeAreaTop: 60,
            safeAreaLeading: 90,
            safeAreaBottom: 60,
            safeAreaTrailing: 90,
            horizontalSizeClassIsCompact: true
        )

        XCTAssertEqual(metrics.conditionColumnCount, 2)
        XCTAssertEqual(metrics.upcomingColumnCount, 1)
        XCTAssertLessThan(metrics.scale, 1.0)
    }

    func testNarrowViewportUsesAdaptiveConditionColumns() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 640,
            screenHeight: 560,
            safeAreaTop: 28,
            safeAreaLeading: 32,
            safeAreaBottom: 28,
            safeAreaTrailing: 32
        )

        XCTAssertLessThan(metrics.conditionColumnCount, 4)
        XCTAssertGreaterThanOrEqual(metrics.conditionAdaptiveMinimum, 200)
        XCTAssertEqual(metrics.upcomingColumnCount, 1)
    }

    func testShortViewportCompressesVerticalSpacingWithoutZeroingType() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 820,
            safeAreaTop: 48,
            safeAreaLeading: 90,
            safeAreaBottom: 48,
            safeAreaTrailing: 90,
            verticalSizeClassIsCompact: true
        )

        XCTAssertLessThan(metrics.verticalCompression, 1.0)
        XCTAssertLessThan(metrics.sectionSpacing, 18)
        XCTAssertEqual(metrics.countdownFontSize, 72 * metrics.scale, accuracy: 0.15)
        XCTAssertGreaterThan(metrics.conditionCardMinHeight, 80)
    }

    func testUpcomingScheduleSlotReservesTwoCardsOnWideCanvases() {
        let hd = HomeLayoutMetrics.reference1080p
        XCTAssertEqual(hd.upcomingColumnCount, 2)
        XCTAssertGreaterThanOrEqual(hd.upcomingCardMinHeight, 140)
        XCTAssertLessThanOrEqual(hd.upcomingCardMinHeight, 144)
        XCTAssertGreaterThan(hd.upcomingSectionReservedHeight, hd.upcomingCardMinHeight)
        XCTAssertGreaterThan(hd.upcomingAdaptiveMinimum, hd.conditionAdaptiveMinimum)

        let stacked = HomeLayoutMetrics.make(
            screenWidth: 1000,
            screenHeight: 800,
            horizontalSizeClassIsCompact: true
        )
        XCTAssertEqual(stacked.upcomingColumnCount, 1)
        XCTAssertGreaterThan(stacked.upcomingSectionReservedHeight, stacked.upcomingCardMinHeight * 1.8)
    }

    func test1080pHomeFitsHeroUpcomingAndConditionsInsideTheSafeArea() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 1920,
            screenHeight: 1080,
            safeAreaTop: 60,
            safeAreaLeading: 90,
            safeAreaBottom: 60,
            safeAreaTrailing: 90,
            upcomingLaunchCount: 2
        )

        XCTAssertTrue(metrics.fitsCurrentHomeWithoutScrolling)
        XCTAssertFalse(metrics.prefersVerticalScrolling)
        XCTAssertEqual(metrics.upcomingLaunchCount, 2)
        XCTAssertEqual(metrics.upcomingColumnCount, 2)
        XCTAssertEqual(metrics.homeBlockSpacing, 36, accuracy: 0.05)
        XCTAssertLessThanOrEqual(metrics.estimatedCurrentHomeHeight, 1020)
        XCTAssertGreaterThan(metrics.estimatedCurrentHomeHeight, 900)
    }

    func testZeroAndNegativeInputsStayPositive() {
        let metrics = HomeLayoutMetrics.make(
            screenWidth: 0,
            screenHeight: -10,
            safeAreaTop: -4,
            safeAreaLeading: -8
        )
        XCTAssertGreaterThan(metrics.screenWidth, 0)
        XCTAssertGreaterThan(metrics.screenHeight, 0)
        XCTAssertGreaterThan(metrics.contentWidth, 0)
        XCTAssertGreaterThan(metrics.countdownFontSize, 0)
        XCTAssertGreaterThanOrEqual(metrics.safeAreaTop, 0)
    }
}
