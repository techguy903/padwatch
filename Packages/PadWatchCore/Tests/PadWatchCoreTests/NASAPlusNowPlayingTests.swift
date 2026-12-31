import XCTest
@testable import PadWatchCore

final class NASAPlusNowPlayingTests: XCTestCase {
    private let masterURL = URL(string: "https://cdn.example.com/v1/channel/NASAPrime/NASAPlus.m3u8")!
    private let mediaURL = URL(string: "https://cdn.example.com/v1/channel/NASAPrime/NASAPlus/1.m3u8")!

    func testLiveEventSubtitleTakesPrecedenceOverLinearAndUpcomingTitles() {
        let stream = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            subtitle: "Spacewalk 104",
            provider: .nasaPlus,
            badge: .live,
            description: "ISS Expedition · Started 12 min ago"
        )
        let upcoming = StreamCatalogEntry(
            id: "nasa-plus-spacewalk-105",
            title: "Spacewalk 105",
            provider: .nasaPlus,
            scheduledStartISO8601: "2026-12-31T22:00:00Z"
        )
        let preview = NASAPlusPreviewCopy.make(
            stream: stream,
            events: [upcoming],
            linearNowPlayingTitle: "Cosmic Dawn: The Untold Story of the James Webb Space Telescope",
            now: Fixture.date("2026-12-31T18:00:00Z"),
            timeZone: TimeZone(secondsFromGMT: 0)!
        )

