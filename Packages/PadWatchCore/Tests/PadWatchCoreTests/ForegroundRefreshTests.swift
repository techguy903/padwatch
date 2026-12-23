import XCTest
@testable import PadWatchCore

final class ForegroundRefreshTests: XCTestCase {
    func testConditionsRefreshIntervalIsFiveMinutes() {
        XCTAssertEqual(ForegroundRefreshPolicy.conditionsRefreshInterval, 5 * 60)
        XCTAssertEqual(ForegroundRefreshPolicy.streamRefreshInterval, 75)
    }

    func testWeatherTTLsMatchTheFiveMinutePoll() {
        XCTAssertEqual(NWSClient.freshTTL, ForegroundRefreshPolicy.conditionsRefreshInterval)
        XCTAssertEqual(OpenMeteoClient.freshTTL, ForegroundRefreshPolicy.conditionsRefreshInterval)
        XCTAssertEqual(BeachAccessClient.freshTTL, ForegroundRefreshPolicy.conditionsRefreshInterval)
        XCTAssertEqual(TFRClient.freshTTL, ForegroundRefreshPolicy.conditionsRefreshInterval)
    }

    func testConditionTTLsAreFiveMinutesAndLaunchLibraryStaysSeven() {
        XCTAssertEqual(NWSClient.freshTTL, 5 * 60)
        XCTAssertEqual(OpenMeteoClient.freshTTL, 5 * 60)
        XCTAssertEqual(BeachAccessClient.freshTTL, 5 * 60)
        XCTAssertEqual(TFRClient.freshTTL, 5 * 60)
        XCTAssertEqual(LaunchLibraryClient.freshTTL, 7 * 60)
        XCTAssertGreaterThanOrEqual(LaunchLibraryClient.freshTTL, ForegroundRefreshPolicy.conditionsRefreshInterval)
        XCTAssertLessThanOrEqual(LaunchLibraryClient.freshTTL, 10 * 60)
    }

    func testCacheIsFreshUntilTheTTLBoundary() {
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")
        let ttl = ForegroundRefreshPolicy.conditionsRefreshInterval

        XCTAssertTrue(
            ForegroundRefreshPolicy.isCacheFresh(
                fetchedAt: fetchedAt,
                now: fetchedAt.addingTimeInterval(ttl - 1),
                ttl: ttl
            )
        )
        XCTAssertFalse(
            ForegroundRefreshPolicy.isCacheFresh(
                fetchedAt: fetchedAt,
                now: fetchedAt.addingTimeInterval(ttl),
                ttl: ttl
            )
        )
        XCTAssertTrue(
            ForegroundRefreshPolicy.pollShouldFetch(
                fetchedAt: fetchedAt,
                now: fetchedAt.addingTimeInterval(ttl),
                ttl: ttl
            )
        )
    }

