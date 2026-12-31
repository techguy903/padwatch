import XCTest
@testable import PadWatchCore

final class StarbaseFeedTests: XCTestCase {
    func testNWSParsesKBROObservationAndAlerts() async throws {
        let http = StubHTTP()
        let points = """
        {"properties":{"observationStations":"https://api.weather.gov/gridpoints/BRO/91,9/stations"}}
        """
        let stations = """
        {"features":[
          {"properties":{"stationIdentifier":"KPIL"}},
          {"properties":{"stationIdentifier":"KBRO"}}
        ]}
        """
        let observation = """
        {"properties":{
          "timestamp":"2026-12-21T21:53:00+00:00",
          "textDescription":"Partly Cloudy",
          "temperature":{"unitCode":"wmoUnit:degC","value":25.6},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":100},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":14.76},
          "windGust":{"unitCode":"wmoUnit:km_h-1","value":null}
        }}
        """
        let alerts = """
        {"features":[{"properties":{"id":"alert-1","event":"Wind Advisory","severity":"Moderate","headline":"Windy"}}]}
        """
        http.add(url: NWSClient.pointsURL, body: Fixture.data(points))
        http.add(matching: "/gridpoints/BRO/91,9/stations", body: Fixture.data(stations))
        http.add(matching: "/stations/KBRO/observations/latest", body: Fixture.data(observation))
        http.add(url: NWSClient.alertsURL, body: Fixture.data(alerts))

        let snapshot = await NWSClient(
            http: http,
            cache: MemoryResponseCache(),
            now: { Fixture.date("2026-12-21T22:00:00Z") }
        ).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(snapshot.state, .revalidated)
        XCTAssertEqual(weather.stationID, "KBRO")
        XCTAssertEqual(weather.summary, "Partly Cloudy")
        XCTAssertEqual(weather.temperatureFahrenheit ?? 0, 78.08, accuracy: 0.01)
        XCTAssertEqual(weather.windSpeedMPH ?? 0, 9.17, accuracy: 0.02)
        XCTAssertNil(weather.windGustMPH)
        XCTAssertEqual(weather.windDirectionDegrees, 100)
        XCTAssertEqual(weather.windLine, "E 9 mph")
        XCTAssertNil(weather.humidityPercent)
        XCTAssertEqual(weather.humidityLine, "Humidity unavailable")
        XCTAssertNil(weather.visibilityMiles)
        XCTAssertEqual(weather.visibilityHeadline, "Unavailable")
        XCTAssertEqual(weather.visibilityStatusLine, "NWS KBRO")
        XCTAssertEqual(weather.temperatureHeadline, "78°F")
        XCTAssertEqual(weather.conditionLine, "Partly Cloudy")
        XCTAssertEqual(weather.alerts.map(\.event), ["Wind Advisory"])
        XCTAssertEqual(weather.observedAt, Fixture.date("2026-12-21T21:53:00Z"))
        XCTAssertTrue(NWSClient.pointsURL.absoluteString.contains("25.997,-97.157"))
        XCTAssertTrue(NWSClient.alertsURL.absoluteString.contains("point=25.997%2C-97.157") || NWSClient.alertsURL.absoluteString.contains("point=25.997,-97.157"))
    }

