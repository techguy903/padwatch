import XCTest
@testable import PadWatchCore

final class LaunchLibraryTests: XCTestCase {
    private let fixture = """
    {
      "count": 4,
      "results": [
        {
          "id": "sx-orbital",
          "name": "Vehicle | Orbital Group",
          "net": "2026-12-23T18:00:00Z",
          "window_start": "2026-12-23T17:30:00Z",
          "window_end": "2026-12-23T19:00:00Z",
          "status": {"id": 1, "name": "Go for Launch", "abbrev": "Go"},
          "launch_service_provider": {"id": 121, "name": "SpaceX"},
          "mission": {"name": "Orbital Group", "orbit": {"name": "Low Earth Orbit", "abbrev": "LEO"}},
          "rocket": {"configuration": {"name": "Orbital Vehicle"}},
          "pad": {"name": "Orbital Launch Pad", "location": {"name": "Starbase, TX, USA"}},
          "webcast_live": false
        },
        {
          "id": "other",
          "name": "Other Rocket",
          "net": "2026-12-22T12:00:00Z",
          "status": {"id": 1, "name": "Go", "abbrev": "Go"},
          "launch_service_provider": {"id": 44, "name": "Other Agency"},
          "mission": {"name": "Demo", "orbit": {"name": "Low Earth Orbit", "abbrev": "LEO"}},
          "rocket": {"configuration": {"name": "Other"}},
          "pad": {"name": "Pad", "location": {"name": "Elsewhere"}}
        },
        {
          "id": "sx-sub",
          "name": "Hop",
          "net": "2026-12-22T12:00:00Z",
          "status": {"id": 2, "name": "To Be Determined", "abbrev": "TBD"},
          "launch_service_provider": {"id": 121, "name": "SpaceX"},
          "mission": {"name": "Hop", "orbit": {"name": "Suborbital", "abbrev": "Sub"}},
          "rocket": {"configuration": {"name": "Hopper"}},
          "pad": {"name": "Suborbital Pad", "location": {"name": "Starbase, TX, USA"}}
        },
        {
          "id": "sx-soon",
          "name": "Sooner Orbital",
          "net": "2026-12-22T20:00:00Z",
          "status": {"id": 5, "name": "On Hold", "abbrev": "Hold"},
          "launch_service_provider": {"id": 121, "name": "SpaceX"},
          "mission": {"name": "Sooner", "orbit": {"name": "Low Earth Orbit", "abbrev": "LEO"}},
          "rocket": {"configuration": {"name": "Orbital Vehicle"}},
          "pad": {"name": "Pad 2", "location": {"name": "Starbase, TX, USA"}}
        }
      ]
    }
    """

    func testParserFiltersSortsAndIgnoresWebcastURLs() throws {
        let schedule = try LaunchLibraryParser.schedule(from: Fixture.data(fixture))
        XCTAssertEqual(schedule.launches.map(\.id), ["sx-soon", "sx-orbital"])
        let sooner = try XCTUnwrap(schedule.launches.first)
        XCTAssertEqual(sooner.status, .hold)
        XCTAssertEqual(sooner.vehicle, "Orbital Vehicle")
        XCTAssertEqual(sooner.orbit, "LEO")
        XCTAssertEqual(sooner.location, "Starbase, TX, USA")
        XCTAssertEqual(sooner.providerID, 121)
        XCTAssertFalse(sooner.webcastExpected)
        XCTAssertNil(sooner.webcastHLSURL)
        XCTAssertNil(sooner.webcastBroadcastID)
        let orbital = schedule.launches[1]
        XCTAssertEqual(orbital.status, .go)
        XCTAssertEqual(orbital.net, Fixture.date("2026-12-23T18:00:00Z"))
        XCTAssertEqual(orbital.windowEnd, Fixture.date("2026-12-23T19:00:00Z"))
    }

    func testParserReadsDetailedWebcastMetadataAndRejectsYouTube() throws {
        let detailed = """
        {
          "results": [
            {
              "id": "sx-live",
              "name": "Vehicle | Live Flight",
              "net": "2026-12-22T20:00:00Z",
              "status": {"id": 6, "name": "Launch in Flight", "abbrev": "In Flight"},
              "launch_service_provider": {"id": 121, "name": "SpaceX"},
              "mission": {"name": "Live Flight", "orbit": {"abbrev": "LEO"}},
              "rocket": {"configuration": {"name": "Orbital Vehicle"}},
              "pad": {"name": "Pad 2", "location": {"name": "Starbase, TX, USA"}},
              "webcast_live": true,
              "vid_urls": [
                {"priority": 10, "source": "youtube.com", "url": "https://www.youtube.com/watch?v=abc", "live": true},
                {"priority": 11, "source": "x.com", "url": "https://x.com/i/broadcasts/2YRrVkRznZoApm", "live": true},
                {"priority": 12, "source": "hls", "url": "https://media.example.com/live/master.m3u8", "live": true},
                {"priority": 1, "source": "http", "url": "http://media.example.com/insecure.m3u8", "live": true}
              ]
            },
            {
              "id": "sx-camel",
              "name": "Camel Case",
              "net": "2026-12-23T20:00:00Z",
              "status": {"id": 1, "name": "Go", "abbrev": "Go"},
              "launch_service_provider": {"id": 121, "name": "SpaceX"},
              "mission": {"name": "Camel", "orbit": {"abbrev": "LEO"}},
              "webcast_live": false,
              "vidURLs": [
                {"priority": 10, "url": "https://twitter.com/i/broadcasts/CamelCast1", "live": false}
              ]
            }
          ]
        }
        """
        let schedule = try LaunchLibraryParser.schedule(from: Fixture.data(detailed))
        XCTAssertEqual(schedule.launches.map(\.id), ["sx-live", "sx-camel"])
        let live = schedule.launches[0]
        XCTAssertTrue(live.webcastExpected)
        XCTAssertTrue(live.webcastStreamLive)
        XCTAssertEqual(live.webcastHLSURL?.absoluteString, "https://media.example.com/live/master.m3u8")
        XCTAssertEqual(live.webcastBroadcastID, "2YRrVkRznZoApm")
        let camel = schedule.launches[1]
        XCTAssertEqual(camel.webcastBroadcastID, "CamelCast1")
        XCTAssertNil(camel.webcastHLSURL)
        XCTAssertFalse(camel.hasLiveWebcastHint)
    }

