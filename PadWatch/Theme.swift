import PadWatchCore
import SwiftUI

enum TVOverscan {
    /// tvOS overscan safe area used by Settings and the player chrome.
    /// Home reads live safe-area insets and `HomeLayoutMetrics` instead.
    static let horizontal: CGFloat = 90
    static let vertical: CGFloat = 60
}

enum Theme {
    /// Pure OLED black canvas for the 10-foot Home layout.
    static let background = Color(hex: 0x000000)
    /// Resting pill / utility fill.
    static let restFill = Color(hex: 0x141518)
    /// Resting card fill.
    static let card = Color(hex: 0x16181C)
    static let stroke = Color(hex: 0x2F3336)
    static let cardHairline = Color.white.opacity(0.18)
    static let restBorder = Color.white.opacity(0.16)
    static let focusBorder = Color.white.opacity(0.68)
    static let hairline = Color.white.opacity(0.18)
    static let primaryText = Color(hex: 0xF0F0FA)
    static let muted = Color(hex: 0xA1A1AA)
    static let secondaryText = muted
    static let quiet = Color(hex: 0x71767B)
    /// Kept for player chrome that still reads `Theme.accent`. Home uses monochrome glass.
    static let accent = Color(hex: 0x1D9BF0)
    static let amber = accent
    static let horizon = Color(hex: 0x005288)
    static let go = Color(red: 0.36, green: 0.86, blue: 0.58)
    static let hold = Color(red: 0.96, green: 0.74, blue: 0.32)
    static let scrubbed = Color(red: 0.94, green: 0.38, blue: 0.34)
    static let liveGreen = Color(hex: 0x22C55E)
    static let standbyRed = Color(hex: 0xEF4444)
    static let liveDot = standbyRed
    static let focusGlass = Color(red: 22 / 255, green: 24 / 255, blue: 28 / 255, opacity: 0.42)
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
                .init(color: Theme.horizon.opacity(0.10), location: 0),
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

// MARK: - Focused Liquid Glass tokens

enum FocusedLiquidGlass {
    static let specular = LinearGradient(
        colors: [Color.white.opacity(0.30), Color.clear],
        startPoint: UnitPoint(x: 0.08, y: 0.0),
        endPoint: UnitPoint(x: 0.92, y: 1.0)
    )
}

struct FocusedLiquidGlassFill<S: InsettableShape>: View {
    var shape: S
    var focused: Bool
    var restFill: Color

    var body: some View {
        shape
            .fill(focused ? Theme.focusGlass : restFill)
            .overlay {
                if focused {
                    shape.fill(FocusedLiquidGlass.specular)
                }
            }
            .overlay {
                shape.strokeBorder(
                    focused ? Theme.focusBorder : Theme.restBorder,
                    lineWidth: 1
                )
            }
            .overlay(alignment: .top) {
                if focused {
                    shape
                        .strokeBorder(Color.white.opacity(0.34), lineWidth: 1)
                        .mask(
                            LinearGradient(
                                colors: [Color.white, Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                        .padding(1)
                }
            }
    }
}

struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color = Theme.card.opacity(0.35)
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                FocusedLiquidGlassFill(shape: shape, focused: isFocused, restFill: Theme.card)
            }
            .clipShape(shape)
    }
}

struct SolidHomeCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    @Environment(\.isFocused) private var isFocused

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background {
                FocusedLiquidGlassFill(shape: shape, focused: isFocused, restFill: Theme.card)
            }
            .clipShape(shape)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var tint: Color
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content
            .background {
                FocusedLiquidGlassFill(shape: Capsule(), focused: isFocused, restFill: Theme.restFill)
            }
    }
}

/// Custom tvOS button chrome. Resting controls stay matte; focus takes the
/// translucent Liquid Glass sheen, bright hairline, and inset top rim.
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

    private var scale: CGFloat {
        if configuration.isPressed { return 0.97 }
        return isFocused ? 1.03 : 1.0
    }

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.white : (variant == .prominent ? Theme.primaryText : Theme.muted))
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background {
                FocusedLiquidGlassFill(
                    shape: shape,
                    focused: isFocused,
                    restFill: variant == .prominent ? Theme.card : Theme.restFill
                )
            }
            .contentShape(shape)
            .scaleEffect(scale)
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PadWatchCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PadWatchCapsuleButtonChrome(configuration: configuration)
    }
}

private struct PadWatchCapsuleButtonChrome: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.white : Theme.muted)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background {
                FocusedLiquidGlassFill(shape: Capsule(), focused: isFocused, restFill: Theme.restFill)
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.03 : 1.0))
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PadWatchUtilityButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PadWatchUtilityButtonChrome(configuration: configuration)
    }
}

private struct PadWatchUtilityButtonChrome: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.white : Theme.muted)
            .background {
                FocusedLiquidGlassFill(shape: Circle(), focused: isFocused, restFill: Theme.restFill)
            }
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.04 : 1.0))
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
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

    func liquidGlassCapsuleButton() -> some View {
        buttonStyle(PadWatchCapsuleButtonStyle())
    }

    func liquidGlassUtilityButton() -> some View {
        buttonStyle(PadWatchUtilityButtonStyle())
    }

    func liquidGlassCardButton(cornerRadius: CGFloat = 22) -> some View {
        buttonStyle(PadWatchCardButtonStyle(cornerRadius: cornerRadius))
    }
}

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

    var body: some View {
        configuration.label
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.98 : (isFocused ? 1.02 : 1.0))
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