    func testNWSParsesRelativeHumidityWhenPresent() async throws {
        let http = StubHTTP()
        http.add(url: NWSClient.pointsURL, body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/BRO/91,9/stations"}}"#))
        http.add(matching: "/gridpoints/BRO/91,9/stations", body: Fixture.data(#"{"features":[{"properties":{"stationIdentifier":"KBRO"}}]}"#))
        http.add(matching: "/stations/KBRO/observations/latest", body: Fixture.data("""
        {"properties":{
          "textDescription":"Mostly Cloudy",
          "temperature":{"unitCode":"wmoUnit:degC","value":23.9},
          "relativeHumidity":{"unitCode":"wmoUnit:percent","value":87.4},
          "windDirection":{"unitCode":"wmoUnit:degree_(angle)","value":100},
          "windSpeed":{"unitCode":"wmoUnit:km_h-1","value":14.76}
        }}
        """))
        http.add(url: NWSClient.alertsURL, body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await NWSClient(http: http, cache: MemoryResponseCache()).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(weather.humidityPercent ?? 0, 87.4, accuracy: 0.01)
        XCTAssertEqual(weather.humidityLine, "Humidity 87%")
        XCTAssertEqual(weather.temperatureHeadline, "75°F")
        XCTAssertEqual(weather.conditionLine, "Mostly Cloudy")
        XCTAssertEqual(weather.windLine, "E 9 mph")
    }

    func testNWSHumidityNilWhenRelativeHumidityMissingOrNull() async throws {
        let http = StubHTTP()
        http.add(url: NWSClient.pointsURL, body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/BRO/91,9/stations"}}"#))
        http.add(matching: "/gridpoints/BRO/91,9/stations", body: Fixture.data(#"{"features":[{"properties":{"stationIdentifier":"KBRO"}}]}"#))
        http.add(matching: "/stations/KBRO/observations/latest", body: Fixture.data("""
        {"properties":{
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":20},
          "relativeHumidity":{"unitCode":"wmoUnit:percent","value":null}
        }}
        """))
        http.add(url: NWSClient.alertsURL, body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await NWSClient(http: http, cache: MemoryResponseCache()).load()
        let weather = try XCTUnwrap(snapshot.value)
        XCTAssertNil(weather.humidityPercent)
        XCTAssertEqual(weather.humidityLine, "Humidity unavailable")
        XCTAssertNil(weather.visibilityMiles)
        XCTAssertEqual(weather.visibilityHeadline, "Unavailable")
        XCTAssertEqual(weather.visibilityStatusLine, "NWS KBRO")
    }

    func testNWSParsesVisibilityAtOrAboveTenMiles() async throws {
        let weather = try await loadObservation("""
        {"properties":{
          "textDescription":"Clear",
          "temperature":{"unitCode":"wmoUnit:degC","value":20},
          "visibility":{"unitCode":"wmoUnit:m","value":16093.44}
        }}
        """)
        XCTAssertEqual(weather.visibilityMiles ?? 0, 10, accuracy: 0.01)
        XCTAssertEqual(weather.visibilityHeadline, "10 mi")
        XCTAssertEqual(weather.visibilityStatusLine, "Clear view")
    }

    func testNWSParsesVisibilityBelowTenMiles() async throws {
        let weather = try await loadObservation("""
        {"properties":{
          "textDescription":"Haze",
          "temperature":{"unitCode":"wmoUnit:degC","value":20},
          "visibility":{"unitCode":"wmoUnit:m","value":9977.9328}
        }}
        """)
        XCTAssertEqual(weather.visibilityMiles ?? 0, 6.2, accuracy: 0.01)
        XCTAssertEqual(weather.visibilityHeadline, "6.2 mi")
        XCTAssertEqual(weather.visibilityStatusLine, "Good visibility")
    }

    func testNWSVisibilityStatusBandsAndNilFallback() {
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Clear", visibilityMiles: 10).visibilityStatusLine, "Clear view")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Clear", visibilityMiles: 6.2).visibilityHeadline, "6.2 mi")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Mist", visibilityMiles: 4).visibilityStatusLine, "Reduced")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Fog", visibilityMiles: 2.4).visibilityHeadline, "2.4 mi")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Fog", visibilityMiles: 2.4).visibilityStatusLine, "Low visibility")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Clear").visibilityHeadline, "Unavailable")
        XCTAssertEqual(SurfaceWeather(stationID: "KBRO", summary: "Clear").visibilityStatusLine, "NWS KBRO")
    }

    func testNWSFailureUsesCachedObservation() async throws {
        let cache = MemoryResponseCache()
        let cached = SurfaceWeather(stationID: "KBRO", summary: "Cached", temperatureFahrenheit: 70, alerts: [])
        let fetchedAt = Fixture.date("2026-12-21T20:00:00Z")
        cache.write(
            key: NWSClient.cacheKey,
            entry: CachedEntry(fetchedAt: fetchedAt, payload: try FeedCoding.encoder().encode(cached))
        )
        let http = StubHTTP()
        http.failAll()
        let now = fetchedAt.addingTimeInterval(NWSClient.freshTTL + 5)
        let snapshot = await NWSClient(http: http, cache: cache, now: { now }).load()
        XCTAssertEqual(snapshot.state, .staleFallback)
        XCTAssertEqual(snapshot.value?.summary, "Cached")
        XCTAssertEqual(snapshot.lastUpdated, fetchedAt)
    }

    func testOpenMeteoParsesSurfaceAndUpperWinds() async throws {
        let body = """
        {
          "current": {"time":"2026-12-21T16:15","wind_speed_10m":5.6,"wind_direction_10m":104,"wind_gusts_10m":6.0},
          "hourly": {
            "time":["2026-12-21T16:00","2026-12-21T17:00"],
            "wind_speed_1000hPa":[2.7,3.1],
            "wind_direction_1000hPa":[159,160],
            "wind_speed_850hPa":[9.8,10.0],
            "wind_direction_850hPa":[253,250],
            "wind_speed_700hPa":[22.8,21.0],
            "wind_direction_700hPa":[260,255],
            "wind_speed_500hPa":[37.7,36.0],
            "wind_direction_500hPa":[229,230]
          }
        }
        """
        let http = StubHTTP()
        http.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(body))
        let snapshot = await OpenMeteoClient(http: http, cache: MemoryResponseCache()).load()
        let profile = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(profile.surfaceSpeedKnots ?? 0, 5.6, accuracy: 0.01)
        XCTAssertEqual(profile.surfaceGustKnots ?? 0, 6.0, accuracy: 0.01)
        XCTAssertEqual(profile.surfaceDirectionDegrees, 104)
        XCTAssertEqual(profile.upperLevels.map(\.id), ["1000", "850", "700", "500"])
        XCTAssertEqual(profile.upperLevels[0].speedKnots ?? 0, 2.7, accuracy: 0.01)
        XCTAssertEqual(profile.surfaceLine, "E 6 mph / 7 mph gust")
        XCTAssertEqual(profile.upperLevels[0].line, "1000 hPa S 3 mph")
        XCTAssertEqual(profile.upperLevels[2].line, "700 hPa W 26 mph")
        XCTAssertEqual(profile.upperLevels[2].line.contains("700 hPa"), true)
        XCTAssertFalse(profile.surfaceLine.contains("kt"))
        XCTAssertFalse(profile.upperLevels[2].line.contains("kt"))
        XCTAssertTrue(OpenMeteoClient.forecastURL.absoluteString.contains("latitude=25.997"))
        XCTAssertTrue(OpenMeteoClient.forecastURL.absoluteString.contains("longitude=-97.157"))
        XCTAssertTrue(OpenMeteoClient.forecastURL.absoluteString.contains("temperature_2m"))
        XCTAssertTrue(OpenMeteoClient.forecastURL.absoluteString.contains("visibility"))
        XCTAssertNil(profile.surfaceTemperatureCelsius)
        XCTAssertNil(profile.surfaceVisibilityMeters)
        XCTAssertNotNil(profile.observedAt)
    }

    func testOpenMeteoParsesSurfaceTemperatureAndVisibility() async throws {
        let body = """
        {"current":{"time":"2026-12-21T16:15","temperature_2m":19.4,"visibility":16093.44,"wind_speed_10m":5.6,"wind_direction_10m":104,"wind_gusts_10m":6.0}}
        """
        let http = StubHTTP()
        http.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(body))
        let snapshot = await OpenMeteoClient(http: http, cache: MemoryResponseCache()).load()
        let profile = try XCTUnwrap(snapshot.value)
        XCTAssertEqual(profile.surfaceTemperatureCelsius ?? -999, 19.4, accuracy: 0.01)
        XCTAssertEqual(profile.surfaceVisibilityMeters ?? 0, 16093.44, accuracy: 0.01)
    }

