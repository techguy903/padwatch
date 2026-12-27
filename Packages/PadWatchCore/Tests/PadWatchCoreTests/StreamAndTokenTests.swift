import XCTest
@testable import PadWatchCore

final class StreamAndTokenTests: XCTestCase {
    private func source(
        id: String,
        badge: StreamBadge = .live,
        hls: String? = "https://media.example.com/live.m3u8",
        standby: String? = "https://media.example.com/standby.m3u8"
    ) -> StreamSource {
        StreamSource(
            id: id,
            title: id,
            provider: .publicPlaylist,
            hlsURL: hls.flatMap(URL.init(string:)),
            standbyURL: standby.flatMap(URL.init(string:)),
            badge: badge
        )
    }

    func testStateMachineDemotesLiveToStandbyThenSlate() {
        var machine = StreamFallbackStateMachine(catalog: [source(id: "primary")])
        guard case .liveHLS(let live) = machine.phase else {
            return XCTFail("Expected live HLS, got \(machine.phase)")
        }
        XCTAssertEqual(live.id, "primary")

        machine.playbackFailed()
        guard case .replayOrStandby = machine.phase else {
            return XCTFail("Expected standby, got \(machine.phase)")
        }

        machine.playbackEnded()
        XCTAssertEqual(machine.phase, .countdownSlate(.playbackEnded))

        machine.playbackFailed()
        XCTAssertEqual(machine.phase, .countdownSlate(.playbackEnded))
    }

    func testLiveWithoutStandbyDropsStraightToSlate() {
        var machine = StreamFallbackStateMachine(catalog: [source(id: "solo", standby: nil)])
        machine.playbackFailed()
        XCTAssertEqual(machine.phase, .countdownSlate(.playbackFailed))
    }

    func testMissingURLStartsOnSlate() {
        let machine = StreamFallbackStateMachine(catalog: [source(id: "none", badge: .standby, hls: nil, standby: nil)])
        XCTAssertEqual(machine.phase, .countdownSlate(.noLiveStream))
    }

    func testStandbyBadgePlaysReplayInsteadOfLive() {
        let machine = StreamFallbackStateMachine(catalog: [source(id: "replay", badge: .standby)])
        guard case .replayOrStandby(let source) = machine.phase else {
            return XCTFail("Expected replay, got \(machine.phase)")
        }
        XCTAssertEqual(source.badge, .standby)
    }

    func testLiveFallbackFindsAnotherLiveHLSSource() {
        let machine = StreamFallbackStateMachine(catalog: [
            source(id: "spacex", badge: .standby, hls: nil, standby: nil),
            source(id: "nasa", badge: .live, hls: "https://media.example.com/nasa.m3u8", standby: nil)
        ])
        XCTAssertEqual(machine.phase, .countdownSlate(.noLiveStream))
        XCTAssertEqual(machine.liveFallback?.id, "nasa")
    }

    func testLiveFallbackIsNilWhenNoOtherLiveHLSExists() {
        let machine = StreamFallbackStateMachine(catalog: [
            source(id: "spacex", badge: .standby, hls: nil, standby: nil),
            source(id: "nasa", badge: .standby, hls: nil, standby: "https://media.example.com/nasa.m3u8")
        ])
        XCTAssertNil(machine.liveFallback)
    }

