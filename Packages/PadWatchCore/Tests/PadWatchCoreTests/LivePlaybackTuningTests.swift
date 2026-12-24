import XCTest
@testable import PadWatchCore

final class LivePlaybackTuningTests: XCTestCase {
    func testDefaultValuesMatchTheLiveHLSCushion() {
        let tuning = LivePlaybackTuning.default
        XCTAssertEqual(tuning.preferredForwardBufferDuration, 6.0)
        XCTAssertTrue(tuning.automaticallyWaitsToMinimizeStalling)
        XCTAssertFalse(tuning.canUseNetworkResourcesForLiveStreamingWhilePaused)
    }

    func testDefaultSafetyInvariants() {
        let tuning = LivePlaybackTuning.default
        XCTAssertGreaterThan(tuning.preferredForwardBufferDuration, 0)
        XCTAssertGreaterThanOrEqual(
            tuning.preferredForwardBufferDuration,
            LivePlaybackTuning.minimumSafeForwardBufferDuration
        )
        XCTAssertLessThanOrEqual(
            tuning.preferredForwardBufferDuration,
            LivePlaybackTuning.maximumSafeForwardBufferDuration
        )
        XCTAssertGreaterThanOrEqual(tuning.preferredForwardBufferDuration, 4.0)
        XCTAssertLessThanOrEqual(tuning.preferredForwardBufferDuration, 10.0)
        XCTAssertTrue(tuning.hasSafeForwardBuffer)
        XCTAssertTrue(tuning.automaticallyWaitsToMinimizeStalling)
        XCTAssertFalse(tuning.canUseNetworkResourcesForLiveStreamingWhilePaused)
    }

    func testSafetyWindowRejectsAggressiveAndOversizedBuffers() {
        XCTAssertEqual(LivePlaybackTuning.minimumSafeForwardBufferDuration, 4.0)
        XCTAssertEqual(LivePlaybackTuning.maximumSafeForwardBufferDuration, 10.0)

        let tooShort = LivePlaybackTuning(preferredForwardBufferDuration: 2.0)
        XCTAssertFalse(tooShort.hasSafeForwardBuffer)

        let tooLong = LivePlaybackTuning(preferredForwardBufferDuration: 15.0)
        XCTAssertFalse(tooLong.hasSafeForwardBuffer)

        let zero = LivePlaybackTuning(preferredForwardBufferDuration: 0)
        XCTAssertFalse(zero.hasSafeForwardBuffer)
    }
}
