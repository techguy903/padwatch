import XCTest
@testable import PadWatchCore

final class RevalidatingLoaderTests: XCTestCase {
    func testForceRevalidateAdvancesLastUpdatedWhenTheFiveMinuteTickFiresEarly() async {
        let startedAt = Fixture.date("2026-12-23T18:00:00Z")
        let clock = TestClock(startedAt)
        let cache = MemoryResponseCache()
        let loader = RevalidatingLoader(cache: cache, now: { clock.now() })
        let ttl = ForegroundRefreshPolicy.conditionsRefreshInterval

        clock.advance(1.5)
        let first = await loader.load(key: "conditions.surface", ttl: ttl) {
            SamplePayload(name: "first")
        }
        XCTAssertEqual(first.state, .revalidated)
        XCTAssertEqual(first.lastUpdated, startedAt.addingTimeInterval(1.5))
        XCTAssertEqual(first.value?.name, "first")

        clock.set(startedAt.addingTimeInterval(ttl))
        let age = clock.now().timeIntervalSince(first.lastUpdated!)
        XCTAssertEqual(age, ttl - 1.5, accuracy: 0.0001)
        XCTAssertLessThan(age, ttl)

        let skipped = await loader.load(key: "conditions.surface", ttl: ttl) {
            SamplePayload(name: "skipped")
        }
        XCTAssertEqual(skipped.state, .fresh)
        XCTAssertEqual(skipped.lastUpdated, first.lastUpdated)
        XCTAssertEqual(skipped.value?.name, "first")

        let forced = await loader.load(key: "conditions.surface", ttl: ttl, forceRevalidate: true) {
            SamplePayload(name: "second")
        }
        XCTAssertEqual(forced.state, .revalidated)
        XCTAssertEqual(forced.lastUpdated, startedAt.addingTimeInterval(ttl))
        XCTAssertEqual(forced.value?.name, "second")
        XCTAssertGreaterThan(forced.lastUpdated!, first.lastUpdated!)
    }

    func testFailedForceRevalidateKeepsCachedValueAndOriginalLastUpdated() async {
        let startedAt = Fixture.date("2026-12-23T18:00:00Z")
        let clock = TestClock(startedAt)
        let cache = MemoryResponseCache()
        let loader = RevalidatingLoader(cache: cache, now: { clock.now() })
        let ttl = ForegroundRefreshPolicy.conditionsRefreshInterval

        clock.advance(1.5)
        let first = await loader.load(key: "conditions.surface", ttl: ttl) {
            SamplePayload(name: "cached")
        }
        XCTAssertEqual(first.state, .revalidated)

        clock.set(startedAt.addingTimeInterval(ttl))
        let failed: FeedSnapshot<SamplePayload> = await loader.load(
            key: "conditions.surface",
            ttl: ttl,
            forceRevalidate: true
        ) {
            throw URLError(.notConnectedToInternet)
        }
        XCTAssertEqual(failed.state, .staleFallback)
        XCTAssertEqual(failed.value?.name, "cached")
        XCTAssertEqual(failed.lastUpdated, first.lastUpdated)
        XCTAssertEqual(failed.message, "Showing cached data")
    }

    func testFailedForceRevalidateWithoutCacheIsUnavailable() async {
        let loader = RevalidatingLoader(cache: MemoryResponseCache())
        let failed: FeedSnapshot<SamplePayload> = await loader.load(
            key: "conditions.surface",
            ttl: ForegroundRefreshPolicy.conditionsRefreshInterval,
            forceRevalidate: true
        ) {
            throw URLError(.notConnectedToInternet)
        }
        XCTAssertEqual(failed.state, .unavailable)
        XCTAssertNil(failed.value)
        XCTAssertNil(failed.lastUpdated)
    }

    func testForcedConditionClientsRevalidateInsideTheFiveMinuteWindow() async throws {
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")
        let earlyTick = fetchedAt.addingTimeInterval(ForegroundRefreshPolicy.conditionsRefreshInterval - 1.5)

        let nwsCache = MemoryResponseCache()
        let nwsHTTP = StubHTTP()
        stubNWS(nwsHTTP, summary: "Partly Cloudy")
        let nwsFirst = await NWSClient(http: nwsHTTP, cache: nwsCache, now: { fetchedAt }).load()
        XCTAssertEqual(nwsFirst.state, .revalidated)

        let nwsForcedHTTP = StubHTTP()
        stubNWS(nwsForcedHTTP, summary: "Clear")
        let nwsForced = await NWSClient(http: nwsForcedHTTP, cache: nwsCache, now: { earlyTick })
            .load(forceRevalidate: true)
        XCTAssertEqual(nwsForced.state, .revalidated)
        XCTAssertEqual(nwsForced.value?.summary, "Clear")
        XCTAssertEqual(nwsForced.lastUpdated, earlyTick)
        XCTAssertFalse(nwsForcedHTTP.requestedURLs.isEmpty)

        let windCache = MemoryResponseCache()
        let windHTTP = StubHTTP()
        windHTTP.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(openMeteoBody(speed: 5.6)))
        let windFirst = await OpenMeteoClient(http: windHTTP, cache: windCache, now: { fetchedAt }).load()
        XCTAssertEqual(windFirst.state, .revalidated)

