import PadWatchCore
import SwiftUI

enum TVOverscan {
    /// tvOS overscan safe area. Home content is inset by these values explicitly
    /// so the 10-foot layout does not depend on a simulator reporting smaller insets.
    static let horizontal: CGFloat = 90
    static let vertical: CGFloat = 60
}

enum Theme {
    /// Pure OLED black. Liquid Glass needs a true black field so the horizon glow
    /// can read as depth without lifting the rest of the screen.
    static let background = Color(hex: 0x000000)
    static let card = Color(hex: 0x16181C)
    static let stroke = Color(hex: 0x2F3336)
    static let primaryText = Color(hex: 0xF0F0FA)
    static let muted = Color(hex: 0xA7A9AC)
    /// Quiet freshness timestamps, readable at 10 feet without competing with tile values.
    static let quiet = Color(hex: 0x71767B)
    /// X Blue. Primary accent for Watch Live, stream buttons, the `T-` sign, and tile headers.
    static let accent = Color(hex: 0x1D9BF0)
    /// Kept so existing call sites can move to `Theme.accent` without a flag day.
    static let amber = accent
    static let horizon = Color(hex: 0x005288)
    static let go = Color(red: 0.36, green: 0.86, blue: 0.58)
    static let hold = Color(red: 0.96, green: 0.74, blue: 0.32)
    static let scrubbed = Color(red: 0.94, green: 0.38, blue: 0.34)
    static let liveDot = Color(hex: 0xEF4444)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Soft top-leading deep-space horizon so Liquid Glass can refract real depth
/// while the rest of the screen stays unmistakably pure black.
struct HorizonGlow: View {
    var body: some View {
        RadialGradient(
            stops: [
                .init(color: Theme.horizon.opacity(0.18), location: 0),
                .init(color: Theme.accent.opacity(0.06), location: 0.42),
                .init(color: Theme.background, location: 1)
            ],
            center: UnitPoint(x: 0.26, y: 0.0),
            startRadius: 8,
            endRadius: 980
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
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

// MARK: - Liquid Glass modifiers
//
// tvOS 26 APIs are compiled only when the SDK ships them (`compiler(>=6.2)`,
// Xcode 26 / Swift 6.2). Runtime availability still gates tvOS 17–25, which
// keep a charcoal + ultra-thin material fallback.

struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color = Theme.card.opacity(0.35)

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .glassEffect(
                    .regular.tint(tint),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.card)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Theme.stroke],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            }
            .clipped()
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var tint: Color

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .glassEffect(.regular.tint(tint.opacity(0.25)), in: Capsule())
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background(tint.opacity(0.18), in: Capsule())
            .overlay(Capsule().stroke(tint, lineWidth: 2))
    }
}

struct LiquidGlassProminentButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
    }
}

struct LiquidGlassSecondaryButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .buttonStyle(.glass)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .buttonStyle(.card)
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 22, tint: Color = Theme.card.opacity(0.35)) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func liquidGlassCapsule(tint: Color) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint))
    }

    func liquidGlassProminentButton() -> some View {
        modifier(LiquidGlassProminentButtonModifier())
    }

    func liquidGlassSecondaryButton() -> some View {
        modifier(LiquidGlassSecondaryButtonModifier())
    }
}
