import XCTest
@testable import PadWatchCore

final class UpcomingLaunchTests: XCTestCase {
    private let chicago = TimeZone(identifier: "America/Chicago")!

    private func launch(
        id: String,
        name: String = "Flight",
        net: String?,
        status: LaunchStatus,
        pad: String? = "SLC-40",
        location: String? = "Cape Canaveral, FL"
    ) -> Launch {
        Launch(
            id: id,
            name: name,
            provider: "SpaceX",
            providerID: 121,
            pad: pad,
            location: location,
            net: net.map(Fixture.date),
            status: status
        )
    }

    func testFollowOnSelectionExcludesHeroAndCapsAtTwo() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let hero = launch(id: "hero", net: "2026-12-23T20:00:00Z", status: .go)
        let first = launch(id: "next-1", net: "2026-12-27T22:30:00Z", status: .go)
        let second = launch(id: "next-2", net: "2026-12-30T16:00:00Z", status: .tbd)
        let third = launch(id: "next-3", net: "2027-01-04T16:00:00Z", status: .hold)
        let past = launch(id: "past", net: "2026-12-20T16:00:00Z", status: .success)

        let selected = UpcomingSelection.followOnLaunches(
            in: [past, third, hero, second, first],
            excluding: hero,
            now: now
        )

        XCTAssertEqual(selected.map(\.id), ["next-1", "next-2"])
    }

    func testFollowOnSelectionReturnsOneLaunchWithoutAPlaceholder() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let hero = launch(id: "hero", net: "2026-12-23T20:00:00Z", status: .go)
        let only = launch(id: "only", net: "2026-12-27T22:30:00Z", status: .hold)

        let selected = UpcomingSelection.followOnLaunches(
            in: [hero, only],
            excluding: hero,
            now: now
        )

        XCTAssertEqual(selected.map(\.id), ["only"])
    }

    func testFollowOnSelectionIsEmptyWhenNoLaterLaunchExists() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let hero = launch(id: "hero", net: "2026-12-23T20:00:00Z", status: .go)
        let past = launch(id: "past", net: "2026-12-20T16:00:00Z", status: .success)

        XCTAssertTrue(
            UpcomingSelection.followOnLaunches(in: [hero, past], excluding: hero, now: now).isEmpty
        )
        XCTAssertTrue(
            UpcomingSelection.followOnLaunches(in: [hero], excluding: hero, now: now).isEmpty
        )
    }

    func testTimingTagUsesRelativeCountdownInsideAWeek() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let net = Fixture.date("2026-12-27T08:00:00Z")
        XCTAssertEqual(
            UpcomingLaunchFormatting.timingTag(net: net, now: now, timeZone: chicago),
            "T-3D 14H"
        )
    }

    func testTimingTagUsesShortDateBeyondAWeek() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let net = Fixture.date("2027-01-04T18:00:00Z")
        XCTAssertEqual(
            UpcomingLaunchFormatting.timingTag(net: net, now: now, timeZone: chicago),
            "JAN 4"
        )
    }

    func testTimingTagIsTBDWithoutANet() {
        XCTAssertEqual(
            UpcomingLaunchFormatting.timingTag(
                net: nil,
                now: Fixture.date("2026-12-23T18:00:00Z"),
                timeZone: chicago
            ),
            "TBD"
        )
    }

    func testNetLineUsesViewerTimeZoneAndPad() {
        let flight = launch(
            id: "next",
            net: "2026-12-27T22:30:00Z",
            status: .go,
            pad: "SLC-40"
        )
        XCTAssertEqual(
            UpcomingLaunchFormatting.netLine(launch: flight, timeZone: chicago),
            "Dec 27 · 4:30 PM CST · SLC-40"
        )
    }

    func testNetLineFallsBackToLocationWhenPadIsMissing() {
        let flight = launch(
            id: "next",
            net: "2026-12-27T22:30:00Z",
            status: .tbd,
            pad: nil,
            location: "Starbase, TX"
        )
        XCTAssertEqual(
            UpcomingLaunchFormatting.netLine(launch: flight, timeZone: chicago),
            "Dec 27 · 4:30 PM CST · Starbase, TX"
        )
    }
}
