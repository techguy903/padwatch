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
                    return "Standing by: \(standbyStreamTitle(name))"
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

    /// Standby slate stream name. Appends `Stream` when the catalog title does not already include it.
    public static func standbyStreamTitle(_ title: String) -> String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.range(of: "stream", options: .caseInsensitive) != nil {
            return name
        }
        return "\(name) Stream"
    }

    /// Primary standby-slate action. Names a live fallback when one exists.
    public static func backupButtonTitle(liveFallbackTitle: String?) -> String {
        if let name = sanitizedTitle(liveFallbackTitle) {
            return "Switch to \(name)"
        }
        return "Switch Stream"
    }

    private static func sanitizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
