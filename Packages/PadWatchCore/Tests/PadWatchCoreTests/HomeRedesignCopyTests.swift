import XCTest
@testable import PadWatchCore

final class HomeRedesignCopyTests: XCTestCase {
    func testTopBarReadoutUsesMilesPerHourAndJoinsStarbaseFacts() {
        let conditions = StarbaseConditions(
            surface: FeedSnapshot(
                value: SurfaceWeather(
                    stationID: "KBRO",
                    summary: "Clear",
                    temperatureFahrenheit: 74,
                    windSpeedMPH: 14,
                    windDirectionDegrees: 135,
                    visibilityMiles: 10
                ),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            upperWinds: FeedSnapshot(
                value: WindProfile(surfaceSpeedKnots: 12, surfaceDirectionDegrees: 135),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            beachAccess: FeedSnapshot(
                value: BeachAccess(beach: .closed, road: .open, headline: "Beach Closed"),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            airspace: .loading
        )

        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: conditions),
            "74°F · SE 14 mph · Hwy 4 Open · 10 mi Vis"
        )
        XCTAssertFalse(StarbaseReadout.topBarLine(conditions: conditions).contains("kt"))
        XCTAssertFalse(StarbaseReadout.topBarLine(conditions: conditions).localizedCaseInsensitiveContains("knot"))
    }

    func testTopBarReadoutConvertsUpperWindKnotsWhenSurfaceWindIsMissing() {
        let conditions = StarbaseConditions(
            surface: FeedSnapshot(
                value: SurfaceWeather(stationID: "KBRO", summary: "Clear", temperatureFahrenheit: 74),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            upperWinds: FeedSnapshot(
                value: WindProfile(surfaceSpeedKnots: 12, surfaceDirectionDegrees: 135),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            beachAccess: .loading,
            airspace: .loading
        )

        XCTAssertEqual(StarbaseReadout.windReadout(surface: conditions.surface.value, upper: conditions.upperWinds.value), "SE 14 mph")
        XCTAssertEqual(Units.wholeMilesPerHour(fromKnots: 12), 14)
    }

    func testInlineCountdownUsesCompactMonospacedClock() {
        let snapshot = CountdownSnapshot(
            mode: .tMinus,
            days: 0,
            hours: 0,
            minutes: 14,
            seconds: 22,
            signText: "T-",
            digitsText: "00:14:22",
            heroText: "T- 00:14:22",
            netLocalText: "Dec 27, 2026  4:30:00 PM CST",
            netUTCText: "Dec 27, 2026  10:30:00 PM GMT"
        )
        XCTAssertEqual(HomeHeroCopy.inlineCountdown(snapshot), "T-00:14:22")
        XCTAssertEqual(HomeHeroCopy.statusLabel(spaceXLive: true), "LIVE")
        XCTAssertEqual(HomeHeroCopy.statusLabel(spaceXLive: false), "NEXT LAUNCH")
    }

    func testStandbyModalCopyNamesTheLiveNASAProgramAndFallbackAction() {
        let launch = Launch(
            id: "hero",
            name: "Starship Flight Test",
            provider: "SpaceX",
            pad: "Starbase",
            location: "TX",
            status: .go,
            webcastExpected: true
        )
        let countdown = CountdownSnapshot(
            mode: .tMinus,
            days: 0,
            hours: 0,
            minutes: 14,
            seconds: 22,
            signText: "T-",
            digitsText: "00:14:22",
            heroText: "T- 00:14:22",
            netLocalText: "Dec 27, 2026  4:30:00 PM CST",
            netUTCText: "Dec 27, 2026  10:30:00 PM GMT"
        )
        let nasa = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            subtitle: "U.S. Spacewalk 102",
            provider: .nasaPlus,
            badge: .live,
            description: "ISS Exterior Maintenance · Started 42 min ago"
        )

        let copy = SpaceXStandbyCopy.make(launch: launch, countdown: countdown, nasaPlus: nasa)
        XCTAssertEqual(copy.pill, "SPACEX · STANDING BY")
        XCTAssertEqual(copy.title, "Broadcast hasn't started yet")
        XCTAssertEqual(copy.subtitle, "Starship Flight Test · Webcast typically begins ~30 min before liftoff")
        XCTAssertEqual(copy.countdown, "T-00:14:22")
        XCTAssertEqual(copy.nasaLiveLine, "NASA+ is live: U.S. Spacewalk 102")
        XCTAssertEqual(copy.watchFallbackTitle, "Watch U.S. Spacewalk 102 Live")
        XCTAssertTrue(copy.fallbackIsLive)
        XCTAssertEqual(copy.backTitle, "Back to Home")
        XCTAssertEqual(copy.menuHint, "Press MENU on Siri Remote anytime to return home")
        XCTAssertFalse(copy.watchFallbackTitle.contains("1080p"))
        XCTAssertFalse(copy.subtitle.contains("HLS"))
    }

    func testNASAPlusPreviewUsesProgramTitleWithoutTechnicalBadges() {
        let stream = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            subtitle: "U.S. Spacewalk 102",
            provider: .nasaPlus,
            badge: .live,
            description: "ISS Exterior Maintenance · Started 42 min ago"
        )
        let preview = NASAPlusPreviewCopy.make(stream: stream)
        XCTAssertTrue(preview.isLive)
        XCTAssertEqual(preview.programTitle, "U.S. Spacewalk 102")
        XCTAssertEqual(preview.nowPlayingLine, "Now playing: U.S. Spacewalk 102")
        XCTAssertEqual(preview.detail, "ISS Exterior Maintenance · Started 42 min ago")
        XCTAssertEqual(preview.hint, "Press Select to switch stream")
        XCTAssertNil(preview.upNextLine)
        XCTAssertFalse(preview.detail.contains("1080p"))
        XCTAssertFalse(preview.detail.contains("HLS"))
        XCTAssertFalse(preview.programTitle.contains("1080p"))
        XCTAssertFalse(preview.nowPlayingLine.contains("NOW PLAYING ON NASA+"))
    }

    func testSpaceXLivePreviewUsesWorkerSubtitleThenLaunchName() {
        let live = StreamSource(
            id: "launch-broadcast",
            title: "SpaceX",
            subtitle: "Starship Flight 12",
            provider: .xBroadcast,
            badge: .live
        )
        let launch = Launch(
            id: "hero",
            name: "Starship Flight Test",
            provider: "SpaceX",
            status: .go
        )
        let preview = SpaceXPreviewCopy.make(stream: live, launch: launch)
        XCTAssertTrue(preview.isLive)
        XCTAssertEqual(preview.headline, "Now playing: Starship Flight 12")
        XCTAssertNil(preview.detail)
        XCTAssertEqual(preview.hint, "Press Select to watch live")
        XCTAssertFalse(preview.headline.contains("1080p"))
        XCTAssertFalse(preview.headline.contains("HLS"))

        let untitled = StreamSource(
            id: "launch-broadcast",
            title: "SpaceX",
            subtitle: "  ",
            provider: .xBroadcast,
            badge: .live
        )
        let named = SpaceXPreviewCopy.make(stream: untitled, launch: launch)
        XCTAssertEqual(named.headline, "Now playing: Starship Flight Test")

        let fallback = SpaceXPreviewCopy.make(stream: untitled, launch: nil)
        XCTAssertEqual(fallback.headline, "Now playing: SpaceX Live Broadcast")
    }

    func testSpaceXStandbyPreviewShowsNextUpcomingLaunch() {
        let standby = StreamSource(
            id: "launch-broadcast",
            title: "SpaceX",
            subtitle: nil,
            provider: .xBroadcast,
            badge: .standby
        )
        let launch = Launch(
            id: "hero",
            name: "Starship Flight Test",
            provider: "SpaceX",
            net: Fixture.date("2026-12-31T22:00:00Z"),
            status: .go
        )
        let preview = SpaceXPreviewCopy.make(
            stream: standby,
            launch: launch,
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
        XCTAssertFalse(preview.isLive)
        XCTAssertEqual(preview.headline, "Standing by")
        XCTAssertEqual(preview.detail, "Next up: Starship Flight Test · Thursday, December 31 · 10:00 PM GMT")
        XCTAssertEqual(preview.hint, "Press Select for standby info")

        let undated = Launch(id: "hero", name: "Starship Flight Test", provider: "SpaceX", status: .tbd)
        let withoutTime = SpaceXPreviewCopy.make(stream: standby, launch: undated)
        XCTAssertEqual(withoutTime.detail, "Next up: Starship Flight Test")

        let empty = SpaceXPreviewCopy.make(stream: standby, launch: nil)
        XCTAssertEqual(empty.headline, "Standing by")
        XCTAssertNil(empty.detail)
        XCTAssertEqual(empty.hint, "Press Select for standby info")
    }

    func testUpcomingEyebrowsUseProviderAndLocalDateTime() {
        let chicago = TimeZone(identifier: "America/Chicago")!
        let now = Fixture.date("2026-12-23T18:00:00Z")
        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(
                provider: "SpaceX",
                net: Fixture.date("2026-12-26T18:00:00Z"),
                now: now,
                timeZone: chicago
            ),
            "SPACEX · Saturday, December 26 · 12:00 PM CST"
        )
        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(
                provider: "NASA+",
                net: Fixture.date("2026-12-24T18:00:00Z"),
                now: now,
                timeZone: chicago
            ),
            "NASA+ · Thursday, December 24 · 12:00 PM CST"
        )
        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(provider: "SpaceX", net: nil, now: now, timeZone: chicago),
            "SPACEX · TBD"
        )
    }

    func testUpcomingEyebrowsSpellFullWeekdayMonthAndLocalTimeZone() {
        let net = Fixture.date("2027-01-08T23:02:00Z")
        let now = Fixture.date("2026-12-31T18:00:00Z")
        let chicago = TimeZone(identifier: "America/Chicago")!
        let eastern = TimeZone(identifier: "America/New_York")!
        let pacific = TimeZone(identifier: "America/Los_Angeles")!

        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(provider: "SpaceX", net: net, now: now, timeZone: chicago),
            "SPACEX · Friday, January 8 · 5:02 PM CST"
        )
        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(provider: "SpaceX", net: net, now: now, timeZone: eastern),
            "SPACEX · Friday, January 8 · 6:02 PM EST"
        )
        XCTAssertEqual(
            HomeUpcomingCopy.eyebrow(provider: "SpaceX", net: net, now: now, timeZone: pacific),
            "SPACEX · Friday, January 8 · 3:02 PM PST"
        )
        XCTAssertFalse(
            HomeUpcomingCopy.localWhen(net, timeZone: chicago).contains("FRI")
        )
        XCTAssertTrue(HomeUpcomingCopy.localWhen(net, timeZone: .autoupdatingCurrent).contains(","))
    }

    func testNonStarbaseTopBarReadoutIncludesPadAndAirspace() {
        let conditions = StarbaseConditions(
            surface: FeedSnapshot(
                value: SurfaceWeather(
                    stationID: "KXMR",
                    summary: "Clear",
                    temperatureFahrenheit: 67,
                    windSpeedMPH: 16,
                    windDirectionDegrees: 0,
                    visibilityMiles: 10
                ),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            upperWinds: .loading,
            beachAccess: .loading,
            airspace: FeedSnapshot(
                value: AirspaceStatus(activeCount: 0, launchHazardActive: false, summary: "No Cape Canaveral-area TFR", notices: []),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            )
        )
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: conditions, site: .capeCanaveral, padName: "Space Launch Complex 40"),
            "67°F · N 16 mph · SLC-40 · No TFR · 10 mi Vis"
        )
    }
}
