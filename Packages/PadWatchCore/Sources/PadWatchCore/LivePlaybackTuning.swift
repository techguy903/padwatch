import Foundation

/// Balanced AVFoundation buffering for PadWatch live HLS on Apple TV.
///
/// AVPlayer's adaptive default forward buffer is often about 15–30 seconds,
/// which adds living-room latency on a launch broadcast. Six seconds is a
/// shorter cushion that still rides out typical Apple TV Wi-Fi jitter.
///
/// Stall protection stays enabled so a trimmed buffer does not start a
/// rebuffer loop. Paused live items do not keep downloading, which avoids
/// stacking stale segments while the Siri Remote is paused.
///
/// PadWatch does not seek to the live edge on ready-to-play or unpause.
/// AVPlayer already joins a live HLS playlist near the live edge, and a
/// forced seek can empty the forward buffer, stall startup, and trip the
/// 15-second rebuffer fallback.
public struct LivePlaybackTuning: Equatable, Sendable {
    /// Seconds of media `AVPlayerItem` should try to keep ahead of the playhead.
    /// A value of `0` restores AVPlayer's adaptive default.
    public var preferredForwardBufferDuration: TimeInterval

    /// When `true`, `AVPlayer` delays start or resume until a stall is unlikely.
    public var automaticallyWaitsToMinimizeStalling: Bool

    /// When `false`, a paused live item stops fetching new segments.
    /// This property is applied on `AVPlayerItem`.
    public var canUseNetworkResourcesForLiveStreamingWhilePaused: Bool

    /// Lower bound of the safe live cushion. Below this, Wi-Fi jitter stalls more easily.
    public static let minimumSafeForwardBufferDuration: TimeInterval = 4.0

    /// Upper bound of the safe live cushion. Above this, live latency grows without
    /// buying much stall protection on a typical HLS live window.
    public static let maximumSafeForwardBufferDuration: TimeInterval = 10.0

    public init(
        preferredForwardBufferDuration: TimeInterval = 6.0,
        automaticallyWaitsToMinimizeStalling: Bool = true,
        canUseNetworkResourcesForLiveStreamingWhilePaused: Bool = false
    ) {
        self.preferredForwardBufferDuration = preferredForwardBufferDuration
        self.automaticallyWaitsToMinimizeStalling = automaticallyWaitsToMinimizeStalling
        self.canUseNetworkResourcesForLiveStreamingWhilePaused = canUseNetworkResourcesForLiveStreamingWhilePaused
    }

    /// Safe defaults for Apple TV live HLS: ~6s cushion, stall waits on, no paused live fetch.
    public static let `default` = LivePlaybackTuning()

    /// `true` when the forward buffer is positive and inside the 4–10 second safety window.
    public var hasSafeForwardBuffer: Bool {
        preferredForwardBufferDuration > 0
            && preferredForwardBufferDuration >= Self.minimumSafeForwardBufferDuration
            && preferredForwardBufferDuration <= Self.maximumSafeForwardBufferDuration
    }
}
