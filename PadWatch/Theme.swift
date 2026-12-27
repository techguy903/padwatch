import PadWatchCore
import SwiftUI

enum TVOverscan {
    /// tvOS overscan safe area used by Settings and the player chrome.
    /// Home reads live safe-area insets and `HomeLayoutMetrics` instead.
    static let horizontal: CGFloat = 90
    static let vertical: CGFloat = 60
}

enum Theme {
    /// Pure OLED black. Liquid Glass needs a true black field so the horizon glow
    /// can read as depth without lifting the rest of the screen.
    static let background = Color(hex: 0x000000)
    static let card = Color(hex: 0x16181C)
    static let stroke = Color(hex: 0x2F3336)
    /// Resting hairline on solid Home cards. Reads as a crisp edge over `#16181C` and `#000000`.
    static let cardHairline = Color(white: 0.6, opacity: 0.25)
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
    Unofficial. Liftoff TV is not affiliated with, endorsed by, or sponsored by SpaceX or NASA.
    """

    static let aboutSummary = """
    Liftoff TV is built for the big screen. Live launch streams, real-time T-minus \
    countdowns in your local time zone, and live Starbase pad and weather conditions \
    come together in one clean Apple TV experience.
    """

    static let aboutHighlights = [
        "Watch live launch coverage from the couch, with a picture that stays on the TV.",
        "Follow the countdown and NET time in the time zone set on this Apple TV.",
        "See Starbase pad, weather, beach, and visibility conditions at a glance."
    ]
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

/// Opaque Home card chrome for the Countdown Hero, Starbase Conditions, and Upcoming cards.
/// Flat `Theme.card` (`#16181C`) fill and a 1pt `Theme.cardHairline` border.
struct SolidHomeCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: shape)
            .overlay {
                shape.strokeBorder(Theme.cardHairline, lineWidth: 1)
            }
            .clipShape(shape)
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

/// Custom tvOS button chrome. System `.glassProminent`, `.borderedProminent`,
/// `.glass`, and `.card` styles paint a bright white focus fill that washes out
/// white labels and the X Blue surface. This style keeps the fill and draws a
/// border, glow, and slight scale when the control is focused.
struct PadWatchButtonStyle: ButtonStyle {
    enum Variant {
        case prominent
        case secondary
    }

    var variant: Variant
    var cornerRadius: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        PadWatchButtonChrome(
            configuration: configuration,
            variant: variant,
            cornerRadius: cornerRadius
        )
    }
}

private struct PadWatchButtonChrome: View {
    let configuration: ButtonStyle.Configuration
    let variant: PadWatchButtonStyle.Variant
    var cornerRadius: CGFloat
    @Environment(\.isFocused) private var isFocused

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var labelColor: Color {
        variant == .prominent ? Color.white : Theme.primaryText
    }

    private var unfocusedBorder: Color {
        variant == .prominent ? Color.white.opacity(0.18) : Theme.stroke
    }

    private var scale: CGFloat {
        if configuration.isPressed { return 0.97 }
        return isFocused ? 1.04 : 1.0
    }

    var body: some View {
        configuration.label
            .foregroundStyle(labelColor)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .modifier(PadWatchButtonSurface(variant: variant, shape: shape))
            .overlay {
                shape.strokeBorder(
                    isFocused ? Theme.primaryText : unfocusedBorder,
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .contentShape(shape)
            .shadow(
                color: isFocused ? Theme.accent.opacity(0.65) : .clear,
                radius: isFocused ? 16 : 0,
                y: isFocused ? 4 : 0
            )
            .scaleEffect(scale)
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

private struct PadWatchButtonSurface: ViewModifier {
    var variant: PadWatchButtonStyle.Variant
    var shape: RoundedRectangle

    func body(content: Content) -> some View {
        switch variant {
        case .prominent:
            prominent(content)
        case .secondary:
            secondary(content)
        }
    }

    @ViewBuilder
    private func prominent(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .background(Theme.accent.opacity(0.85), in: shape)
                .glassEffect(.regular.tint(Theme.accent.opacity(0.85)), in: shape)
        } else {
            content
                .background(Theme.accent, in: shape)
        }
        #else
        content
            .background(Theme.accent, in: shape)
        #endif
    }

    @ViewBuilder
    private func secondary(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(tvOS 26.0, *) {
            content
                .background(Theme.card, in: shape)
                .glassEffect(.regular.tint(Theme.card.opacity(0.5)), in: shape)
        } else {
            content
                .background(Theme.card, in: shape)
        }
        #else
        content
            .background(Theme.card, in: shape)
        #endif
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 22, tint: Color = Theme.card.opacity(0.35)) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func solidHomeCard(cornerRadius: CGFloat = 22) -> some View {
        modifier(SolidHomeCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassCapsule(tint: Color) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint))
    }

    func liquidGlassProminentButton() -> some View {
        buttonStyle(PadWatchButtonStyle(variant: .prominent))
    }

    func liquidGlassSecondaryButton() -> some View {
        buttonStyle(PadWatchButtonStyle(variant: .secondary))
    }

    func liquidGlassCardButton(cornerRadius: CGFloat = 22) -> some View {
        buttonStyle(PadWatchCardButtonStyle(cornerRadius: cornerRadius))
    }
}

/// Focus chrome for large Home cards. Keeps the `#16181C` fill and `#F0F0FA` type
/// intact, then draws a 2pt `#1D9BF0` accent border and X Blue glow.
struct PadWatchCardButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        PadWatchCardButtonChrome(configuration: configuration, cornerRadius: cornerRadius)
    }
}

private struct PadWatchCardButtonChrome: View {
    let configuration: ButtonStyle.Configuration
    var cornerRadius: CGFloat
    @Environment(\.isFocused) private var isFocused

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    private var scale: CGFloat {
        if configuration.isPressed { return 0.97 }
        return isFocused ? 1.04 : 1.0
    }

    var body: some View {
        configuration.label
            .overlay {
                shape.strokeBorder(
                    isFocused ? Theme.accent : Color.clear,
                    lineWidth: isFocused ? 2 : 0
                )
            }
            .contentShape(shape)
            .shadow(
                color: isFocused ? Theme.accent.opacity(0.65) : .clear,
                radius: isFocused ? 16 : 0,
                y: isFocused ? 4 : 0
            )
            .scaleEffect(scale)
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
