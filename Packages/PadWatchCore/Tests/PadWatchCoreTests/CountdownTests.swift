import XCTest
@testable import PadWatchCore

final class CountdownTests: XCTestCase {
    private let calculator = CountdownCalculator()
    private let chicago = TimeZone(identifier: "America/Chicago")!

    private func launch(
        net: String?,
        status: LaunchStatus,
        windowEnd: String? = nil
    ) -> Launch {
        Launch(
            id: "launch",
            name: "Orbital Test",
            provider: "SpaceX",
            providerID: 121,
            net: net.map(Fixture.date),
            windowEnd: windowEnd.map(Fixture.date),
            status: status
        )
    }

    func testCountdownBeforeNetIsTMinus() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .go),
            now: Fixture.date("2026-12-22T15:00:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .tMinus)
        XCTAssertEqual(snapshot.signText, "T-")
        XCTAssertEqual(snapshot.digitsText, "03:00:00")
        XCTAssertEqual(snapshot.heroText, "T- 03:00:00")
        XCTAssertEqual(snapshot.hours, 3)
    }

    func testCountdownAfterNetIsTPlus() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .success),
            now: Fixture.date("2026-12-22T18:00:05Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .tPlus)
        XCTAssertEqual(snapshot.heroText, "T+ 00:00:05")
    }

    func testInFlightIsLiveEvenBeforeNet() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .inFlight),
            now: Fixture.date("2026-12-22T17:59:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .live)
        XCTAssertEqual(snapshot.heroText, "LIVE")
        XCTAssertEqual(snapshot.digitsText, "")
    }

    func testGoInsideWindowAfterNetIsLive() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .go, windowEnd: "2026-12-22T19:00:00Z"),
            now: Fixture.date("2026-12-22T18:10:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .live)
    }

    func testGoAfterWindowIsTPlus() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .go, windowEnd: "2026-12-22T18:30:00Z"),
            now: Fixture.date("2026-12-22T18:45:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .tPlus)
        XCTAssertEqual(snapshot.heroText, "T+ 00:45:00")
    }

    func testMultiDayCountdown() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-24T21:04:05Z", status: .hold),
            now: Fixture.date("2026-12-22T18:00:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.days, 2)
        XCTAssertEqual(snapshot.hours, 3)
        XCTAssertEqual(snapshot.minutes, 4)
        XCTAssertEqual(snapshot.seconds, 5)
        XCTAssertEqual(snapshot.heroText, "T- 2d 03:04:05")
    }

    func testMissingNetIsPending() {
        let snapshot = calculator.snapshot(
            launch: launch(net: nil, status: .tbd),
            now: Fixture.date("2026-12-22T18:00:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .pending)
        XCTAssertEqual(snapshot.heroText, "TBD")
        XCTAssertEqual(snapshot.netLocalText, "NET unavailable")
    }

    func testScrubbedStillCountsDown() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T19:00:00Z", status: .scrubbed),
            now: Fixture.date("2026-12-22T18:00:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(snapshot.mode, .tMinus)
        XCTAssertEqual(snapshot.heroText, "T- 01:00:00")
    }

    func testLocalAndUTCNetFormatting() {
        let snapshot = calculator.snapshot(
            launch: launch(net: "2026-12-22T18:00:00Z", status: .go),
            now: Fixture.date("2026-12-22T17:00:00Z"),
            timeZone: chicago
        )
        XCTAssertTrue(snapshot.netLocalText.contains("Dec 22, 2026"))
        XCTAssertTrue(snapshot.netLocalText.contains("12:00:00 PM"))
        XCTAssertTrue(snapshot.netLocalText.contains("CST"))
        XCTAssertTrue(snapshot.netUTCText.contains("6:00:00 PM"))
        XCTAssertTrue(snapshot.netUTCText.contains("GMT"))
    }

    func testNetFormattingFollowsViewerTimeZoneAndDaylightSaving() {
        let winterNet = launch(net: "2026-01-15T18:00:00Z", status: .go)
        let summerNet = launch(net: "2026-07-15T18:00:00Z", status: .go)
        let winterNow = Fixture.date("2026-01-15T17:00:00Z")
        let summerNow = Fixture.date("2026-07-15T17:00:00Z")

        let cases: [(TimeZone, Date, Launch, String, String)] = [
            (TimeZone(identifier: "America/Los_Angeles")!, winterNow, winterNet, "10:00:00 AM", "PST"),
            (TimeZone(identifier: "America/Los_Angeles")!, summerNow, summerNet, "11:00:00 AM", "PDT"),
            (TimeZone(identifier: "America/Denver")!, winterNow, winterNet, "11:00:00 AM", "MST"),
            (TimeZone(identifier: "America/Denver")!, summerNow, summerNet, "12:00:00 PM", "MDT"),
            (TimeZone(identifier: "America/Chicago")!, winterNow, winterNet, "12:00:00 PM", "CST"),
            (TimeZone(identifier: "America/Chicago")!, summerNow, summerNet, "1:00:00 PM", "CDT"),
            (TimeZone(identifier: "America/New_York")!, winterNow, winterNet, "1:00:00 PM", "EST"),
            (TimeZone(identifier: "America/New_York")!, summerNow, summerNet, "2:00:00 PM", "EDT"),
            (TimeZone(secondsFromGMT: 0)!, winterNow, winterNet, "6:00:00 PM", "GMT"),
            (TimeZone(identifier: "Europe/London")!, winterNow, winterNet, "6:00:00 PM", "GMT"),
            (TimeZone(identifier: "Europe/London")!, summerNow, summerNet, "7:00:00 PM", "GMT+1"),
            (TimeZone(identifier: "Asia/Tokyo")!, winterNow, winterNet, "3:00:00 AM", "GMT+9")
        ]

        for (timeZone, now, launch, clock, abbreviation) in cases {
            let snapshot = calculator.snapshot(launch: launch, now: now, timeZone: timeZone)
            XCTAssertTrue(snapshot.netLocalText.contains(clock), "\(timeZone.identifier) \(snapshot.netLocalText)")
            XCTAssertTrue(snapshot.netLocalText.contains(abbreviation), "\(timeZone.identifier) \(snapshot.netLocalText)")
        }

        let tokyo = calculator.snapshot(
            launch: winterNet,
            now: winterNow,
            timeZone: TimeZone(identifier: "Asia/Tokyo")!
        )
        XCTAssertTrue(tokyo.netLocalText.contains("Jan 16, 2026"), tokyo.netLocalText)
    }

    func testStatusPillText() {
        XCTAssertEqual(LaunchStatus.go.pillText, "GO")
        XCTAssertEqual(LaunchStatus.hold.pillText, "HOLD")
        XCTAssertEqual(LaunchStatus.scrubbed.pillText, "SCRUBBED")
        XCTAssertEqual(LaunchStatus.from(id: 6, abbrev: "In Flight", name: "Launch in Flight"), .inFlight)
        XCTAssertEqual(LaunchStatus.from(id: 5, abbrev: "Hold", name: "On Hold"), .hold)
        XCTAssertEqual(LaunchStatus.from(id: nil, abbrev: "Scrubbed", name: "Scrubbed"), .scrubbed)
        XCTAssertEqual(LaunchStatus.from(id: 8, abbrev: "TBC", name: "To Be Confirmed"), .tbd)
    }

    func testFilterKeepsOrbitalSpaceXAndDropsSuborbitalAndOthers() {
        let orbital = Launch(id: "a", name: "Orbital", provider: "SpaceX", providerID: 121, orbit: "LEO", status: .go)
        let byID = Launch(id: "b", name: "By ID", provider: "", providerID: 121, orbit: nil, status: .tbd)
        let suborbital = Launch(id: "c", name: "Hop", provider: "spacex", orbit: "Sub", status: .tbd)
        let other = Launch(id: "d", name: "Other", provider: "Other Agency", providerID: 44, orbit: "LEO", status: .go)
        let namedSuborbital = Launch(id: "e", name: "Hop 2", provider: "SpaceX", orbit: "Suborbital", status: .go)
        XCTAssertTrue(LaunchFilter.isOrbitalSpaceX(orbital))
        XCTAssertTrue(LaunchFilter.isOrbitalSpaceX(byID))
        XCTAssertFalse(LaunchFilter.isOrbitalSpaceX(suborbital))
        XCTAssertFalse(LaunchFilter.isOrbitalSpaceX(other))
        XCTAssertFalse(LaunchFilter.isOrbitalSpaceX(namedSuborbital))
    }

    func testHeroPrefersInFlightThenSoonestFuture() {
        let now = Fixture.date("2026-12-22T18:00:00Z")
        let past = Launch(id: "past", name: "Past", provider: "SpaceX", net: Fixture.date("2026-12-22T12:00:00Z"), status: .success)
        let soon = Launch(id: "soon", name: "Soon", provider: "SpaceX", net: Fixture.date("2026-12-22T20:00:00Z"), status: .go)
        let later = Launch(id: "later", name: "Later", provider: "SpaceX", net: Fixture.date("2026-12-23T20:00:00Z"), status: .go)
        let flying = Launch(id: "fly", name: "Fly", provider: "SpaceX", net: Fixture.date("2026-12-22T17:50:00Z"), status: .inFlight)
        XCTAssertEqual(HeroSelection.hero(in: [past, later, soon], now: now)?.id, "soon")
        XCTAssertEqual(HeroSelection.hero(in: [past, soon, flying], now: now)?.id, "fly")
        XCTAssertEqual(HeroSelection.hero(in: [past], now: now)?.id, "past")
    }

    func testFreshnessLabelUsesCentralTime() {
        let label = Freshness.label(
            lastUpdated: Fixture.date("2026-12-22T18:15:00Z"),
            now: Fixture.date("2026-12-22T18:20:00Z"),
            timeZone: chicago
        )
        XCTAssertEqual(label, "Last updated 12:15 PM CST")
        XCTAssertEqual(Freshness.label(lastUpdated: nil, now: Date(), timeZone: chicago), "No cached update")
    }

    func testFreshnessLabelFollowsViewerTimeZoneAndDaylightSaving() {
        let winterUpdated = Fixture.date("2026-01-15T18:15:00Z")
        let summerUpdated = Fixture.date("2026-07-15T18:15:00Z")
        let winterNow = Fixture.date("2026-01-15T18:20:00Z")
        let summerNow = Fixture.date("2026-07-15T18:20:00Z")

        let cases: [(TimeZone, Date, Date, String)] = [
            (TimeZone(identifier: "America/Los_Angeles")!, winterUpdated, winterNow, "Last updated 10:15 AM PST"),
            (TimeZone(identifier: "America/Los_Angeles")!, summerUpdated, summerNow, "Last updated 11:15 AM PDT"),
            (TimeZone(identifier: "America/Chicago")!, winterUpdated, winterNow, "Last updated 12:15 PM CST"),
            (TimeZone(identifier: "America/Chicago")!, summerUpdated, summerNow, "Last updated 1:15 PM CDT"),
            (TimeZone(identifier: "America/New_York")!, winterUpdated, winterNow, "Last updated 1:15 PM EST"),
            (TimeZone(identifier: "America/New_York")!, summerUpdated, summerNow, "Last updated 2:15 PM EDT"),
            (TimeZone(secondsFromGMT: 0)!, winterUpdated, winterNow, "Last updated 6:15 PM GMT"),
            (TimeZone(identifier: "Asia/Tokyo")!, winterUpdated, winterNow, "Last updated 3:15 AM GMT+9")
        ]

        for (timeZone, lastUpdated, now, expected) in cases {
            XCTAssertEqual(
                Freshness.label(lastUpdated: lastUpdated, now: now, timeZone: timeZone),
                expected,
                timeZone.identifier
            )
        }
    }
}
