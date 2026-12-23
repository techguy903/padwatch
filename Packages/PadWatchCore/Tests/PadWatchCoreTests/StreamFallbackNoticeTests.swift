import XCTest
@testable import PadWatchCore

final class StreamFallbackNoticeTests: XCTestCase {
    private func source(
        id: String,
        title: String,
        badge: StreamBadge = .live,
        hls: String? = "https://media.example.com/live.m3u8",
        standby: String? = nil
    ) -> StreamSource {
        StreamSource(
            id: id,
            title: title,
            provider: id == "nasa-plus" ? .nasaPlus : .xBroadcast,
            hlsURL: hls.flatMap(URL.init(string:)),
            standbyURL: standby.flatMap(URL.init(string:)),
            badge: badge
        )
    }

    func testPlaybackEndedAutomaticHandoffFormatsWebcastEndedCopy() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX"),
            source(id: "nasa-plus", title: "NASA+")
        ])
        let notice = machine.playbackEnded()
        XCTAssertEqual(notice?.message, "SpaceX webcast ended · Switched to NASA+")
        XCTAssertEqual(notice?.reason, .playbackEnded)
        XCTAssertEqual(machine.current?.id, "nasa-plus")
        guard case .liveHLS(let live) = machine.phase else {
            return XCTFail("Expected NASA+ live HLS, got \(machine.phase)")
        }
        XCTAssertEqual(live.id, "nasa-plus")
    }

    func testPlaybackFailedAutomaticHandoffFormatsUnavailableCopy() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX"),
            source(id: "nasa-plus", title: "NASA+")
        ])
        let notice = machine.playbackFailed()
        XCTAssertEqual(notice?.message, "SpaceX unavailable · Switched to NASA+")
        XCTAssertEqual(notice?.reason, .playbackFailed)
        XCTAssertEqual(machine.current?.title, "NASA+")
    }

    func testRebufferTimeoutUsesUnavailableCopy() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX"),
            source(id: "nasa-plus", title: "NASA+")
        ])
        let notice = machine.stallTimedOut()
        XCTAssertEqual(notice?.message, "SpaceX unavailable · Switched to NASA+")
        XCTAssertEqual(notice?.reason, .playbackFailed)
        XCTAssertEqual(machine.current?.id, "nasa-plus")
    }

    func testNoToastWhenNoFallbackStreamIsAvailable() {
        var solo = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX")
        ])
        XCTAssertNil(solo.playbackEnded())
        XCTAssertEqual(solo.phase, .countdownSlate(.playbackEnded))

        var unplayableBackup = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX"),
            source(id: "nasa-plus", title: "NASA+", badge: .standby, hls: nil, standby: nil)
        ])
        XCTAssertNil(unplayableBackup.playbackFailed())
        XCTAssertEqual(unplayableBackup.phase, .countdownSlate(.playbackFailed))
        XCTAssertEqual(unplayableBackup.current?.id, "launch-broadcast")
    }

    func testManualStreamSelectionProducesNoToast() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(id: "launch-broadcast", title: "SpaceX"),
            source(id: "nasa-plus", title: "NASA+")
        ])
        machine.activate(source(id: "nasa-plus", title: "NASA+"))
        XCTAssertEqual(machine.current?.id, "nasa-plus")

        machine.switchToBackup()
        XCTAssertEqual(machine.current?.id, "launch-broadcast")
        XCTAssertNil(
            StreamFallbackNotice.make(
                from: source(id: "launch-broadcast", title: "SpaceX"),
                to: source(id: "nasa-plus", title: "NASA+"),
                reason: .noLiveStream
            )
        )
    }

    func testStandbyDemoteDoesNotToastUntilTheSourceIsExhausted() {
        var machine = StreamFallbackStateMachine(catalog: [
            source(
                id: "launch-broadcast",
                title: "SpaceX",
                standby: "https://media.example.com/standby.m3u8"
            ),
            source(id: "nasa-plus", title: "NASA+")
        ])
        XCTAssertNil(machine.playbackFailed())
        guard case .replayOrStandby = machine.phase else {
            return XCTFail("Expected standby, got \(machine.phase)")
        }
        let notice = machine.playbackEnded()
        XCTAssertEqual(notice?.message, "SpaceX webcast ended · Switched to NASA+")
        XCTAssertEqual(machine.current?.id, "nasa-plus")
    }
}