    func testFiveMinuteTickRevalidatesConditionsAndKeepsLaunchLibraryCached() {
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")
        let firstTick = fetchedAt.addingTimeInterval(ForegroundRefreshPolicy.conditionsRefreshInterval)
        let secondTick = fetchedAt.addingTimeInterval(2 * ForegroundRefreshPolicy.conditionsRefreshInterval)

        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: firstTick, ttl: NWSClient.freshTTL))
        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: firstTick, ttl: OpenMeteoClient.freshTTL))
        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: firstTick, ttl: BeachAccessClient.freshTTL))
        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: firstTick, ttl: TFRClient.freshTTL))
        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: firstTick, ttl: LaunchLibraryClient.freshTTL))

        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: secondTick, ttl: LaunchLibraryClient.freshTTL))
        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: secondTick, ttl: BeachAccessClient.freshTTL))
        XCTAssertTrue(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: secondTick, ttl: TFRClient.freshTTL))
    }

    func testQuickForegroundReturnDoesNotRevalidateFreshCaches() {
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")
        let resume = fetchedAt.addingTimeInterval(20)

        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: resume, ttl: NWSClient.freshTTL))
        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: resume, ttl: OpenMeteoClient.freshTTL))
        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: resume, ttl: LaunchLibraryClient.freshTTL))
        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: resume, ttl: BeachAccessClient.freshTTL))
        XCTAssertFalse(ForegroundRefreshPolicy.pollShouldFetch(fetchedAt: fetchedAt, now: resume, ttl: TFRClient.freshTTL))
    }

    func testRefreshGateDropsOverlappingBeginsUntilEnd() {
        let gate = RefreshGate()
        XCTAssertTrue(gate.begin())
        XCTAssertTrue(gate.isInFlight)
        XCTAssertFalse(gate.begin())
        XCTAssertFalse(gate.begin())
        gate.end()
        XCTAssertFalse(gate.isInFlight)
        XCTAssertTrue(gate.begin())
        gate.end()
    }

    func testRefreshGateSerializesConcurrentCallers() async {
        let gate = RefreshGate()
        XCTAssertTrue(gate.begin())
        let rejected = Counter()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<12 {
                group.addTask {
                    if gate.begin() {
                        gate.end()
                    } else {
                        await rejected.increment()
                    }
                }
            }
        }

        let rejectedCount = await rejected.value
        XCTAssertEqual(rejectedCount, 12)
        XCTAssertTrue(gate.isInFlight)
        gate.end()
        XCTAssertFalse(gate.isInFlight)
        XCTAssertTrue(gate.begin())
        gate.end()
    }

    func testNWSRevalidatesAtTheFiveMinuteBoundary() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        stubNWS(http, summary: "Partly Cloudy")
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")

        let first = await NWSClient(http: http, cache: cache, now: { fetchedAt }).load()
        XCTAssertEqual(first.state, .revalidated)
        XCTAssertEqual(first.value?.summary, "Partly Cloudy")
        let requestsAfterFirst = http.requestedURLs.count
        XCTAssertGreaterThan(requestsAfterFirst, 0)

        let stillFreshHTTP = StubHTTP()
        stillFreshHTTP.failAll()
        let beforeBoundary = await NWSClient(
            http: stillFreshHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(NWSClient.freshTTL - 1) }
        ).load()
        XCTAssertEqual(beforeBoundary.state, .fresh)
        XCTAssertEqual(beforeBoundary.value?.summary, "Partly Cloudy")
        XCTAssertTrue(stillFreshHTTP.requestedURLs.isEmpty)

        let boundaryHTTP = StubHTTP()
        stubNWS(boundaryHTTP, summary: "Clear")
        let atBoundary = await NWSClient(
            http: boundaryHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(NWSClient.freshTTL) }
        ).load()
        XCTAssertEqual(atBoundary.state, .revalidated)
        XCTAssertEqual(atBoundary.value?.summary, "Clear")
        XCTAssertFalse(boundaryHTTP.requestedURLs.isEmpty)
    }

    func testOpenMeteoRevalidatesAtTheFiveMinuteBoundary() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        http.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(openMeteoBody(speed: 5.6)))
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")

        let first = await OpenMeteoClient(http: http, cache: cache, now: { fetchedAt }).load()
        XCTAssertEqual(first.state, .revalidated)
        XCTAssertEqual(first.value?.surfaceSpeedKnots, 5.6)

        let stillFreshHTTP = StubHTTP()
        stillFreshHTTP.failAll()
        let beforeBoundary = await OpenMeteoClient(
            http: stillFreshHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(OpenMeteoClient.freshTTL - 1) }
        ).load()
        XCTAssertEqual(beforeBoundary.state, .fresh)
        XCTAssertEqual(beforeBoundary.value?.surfaceSpeedKnots, 5.6)
        XCTAssertTrue(stillFreshHTTP.requestedURLs.isEmpty)

        let boundaryHTTP = StubHTTP()
        boundaryHTTP.add(url: OpenMeteoClient.forecastURL, body: Fixture.data(openMeteoBody(speed: 8.0)))
        let atBoundary = await OpenMeteoClient(
            http: boundaryHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(OpenMeteoClient.freshTTL) }
        ).load()
        XCTAssertEqual(atBoundary.state, .revalidated)
        XCTAssertEqual(atBoundary.value?.surfaceSpeedKnots, 8.0)
        XCTAssertEqual(boundaryHTTP.requestedURLs, [OpenMeteoClient.forecastURL])
    }

    func testLaunchLibraryStaysCachedAcrossAFiveMinutePoll() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        http.add(url: LaunchLibraryClient.upcomingURL, body: Fixture.data(launchFixture(net: "2026-12-23T20:02:00Z")))
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")

        let first = await LaunchLibraryClient(http: http, cache: cache, now: { fetchedAt }).load()
        XCTAssertEqual(first.state, .revalidated)
        XCTAssertEqual(first.value?.launches.first?.net, Fixture.date("2026-12-23T20:02:00Z"))

        let fiveMinuteHTTP = StubHTTP()
        fiveMinuteHTTP.failAll()
        let atFiveMinutes = await LaunchLibraryClient(
            http: fiveMinuteHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(ForegroundRefreshPolicy.conditionsRefreshInterval) }
        ).load()
        XCTAssertEqual(atFiveMinutes.state, .fresh)
        XCTAssertEqual(atFiveMinutes.value?.launches.first?.net, Fixture.date("2026-12-23T20:02:00Z"))
        XCTAssertTrue(fiveMinuteHTTP.requestedURLs.isEmpty)

        let laterHTTP = StubHTTP()
        laterHTTP.add(url: LaunchLibraryClient.upcomingURL, body: Fixture.data(launchFixture(net: "2026-12-23T22:49:00Z")))
        let afterTTL = await LaunchLibraryClient(
            http: laterHTTP,
            cache: cache,
            now: { fetchedAt.addingTimeInterval(LaunchLibraryClient.freshTTL) }
        ).load()
        XCTAssertEqual(afterTTL.state, .revalidated)
        XCTAssertEqual(afterTTL.value?.launches.first?.net, Fixture.date("2026-12-23T22:49:00Z"))
        XCTAssertEqual(laterHTTP.requestedURLs, [LaunchLibraryClient.upcomingURL])
    }

    func testBeachAndTFRRevalidateAtTheFiveMinuteBoundary() async throws {
        let fetchedAt = Fixture.date("2026-12-23T18:00:00Z")
        let fiveMinutes = fetchedAt.addingTimeInterval(ForegroundRefreshPolicy.conditionsRefreshInterval)
        let closedHTML = "<html><body><span>Boca Chica Beach is currently closed.</span><h2>Road Updates</h2><p>No road delays.</p></body></html>"
        let openHTML = "<html><body><span>Boca Chica Beach is currently open.</span><h2>Road Updates</h2><p>No road delays.</p></body></html>"

        let beachCache = MemoryResponseCache()
        let beachHTTP = StubHTTP()
        beachHTTP.add(url: BeachAccessClient.pageURL, body: Fixture.data(closedHTML))
        let beachFirst = await BeachAccessClient(http: beachHTTP, cache: beachCache, now: { fetchedAt }).load()
        XCTAssertEqual(beachFirst.state, .revalidated)
        XCTAssertEqual(beachFirst.value?.beach, .closed)

        let beachFreshHTTP = StubHTTP()
        beachFreshHTTP.failAll()
        let beachBeforeBoundary = await BeachAccessClient(
            http: beachFreshHTTP,
            cache: beachCache,
            now: { fetchedAt.addingTimeInterval(BeachAccessClient.freshTTL - 1) }
        ).load()
        XCTAssertEqual(beachBeforeBoundary.state, .fresh)
        XCTAssertTrue(beachFreshHTTP.requestedURLs.isEmpty)

        let beachBoundaryHTTP = StubHTTP()
        beachBoundaryHTTP.add(url: BeachAccessClient.pageURL, body: Fixture.data(openHTML))
        let beachAtFive = await BeachAccessClient(http: beachBoundaryHTTP, cache: beachCache, now: { fiveMinutes }).load()
        XCTAssertEqual(beachAtFive.state, .revalidated)
        XCTAssertEqual(beachAtFive.value?.beach, .open)
        XCTAssertEqual(beachBoundaryHTTP.requestedURLs, [BeachAccessClient.pageURL])

        let tfrCache = MemoryResponseCache()
        let tfrHTTP = StubHTTP()
        tfrHTTP.add(url: TFRClient.listURL, body: Fixture.data("[]"))
        let tfrFirst = await TFRClient(http: tfrHTTP, cache: tfrCache, now: { fetchedAt }).load()
        XCTAssertEqual(tfrFirst.state, .revalidated)

        let tfrFreshHTTP = StubHTTP()
        tfrFreshHTTP.failAll()
        let tfrBeforeBoundary = await TFRClient(
            http: tfrFreshHTTP,
            cache: tfrCache,
            now: { fetchedAt.addingTimeInterval(TFRClient.freshTTL - 1) }
        ).load()
        XCTAssertEqual(tfrBeforeBoundary.state, .fresh)
        XCTAssertTrue(tfrFreshHTTP.requestedURLs.isEmpty)

        let tfrBoundaryHTTP = StubHTTP()
        tfrBoundaryHTTP.add(
            url: TFRClient.listURL,
            body: Fixture.data(#"[{"notam_id":"1","type":"SPACE OPERATIONS","state":"TX","description":"Starbase, TX"}]"#)
        )
        let tfrAtFive = await TFRClient(http: tfrBoundaryHTTP, cache: tfrCache, now: { fiveMinutes }).load()
        XCTAssertEqual(tfrAtFive.state, .revalidated)
        XCTAssertEqual(tfrAtFive.value?.notices.map(\.id), ["1"])
        XCTAssertEqual(tfrBoundaryHTTP.requestedURLs, [TFRClient.listURL])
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

private actor Counter {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