    func testBeachParserIgnoresOfficeClosureAndReadsRoadStatus() {
        let html = """
        <html><body>
        <p class="holiday-closure-banner-text">Holiday Closure: City of Starbase offices will be closed Monday.</p>
        <span class="beach-closure-bold">Boca Chica Beach is currently closed.</span>
        <div id="beach-closure">
          <p>Primary: Dec. 21 9:15 AM to Dec. 21 9:00 PM</p>
          <p>Primary: Dec. 22 9:15 AM to Dec. 22 9:00 PM</p>
        </div>
        <h2>Road Updates</h2>
        <p>No road delays.</p>
        <p>Pursuant to Mayor&#x27;s Order No. 2026-30, the roadway notice follows.</p>
        </body></html>
        """
        let access = BeachAccessParser.parse(html: Fixture.data(html))
        XCTAssertEqual(access.beach, .closed)
        XCTAssertEqual(access.road, .open)
        XCTAssertEqual(access.windows.count, 2)
        XCTAssertTrue(access.windows[0].contains("Dec. 21"))
        XCTAssertEqual(access.detail, "City order Order No. 2026-30")
        XCTAssertFalse(access.headline.lowercased().contains("offices"))
        XCTAssertEqual(access.summaryLine, "Beach Closed")
        XCTAssertEqual(access.roadLine, "Hwy 4 Open")
        XCTAssertEqual(access.compactWindowLine, "Dec 21, 9:15 AM–9 PM")
    }

