import PadWatchCore
import SwiftUI

enum TVOverscan {
    /// tvOS overscan safe area. Home content is inset by these values explicitly
    /// so the 10-foot layout does not depend on a simulator reporting smaller insets.
    static let horizontal: CGFloat = 90
    static let vertical: CGFloat = 60
}

enum Theme {
    static let background = Color(red: 0.027, green: 0.035, blue: 0.059)
    static let card = Color.white.opacity(0.08)
    static let stroke = Color.white.opacity(0.14)
    static let amber = Color(red: 0.96, green: 0.64, blue: 0.27)
    static let go = Color(red: 0.36, green: 0.86, blue: 0.58)
    static let hold = Color(red: 0.96, green: 0.74, blue: 0.32)
    static let scrubbed = Color(red: 0.94, green: 0.38, blue: 0.34)
    static let muted = Color.white.opacity(0.68)
}

enum LegalCopy {
    static let unofficialDisclaimer = """
    Unofficial. PadWatch is not affiliated with, endorsed by, or sponsored by SpaceX. \
    Launch names arrive from a public schedule feed. Playback is limited to direct HLS \
    URLs you configure, plus an optional official broadcast lookup that uses a bearer \
    token stored in this Apple TV's Keychain. PadWatch does not embed web pages, open \
    YouTube, or call a paid data API.
    """
}

enum StatusStyle {
    static func color(for status: LaunchStatus) -> Color {
        switch status {
        case .go, .success, .inFlight: return Theme.go
        case .hold, .tbd: return Theme.hold
        case .scrubbed, .failure: return Theme.scrubbed
        case .unknown: return Theme.muted
        }
    }
}
