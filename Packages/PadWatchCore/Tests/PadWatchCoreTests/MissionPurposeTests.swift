import XCTest
@testable import PadWatchCore

final class MissionPurposeTests: XCTestCase {
    func testParserDecodesMissionDescriptionAndType() throws {
        let payload = """
        {
          "results": [
            {
              "id": "sx-starlink",
              "name": "Falcon 9 | Starlink Group 12-8",
              "net": "2026-12-27T22:30:00Z",
              "status": {"id": 1, "name": "Go", "abbrev": "Go"},
              "launch_service_provider": {"id": 121, "name": "SpaceX"},
              "mission": {
                "name": "Starlink Group 12-8",
                "description": "Note: USSF designation TBD.\\n\\nA batch of Starlink satellites for global internet coverage. Extra paragraph stays off the card.",
                "type": "Communications",
                "orbit": {"name": "Low Earth Orbit", "abbrev": "LEO"}
              },
              "rocket": {"configuration": {"name": "Falcon 9"}},
              "pad": {"name": "SLC-40", "location": {"name": "Cape Canaveral, FL, USA"}}
            }
          ]
        }
        """
        let schedule = try LaunchLibraryParser.schedule(from: Fixture.data(payload))
        let launch = try XCTUnwrap(schedule.launches.first)
        XCTAssertEqual(launch.missionDescription, "Note: USSF designation TBD.\n\nA batch of Starlink satellites for global internet coverage. Extra paragraph stays off the card.")
        XCTAssertEqual(launch.missionType, "Communications")
        XCTAssertEqual(launch.orbit, "LEO")
        XCTAssertEqual(
            launch.missionSummary,
            "A batch of Starlink satellites for global internet coverage."
        )
    }

    func testMissionSummaryStripsLeadingNotePreambleAndKeepsTheFirstSentence() {
        let launch = Launch(
            id: "ussf",
            name: "USSF Flight",
            provider: "SpaceX",
            missionDescription: """
            Note: USSF designation TBD.

            The booster will deliver a classified payload to geosynchronous orbit. Tracking notes follow.
            """,
            missionType: "Government/Top Secret",
            orbit: "GTO",
            status: .go
        )
        XCTAssertEqual(
            launch.missionSummary,
            "The booster will deliver a classified payload to geosynchronous orbit."
        )
        XCTAssertFalse(launch.missionSummary?.localizedCaseInsensitiveContains("Note:") == true)
        XCTAssertFalse(launch.missionSummary?.contains("Tracking notes") == true)
    }

    func testMissionSummaryFallsBackToTypeAndOrbit() {
        let both = Launch(
            id: "fallback-both",
            name: "Fallback",
            provider: "SpaceX",
            missionDescription: "   ",
            missionType: "Communications",
            orbit: "LEO",
            status: .go
        )
        XCTAssertEqual(both.missionSummary, "Communications · LEO")

        let typeOnly = Launch(
            id: "fallback-type",
            name: "Type Only",
            provider: "SpaceX",
            missionType: "Earth Science",
            status: .tbd
        )
        XCTAssertEqual(typeOnly.missionSummary, "Earth Science")

        let orbitOnly = Launch(
            id: "fallback-orbit",
            name: "Orbit Only",
            provider: "SpaceX",
            orbit: "SSO",
            status: .go
        )
        XCTAssertEqual(orbitOnly.missionSummary, "SSO")
    }

    func testCachedLaunchJSONWithoutNewFieldsStillDecodes() throws {
        let cached = """
        {
          "id": "cached",
          "name": "Cached Flight",
          "provider": "SpaceX",
          "providerID": 121,
          "mission": "Starlink",
          "orbit": "LEO",
          "status": "go",
          "webcastExpected": false,
          "webcastStreamLive": false
        }
        """
        let launch = try FeedCoding.decoder().decode(Launch.self, from: Fixture.data(cached))
        XCTAssertEqual(launch.id, "cached")
        XCTAssertEqual(launch.mission, "Starlink")
        XCTAssertEqual(launch.orbit, "LEO")
        XCTAssertNil(launch.missionDescription)
        XCTAssertNil(launch.missionType)
        XCTAssertEqual(launch.missionSummary, "LEO")
    }

    func testUpcomingCardsCarryCompactSpaceXAndNASASummaries() {
        let now = Fixture.date("2026-12-23T18:00:00Z")
        let launch = Launch(
            id: "next",
            name: "Starlink Group 12-8",
            provider: "SpaceX",
            missionDescription: "Note: Internal only.\nA batch of Starlink satellites for global internet coverage. More detail.",
            missionType: "Communications",
            orbit: "LEO",
            net: Fixture.date("2026-12-27T22:30:00Z"),
            status: .go
        )
        let nasa = StreamCatalogEntry(
            id: "nasa-plus-u-s-spacewalk-102",
            title: "U.S. Spacewalk 102",
            subtitle: "NASA+",
            provider: .nasaPlus,
            scheduledStartISO8601: "2026-12-24T11:00:00Z",
            description: "ISS exterior maintenance spacewalk. Extra NASA notes stay off the card."
        )

        let items = HomeUpcomingCopy.items(launches: [launch], nasaEvents: [nasa], now: now)
        XCTAssertEqual(items.map(\.id), ["nasa-plus-u-s-spacewalk-102", "spacex-next"])
        XCTAssertEqual(items[0].subtitle, "ISS exterior maintenance spacewalk.")
        XCTAssertEqual(items[1].subtitle, "A batch of Starlink satellites for global internet coverage.")
    }
}