    func testBeachParserOpenAndRestrictedRoad() {
        let html = """
        <html><body>
        <span>Boca Chica Beach is currently open.</span>
        <h2>Road Updates</h2>
        <p>Road delay on Highway 4.</p>
        </body></html>
        """
        let access = BeachAccessParser.parse(html: Fixture.data(html))
        XCTAssertEqual(access.beach, .open)
        XCTAssertEqual(access.road, .restricted)
        XCTAssertEqual(access.summaryLine, "Beach Open")
        XCTAssertEqual(access.roadLine, "Hwy 4 Delayed")
        XCTAssertEqual(access.headline, "Boca Chica Beach is currently open")
    }

    func testBeachParserReadsLiveOpenWordingWithoutCurrently() {
        let text = "BEACH Access Status Boca Chica Beach is open. Road Updates Road Delay No road delays."
        let access = BeachAccessParser.parse(text: text)
        XCTAssertEqual(access.beach, .open)
        XCTAssertEqual(access.road, .open)
        XCTAssertEqual(access.headline, "Boca Chica Beach is open")
        XCTAssertEqual(access.summaryLine, "Beach Open")
    }

    func testBeachParserReadsClosedWordingWithoutCurrently() {
        let access = BeachAccessParser.parse(text: "Boca Chica Beach is closed.")
        XCTAssertEqual(access.beach, .closed)
        XCTAssertEqual(access.headline, "Boca Chica Beach is closed")
        XCTAssertEqual(access.summaryLine, "Beach Closed")
    }

    func testBeachParserKeepsCurrentlyOpenAndClosedHeadlines() {
        let open = BeachAccessParser.parse(text: "Boca Chica Beach is currently open")
        XCTAssertEqual(open.beach, .open)
        XCTAssertEqual(open.headline, "Boca Chica Beach is currently open")

        let closed = BeachAccessParser.parse(text: "Boca Chica Beach is currently closed")
        XCTAssertEqual(closed.beach, .closed)
        XCTAssertEqual(closed.headline, "Boca Chica Beach is currently closed")
    }

    func testBeachAccessFormattingHelpersStayConcise() {
        XCTAssertEqual(BeachAccess(beach: .restricted, road: .closed, headline: "Boca Chica Beach is currently closed").summaryLine, "Beach Restricted")
        XCTAssertEqual(BeachAccess(beach: .unknown, road: .unknown, headline: "").summaryLine, "Beach Unknown")
        XCTAssertEqual(BeachAccess(beach: .closed, road: .closed, headline: "").roadLine, "Hwy 4 Closed")
        XCTAssertEqual(
            BeachAccess(beach: .closed, road: .open, headline: "", windows: ["Dec 23 7:00 AM to Dec 23 12:00 PM"]).compactWindowLine,
            "Dec 23, 7 AM–12 PM"
        )
        XCTAssertEqual(
            BeachAccess(beach: .closed, road: .open, headline: "", windows: ["Today 9:15 AM to 9:00 PM"]).compactWindowLine,
            "Today, 9:15 AM–9 PM"
        )
    }

    func testOfficeClosureAloneIsNotABeachClosure() {
        let html = "<html><body><p>City of Starbase offices will be closed Friday.</p></body></html>"
        let access = BeachAccessParser.parse(html: Fixture.data(html))
        XCTAssertEqual(access.beach, .unknown)
        XCTAssertEqual(access.road, .unknown)
        XCTAssertTrue(access.isEmptyParse)
    }