    func testSwitchToBackupAdvancesAndWraps() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(id: "a", hls: nil, standby: nil),
            source(id: "b", badge: .standby, hls: nil, standby: "https://media.example.com/b.m3u8")
        ])
        XCTAssertEqual(machine.phase, .countdownSlate(.noLiveStream))
        machine.switchToBackup()
        guard case .replayOrStandby(let source) = machine.phase else {
            return XCTFail("Expected backup replay, got \(machine.phase)")
        }
        XCTAssertEqual(source.id, "b")
        machine.switchToBackup()
        XCTAssertEqual(machine.current?.id, "a")
        XCTAssertEqual(machine.phase, .countdownSlate(.noLiveStream))
    }

    func testYouTubeAndInsecureURLsAreRejected() throws {
        let document = """
        {"entries":[
          {"id":"yt","title":"Web","provider":"publicPlaylist","hlsURL":"https://www.youtube.com/watch?v=abc","initiallyLive":true},
          {"id":"http","title":"Insecure","provider":"nasaPlus","hlsURL":"http://media.example.com/a.m3u8","initiallyLive":true},
          {"id":"ok","title":"NASA+","subtitle":"Official","provider":"nasaPlus","hlsURL":"https://media.example.com/nasa.m3u8","replayOrStandbyURL":"https://youtu.be/xyz","initiallyLive":true},
          {"id":"x","title":"Launch Broadcast","provider":"xBroadcast","mediaKey":"28_1","initiallyLive":false}
        ]}
        """
        let entries = try StreamCatalog.entries(from: Fixture.data(document))
        XCTAssertEqual(entries.map(\.provider), [.publicPlaylist, .nasaPlus, .nasaPlus, .xBroadcast])
        let youtube = StreamCatalog.source(from: entries[0], resolvedLiveURL: nil)
        XCTAssertNil(youtube.hlsURL)
        XCTAssertEqual(youtube.badge, .standby)
        let insecure = StreamCatalog.source(from: entries[1], resolvedLiveURL: nil)
        XCTAssertNil(insecure.hlsURL)
        let nasa = StreamCatalog.source(from: entries[2], resolvedLiveURL: nil)
        XCTAssertEqual(nasa.hlsURL?.host, "media.example.com")
        XCTAssertNil(nasa.standbyURL)
        XCTAssertEqual(nasa.badge, .live)
        let resolved = StreamCatalog.source(from: entries[3], resolvedLiveURL: URL(string: "https://media.example.com/from-api.m3u8"))
        XCTAssertEqual(resolved.badge, .live)
        XCTAssertEqual(resolved.provider, .xBroadcast)
    }

    func testStallTimeoutTransitionsToFallbackSlate() {
        var machine = StreamFallbackStateMachine(catalog: [source(id: "live")])
        guard case .liveHLS = machine.phase else {
            return XCTFail("Expected live HLS, got \(machine.phase)")
        }
        var watch = RebufferWatch()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertFalse(watch.observe(isWaiting: true, now: start))
        XCTAssertFalse(watch.observe(isWaiting: true, now: start.addingTimeInterval(14)))
        XCTAssertFalse(watch.observe(isWaiting: false, now: start.addingTimeInterval(14.5)))
        XCTAssertFalse(watch.observe(isWaiting: true, now: start.addingTimeInterval(16)))
        XCTAssertFalse(watch.observe(isWaiting: true, now: start.addingTimeInterval(30)))
        XCTAssertTrue(watch.observe(isWaiting: true, now: start.addingTimeInterval(31)))
        machine.stallTimedOut()
        XCTAssertEqual(machine.phase, .countdownSlate(.playbackFailed))

        var standby = StreamFallbackStateMachine(catalog: [source(id: "replay", badge: .standby)])
        standby.stallTimedOut()
        XCTAssertEqual(standby.phase, .countdownSlate(.playbackFailed))
        standby.stallTimedOut()
        XCTAssertEqual(standby.phase, .countdownSlate(.playbackFailed))
    }

    func testBundledCatalogHasTwoDirectFeeds() throws {
        let entries = try StreamCatalog.bundled()
        XCTAssertEqual(entries.map(\.id), ["launch-broadcast", "nasa-plus"])
        XCTAssertEqual(entries.map(\.title), ["SpaceX", "NASA+"])
        XCTAssertEqual(entries.map(\.subtitle), [nil, nil])
        XCTAssertEqual(entries.map(\.provider), [.xBroadcast, .nasaPlus])
        XCTAssertNil(entries[0].hlsURL)
        XCTAssertNil(entries[0].replayOrStandbyURL)
        XCTAssertNil(entries[0].mediaKey)
        XCTAssertEqual(
            entries[1].hlsURL?.absoluteString,
            "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"
        )
        XCTAssertTrue(entries[1].initiallyLive)
        XCTAssertNil(entries[1].replayOrStandbyURL)
        let nasa = StreamCatalog.source(from: entries[1], resolvedLiveURL: nil)
        XCTAssertEqual(nasa.badge, .live)
        XCTAssertEqual(StreamFallbackStateMachine.phase(for: nasa), .liveHLS(nasa))
        let launch = StreamCatalog.source(from: entries[0], resolvedLiveURL: nil)
        XCTAssertEqual(launch.badge, .standby)
    }

    func testHostedCatalogParsesAsStreamCatalog() throws {
        let data = try Data(contentsOf: hostedCatalogFile())
        let entries = try StreamCatalog.entries(from: data)
        XCTAssertEqual(entries.map(\.id), ["launch-broadcast", "nasa-plus"])
        XCTAssertEqual(entries.map(\.title), ["SpaceX", "NASA+"])
        XCTAssertEqual(entries.map(\.provider), [.xBroadcast, .nasaPlus])
        XCTAssertNil(entries[0].hlsURL)
        XCTAssertNil(entries[0].replayOrStandbyURL)
        XCTAssertNil(entries[0].mediaKey)
        XCTAssertFalse(entries[0].initiallyLive)
        XCTAssertEqual(
            entries[1].hlsURL?.absoluteString,
            "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"
        )
        XCTAssertTrue(entries[1].initiallyLive)
        XCTAssertEqual(
            StreamCatalog.defaultRemoteCatalogURLString,
            "https://padwatch-catalog.alexbeard903.workers.dev/streams.json"
        )
        XCTAssertEqual(
            StreamCatalog.defaultRemoteCatalogURL.absoluteString,
            StreamCatalog.defaultRemoteCatalogURLString
        )
        XCTAssertEqual(StreamFeedClient.freshTTL, 60)
    }

    func testRemoteLaunchBroadcastDirectHLSIsLiveWithoutToken() throws {
        let document = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":"https://media.example.com/spacex/live.m3u8","replayOrStandbyURL":null,"mediaKey":null,"initiallyLive":true}]}
        """
        let entries = try StreamCatalog.entries(from: Fixture.data(document))
        let source = StreamCatalog.source(from: entries[0], resolvedLiveURL: nil)
        XCTAssertEqual(source.badge, .live)
        XCTAssertEqual(source.hlsURL?.absoluteString, "https://media.example.com/spacex/live.m3u8")
        XCTAssertEqual(StreamFallbackStateMachine.phase(for: source), .liveHLS(source))
    }

    func testRemoteLaunchBroadcastWithoutHLSStaysStandby() throws {
        let document = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":null,"replayOrStandbyURL":null,"mediaKey":null,"initiallyLive":false}]}
        """
        let entries = try StreamCatalog.entries(from: Fixture.data(document))
        let source = StreamCatalog.source(from: entries[0], resolvedLiveURL: nil)
        XCTAssertEqual(source.badge, .standby)
        XCTAssertNil(source.hlsURL)
        XCTAssertEqual(StreamFallbackStateMachine.phase(for: source), .countdownSlate(.noLiveStream))
    }

    func testRemoteCatalogCachesAndFallsBackToBundle() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        let remote = URL(string: "https://config.example.com/streams.json")!
        let body = """
        {"entries":[{"id":"remote","title":"Remote","provider":"nasaPlus","hlsURL":"https://media.example.com/live.m3u8","initiallyLive":true}]}
        """
        http.add(url: remote, body: Fixture.data(body))
        let now = Fixture.date("2026-12-22T00:00:00Z")
        let client = StreamFeedClient(http: http, cache: cache, remoteURL: remote, now: { now })
        let loaded = await client.load()
        XCTAssertEqual(loaded.map(\.id), ["remote"])

        let offline = StubHTTP()
        offline.failAll()
        let stale = StreamFeedClient(http: offline, cache: cache, remoteURL: remote, now: { now.addingTimeInterval(30 * 60) })
        let cached = await stale.load()
        XCTAssertEqual(cached.map(\.id), ["remote"])

        let noRemote = StreamFeedClient(http: offline, cache: MemoryResponseCache(), remoteURL: nil)
        let bundled = await noRemote.load()
        XCTAssertEqual(bundled.map(\.id), ["launch-broadcast", "nasa-plus"])
        XCTAssertEqual(bundled.map(\.provider), [.xBroadcast, .nasaPlus])
    }

    func testDefaultRemoteCatalogFallsBackToBundleWhenUnreachable() async {
        let offline = StubHTTP()
        offline.failAll()
        let client = StreamFeedClient(
            http: offline,
            cache: MemoryResponseCache(),
            remoteURL: StreamCatalog.defaultRemoteCatalogURL
        )
        let bundled = await client.load()
        XCTAssertEqual(bundled.map(\.id), ["launch-broadcast", "nasa-plus"])
        XCTAssertEqual(bundled.map(\.title), ["SpaceX", "NASA+"])
        XCTAssertEqual(offline.requestedURLs, [StreamCatalog.defaultRemoteCatalogURL])
    }

    func testRemoteCatalogRevalidatesAfterFreshTTL() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        let remote = StreamCatalog.defaultRemoteCatalogURL
        let standby = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":null,"initiallyLive":false}]}
        """
        http.add(url: remote, body: Fixture.data(standby))
        let start = Fixture.date("2026-12-22T00:00:00Z")
        let first = StreamFeedClient(http: http, cache: cache, remoteURL: remote, now: { start })
        let loaded = await first.load()
        XCTAssertEqual(loaded.first?.initiallyLive, false)
        XCTAssertEqual(http.requestedURLs.count, 1)

        let stillFreshHTTP = StubHTTP()
        stillFreshHTTP.failAll()
        let stillFresh = StreamFeedClient(
            http: stillFreshHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30) }
        )
        let cached = await stillFresh.load()
        XCTAssertEqual(cached.first?.initiallyLive, false)
        XCTAssertTrue(stillFreshHTTP.requestedURLs.isEmpty)

        let liveHTTP = StubHTTP()
        let live = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":"https://media.example.com/spacex/live.m3u8","initiallyLive":true}]}
        """
        liveHTTP.add(url: remote, body: Fixture.data(live))
        let expired = StreamFeedClient(
            http: liveHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(StreamFeedClient.freshTTL + 1) }
        )
        let refreshed = await expired.load()
        XCTAssertEqual(refreshed.first?.hlsURL?.absoluteString, "https://media.example.com/spacex/live.m3u8")
        XCTAssertEqual(refreshed.first?.initiallyLive, true)
        XCTAssertEqual(liveHTTP.requestedURLs.count, 1)
        let source = StreamCatalog.source(from: refreshed[0], resolvedLiveURL: nil)
        XCTAssertEqual(source.badge, .live)
    }

    func testForceRevalidateBypassesFreshStreamCatalogCache() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        let remote = StreamCatalog.defaultRemoteCatalogURL
        let standby = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":null,"initiallyLive":false}]}
        """
        http.add(url: remote, body: Fixture.data(standby))
        let start = Fixture.date("2026-12-22T00:00:00Z")
        let first = StreamFeedClient(http: http, cache: cache, remoteURL: remote, now: { start })
        let loaded = await first.load()
        XCTAssertEqual(loaded.first?.initiallyLive, false)
        XCTAssertEqual(http.requestedURLs.count, 1)

        let liveHTTP = StubHTTP()
        let live = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":"https://media.example.com/spacex/live.m3u8","initiallyLive":true}]}
        """
        liveHTTP.add(url: remote, body: Fixture.data(live))
        let forced = StreamFeedClient(
            http: liveHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30) }
        )
        let refreshed = await forced.load(forceRevalidate: true)
        XCTAssertEqual(refreshed.first?.hlsURL?.absoluteString, "https://media.example.com/spacex/live.m3u8")
        XCTAssertEqual(refreshed.first?.initiallyLive, true)
        XCTAssertEqual(liveHTTP.requestedURLs.count, 1)
        let source = StreamCatalog.source(from: refreshed[0], resolvedLiveURL: nil)
        XCTAssertEqual(source.badge, .live)
    }

    func testFailedForceRevalidateKeepsFreshCachedStreamCatalog() async throws {
        let cache = MemoryResponseCache()
        let http = StubHTTP()
        let remote = StreamCatalog.defaultRemoteCatalogURL
        let standby = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":null,"initiallyLive":false}]}
        """
        http.add(url: remote, body: Fixture.data(standby))
        let start = Fixture.date("2026-12-22T00:00:00Z")
        let first = StreamFeedClient(http: http, cache: cache, remoteURL: remote, now: { start })
        let loaded = await first.load()
        XCTAssertEqual(loaded.map(\.id), ["launch-broadcast"])

        let offline = StubHTTP()
        offline.failAll()
        let forced = StreamFeedClient(
            http: offline,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30) }
        )
        let cached = await forced.load(forceRevalidate: true)
        XCTAssertEqual(cached.map(\.id), ["launch-broadcast"])
        XCTAssertEqual(cached.first?.initiallyLive, false)
        XCTAssertEqual(offline.requestedURLs, [remote])
    }

    func testWorkerCatalogNoStoreStillUsesDiskCacheAndForceRevalidate() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = try FileResponseCache(directory: directory)
        let remote = StreamCatalog.defaultRemoteCatalogURL
        XCTAssertEqual(remote.host, "padwatch-catalog.alexbeard903.workers.dev")
        XCTAssertEqual(remote.path, "/streams.json")

        let noStore = ["Cache-Control": "no-store, max-age=0"]
        let standby = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":null,"initiallyLive":false},{"id":"nasa-plus","title":"NASA+","provider":"nasaPlus","hlsURL":"https://media.example.com/nasa.m3u8","initiallyLive":true}]}
        """
        let http = StubHTTP()
        http.add(url: remote, body: Fixture.data(standby), headers: noStore)
        let start = Fixture.date("2026-12-22T00:00:00Z")
        let first = StreamFeedClient(http: http, cache: cache, remoteURL: remote, now: { start })
        let loaded = await first.load()
        XCTAssertEqual(loaded.map(\.id), ["launch-broadcast", "nasa-plus"])
        XCTAssertEqual(loaded.first?.initiallyLive, false)
        XCTAssertEqual(http.requestedURLs, [remote])
        XCTAssertEqual(http.requests.first?.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(http.requests.first?.value(forHTTPHeaderField: "Cache-Control"), "no-cache")

        let stillFreshHTTP = StubHTTP()
        stillFreshHTTP.failAll()
        let stillFresh = StreamFeedClient(
            http: stillFreshHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30) }
        )
        let cached = await stillFresh.load()
        XCTAssertEqual(cached.first?.initiallyLive, false)
        XCTAssertTrue(stillFreshHTTP.requestedURLs.isEmpty)

        let live = """
        {"entries":[{"id":"launch-broadcast","title":"SpaceX","provider":"xBroadcast","hlsURL":"https://media.example.com/spacex/live.m3u8","initiallyLive":true},{"id":"nasa-plus","title":"NASA+","provider":"nasaPlus","hlsURL":"https://media.example.com/nasa.m3u8","initiallyLive":true}]}
        """
        let liveHTTP = StubHTTP()
        liveHTTP.add(url: remote, body: Fixture.data(live), headers: noStore)
        let forced = StreamFeedClient(
            http: liveHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30) }
        )
        let refreshed = await forced.load(forceRevalidate: true)
        XCTAssertEqual(refreshed.first?.hlsURL?.absoluteString, "https://media.example.com/spacex/live.m3u8")
        XCTAssertEqual(refreshed.first?.initiallyLive, true)
        XCTAssertEqual(liveHTTP.requestedURLs, [remote])
        XCTAssertEqual(liveHTTP.requests.first?.cachePolicy, .reloadIgnoringLocalCacheData)

        let expiredHTTP = StubHTTP()
        expiredHTTP.add(url: remote, body: Fixture.data(standby), headers: noStore)
        let expired = StreamFeedClient(
            http: expiredHTTP,
            cache: cache,
            remoteURL: remote,
            now: { start.addingTimeInterval(30 + StreamFeedClient.freshTTL + 1) }
        )
        let afterTTL = await expired.load()
        XCTAssertEqual(afterTTL.first?.initiallyLive, false)
        XCTAssertEqual(expiredHTTP.requestedURLs, [remote])
    }

    private func hostedCatalogFile() -> URL {
        var directory = URL(fileURLWithPath: #filePath)
        while directory.path != "/" {
            let candidate = directory.appendingPathComponent("catalog/streams.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            directory.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: "/catalog/streams.json")
    }

    func testWebcastLinkExtractsBroadcastIDsAndDirectHLS() {
        XCTAssertEqual(WebcastLink.broadcastID(from: "https://x.com/i/broadcasts/2YRrVkRznZoApm"), "2YRrVkRznZoApm")
        XCTAssertEqual(WebcastLink.broadcastID(from: "https://twitter.com/i/broadcasts/1ypKdkNjlKqxW"), "1ypKdkNjlKqxW")
        XCTAssertNil(WebcastLink.broadcastID(from: "https://www.youtube.com/watch?v=abc"))
        XCTAssertEqual(
            StreamURLPolicy.discoveredHLS(from: "https://media.example.com/live/master.m3u8")?.absoluteString,
            "https://media.example.com/live/master.m3u8"
        )
        XCTAssertNil(StreamURLPolicy.discoveredHLS(from: "https://www.youtube.com/watch?v=abc"))
        XCTAssertNil(StreamURLPolicy.discoveredHLS(from: "http://media.example.com/live.m3u8"))
        XCTAssertNil(StreamURLPolicy.discoveredHLS(from: "https://x.com/i/broadcasts/abc"))
        let scanned = WebcastLink.scan(#"watch https://cdn.example.com/spacex.m3u8 and https://x.com/i/broadcasts/AbC123"#)
        XCTAssertEqual(scanned.hlsURL?.host, "cdn.example.com")
        XCTAssertEqual(scanned.broadcastID, "AbC123")
    }

    func testDiscoveryUsesHeroDirectHLSWhenLive() async {
        let http = StubHTTP()
        http.failAll()
        let hero = Launch(
            id: "hero",
            name: "Orbital",
            provider: "SpaceX",
            providerID: 121,
            status: .go,
            webcastExpected: true,
            webcastHLSURL: URL(string: "https://media.example.com/spacex/live.m3u8"),
            webcastBroadcastID: "abc",
            webcastStreamLive: true
        )
        let client = SpaceXLiveDiscoveryClient(http: http, tokenStore: InMemoryTokenStore())
        let url = await client.liveHLSURL(hero: hero)
        XCTAssertEqual(url?.absoluteString, "https://media.example.com/spacex/live.m3u8")
        XCTAssertTrue(http.requestedURLs.isEmpty)
    }

    func testDiscoveryRejectsYouTubeHeroURLAndFallsBackWithoutToken() async {
        let http = StubHTTP()
        http.add(url: SpaceXLiveDiscoveryClient.launchesPageURL, body: Fixture.data("<html>https://www.youtube.com/watch?v=abc</html>"))
        http.add(url: SpaceXLiveDiscoveryClient.upcomingTilesURL, body: Fixture.data(#"[{"link":"starship-flight-16","isLive":false}]"#))
        let hero = Launch(
            id: "hero",
            name: "Orbital",
            provider: "SpaceX",
            providerID: 121,
            status: .inFlight,
            webcastExpected: true,
            webcastHLSURL: URL(string: "https://www.youtube.com/watch?v=abc"),
            webcastBroadcastID: "2YRrVkRznZoApm",
            webcastStreamLive: true
        )
        let client = SpaceXLiveDiscoveryClient(http: http, tokenStore: InMemoryTokenStore())
        let discovered = await client.discover(hero: hero)
        XCTAssertNil(discovered.hlsURL)
        XCTAssertEqual(discovered.broadcastID, "2YRrVkRznZoApm")
        XCTAssertTrue(discovered.isLive)
        let url = await client.liveHLSURL(hero: hero)
        XCTAssertNil(url)
    }

    func testDiscoveryResolvesHeroBroadcastWhenTokenPresent() async throws {
        let http = StubHTTP()
        http.add(url: SpaceXLiveDiscoveryClient.launchesPageURL, body: Fixture.data("<html></html>"))
        http.add(url: SpaceXLiveDiscoveryClient.upcomingTilesURL, body: Fixture.data("[]"))
        let mediaKey = "2YRrVkRznZoApm"
        http.add(
            url: XBroadcastResolver.defaultURL(mediaKey: mediaKey),
            body: Fixture.data(#"{"source":{"location":"https://media.example.com/x/master.m3u8"}}"#)
        )
        let store = InMemoryTokenStore()
        try store.saveBearerToken("token")
        let hero = Launch(
            id: "hero",
            name: "Orbital",
            provider: "SpaceX",
            providerID: 121,
            status: .go,
            webcastExpected: true,
            webcastBroadcastID: mediaKey
        )
        let url = await SpaceXLiveDiscoveryClient(http: http, tokenStore: store).liveHLSURL(hero: hero)
        XCTAssertEqual(url?.absoluteString, "https://media.example.com/x/master.m3u8")
    }

    func testDiscoveryReadsSpaceXPageHLSAndMissionBroadcast() async {
        let http = StubHTTP()
        http.add(
            url: SpaceXLiveDiscoveryClient.launchesPageURL,
            body: Fixture.data(#"<html><a href="https://www.youtube.com/embed/xyz">yt</a><source src="https://media.example.com/sx.m3u8"></html>"#)
        )
        let pageClient = SpaceXLiveDiscoveryClient(http: http, tokenStore: InMemoryTokenStore())
        let pageURL = await pageClient.liveHLSURL(hero: nil)
        XCTAssertEqual(pageURL?.absoluteString, "https://media.example.com/sx.m3u8")

        let liveHTTP = StubHTTP()
        liveHTTP.add(url: SpaceXLiveDiscoveryClient.launchesPageURL, body: Fixture.data("<html><app-root></app-root></html>"))
        liveHTTP.add(
            url: SpaceXLiveDiscoveryClient.upcomingTilesURL,
            body: Fixture.data(#"[{"link":"starship-flight-16","isLive":true}]"#)
        )
        liveHTTP.add(
            url: SpaceXLiveDiscoveryClient.missionURL(id: "starship-flight-16"),
            body: Fixture.data(#"{"webcasts":[{"videoId":"2YRrVkRznZoApm","streamingVideoType":"x-live-studio"}]}"#)
        )
        let discovered = await SpaceXLiveDiscoveryClient(http: liveHTTP, tokenStore: InMemoryTokenStore()).discover(hero: nil)
        XCTAssertEqual(discovered.broadcastID, "2YRrVkRznZoApm")
        XCTAssertTrue(discovered.isLive)
        let unresolved = await SpaceXLiveDiscoveryClient(http: liveHTTP, tokenStore: InMemoryTokenStore()).liveHLSURL(hero: nil)
        XCTAssertNil(unresolved)
    }

    func testDiscoveryFallsBackWhenNothingIsLive() async {
        let http = StubHTTP()
        http.add(url: SpaceXLiveDiscoveryClient.launchesPageURL, body: Fixture.data("<html></html>"))
        http.add(url: SpaceXLiveDiscoveryClient.upcomingTilesURL, body: Fixture.data(#"[{"link":"sl-15-21","isLive":false}]"#))
        let hero = Launch(
            id: "hero",
            name: "Orbital",
            provider: "SpaceX",
            providerID: 121,
            status: .go,
            webcastExpected: false,
            webcastBroadcastID: "endedBroadcast",
            webcastStreamLive: false
        )
        let client = SpaceXLiveDiscoveryClient(http: http, tokenStore: InMemoryTokenStore())
        let discovered = await client.discover(hero: hero)
        XCTAssertFalse(discovered.isLive)
        let url = await client.liveHLSURL(hero: hero)
        XCTAssertNil(url)
        let standby = StreamCatalog.source(
            from: StreamCatalogEntry(id: "launch-broadcast", title: "Launch Broadcast", provider: .xBroadcast),
            resolvedLiveURL: url
        )
        XCTAssertEqual(standby.badge, .standby)
    }

    func testResolverDoesNothingWithoutTokenOrMediaKey() async {
        let http = StubHTTP()
        http.failAll()
        let resolver = XBroadcastResolver(http: http, tokenStore: InMemoryTokenStore())
        let missingToken = await resolver.resolve(mediaKey: "28_1")
        XCTAssertNil(missingToken)
        XCTAssertTrue(http.requestedURLs.isEmpty)

        let store = InMemoryTokenStore()
        try! store.saveBearerToken("secret-token")
        let withToken = XBroadcastResolver(http: http, tokenStore: store)
        let missingKey = await withToken.resolve(mediaKey: "  ")
        XCTAssertNil(missingKey)
        XCTAssertTrue(http.requestedURLs.isEmpty)
    }

    func testResolverSendsBearerTokenAndParsesHLS() async throws {
        let http = StubHTTP()
        let mediaKey = "28_123"
        let url = XBroadcastResolver.defaultURL(mediaKey: mediaKey)
        http.add(url: url, body: Fixture.data(#"{"source":{"location":"https://media.example.com/live/master.m3u8"}}"#))
        let store = InMemoryTokenStore()
        try store.saveBearerToken("  super-secret  ")
        let resolver = XBroadcastResolver(http: http, tokenStore: store)
        let resolved = await resolver.resolve(mediaKey: mediaKey)
        XCTAssertEqual(resolved, URL(string: "https://media.example.com/live/master.m3u8"))
        let request = try XCTUnwrap(http.requests.first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer super-secret")
        XCTAssertFalse(request.url?.absoluteString.contains("super-secret") ?? true)
    }

    func testResolverRejectsWebPlayerLocations() async {
        let http = StubHTTP()
        let url = XBroadcastResolver.defaultURL(mediaKey: "abc")
        http.add(url: url, body: Fixture.data(#"{"source":{"location":"https://www.youtube.com/watch?v=abc"}}"#))
        let store = InMemoryTokenStore()
        try! store.saveBearerToken("token")
        let resolved = await XBroadcastResolver(http: http, tokenStore: store).resolve(mediaKey: "abc")
        XCTAssertNil(resolved)
    }

    func testInMemoryTokenStoreTrimsAndDeletes() throws {
        let store = InMemoryTokenStore()
        XCTAssertNil(try store.loadBearerToken())
        try store.saveBearerToken("  abc  ")
        XCTAssertEqual(try store.loadBearerToken(), "abc")
        try store.saveBearerToken("   ")
        XCTAssertNil(try store.loadBearerToken())
        try store.saveBearerToken("abc")
        try store.deleteBearerToken()
        XCTAssertNil(try store.loadBearerToken())
    }

    func testKeychainTokenRoundTrip() throws {
        let store = KeychainTokenStore(service: "com.padwatch.tests.\(UUID().uuidString)", account: "bearer")
        defer { try? store.deleteBearerToken() }
        XCTAssertNil(try store.loadBearerToken())
        try store.saveBearerToken("keychain-token")
        XCTAssertEqual(try store.loadBearerToken(), "keychain-token")
        try store.saveBearerToken("rotated-token")
        XCTAssertEqual(try store.loadBearerToken(), "rotated-token")
        try store.deleteBearerToken()
        XCTAssertNil(try store.loadBearerToken())
    }

    func testFileCacheRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cache = try FileResponseCache(directory: directory)
        let entry = CachedEntry(fetchedAt: Fixture.date("2026-12-22T00:00:00Z"), payload: Fixture.data("{\"ok\":true}"))
        cache.write(key: "ll2.upcoming.spacex.normal.v1", entry: entry)
        let other = try FileResponseCache(directory: directory)
        XCTAssertEqual(other.read(key: "ll2.upcoming.spacex.normal.v1"), entry)
    }
}
