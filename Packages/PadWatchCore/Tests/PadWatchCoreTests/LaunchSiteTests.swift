import XCTest
@testable import PadWatchCore

final class LaunchSiteTests: XCTestCase {
    func testResolverDefaultsToStarbaseWhenNoLaunchIsLoaded() {
        XCTAssertEqual(LaunchSiteResolver.site(for: nil), .starbase)
        XCTAssertTrue(LaunchSiteResolver.site(for: nil).isStarbase)
    }

    func testResolverMatchesCapeCanaveralKSCVandenbergAndStarbase() {
        let cape = Launch(
            id: "lf-05",
            name: "Amazon Leo LF-05",
            provider: "SpaceX",
            pad: "Space Launch Complex 40",
            location: "Cape Canaveral SFS, FL, USA",
            padLatitude: 28.56194122,
            padLongitude: -80.57735736,
            status: .go
        )
        let ksc = Launch(
            id: "ksc",
            name: "Crew Flight",
            provider: "SpaceX",
            pad: "Launch Complex 39A",
            location: "Kennedy Space Center, FL, USA",
            padLatitude: 28.60822681,
            padLongitude: -80.60428186,
            status: .go
        )
        let vandy = Launch(
            id: "ussf-494",
            name: "USSF-494",
            provider: "SpaceX",
            pad: "Space Launch Complex 4E",
            location: "Vandenberg SFB, CA, USA",
            padLatitude: 34.632,
            padLongitude: -120.611,
            status: .go
        )
        let starbase = Launch(
            id: "starship",
            name: "Starship Flight",
            provider: "SpaceX",
            pad: "Orbital Launch Pad",
            location: "Starbase, TX, USA",
            padLatitude: 25.9972,
            padLongitude: -97.1561,
            status: .go
        )

        XCTAssertEqual(LaunchSiteResolver.site(for: cape), .capeCanaveral)
        XCTAssertEqual(LaunchSiteResolver.site(for: ksc), .kennedy)
        XCTAssertEqual(LaunchSiteResolver.site(for: vandy), .vandenberg)
        XCTAssertEqual(LaunchSiteResolver.site(for: starbase), .starbase)
        XCTAssertEqual(LaunchSiteResolver.site(for: cape).displayName, "Cape Canaveral, FL")
        XCTAssertEqual(LaunchSiteResolver.shortPadName(cape.pad), "SLC-40")
        XCTAssertEqual(LaunchSiteResolver.shortPadName(vandy.pad), "SLC-4E")
    }

    func testResolverUsesCoordinatesWhenNamesAreMissing() {
        let launch = Launch(
            id: "coords",
            name: "Unknown Pad Flight",
            provider: "SpaceX",
            padLatitude: 34.6320,
            padLongitude: -120.6110,
            status: .go
        )
        XCTAssertEqual(LaunchSiteResolver.site(for: launch), .vandenberg)
    }

    func testUnknownPadFallsBackToGenericSite() {
        let launch = Launch(
            id: "wallops",
            name: "Wallops Flight",
            provider: "SpaceX",
            pad: "Pad 0B",
            location: "Wallops Island, VA, USA",
            padLatitude: 37.8337,
            padLongitude: -75.4881,
            status: .go
        )
        let site = LaunchSiteResolver.site(for: launch)
        XCTAssertFalse(site.isStarbase)
        XCTAssertEqual(site.displayName, "Wallops Island, VA")
        XCTAssertEqual(site.latitude, 37.8337, accuracy: 0.0001)
        XCTAssertEqual(site.longitude, -75.4881, accuracy: 0.0001)
        XCTAssertNil(site.nwsStationID)
        XCTAssertEqual(site.surfaceCacheKey, "nws.surface.\(site.id)")
        XCTAssertEqual(site.windsCacheKey, "openmeteo.winds.\(site.id)")
    }

    func testSiteScopedCacheKeysStayDistinct() {
        XCTAssertEqual(LaunchSite.starbase.surfaceCacheKey, "nws.surface.starbase")
        XCTAssertEqual(LaunchSite.capeCanaveral.surfaceCacheKey, "nws.surface.cape-canaveral")
        XCTAssertEqual(LaunchSite.kennedy.windsCacheKey, "openmeteo.winds.kennedy")
        XCTAssertEqual(LaunchSite.vandenberg.airspaceCacheKey, "faa.tfr.vandenberg")
        XCTAssertNotEqual(LaunchSite.starbase.surfaceCacheKey, LaunchSite.capeCanaveral.surfaceCacheKey)
        XCTAssertNotEqual(LaunchSite.starbase.windsCacheKey, LaunchSite.vandenberg.windsCacheKey)
    }

    func testLaunchLibraryDecodesPadCoordinatesAsNumbersOrStrings() throws {
        let numeric = """
        {"results":[{
          "id":"num","name":"Numeric Pad","net":"2026-12-23T18:00:00Z",
          "status":{"id":1,"abbrev":"Go"},
          "launch_service_provider":{"id":121,"name":"SpaceX"},
          "mission":{"orbit":{"abbrev":"LEO"}},
          "pad":{"name":"Space Launch Complex 40","latitude":28.56194122,"longitude":-80.57735736,
                 "location":{"name":"Cape Canaveral SFS, FL, USA"}}
        }]}
        """
        let textual = """
        {"results":[{
          "id":"str","name":"String Pad","net":"2026-12-23T18:00:00Z",
          "status":{"id":1,"abbrev":"Go"},
          "launch_service_provider":{"id":121,"name":"SpaceX"},
          "mission":{"orbit":{"abbrev":"LEO"}},
          "pad":{"name":"Space Launch Complex 4E","latitude":"34.6320","longitude":"-120.6110",
                 "location":{"name":"Vandenberg SFB, CA, USA"}}
        }]}
        """
        let numbered = try LaunchLibraryParser.schedule(from: Fixture.data(numeric))
        XCTAssertEqual(numbered.launches.first?.padLatitude ?? 0, 28.56194122, accuracy: 0.0000001)
        XCTAssertEqual(numbered.launches.first?.padLongitude ?? 0, -80.57735736, accuracy: 0.0000001)
        XCTAssertEqual(LaunchSiteResolver.site(for: numbered.launches.first), .capeCanaveral)

        let stringed = try LaunchLibraryParser.schedule(from: Fixture.data(textual))
        XCTAssertEqual(stringed.launches.first?.padLatitude ?? 0, 34.6320, accuracy: 0.0001)
        XCTAssertEqual(stringed.launches.first?.padLongitude ?? 0, -120.6110, accuracy: 0.0001)
        XCTAssertEqual(LaunchSiteResolver.site(for: stringed.launches.first), .vandenberg)
    }

