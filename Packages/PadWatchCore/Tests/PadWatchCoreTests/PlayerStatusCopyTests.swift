import XCTest
@testable import PadWatchCore

final class PlayerStatusCopyTests: XCTestCase {
    private func source(title: String = "SpaceX") -> StreamSource {
        StreamSource(
            id: "launch-broadcast",
            title: title,
            provider: .xBroadcast,
            hlsURL: URL(string: "https://media.example.com/live.m3u8"),
            standbyURL: URL(string: "https://media.example.com/standby.m3u8"),
            badge: .live
        )
    }

    func testCountdownSlateNoLiveStreamUsesStandingBy() {
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.noLiveStream), title: "SpaceX"),
            "Standing by: SpaceX Stream"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.noLiveStream), title: "NASA+"),
            "Standing by: NASA+ Stream"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.noLiveStream), title: "NASA+ Stream"),
            "Standing by: NASA+ Stream"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.noLiveStream), title: nil),
            "Standing by"
        )
    }

    func testStandbyStreamTitleAppendsStreamWhenMissing() {
        XCTAssertEqual(PlayerStatusCopy.standbyStreamTitle("SpaceX"), "SpaceX Stream")
        XCTAssertEqual(PlayerStatusCopy.standbyStreamTitle("NASA+"), "NASA+ Stream")
        XCTAssertEqual(PlayerStatusCopy.standbyStreamTitle("SpaceX Stream"), "SpaceX Stream")
    }

    func testBackupButtonTitleNamesLiveFallback() {
        XCTAssertEqual(
            PlayerStatusCopy.backupButtonTitle(liveFallbackTitle: "NASA+"),
            "Switch to NASA+"
        )
        XCTAssertEqual(
            PlayerStatusCopy.backupButtonTitle(liveFallbackTitle: nil),
            "Switch Stream"
        )
        XCTAssertEqual(
            PlayerStatusCopy.backupButtonTitle(liveFallbackTitle: "  "),
            "Switch Stream"
        )
    }

    func testCountdownSlatePlaybackFailedUsesUnavailable() {
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackFailed), title: "SpaceX"),
            "Unavailable: SpaceX"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackFailed), title: nil),
            "Stream unavailable"
        )
    }

    func testCountdownSlatePlaybackEndedUsesEnded() {
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackEnded), title: "NASA+"),
            "Ended: NASA+"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackEnded), title: nil),
            "Broadcast ended"
        )
    }

    func testLiveAndStandbyPlaybackUseNowPlaying() {
        let live = source()
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .liveHLS(live), title: live.title),
            "Now playing: SpaceX"
        )

        let standby = source(title: "NASA+")
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .replayOrStandby(standby), title: standby.title),
            "Now playing: NASA+"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .liveHLS(live), title: nil),
            "Now playing"
        )
    }

    func testBlankTitleFallsBackToUntitledCopy() {
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.noLiveStream), title: "  "),
            "Standing by"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackFailed), title: ""),
            "Stream unavailable"
        )
        XCTAssertEqual(
            PlayerStatusCopy.label(phase: .countdownSlate(.playbackEnded), title: "\n"),
            "Broadcast ended"
        )
    }
}
