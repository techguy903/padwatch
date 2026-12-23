import XCTest
@testable import PadWatchCore

final class NASAPlusScheduleTests: XCTestCase {
    func testNativeNASAPlusEventsPassFilterAndNormalize() throws {
        let data = try Data(contentsOf: fixture("nasa-plus-scheduled-video.json"))
        let now = Fixture.date("2026-12-23T16:00:00Z")
        let entries = try NASAPlusScheduleCatalog.normalizedEntries(
            fromScheduledVideo: data,
            now: now,
            upcomingOnly: true
        )

        XCTAssertEqual(entries.map(\.id), [
            "nasa-plus-u-s-spacewalk-102",
            "nasa-plus-u-s-spacewalk-103"
        ])
        XCTAssertEqual(entries.map(\.provider), [.nasaPlus, .nasaPlus])

        let spacewalk102 = try XCTUnwrap(entries.first)
        XCTAssertEqual(spacewalk102.title, "U.S. Spacewalk 102")
        XCTAssertEqual(
            spacewalk102.hlsURL?.absoluteString,
            "https://ntv1.akamaized.net/hls/live/2004905/spwalk122426/master.m3u8"
        )
        XCTAssertEqual(spacewalk102.scheduledStartISO8601, "2026-12-24T11:00:00Z")
        XCTAssertEqual(spacewalk102.sourceURL?.host, "plus.nasa.gov")
        XCTAssertFalse(spacewalk102.initiallyLive)
        XCTAssertEqual(StreamURLPolicy.discoveredHLS(spacewalk102.hlsURL), spacewalk102.hlsURL)
        XCTAssertFalse(StreamURLPolicy.isYouTube(spacewalk102.hlsURL))

        let spacewalk103 = entries[1]
        XCTAssertEqual(spacewalk103.title, "U.S. Spacewalk 103")
        XCTAssertNil(spacewalk103.hlsURL)
        XCTAssertEqual(spacewalk103.scheduledStartISO8601, "2026-12-26T10:30:00Z")
        XCTAssertFalse(spacewalk103.initiallyLive)
    }

    func testYouTubeOnlyEventsAreExcluded() throws {
        let data = try Data(contentsOf: fixture("nasa-plus-scheduled-video.json"))
        let now = Fixture.date("2026-12-23T16:00:00Z")
        let upcoming = try NASAPlusScheduleCatalog.normalizedEntries(
            fromScheduledVideo: data,
            now: now,
            upcomingOnly: true
        )
        XCTAssertFalse(upcoming.contains(where: { $0.id.contains("youtube") }))
        XCTAssertFalse(upcoming.contains(where: { $0.title.contains("Artemis III") }))
        XCTAssertFalse(upcoming.contains(where: { StreamURLPolicy.isYouTube($0.hlsURL) }))
        XCTAssertFalse(upcoming.contains(where: { StreamURLPolicy.isYouTube($0.sourceURL) }))

        let includingPast = try NASAPlusScheduleCatalog.normalizedEntries(
            fromScheduledVideo: data,
            now: now,
            upcomingOnly: false
        )
        let simulcast = try XCTUnwrap(includingPast.first(where: {
            $0.id == "nasa-plus-nasas-spacex-crew-13-dragon-spacecraft-port-relocation"
        }))
        XCTAssertEqual(
            simulcast.hlsURL?.absoluteString,
            "https://ntv1.akamaized.net/hls/live/2004905/spacex122126/master.m3u8"
        )
        XCTAssertFalse(StreamURLPolicy.isYouTube(simulcast.hlsURL))
        XCTAssertNil(includingPast.first(where: { $0.id == "nasa-plus-artemis-iii-youtube-only" }))
        XCTAssertNil(includingPast.first(where: { $0.id == "nasa-plus-youtube-watch-page" }))
    }

    func testHostedNASAPlusCatalogParsesCleanly() throws {
        let data = try Data(contentsOf: hostedNASAPlusCatalogFile())
        let entries = try NASAPlusScheduleCatalog.entries(from: data)
        XCTAssertFalse(entries.isEmpty, "Expected the generated catalog to contain native NASA+ events")
        for entry in entries {
            XCTAssertEqual(entry.provider, .nasaPlus)
            XCTAssertTrue(entry.id.hasPrefix("nasa-plus-"))
            if let hls = entry.hlsURL {
                XCTAssertEqual(StreamURLPolicy.discoveredHLS(hls), hls)
                XCTAssertFalse(StreamURLPolicy.isYouTube(hls))
            }
            XCTAssertFalse(StreamURLPolicy.isYouTube(entry.replayOrStandbyURL))
            XCTAssertFalse(StreamURLPolicy.isYouTube(entry.sourceURL))
        }
        XCTAssertEqual(
            NASAPlusScheduleCatalog.defaultRemoteCatalogURLString,
            "https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json"
        )

        let asStreamCatalog = try StreamCatalog.entries(from: data)
        XCTAssertEqual(asStreamCatalog.map(\.id), entries.map(\.id))
    }

    func testStreamCatalogStillDecodesLegacyEntriesWithoutScheduleMetadata() throws {
        let document = """
        {"entries":[{"id":"nasa-plus","title":"NASA+","provider":"nasaPlus","hlsURL":"https://media.example.com/nasa.m3u8","initiallyLive":true}]}
        """
        let entries = try StreamCatalog.entries(from: Fixture.data(document))
        XCTAssertEqual(entries.count, 1)
        XCTAssertNil(entries[0].scheduledStartISO8601)
        XCTAssertNil(entries[0].description)
        XCTAssertNil(entries[0].sourceURL)
        XCTAssertTrue(entries[0].initiallyLive)
    }

    private func fixture(_ name: String) -> URL {
        Bundle.module.url(forResource: name.replacingOccurrences(of: ".json", with: ""), withExtension: "json", subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Fixtures")
                .appendingPathComponent(name)
    }

    private func hostedNASAPlusCatalogFile() -> URL {
        var directory = URL(fileURLWithPath: #filePath)
        while directory.path != "/" {
            let candidate = directory.appendingPathComponent("catalog/nasa-plus.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            directory.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: "/catalog/nasa-plus.json")
    }
}
