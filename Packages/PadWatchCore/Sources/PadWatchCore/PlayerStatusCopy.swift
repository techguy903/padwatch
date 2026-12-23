import Foundation

/// Player chrome status line. Fallback slates must describe standby, failure, or
/// end of playback instead of claiming a stream is currently playing.
public enum PlayerStatusCopy {
    public static func label(phase: StreamPhase, title: String?) -> String {
        let name = sanitizedTitle(title)
        switch phase {
        case .liveHLS, .replayOrStandby:
            if let name {
                return "Now playing: \(name)"
            }
            return "Now playing"
        case .countdownSlate(let reason):
            switch reason {
            case .noLiveStream:
                if let name {
                    return "Standing by: \(name)"
                }
                return "Standing by"
            case .playbackFailed:
                if let name {
                    return "Unavailable: \(name)"
                }
                return "Stream unavailable"
            case .playbackEnded:
                if let name {
                    return "Ended: \(name)"
                }
                return "Broadcast ended"
            }
        }
    }

    private static func sanitizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
