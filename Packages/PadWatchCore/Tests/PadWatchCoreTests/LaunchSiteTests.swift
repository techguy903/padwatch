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
            StarbaseReadout.topBarLine(conditions: conditions, site: .capeCanaveral, padName: "SLC-40"),
            "74°F · SE 14 mph · SLC-40 · 10 mi Vis"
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

    func testCandidateStationsPreferPreferredThenNearestAndCapAtFive() {
        let ids = NWSClient.candidateStationIDs(
            preferredStationID: "KXMR",
            identifiers: ["KTTS", "KXMR", "KX21", "KCOF", "KMLB", "KDAB"]
        )
        XCTAssertEqual(ids, ["KXMR", "KTTS", "KX21", "KCOF", "KMLB"])

        let unlistedPreferred = NWSClient.candidateStationIDs(
            preferredStationID: "KXMR",
            identifiers: ["KTTS", "KX21"]
        )
        XCTAssertEqual(unlistedPreferred.first, "KXMR")
        XCTAssertEqual(unlistedPreferred, ["KXMR", "KTTS", "KX21"])
    }

    func testMETARParserReadsRemarkTenthsBodyGroupAndZero() {
        XCTAssertEqual(
            METARParser.temperatureCelsius(from: "KXMR 311955Z AUTO 01013KT 10SM CLR 20/12 A3005 RMK AO2 SLP179 T01950115 $") ?? -999,
            19.5,
            accuracy: 0.001
        )
        XCTAssertEqual(METARParser.temperatureCelsius(from: "KXYZ 010000Z 00000KT 10SM CLR M02/M05 A3000") ?? -999, -2, accuracy: 0.001)
        XCTAssertEqual(METARParser.temperatureCelsius(from: "KXYZ 010000Z 00000KT 10SM CLR 00/M01 A3000") ?? -999, 0, accuracy: 0.001)
        XCTAssertEqual(METARParser.temperatureCelsius(from: "KXYZ RMK T00001015") ?? -999, 0, accuracy: 0.001)
    }

    func testPrimaryNullStructuredFieldsRecoverMETARThenFillFromSecondStation() async throws {
        let http = StubHTTP()
        stubCapePointsAndStations(http, stations: ["KXMR", "KTTS", "KX21", "KCOF", "KMLB"])
        http.add(matching: "/stations/KXMR/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "textDescription":"",
          "temperature":{"unitCode":"wmoUnit:degC","value":null,"qualityControl":"Z"},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":null,"qualityControl":"Z"},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":null,"qualityControl":"Z"},
          "rawMessage":"KXMR 311955Z AUTO 01013KT 10SM CLR 20/12 A3005 RMK AO2 SLP179 T01950115 $"
        }}
        """))
        http.add(matching: "/stations/KTTS/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":21.0},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":10},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":24.14},
          "windGust":{"unitCode":"wmoUnit:km_h-1","value":null},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))

        let snapshot = await capeNWS(http).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(weather.stationID, "KXMR")
        XCTAssertEqual(weather.temperatureFahrenheit ?? -999, Units.fahrenheit(fromCelsius: 19.5), accuracy: 0.01)
        XCTAssertEqual(weather.temperatureHeadline, "67°F")
        XCTAssertEqual(weather.windDirectionDegrees, 10)
        XCTAssertEqual(weather.windSpeedMPH ?? 0, 15.00, accuracy: 0.05)
        XCTAssertEqual(weather.visibilityMiles ?? 0, 10, accuracy: 0.01)
        XCTAssertEqual(weather.summary, "Clear")
        XCTAssertFalse(weather.temperatureHeadline.contains("unavailable"))
    }

    func testZeroCelsiusStructuredTemperatureIsValid() async throws {
        let http = StubHTTP()
        stubCapePointsAndStations(http, stations: ["KXMR"])
        http.add(matching: "/stations/KXMR/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":0},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":10},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":0},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await capeNWS(http).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(weather.temperatureFahrenheit ?? -999, 32, accuracy: 0.01)
        XCTAssertEqual(weather.temperatureHeadline, "32°F")
    }

    func testPrimaryStationErrorFallsBackToNextStation() async throws {
        let http = StubHTTP()
        stubCapePointsAndStations(http, stations: ["KXMR", "KTTS"])
        http.add(matching: "/stations/KXMR/observations/latest", status: 500, body: Fixture.data(#"{"error":"upstream"}"#))
        http.add(matching: "/stations/KTTS/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":20},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":16.09344},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":0},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await capeNWS(http).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(weather.stationID, "KTTS")
        XCTAssertEqual(weather.temperatureHeadline, "68°F")
        XCTAssertEqual(weather.windLine, "N 10 mph")
    }

    func testStalePrimaryObservationFallsBackToNextStation() async throws {
        let http = StubHTTP()
        stubCapePointsAndStations(http, stations: ["KXMR", "KTTS"])
        http.add(matching: "/stations/KXMR/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T12:00:00+00:00",
          "textDescription":"Stale",
          "temperature":{"unitCode":"wmoUnit:degC","value":10}
        }}
        """))
        http.add(matching: "/stations/KTTS/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:50:00+00:00",
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":20},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":16.09344},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":90},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await capeNWS(http).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(weather.stationID, "KTTS")
        XCTAssertEqual(weather.summary, "Clear")
        XCTAssertEqual(weather.temperatureHeadline, "68°F")
    }

    func testTotalNWSFailureFallsBackToOpenMeteoSurface() async throws {
        let http = StubHTTP()
        http.failAll()
        let windHTTP = StubHTTP()
        windHTTP.add(
            matching: "api.open-meteo.com",
            body: Fixture.data("""
            {"current":{
              "time":"2026-12-31T15:00",
              "temperature_2m":19.4,
              "visibility":16093.44,
              "wind_speed_10m":13.9,
              "wind_direction_10m":0,
              "wind_gusts_10m":16.0
            }}
            """)
        )
        let airHTTP = StubHTTP()
        airHTTP.add(url: TFRClient.listURL, body: Fixture.data("[]"))
        let client = StarbaseConditionsClient(
            site: .capeCanaveral,
            surface: NWSClient(site: .capeCanaveral, http: http, cache: MemoryResponseCache(), now: capeNow),
            winds: OpenMeteoClient(site: .capeCanaveral, http: windHTTP, cache: MemoryResponseCache(), now: capeNow),
            beach: BeachAccessClient(http: http, cache: MemoryResponseCache(), now: capeNow),
            airspace: TFRClient(site: .capeCanaveral, http: airHTTP, cache: MemoryResponseCache(), now: capeNow)
        )
        let conditions = await client.load()
        let weather = try XCTUnwrap(conditions.surface.value)
        XCTAssertEqual(weather.temperatureHeadline, "67°F")
        XCTAssertEqual(weather.windDirectionDegrees, 0)
        XCTAssertEqual(weather.visibilityMiles ?? 0, 10, accuracy: 0.05)
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: conditions, site: .capeCanaveral, padName: "SLC-40"),
            "67°F · N 16 mph · SLC-40 · No TFR · 10 mi Vis"
        )
        XCTAssertFalse(weather.temperatureHeadline.contains("Temperature unavailable"))
    }

    func testCachedReadsFillMissingSurfaceTemperatureFromOpenMeteo() throws {
        let cache = MemoryResponseCache()
        let partial = SurfaceWeather(stationID: "KXMR", summary: "Clear", alerts: [])
        cache.write(
            key: LaunchSite.capeCanaveral.surfaceCacheKey,
            entry: CachedEntry(fetchedAt: capeNow(), payload: try FeedCoding.encoder().encode(partial))
        )
        let profile = WindProfile(
            surfaceSpeedKnots: 13.9,
            surfaceDirectionDegrees: 0,
            surfaceTemperatureCelsius: 19.4,
            surfaceVisibilityMeters: 16093.44
        )
        cache.write(
            key: LaunchSite.capeCanaveral.windsCacheKey,
            entry: CachedEntry(fetchedAt: capeNow(), payload: try FeedCoding.encoder().encode(profile))
        )
        let client = StarbaseConditionsClient.forSite(
            .capeCanaveral,
            http: StubHTTP(),
            cache: cache,
            now: capeNow
        )
        let cached = client.cached()
        XCTAssertEqual(cached.surface.value?.temperatureHeadline, "67°F")
        XCTAssertEqual(cached.surface.value?.visibilityMiles ?? 0, 10, accuracy: 0.05)
        XCTAssertNotNil(cached.surface.value?.windSpeedMPH)
    }

    func testRefreshForceRevalidateBypassesPartialCacheAndRunsFallbackChain() async throws {
        let cache = MemoryResponseCache()
        let partial = SurfaceWeather(stationID: "KXMR", summary: "", temperatureFahrenheit: nil, alerts: [])
        cache.write(
            key: LaunchSite.capeCanaveral.surfaceCacheKey,
            entry: CachedEntry(fetchedAt: capeNow(), payload: try FeedCoding.encoder().encode(partial))
        )
        cache.write(
            key: LaunchSite.capeCanaveral.windsCacheKey,
            entry: CachedEntry(
                fetchedAt: capeNow(),
                payload: try FeedCoding.encoder().encode(WindProfile(surfaceSpeedKnots: 1))
            )
        )

        let staleHTTP = StubHTTP()
        staleHTTP.failAll()
        let cachedClient = StarbaseConditionsClient.forSite(
            .capeCanaveral,
            http: staleHTTP,
            cache: cache,
            now: capeNow
        )
        let withoutForce = await cachedClient.load(forceRevalidate: false)
        XCTAssertEqual(withoutForce.surface.state, .fresh)
        XCTAssertNil(withoutForce.surface.value?.temperatureFahrenheit)

        let http = StubHTTP()
        stubCapePointsAndStations(http, stations: ["KXMR", "KTTS"])
        http.add(matching: "/stations/KXMR/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "temperature":{"unitCode":"wmoUnit:degC","value":null},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":null},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":null},
          "rawMessage":"KXMR 311955Z AUTO 01013KT 10SM CLR 20/12 A3005 RMK AO2 T01950115"
        }}
        """))
        http.add(matching: "/stations/KTTS/observations/latest", body: Fixture.data("""
        {"properties":{
          "timestamp":"2026-12-31T19:55:00+00:00",
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":21},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":25.74968},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":0},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """))
        http.add(matching: "alerts/active", body: Fixture.data(#"{"features":[]}"#))
        http.add(url: TFRClient.listURL, body: Fixture.data("[]"))
        http.add(
            matching: "api.open-meteo.com",
            body: Fixture.data(#"{"current":{"temperature_2m":18.0,"visibility":8000,"wind_speed_10m":5,"wind_direction_10m":90}}"#)
        )

        let refreshClient = StarbaseConditionsClient.forSite(
            .capeCanaveral,
            http: http,
            cache: cache,
            now: capeNow
        )
        let refreshed = await refreshClient.load(forceRevalidate: true)
        XCTAssertEqual(refreshed.surface.state, .revalidated)
        XCTAssertEqual(refreshed.surface.value?.temperatureHeadline, "67°F")
        XCTAssertEqual(refreshed.surface.value?.windDirectionDegrees, 0)
        XCTAssertEqual(refreshed.surface.value?.visibilityMiles ?? 0, 10, accuracy: 0.05)
        XCTAssertFalse(http.requestedURLs.isEmpty)
        XCTAssertTrue(http.requestedURLs.contains(where: { $0.absoluteString.contains("/stations/KXMR/observations/latest") }))
        XCTAssertTrue(http.requestedURLs.contains(where: { $0.absoluteString.contains("/stations/KTTS/observations/latest") }))
    }

    func testLegacyWindProfileCacheDecodesWithoutTemperatureOrVisibility() throws {
        let json = """
        {"surfaceSpeedKnots":5.6,"surfaceGustKnots":6.0,"surfaceDirectionDegrees":104,"upperLevels":[]}
        """
        let profile = try FeedCoding.decoder().decode(WindProfile.self, from: Fixture.data(json))
        XCTAssertEqual(profile.surfaceSpeedKnots, 5.6)
        XCTAssertNil(profile.surfaceTemperatureCelsius)
        XCTAssertNil(profile.surfaceVisibilityMeters)
    }

    func testNonStarbaseTopBarShowsPadAndTFRStatus() {
        let weather = SurfaceWeather(
            stationID: "KXMR",
            summary: "Clear",
            temperatureFahrenheit: 67,
            windSpeedMPH: 16,
            windDirectionDegrees: 0,
            visibilityMiles: 10
        )
        let surface = FeedSnapshot(value: weather, lastUpdated: Date(), state: .fresh, message: nil)
        let clear = StarbaseConditions(
            surface: surface,
            upperWinds: .loading,
            beachAccess: .loading,
            airspace: FeedSnapshot(
                value: AirspaceStatus(activeCount: 0, launchHazardActive: false, summary: "No Cape Canaveral-area TFR", notices: []),
                lastUpdated: Date(),
                state: .revalidated,
                message: nil
            )
        )
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: clear, site: .capeCanaveral, padName: "SLC-40"),
            "67°F · N 16 mph · SLC-40 · No TFR · 10 mi Vis"
        )

        let active = StarbaseConditions(
            surface: surface,
            upperWinds: .loading,
            beachAccess: .loading,
            airspace: FeedSnapshot(
                value: AirspaceStatus(activeCount: 1, launchHazardActive: true, summary: "1 launch-area TFR", notices: []),
                lastUpdated: Date(),
                state: .fresh,
                message: nil
            )
        )
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: active, site: .capeCanaveral, padName: "SLC-40"),
            "67°F · N 16 mph · SLC-40 · 1 TFR · 10 mi Vis"
        )

        let failed = StarbaseConditions(
            surface: surface,
            upperWinds: .loading,
            beachAccess: .loading,
            airspace: FeedSnapshot(value: nil, lastUpdated: nil, state: .unavailable, message: "Unavailable")
        )
        XCTAssertEqual(
            StarbaseReadout.topBarLine(conditions: failed, site: .capeCanaveral, padName: "SLC-40"),
            "67°F · N 16 mph · SLC-40 · 10 mi Vis"
        )
        XCTAssertFalse(
            StarbaseReadout.topBarLine(conditions: failed, site: .capeCanaveral, padName: "SLC-40").contains("TFR")
        )
    }

    private var capeNow: @Sendable () -> Date {
        { Fixture.date("2026-12-31T20:00:00Z") }
    }

    private func capeNWS(_ http: StubHTTP) -> NWSClient {
        NWSClient(site: .capeCanaveral, http: http, cache: MemoryResponseCache(), now: capeNow)
    }

    private func stubCapePointsAndStations(_ http: StubHTTP, stations: [String]) {
        http.add(
            matching: "/points/28.5619,-80.5774",
            body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/MLB/57,72/stations"}}"#)
        )
        let features = stations.map { #"{"properties":{"stationIdentifier":"\#($0)"}}"# }.joined(separator: ",")
        http.add(matching: "/gridpoints/MLB/57,72/stations", body: Fixture.data("{\"features\":[\(features)]}"))
    }
}