        XCTAssertEqual(preview.programTitle, "Spacewalk 104")
        XCTAssertEqual(preview.nowPlayingLine, "Now playing: Spacewalk 104")
        XCTAssertEqual(preview.detail, "ISS Expedition · Started 12 min ago")
        XCTAssertEqual(preview.watchButtonTitle, "Watch Spacewalk 104 Live")
        XCTAssertFalse(preview.nowPlayingLine.contains("Spacewalk 105"))
        XCTAssertFalse(preview.programTitle.contains("Cosmic Dawn"))
    }

    func testUpcomingEventIsSeparatedIntoUpNextInsteadOfNowPlaying() {
        let stream = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            subtitle: nil,
            provider: .nasaPlus,
            badge: .live
        )
        let upcoming = StreamCatalogEntry(
            id: "nasa-plus-u-s-spacewalk-104",
            title: "U.S. Spacewalk 104",
            provider: .nasaPlus,
            scheduledStartISO8601: "2026-12-31T22:00:00Z",
            description: "This future event must not be labeled now playing."
        )
        let preview = NASAPlusPreviewCopy.make(
            stream: stream,
            events: [upcoming],
            linearNowPlayingTitle: "Cosmic Dawn: The Untold Story of the James Webb Space Telescope",
            now: Fixture.date("2026-12-31T18:00:00Z"),
            timeZone: TimeZone(secondsFromGMT: 0)!
        )

        XCTAssertEqual(
            preview.nowPlayingLine,
            "Now playing: Cosmic Dawn: The Untold Story of the James Webb Space Telescope"
        )
        XCTAssertEqual(preview.programTitle, "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
        XCTAssertEqual(preview.upNextLine, "Up next: U.S. Spacewalk 104 · Thursday, December 31 · 10:00 PM GMT")
        XCTAssertFalse(preview.nowPlayingLine.contains("U.S. Spacewalk 104"))
        XCTAssertFalse(preview.programTitle.contains("U.S. Spacewalk 104"))
        XCTAssertTrue(preview.detail.isEmpty)
        XCTAssertEqual(preview.hint, "Press Select to switch stream")
    }

    func testUnknownLinearIDFallsBackToNASAPlusChannelCopy() {
        let stream = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            provider: .nasaPlus,
            badge: .live
        )
        let preview = NASAPlusPreviewCopy.make(
            stream: stream,
            linearNowPlayingTitle: nil,
            now: Fixture.date("2026-12-31T18:00:00Z")
        )
        XCTAssertEqual(preview.programTitle, "NASA+ 24/7 channel")
        XCTAssertEqual(preview.nowPlayingLine, "Now playing: NASA+ 24/7 channel")
        XCTAssertEqual(preview.watchButtonTitle, "Watch NASA+ Live")
        XCTAssertNil(preview.upNextLine)
    }

    func testStandbyCopyStillNamesTheLiveNASAProgram() {
        let launch = Launch(id: "hero", name: "Starship Flight Test", provider: "SpaceX", status: .go)
        let countdown = CountdownSnapshot(
            mode: .tMinus,
            days: 0,
            hours: 0,
            minutes: 14,
            seconds: 22,
            signText: "T-",
            digitsText: "00:14:22",
            heroText: "T- 00:14:22",
            netLocalText: "Dec 27, 2026  4:30:00 PM CST",
            netUTCText: "Dec 27, 2026  10:30:00 PM GMT"
        )
        let nasa = StreamSource(
            id: "nasa-plus",
            title: "NASA+",
            subtitle: "U.S. Spacewalk 102",
            provider: .nasaPlus,
            badge: .live
        )
        let copy = SpaceXStandbyCopy.make(launch: launch, countdown: countdown, nasaPlus: nasa)
        XCTAssertEqual(copy.nasaLiveLine, "NASA+ is live: U.S. Spacewalk 102")
        XCTAssertEqual(copy.watchFallbackTitle, "Watch U.S. Spacewalk 102 Live")
    }

    func testMasterPlaylistResolvesLowestVideoRenditionAndExtractsSegmentID() {
        let master = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=492000,RESOLUTION=480x270
        NASAPlus/2.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=273000,RESOLUTION=416x234
        NASAPlus/1.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=74000
        NASAPlus/9.m3u8
        """
        let resolved = NASAPlusHLS.lowestBandwidthMediaPlaylistURL(in: master, baseURL: masterURL)
        XCTAssertEqual(resolved, mediaURL)

        XCTAssertEqual(
            NASAPlusHLS.videoID(fromSegment: "https://nasaplus.akamaized.net/output/16927-0_00071.ts"),
            "16927"
        )
        XCTAssertEqual(
            NASAPlusHLS.videoID(fromSegment: "https://nasaplus.akamaized.net/output/16927-8-100.aac"),
            "16927"
        )
    }

    func testPreferredSegmentLooksBackFromTheLiveEdgeAtProgramBoundaries() {
        let media = """
        #EXTM3U
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/11111-0_00001.ts
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/11111-0_00002.ts
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/11111-0_00003.ts
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/11111-0_00004.ts
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/16927-0_00001.ts
        #EXTINF:9.0,
        https://nasaplus.akamaized.net/output/16927-0_00002.ts
        """
        XCTAssertEqual(NASAPlusHLS.preferredVideoID(in: media, lookback: 2), "11111")
        XCTAssertEqual(NASAPlusHLS.mediaSegmentURLs(in: media).count, 6)
    }

    func testClientResolvesTitleFromMasterPlaylistAndWordPressCatalog() async {
        let http = StubHTTP()
        http.add(url: masterURL, body: Fixture.data(masterPlaylist))
        http.add(url: mediaURL, body: Fixture.data(mediaPlaylist(videoID: "16927", newestCount: 4)))
        http.add(
            matching: "wp-json/wp/v2/video",
            body: Fixture.data(catalogJSON),
            headers: ["X-WP-TotalPages": "1"]
        )

        let client = NASAPlusNowPlayingClient(
            http: http,
            cache: MemoryResponseCache(),
            now: { Fixture.date("2026-12-31T18:00:00Z") }
        )
        let title = await client.nowPlayingTitle(masterPlaylistURL: masterURL)
        XCTAssertEqual(title, "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
        XCTAssertTrue(http.requestedURLs.contains(mediaURL))
    }

    func testCatalogParserDecodesHTMLEntities() throws {
        let titles = try NASAPlusVideoCatalogParser.titlesByVideoID(from: Fixture.data(catalogJSON))
        XCTAssertEqual(titles["16927"], "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
        XCTAssertEqual(titles["18001"], "NASA’s Curious Universe & Friends")
        XCTAssertEqual(titles["18002"], "Far Out: “Sailing On Sunlight”")
        XCTAssertEqual(HTMLEntities.decode("Hispan@s de la NASA &#8211; Lucas"), "Hispan@s de la NASA – Lucas")
    }

    func testCatalogCacheHonorsTwentyFourHourTTLAndUnknownIDFallback() async {
        let cache = MemoryResponseCache()
        let clock = TestClock(Fixture.date("2026-12-31T18:00:00Z"))
        let http = StubHTTP()
        http.add(
            matching: "wp-json/wp/v2/video",
            body: Fixture.data(catalogJSON),
            headers: ["X-WP-TotalPages": "1"]
        )
        let client = NASAPlusNowPlayingClient(
            http: http,
            cache: cache,
            now: { clock.now() },
            catalogTTL: 24 * 60 * 60,
            unknownIDRefreshCooldown: 10 * 60
        )

        let first = await client.title(forVideoID: "16927")
        XCTAssertEqual(first, "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
        let fetchesAfterFirst = http.requestedURLs.filter { $0.absoluteString.contains("wp-json/wp/v2/video") }.count
        XCTAssertEqual(fetchesAfterFirst, 1)

        clock.advance(60 * 60)
        let cached = await client.title(forVideoID: "16927")
        XCTAssertEqual(cached, "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
        let fetchesAfterCacheHit = http.requestedURLs.filter { $0.absoluteString.contains("wp-json/wp/v2/video") }.count
        XCTAssertEqual(fetchesAfterCacheHit, 1)

        let unknown = await client.title(forVideoID: "99999")
        XCTAssertNil(unknown)

        clock.advance(25 * 60 * 60)
        http.failAll()
        let stale = await client.title(forVideoID: "16927")
        XCTAssertEqual(stale, "Cosmic Dawn: The Untold Story of the James Webb Space Telescope")
    }

    func testPlaylistFailureReturnsNilWithoutInventingATitle() async {
        let http = StubHTTP()
        http.failAll()
        let client = NASAPlusNowPlayingClient(
            http: http,
            cache: MemoryResponseCache(),
            now: { Fixture.date("2026-12-31T18:00:00Z") }
        )
        let title = await client.nowPlayingTitle(masterPlaylistURL: masterURL)
        XCTAssertNil(title)
    }

    private var masterPlaylist: String {
        """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=273000,RESOLUTION=416x234
        NASAPlus/1.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=74000
        NASAPlus/9.m3u8
        """
    }

    private func mediaPlaylist(videoID: String, newestCount: Int) -> String {
        var lines = ["#EXTM3U"]
        for index in 1...newestCount {
            lines.append("#EXTINF:9.0,")
            lines.append("https://nasaplus.akamaized.net/output/\(videoID)-0_\(String(format: "%05d", index)).ts")
        }
        return lines.joined(separator: "\n")
    }

    private var catalogJSON: String {
        """
        [
          {
            "id": 1,
            "title": {"rendered": "Cosmic Dawn: The Untold Story of the James Webb Space Telescope"},
            "meta": {"video-url": "https://nasaplus.akamaized.net/output/16927.m3u8"}
          },
          {
            "id": 2,
            "title": {"rendered": "NASA&#8217;s Curious Universe &#038; Friends"},
            "meta": {"video-url": "https://nasaplus.akamaized.net/output/18001.m3u8"}
          },
          {
            "id": 3,
            "title": {"rendered": "Far Out: &#8220;Sailing On Sunlight&#8221;"},
            "meta": {"video-url": "https://nasaplus.akamaized.net/output/18002.m3u8"}
          }
        ]
        """
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ current: Date) {
        self.current = current
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(_ interval: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(interval)
        lock.unlock()
    }
}