    func testParserRejectsInvalidJSON() {
        XCTAssertThrowsError(try LaunchLibraryParser.schedule(from: Fixture.data("<html></html>"))) { error in
            XCTAssertEqual(error as? FeedError, .undecodable)
        }
    }

    func testFreshCacheSkipsNetworkAndStaleFailureKeepsTimestamp() async {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        let now = Fixture.date("2026-12-22T18:00:00Z")
        let client = LaunchLibraryClient(http: http, cache: cache, now: { now })
        let schedule = LaunchSchedule(launches: [
            Launch(id: "cached", name: "Cached", provider: "SpaceX", providerID: 121, status: .go)
        ])
        let payload = try! FeedCoding.encoder().encode(schedule)
        cache.write(key: LaunchLibraryClient.cacheKey, entry: CachedEntry(fetchedAt: now.addingTimeInterval(-60), payload: payload))

        let fresh = await client.load()
        XCTAssertEqual(fresh.state, .fresh)
        XCTAssertEqual(fresh.value?.launches.map(\.id), ["cached"])
        XCTAssertTrue(http.requestedURLs.isEmpty)

        let staleHTTP = StubHTTP()
        staleHTTP.failAll()
        let staleClient = LaunchLibraryClient(http: staleHTTP, cache: cache, now: { now.addingTimeInterval(10 * 60) })
        let stale = await staleClient.load()
        XCTAssertEqual(stale.state, .staleFallback)
        XCTAssertEqual(stale.lastUpdated, now.addingTimeInterval(-60))
        XCTAssertEqual(stale.value?.launches.map(\.id), ["cached"])
        XCTAssertEqual(staleHTTP.requestedURLs.count, 1)
    }

    func testSuccessfulRevalidationReplacesCache() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        http.add(url: LaunchLibraryClient.upcomingURL, body: Fixture.data(fixture))
        let fetchedAt = Fixture.date("2026-12-22T12:00:00Z")
        let client = LaunchLibraryClient(http: http, cache: cache, now: { fetchedAt })
        let loaded = await client.load()
        XCTAssertEqual(loaded.state, .revalidated)
        XCTAssertEqual(loaded.value?.launches.map(\.id), ["sx-soon", "sx-orbital"])
        XCTAssertEqual(loaded.lastUpdated, fetchedAt)

        let later = LaunchLibraryClient(http: StubHTTP(), cache: cache, now: { fetchedAt.addingTimeInterval(60) })
        let cached = await later.load()
        XCTAssertEqual(cached.state, .fresh)
        XCTAssertEqual(cached.lastUpdated, fetchedAt)
    }

    func testMissingCacheAndNetworkFailureIsUnavailable() async {
        let http = StubHTTP()
        http.failAll()
        let client = LaunchLibraryClient(http: http, cache: MemoryResponseCache(), now: { Date() })
        let snapshot = await client.load()
        XCTAssertEqual(snapshot.state, .unavailable)
        XCTAssertNil(snapshot.value)
        XCTAssertNil(snapshot.lastUpdated)
    }

    func testLaunchLibraryURLAndTTLStayInsideFreeTier() {
        XCTAssertEqual(LaunchLibraryClient.freshTTL, 7 * 60)
        XCTAssertTrue(LaunchLibraryClient.upcomingURL.absoluteString.contains("ll.thespacedevs.com/2.3.0/launches/upcoming/"))
        XCTAssertTrue(LaunchLibraryClient.upcomingURL.absoluteString.contains("lsp__id=121"))
        XCTAssertTrue(LaunchLibraryClient.upcomingURL.absoluteString.contains("mode=detailed"))
        XCTAssertGreaterThanOrEqual(LaunchLibraryClient.freshTTL, 5 * 60)
        XCTAssertLessThanOrEqual(LaunchLibraryClient.freshTTL, 10 * 60)
    }
}
