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
}