    func testCachedLaunchWithoutPadCoordinatesStillDecodes() throws {
        let json = """
        {"id":"legacy","name":"Legacy","provider":"SpaceX","status":"go","webcastExpected":false,"webcastStreamLive":false}
        """
        let launch = try FeedCoding.decoder().decode(Launch.self, from: Fixture.data(json))
        XCTAssertNil(launch.padLatitude)
        XCTAssertNil(launch.padLongitude)
        XCTAssertEqual(LaunchSiteResolver.site(for: launch), .starbase)
    }

    func testSiteScopedNWSCacheDoesNotReuseStarbaseWeather() async throws {
        let cache = MemoryResponseCache()
        let starbaseWeather = SurfaceWeather(stationID: "KBRO", summary: "Starbase cached", temperatureFahrenheit: 80, alerts: [])
        cache.write(
            key: LaunchSite.starbase.surfaceCacheKey,
            entry: CachedEntry(fetchedAt: Date(), payload: try FeedCoding.encoder().encode(starbaseWeather))
        )
        let http = StubHTTP()
        http.failAll()
        let cape = NWSClient(site: .capeCanaveral, http: http, cache: cache)
        XCTAssertNil(cape.cached()?.value)
        XCTAssertEqual(cape.cacheKey, "nws.surface.cape-canaveral")
        XCTAssertTrue(cape.pointsURL.absoluteString.contains("28.5619,-80.5774"))

        let starbase = NWSClient(site: .starbase, http: http, cache: cache)
        XCTAssertEqual(starbase.cached()?.value?.summary, "Starbase cached")
        XCTAssertEqual(starbase.cacheKey, "nws.surface.starbase")
    }

    func testCapeCanaveralTFRIgnoresStarbaseNotices() throws {
        let json = """
        [
          {"notam_id":"6/4613","type":"SPACE OPERATIONS","state":"TX","description":"Starbase, TX"},
          {"notam_id":"6/1001","type":"SPACE OPERATIONS","state":"FL","description":"Cape Canaveral, FL"}
        ]
        """
        let status = try TFRParser.status(from: Fixture.data(json), site: .capeCanaveral)
        XCTAssertEqual(status.notices.map(\.id), ["6/1001"])
        XCTAssertEqual(status.summary, "1 launch-area TFR")
    }

    func testNonStarbaseReadoutOmitsHighway4() {
        let conditions = StarbaseConditions(
            surface: FeedSnapshot(
                value: SurfaceWeather(
                    stationID: "KXMR",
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
            upperWinds: .loading,
            beachAccess: FeedSnapshot(
                value: BeachAccess(beach: .closed, road: .open, headline: "Beach Closed"),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            ),
            airspace: .loading
        )
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: conditions, site: .capeCanaveral),
            "74°F · SE 14 mph · 10 mi Vis"
        )
        XCTAssertEqual(
            LaunchWeatherConditionsCopy.heading(site: .capeCanaveral),
            "Launch Weather Conditions · Cape Canaveral, FL"
        )
        XCTAssertEqual(LaunchWeatherConditionsCopy.thirdTileTitle(site: .capeCanaveral), "Airspace & pad")
        XCTAssertEqual(LaunchWeatherConditionsCopy.thirdTileTitle(site: .starbase), "Beach & road")
    }

    func testNonStarbaseConditionsSkipBeachFetch() async throws {
        let http = StubHTTP()
        http.add(url: TFRClient.listURL, body: Fixture.data("[]"))
        http.add(
            matching: "api.open-meteo.com",
            body: Fixture.data(#"{"current":{"wind_speed_10m":4.0,"wind_direction_10m":90,"wind_gusts_10m":5.0}}"#)
        )
        http.add(
            matching: "/points/28.5619,-80.5774",
            body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/MLB/57,72/stations"}}"#)
        )
        http.add(matching: "/gridpoints/MLB/57,72/stations", body: Fixture.data(#"{"features":[{"properties":{"stationIdentifier":"KXMR"}}]}"#))
        http.add(matching: "/stations/KXMR/observations/latest", body: Fixture.data("""
        {"properties":{"textDescription":"Clear","temperature":{"unitCode":"wmoUnit:degC","value":20}}}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))

        let client = StarbaseConditionsClient.forSite(
            .capeCanaveral,
            http: http,
            cache: MemoryResponseCache()
        )
        let conditions = await client.load()
        XCTAssertEqual(conditions.surface.value?.stationID, "KXMR")
        XCTAssertNil(conditions.beachAccess.value)
        XCTAssertFalse(http.requestedURLs.contains(where: { $0.absoluteString.contains("beach-road-access") }))
        XCTAssertEqual(conditions.airspace.value?.summary, "No Cape Canaveral-area TFR")
    }
}