        let windForcedHTTP = StubHTTP()
        windForcedHTTP.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(openMeteoBody(speed: 8.0)))
        let windForced = await OpenMeteoClient(http: windForcedHTTP, cache: windCache, now: { earlyTick })
            .load(forceRevalidate: true)
        XCTAssertEqual(windForced.state, .revalidated)
        XCTAssertEqual(windForced.value?.surfaceSpeedKnots, 8.0)
        XCTAssertEqual(windForced.lastUpdated, earlyTick)

        let beachCache = MemoryResponseCache()
        let beachHTTP = StubHTTP()
        beachHTTP.add(
            url: BeachAccessClient.pageURL,
            body: Fixture.data("<html><body><span>Boca Chica Beach is currently closed.</span><h2>Road Updates</h2><p>No road delays.</p></body></html>")
        )
        let beachFirst = await BeachAccessClient(http: beachHTTP, cache: beachCache, now: { fetchedAt }).load()
        XCTAssertEqual(beachFirst.state, .revalidated)

        let beachForcedHTTP = StubHTTP()
        beachForcedHTTP.add(
            url: BeachAccessClient.pageURL,
            body: Fixture.data("<html><body><span>Boca Chica Beach is currently open.</span><h2>Road Updates</h2><p>No road delays.</p></body></html>")
        )
        let beachForced = await BeachAccessClient(http: beachForcedHTTP, cache: beachCache, now: { earlyTick })
            .load(forceRevalidate: true)
        XCTAssertEqual(beachForced.state, .revalidated)
        XCTAssertEqual(beachForced.value?.beach, .open)
        XCTAssertEqual(beachForced.lastUpdated, earlyTick)

        let tfrCache = MemoryResponseCache()
        let tfrHTTP = StubHTTP()
        tfrHTTP.add(url: TFRClient.listURL, body: Fixture.data("[]"))
        let tfrFirst = await TFRClient(http: tfrHTTP, cache: tfrCache, now: { fetchedAt }).load()
        XCTAssertEqual(tfrFirst.state, .revalidated)

        let tfrForcedHTTP = StubHTTP()
        tfrForcedHTTP.add(
            url: TFRClient.listURL,
            body: Fixture.data(#"[{"notam_id":"1","type":"SPACE OPERATIONS","state":"TX","description":"Starbase, TX"}]"#)
        )
        let tfrForced = await TFRClient(http: tfrForcedHTTP, cache: tfrCache, now: { earlyTick })
            .load(forceRevalidate: true)
        XCTAssertEqual(tfrForced.state, .revalidated)
        XCTAssertEqual(tfrForced.value?.notices.map(\.id), ["1"])
        XCTAssertEqual(tfrForced.lastUpdated, earlyTick)
    }

    func testLaunchLibraryDefaultLoadStaysCachedInsideSevenMinutes() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        http.add(url: LaunchLibraryClient.upcomingURL, body: Fixture.data(launchFixture(net: "2026-12-23T20:02:00Z")))
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")

        let first = await LaunchLibraryClient(http: http, cache: cache, now: { fetchedAt }).load()
        XCTAssertEqual(first.state, .revalidated)

        let laterHTTP = StubHTTP()
        laterHTTP.failAll()
        let stillFresh = await LaunchLibraryClient(
            http: laterHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(ForegroundRefreshPolicy.conditionsRefreshInterval) }
        ).load()
        XCTAssertEqual(stillFresh.state, .fresh)
        XCTAssertTrue(laterHTTP.requestedURLs.isEmpty)
        XCTAssertEqual(stillFresh.lastUpdated, fetchedAt)
    }

    private func stubNWS(_ http: StubHTTP, summary: String) {
        http.add(url: NWSClient.pointsURL, body: Fixture.data(#"{"properties":{"observationStations":"https://api.weather.gov/gridpoints/BRO/91,9/stations"}}"#))
        http.add(matching: "/gridpoints/BRO/91,9/stations", body: Fixture.data(#"{"features":[{"properties":{"stationIdentifier":"KBRO"}}]}"#))
        http.add(matching: "/stations/KBRO/observations/latest", body: Fixture.data("""
        {"properties":{
          "textDescription":"\(summary)",
          "temperature":{"unitCode":"wmoUnit:degC","value":20}
        }}
        """))
        http.add(url: NWSClient.alertsURL, body: Fixture.data(#"{"features":[]}"#))
    }

    private func openMeteoBody(speed: Double) -> String {
        """
        {"current":{"time":"2026-12-23T12:00","wind_speed_10m":\(speed),"wind_direction_10m":90,"wind_gusts_10m":6.0}}
        """
    }

    private func launchFixture(net: String) -> String {
        """
        {
          "results": [
            {
              "id": "sx-orbital",
              "name": "Vehicle | Orbital Group",
              "net": "\(net)",
              "status": {"id": 1, "name": "Go for Launch", "abbrev": "Go"},
              "launch_service_provider": {"id": 121, "name": "SpaceX"},
              "mission": {"name": "Orbital Group", "orbit": {"abbrev": "LEO"}},
              "rocket": {"configuration": {"name": "Orbital Vehicle"}},
              "pad": {"name": "Orbital Launch Pad", "location": {"name": "Starbase, TX, USA"}}
            }
          ]
        }
        """
    }
}

private struct SamplePayload: Codable, Equatable, Sendable {
    var name: String
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ date: Date) {
        current = date
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func set(_ date: Date) {
        lock.lock()
        current = date
        lock.unlock()
    }

    func advance(_ interval: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(interval)
        lock.unlock()
    }
}