    func testBeachClientFallsBackToCachedParse() async throws {
        let cache = MemoryResponseCache()
        let cached = BeachAccess(beach: .open, road: .open, headline: "Boca Chica Beach is currently open")
        let fetchedAt = Fixture.date("2026-12-21T12:00:00Z")
        cache.write(key: BeachAccessClient.cacheKey, entry: CachedEntry(fetchedAt: fetchedAt, payload: try FeedCoding.encoder().encode(cached)))
        let http = StubHTTP()
        http.failAll()
        let snapshot = await BeachAccessClient(http: http, cache: cache, now: { fetchedAt.addingTimeInterval(30 * 60) }).load()
        XCTAssertEqual(snapshot.state, .staleFallback)
        XCTAssertEqual(snapshot.value?.beach, .open)
        XCTAssertEqual(snapshot.lastUpdated, fetchedAt)
    }

    func testEmptyBeachPageDoesNotOverwriteCache() async throws {
        let cache = MemoryResponseCache()
        let cached = BeachAccess(beach: .closed, road: .closed, headline: "Boca Chica Beach is currently closed")
        let fetchedAt = Fixture.date("2026-12-21T12:00:00Z")
        cache.write(key: BeachAccessClient.cacheKey, entry: CachedEntry(fetchedAt: fetchedAt, payload: try FeedCoding.encoder().encode(cached)))
        let http = StubHTTP()
        http.add(url: BeachAccessClient.pageURL, body: Fixture.data("<html><body>offices will be closed</body></html>"))
        let snapshot = await BeachAccessClient(http: http, cache: cache, now: { fetchedAt.addingTimeInterval(30 * 60) }).load()
        XCTAssertEqual(snapshot.state, .staleFallback)
        XCTAssertEqual(snapshot.value?.beach, .closed)
        XCTAssertEqual(snapshot.lastUpdated, fetchedAt)
    }

    func testTFRListKeepsStarbaseAreaAndDropsOtherTexasNotices() throws {
        let json = """
        [
          {"notam_id":"6/4613","type":"SPACE OPERATIONS","state":"TX","description":"Starbase, TX, Tuesday, December 22, 2026 Local"},
          {"notam_id":"6/1123","type":"HAZARDS","state":"TX","description":"BROWNSVILLE, TX, Friday, December 4, 2026 UTC"},
          {"notam_id":"6/2478","type":"SECURITY","state":"TX","description":"SAN ANGELO, TX, Sunday, November 1, 2026 Local"},
          {"notam_id":"6/0543","type":"SECURITY","state":"TX","description":"MCGREGOR, TX, Monday, January 5, 2026 UTC"},
          {"notam_id":"5/6914","type":"SECURITY","state":"TX","description":"South Padre Island, TX, Tuesday, May 6, 2025 Local"}
        ]
        """
        let status = try TFRParser.status(from: Fixture.data(json))
        XCTAssertEqual(status.notices.map(\.id), ["6/4613", "6/1123", "5/6914"])
        XCTAssertTrue(status.launchHazardActive)
        XCTAssertEqual(status.summary, "2 launch-area TFRs")
        XCTAssertEqual(status.activeCount, 3)
    }

    func testTFRGeoJSONUsesDistanceAndRejectsHTML() throws {
        let json = """
        {"type":"FeatureCollection","features":[
          {"properties":{"notam_id":"far","type":"HAZARDS","description":"Los Angeles"},
           "geometry":{"type":"Point","coordinates":[-118.2,34.0]}},
          {"properties":{"notam_id":"near","type":"SPACE OPERATIONS","description":"Operations area"},
           "geometry":{"type":"Point","coordinates":[-97.16,25.99]}}
        ]}
        """
        let status = try TFRParser.status(from: Fixture.data(json))
        XCTAssertEqual(status.notices.map(\.id), ["near"])
        XCTAssertThrowsError(try TFRParser.status(from: Fixture.data("<!doctype html><html></html>"))) { error in
            XCTAssertEqual(error as? FeedError, .undecodable)
        }
    }

    func testEmptyTFRListIsACleanClearStatus() throws {
        let status = try TFRParser.status(from: Fixture.data("[]"))
        XCTAssertEqual(status.activeCount, 0)
        XCTAssertFalse(status.launchHazardActive)
        XCTAssertEqual(status.summary, "No Starbase-area TFR")
    }

