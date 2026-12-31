import XCTest
@testable import PadWatchCore

final class MissionPurposeTests: XCTestCase {
    private let chicago = TimeZone(identifier: "America/Chicago")!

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
        XCTAssertEqual(launch.missionSummary, "Starlink broadband satellites")
    }

    func testMissionSummaryStripsLeadingNotePreambleAndKeepsAConcisePurpose() {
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
            "The booster will deliver a classified payload to geosynchronous orbit"
        )
        XCTAssertFalse(launch.missionSummary?.localizedCaseInsensitiveContains("Note:") == true)
        XCTAssertFalse(launch.missionSummary?.contains("Tracking notes") == true)
        XCTAssertLessThanOrEqual(launch.missionSummary?.count ?? 0, MissionPurpose.trimLimit)
    }

    func testStarshieldBoilerplateDistillsToAShortPurpose() {
        let summary = MissionPurpose.summary(
            description: "A classified mission for the United States Space Force, with a batch of Starshield satellites for the SDN Backbone program.",
            type: "Government/Top Secret",
            orbit: "LEO"
        )
        XCTAssertEqual(summary, "Space Force Starshield satellites")
        XCTAssertLessThanOrEqual(summary?.count ?? 0, MissionPurpose.conciseLimit)
    }

    func testAmazonLeoBoilerplateDistillsToBroadbandSatellites() {
        let summary = MissionPurpose.summary(
            description: "Amazon Leo, formerly known as Project Kuiper, is a mega constellation of satellites in Low Earth Orbit designed to offer broadband internet access managed by Kuiper Systems LLC, a subsidiary of Amazon.",
            type: "Communications",
            orbit: "LEO"
        )
        XCTAssertEqual(summary, "Low Earth Orbit broadband internet satellites")
        XCTAssertLessThanOrEqual(summary?.count ?? 0, MissionPurpose.conciseLimit)
    }

    func testStarlinkBoilerplateDistillsToBroadbandSatellites() {
        let summary = MissionPurpose.summary(
            description: "A batch of satellites for the Starlink mega-constellation - SpaceX's project for space-based Internet communication system.",
            type: "Communications",
            orbit: "LEO"
        )
        XCTAssertEqual(summary, "Starlink broadband satellites")
    }

    func testNROLBoilerplateDistillsToReconnaissanceSatellites() {
        let summary = MissionPurpose.summary(
            description: "Seventeenth batch of satellites for a reconnaissance satellite constellation built by SpaceX and Northrop Grumman for the National Reconnaissance Office to provide imaging and other intelligence data.",
            type: "Government/Top Secret",
            orbit: "LEO"
        )
        XCTAssertEqual(summary, "NRO reconnaissance satellites")
    }

    func testLongGenericDescriptionStripsFillerAndTrimsAtAWordBoundary() {
        let summary = MissionPurpose.concisePhrase(
            from: "This mission will deliver a rideshare stack of commercial microsatellites and government hosted payloads into a mid-inclination orbit after a long coast."
        )
        XCTAssertEqual(
            summary,
            "Deliver a rideshare stack of commercial microsatellites and"
        )
        XCTAssertLessThanOrEqual(summary?.count ?? 0, MissionPurpose.trimLimit)
        XCTAssertFalse(summary?.localizedCaseInsensitiveContains("This mission will") == true)

        let launchOf = MissionPurpose.concisePhrase(from: "Launch of a lunar lander pathfinder for a later crew flight.")
        XCTAssertEqual(launchOf, "A lunar lander pathfinder for a later crew flight")

        let missionTo = MissionPurpose.concisePhrase(from: "A mission to resupply the space station with cargo and science.")
        XCTAssertEqual(missionTo, "Resupply the space station with cargo and science")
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

        let items = HomeUpcomingCopy.items(
            launches: [launch],
            nasaEvents: [nasa],
            now: now,
            timeZone: chicago
        )
        XCTAssertEqual(items.map(\.id), ["nasa-plus-u-s-spacewalk-102", "spacex-next"])
        XCTAssertEqual(items[0].subtitle, "ISS exterior maintenance spacewalk")
        XCTAssertEqual(items[1].subtitle, "Starlink broadband satellites")
        XCTAssertEqual(items[0].eyebrow, "NASA+ · Thursday, December 24 · 5:00 AM CST")
        XCTAssertEqual(items[1].eyebrow, "SPACEX · Sunday, December 27 · 4:30 PM CST")
    }

    func testSiblingStarshieldFlightsHaveDistinctCardText() {
        let now = Fixture.date("2026-12-31T18:00:00Z")
        let shared = "A classified mission for the United States Space Force, with a batch of Starshield satellites for the SDN Backbone program."
        let first = Launch(
            id: "ussf-494",
            name: "USSF-494",
            provider: "SpaceX",
            missionDescription: shared,
            missionType: "Government/Top Secret",
            orbit: "LEO",
            pad: "SLC-4E",
            location: "Vandenberg SFB, CA, USA",
            net: Fixture.date("2027-01-08T23:02:00Z"),
            status: .go
        )
        let second = Launch(
            id: "ussf-r10",
            name: "USSF-xxx (\"R-10\")",
            provider: "SpaceX",
            missionDescription: "Note: USSF designation TBD.\n\n\(shared)",
            missionType: "Government/Top Secret",
            orbit: "LEO",
            pad: "SLC-4E",
            location: "Vandenberg SFB, CA, USA",
            net: Fixture.date("2027-01-10T02:45:00Z"),
            status: .tbd
        )

        XCTAssertEqual(first.missionSummary, second.missionSummary)
        XCTAssertEqual(first.missionSummary, "Space Force Starshield satellites")

        let items = HomeUpcomingCopy.items(
            launches: [first, second],
            nasaEvents: [],
            now: now,
            timeZone: chicago
        )
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].eyebrow, "SPACEX · Friday, January 8 · 5:02 PM CST")
        XCTAssertEqual(items[1].eyebrow, "SPACEX · Saturday, January 9 · 8:45 PM CST")
        XCTAssertNotEqual(items[0].eyebrow, items[1].eyebrow)

        let firstCard = [items[0].eyebrow, items[0].title, items[0].subtitle ?? ""].joined(separator: " · ")
        let secondCard = [items[1].eyebrow, items[1].title, items[1].subtitle ?? ""].joined(separator: " · ")
        XCTAssertNotEqual(firstCard, secondCard)
        XCTAssertTrue(firstCard.contains("5:02 PM"))
        XCTAssertTrue(secondCard.contains("8:45 PM"))
    }
}
