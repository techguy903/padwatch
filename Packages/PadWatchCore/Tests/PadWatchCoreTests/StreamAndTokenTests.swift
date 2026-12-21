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

    func testBundledCatalogHasThreeDirectFeeds() throws {
        let entries = try StreamCatalog.bundled()
        XCTAssertEqual(entries.map(\.id), ["launch-broadcast", "public-media", "nasa-plus"])
        XCTAssertEqual(entries.map(\.provider), [.xBroadcast, .publicPlaylist, .nasaPlus])
        XCTAssertNil(entries[0].hlsURL)
        XCTAssertNil(entries[0].replayOrStandbyURL)
        XCTAssertNil(entries[0].mediaKey)
        XCTAssertNil(entries[1].hlsURL)
        XCTAssertNil(entries[1].replayOrStandbyURL)
        XCTAssertEqual(
            entries[2].hlsURL?.absoluteString,
            "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"
        )
        XCTAssertTrue(entries[2].initiallyLive)
        XCTAssertNil(entries[2].replayOrStandbyURL)
        let nasa = StreamCatalog.source(from: entries[2], resolvedLiveURL: nil)
        XCTAssertEqual(nasa.badge, .live)
        XCTAssertEqual(StreamFallbackStateMachine.phase(for: nasa), .liveHLS(nasa))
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
        XCTAssertEqual(bundled.map(\.id), ["launch-broadcast", "public-media", "nasa-plus"])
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