    func testFeedsFailIndependently() async throws {
        let surfaceCache = MemoryResponseCache()
        let beachCache = MemoryResponseCache()
        let fetchedAt = Fixture.date("2026-12-21T18:00:00Z")
        let cachedBeach = BeachAccess(beach: .closed, road: .open, headline: "Boca Chica Beach is currently closed")
        beachCache.write(
            key: BeachAccessClient.cacheKey,
            entry: CachedEntry(fetchedAt: fetchedAt, payload: try FeedCoding.encoder().encode(cachedBeach))
        )

        let surfaceHTTP = StubHTTP()
        surfaceHTTP.failAll()
        let windHTTP = StubHTTP()
        windHTTP.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(#"{"current":{"wind_speed_10m":4.0,"wind_direction_10m":90,"wind_gusts_10m":5.0}}"#))
        let beachHTTP = StubHTTP()
        beachHTTP.failAll()
        let airHTTP = StubHTTP()
        airHTTP.add(url: TFRClient.listURL, body: Fixture.data(#"[{"notam_id":"1","type":"SPACE OPERATIONS","state":"TX","description":"Starbase, TX"}]"#))

        let now = fetchedAt.addingTimeInterval(20 * 60)
        let client = StarbaseConditionsClient(
            surface: NWSClient(http: surfaceHTTP, cache: surfaceCache, now: { now }),
            winds: OpenMeteoClient(http: windHTTP, cache: MemoryResponseCache(), now: { now }),
            beach: BeachAccessClient(http: beachHTTP, cache: beachCache, now: { now }),
            airspace: TFRClient(http: airHTTP, cache: MemoryResponseCache(), now: { now })
        )
        let conditions = await client.load()
        XCTAssertEqual(conditions.surface.state, .revalidated)
        XCTAssertEqual(conditions.surface.value?.stationID, "Open-Meteo")
        XCTAssertEqual(conditions.surface.value?.windSpeedMPH ?? 0, Units.milesPerHour(fromKnots: 4), accuracy: 0.01)
        XCTAssertEqual(conditions.upperWinds.state, .revalidated)
        XCTAssertEqual(conditions.upperWinds.value?.surfaceSpeedKnots, 4)
        XCTAssertEqual(conditions.beachAccess.state, .staleFallback)
        XCTAssertEqual(conditions.beachAccess.lastUpdated, fetchedAt)
        XCTAssertEqual(conditions.beachAccess.value?.beach, .closed)
        XCTAssertEqual(conditions.airspace.state, .revalidated)
        XCTAssertEqual(conditions.airspace.value?.notices.map(\.id), ["1"])
    }

    func testCompassAndUnits() {
        XCTAssertEqual(Compass.cardinal(degrees: 0), "N")
        XCTAssertEqual(Compass.cardinal(degrees: 100), "E")
        XCTAssertEqual(Compass.cardinal(degrees: 359), "N")
        XCTAssertEqual(Units.fahrenheit(fromCelsius: 0), 32, accuracy: 0.001)
        XCTAssertEqual(Units.milesPerHour(value: 10, unitCode: "wmoUnit:km_h-1") ?? 0, 6.2137, accuracy: 0.001)
        XCTAssertEqual(Units.milesPerHour(fromKnots: 1), 1.15078, accuracy: 0.000001)
        XCTAssertEqual(Units.wholeMilesPerHour(fromKnots: 42), 48)
        XCTAssertEqual(Units.statuteMiles(fromMeters: 1609.344), 1, accuracy: 0.000001)
        XCTAssertEqual(Units.statuteMiles(value: 16093.44, unitCode: "wmoUnit:m") ?? 0, 10, accuracy: 0.0001)
    }

    private func loadObservation(_ observation: String) async throws -> SurfaceWeather {
        let http = StubHTTP()
        http.add(url: NWSClient.pointsURL, body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/BRO/91,9/stations"}}"#))
        http.add(matching: "/gridpoints/BRO/91,9/stations", body: Fixture.data(#"{"features":[{"properties":{"stationIdentifier":"KBRO"}}]}"#))
        http.add(matching: "/stations/KBRO/observations/latest", body: Fixture.data(observation))
        http.add(url: NWSClient.alertsURL, body: Fixture.data(#"{"features":[]}"#))
        let snapshot = await NWSClient(http: http, cache: MemoryResponseCache()).load()
        return try XCTUnwrap(snapshot.value)
    }
}
