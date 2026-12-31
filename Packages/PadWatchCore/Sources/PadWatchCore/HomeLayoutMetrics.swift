import Foundation

/// Pure Home-screen layout math. No SwiftUI types, so `swift test` can lock
/// spacing, column counts, and type scales across tvOS viewports.
///
/// Reference canvas is 1920×1080 points, the 10-foot polish pass from PRs #5–#8.
/// Apple TV often reports that same logical size on 4K panels; when a device
/// reports a larger point canvas (3840×2160), every metric scales with it.
public struct HomeLayoutMetrics: Equatable, Sendable {
    public static let referenceWidth = 1920.0
    public static let referenceHeight = 1080.0
    public static let referenceOverscanHorizontal = 90.0
    public static let referenceOverscanVertical = 60.0

    /// Full display bounds in points, before safe-area insets.
    public var screenWidth: Double
    public var screenHeight: Double
    public var safeAreaTop: Double
    public var safeAreaLeading: Double
    public var safeAreaBottom: Double
    public var safeAreaTrailing: Double

    /// Uniform scale versus the 1920×1080 reference, clamped so type stays readable.
    public var scale: Double
    /// Extra compression applied when the usable height is short.
    public var verticalCompression: Double

    public var horizontalMargin: Double
    public var verticalMargin: Double
    /// Padding to apply *inside* a safe-area-respecting GeometryReader.
    public var contentLeadingInset: Double
    public var contentTrailingInset: Double
    public var contentTopInset: Double
    public var contentBottomInset: Double

    public var contentWidth: Double
    public var contentHeight: Double

    public var sectionSpacing: Double
    /// Uniform 1080p gap between Watch Live → Upcoming and Upcoming → Conditions.
    public var homeBlockSpacing: Double
    /// Fixed gap from the top bar to the countdown hero.
    public var heroTopGap: Double
    public var brandMarkSize: Double
    public var conditionsReadoutFontSize: Double
    public var utilityCaptionFontSize: Double
    public var headerStackSpacing: Double
    public var heroStackSpacing: Double
    public var actionRowSpacing: Double
    public var streamRowSpacing: Double
    public var conditionGridSpacing: Double
    public var upcomingGridSpacing: Double

    public var brandFontSize: Double
    public var locationFontSize: Double
    public var countdownFontSize: Double
    public var launchNameFontSize: Double
    public var netFontSize: Double
    public var statusFontSize: Double
    public var watchLiveFontSize: Double
    public var aboutFontSize: Double
    public var sectionFontSize: Double
    public var streamTitleFontSize: Double
    public var streamBadgeFontSize: Double
    public var tileTitleFontSize: Double
    public var tileValueFontSize: Double
    public var tileLineFontSize: Double
    public var tileFreshnessFontSize: Double

    public var watchLiveMinWidth: Double
    public var watchLiveMinHeight: Double
    public var aboutMinWidth: Double
    public var aboutMinHeight: Double
    /// Wide enough for `Updated just now` so the Home action row does not jump.
    public var refreshMinWidth: Double
    public var streamMinWidth: Double
    public var streamMinHeight: Double
    public var streamFocusPadding: Double

    public var conditionColumnCount: Int
    public var conditionAdaptiveMinimum: Double
    public var conditionCardMinHeight: Double
    public var conditionCardPadding: Double
    public var conditionCardCornerRadius: Double

    /// Two-column Upcoming row that sits below Launch Weather Conditions.
    public var upcomingColumnCount: Int
    public var upcomingAdaptiveMinimum: Double
    public var upcomingCardMinHeight: Double
    public var upcomingSectionReservedHeight: Double
    public var upcomingLaunchCount: Int

    public var estimatedCurrentHomeHeight: Double
    public var fitsCurrentHomeWithoutScrolling: Bool
    public var prefersVerticalScrolling: Bool

    public static let reference1080p = make(
        screenWidth: referenceWidth,
        screenHeight: referenceHeight,
        safeAreaTop: referenceOverscanVertical,
        safeAreaLeading: referenceOverscanHorizontal,
        safeAreaBottom: referenceOverscanVertical,
        safeAreaTrailing: referenceOverscanHorizontal
    )

    public static func make(
        screenWidth: Double,
        screenHeight: Double,
        safeAreaTop: Double = 0,
        safeAreaLeading: Double = 0,
        safeAreaBottom: Double = 0,
        safeAreaTrailing: Double = 0,
        horizontalSizeClassIsCompact: Bool = false,
        verticalSizeClassIsCompact: Bool = false,
        upcomingLaunchCount: Int = 0
    ) -> HomeLayoutMetrics {
        let width = max(screenWidth, 1)
        let height = max(screenHeight, 1)
        let leadingSafe = max(safeAreaLeading, 0)
        let trailingSafe = max(safeAreaTrailing, 0)
        let topSafe = max(safeAreaTop, 0)
        let bottomSafe = max(safeAreaBottom, 0)

        let widthScale = width / referenceWidth
        let heightScale = height / referenceHeight
        var scale = min(widthScale, heightScale)
        if horizontalSizeClassIsCompact || verticalSizeClassIsCompact {
            scale *= 0.94
        }
        scale = min(max(scale, 0.62), 2.0)

        let overscanH = referenceOverscanHorizontal * (width / referenceWidth)
        let overscanV = referenceOverscanVertical * (height / referenceHeight)
        let horizontalMargin = max(max(leadingSafe, trailingSafe), overscanH)
        let verticalMargin = max(max(topSafe, bottomSafe), overscanV)

        let contentWidth = max(width - horizontalMargin - horizontalMargin, 1)
        let rawContentHeight = max(height - verticalMargin - verticalMargin, 1)

        let uncompressed = uncompressedEstimate(scale: scale)
        var verticalCompression = 1.0
        if uncompressed > rawContentHeight {
            verticalCompression = max(rawContentHeight / uncompressed, 0.72)
        }
        if verticalSizeClassIsCompact {
            verticalCompression = min(verticalCompression, 0.9)
        }

        let layoutScale = scale
        let spaceScale = scale * verticalCompression

        func space(_ value: Double) -> Double { round(value * spaceScale * 10) / 10 }
        func type(_ value: Double) -> Double { round(value * layoutScale * 10) / 10 }
        func size(_ value: Double) -> Double { round(value * layoutScale * 10) / 10 }

        let sectionSpacing = space(18)
        let conditionGridSpacing = space(18)
        let upcomingGridSpacing = space(28)
        // Keep a 10-foot readability floor so compact canvases drop columns
        // instead of squeezing four telemetry cards into unreadably narrow tiles.
        let conditionMinCardWidth = max(size(280), 200)
        let upcomingMinCardWidth = max(size(420), 300)

        let fourColumnWidth = (contentWidth - conditionGridSpacing * 3) / 4
        let conditionColumnCount: Int
        if horizontalSizeClassIsCompact || fourColumnWidth < conditionMinCardWidth {
            conditionColumnCount = contentWidth >= conditionMinCardWidth * 2 + conditionGridSpacing ? 2 : 1
        } else {
            conditionColumnCount = 4
        }

        let twoUpcomingWidth = (contentWidth - upcomingGridSpacing) / 2
        let upcomingColumnCount: Int
        if horizontalSizeClassIsCompact || twoUpcomingWidth < upcomingMinCardWidth {
            upcomingColumnCount = 1
        } else {
            upcomingColumnCount = 2
        }

        let homeBlockSpacing = space(36)
        let heroTopGap = space(152)
        let conditionCardMinHeight = size(150) * verticalCompression
        let upcomingCardMinHeight = size(168) * verticalCompression
        let upcomingSectionReservedHeight = type(22) + space(8) + upcomingCardMinHeight
            + (upcomingColumnCount == 1 ? upcomingCardMinHeight + upcomingGridSpacing : 0)
        let visibleUpcomingCount = max(upcomingLaunchCount, 0)
        let conditionsSectionReservedHeight = type(22) + space(8) + conditionCardMinHeight
            * Double(conditionColumnCount == 4 ? 1 : (conditionColumnCount == 2 ? 2 : 4))
            + (conditionColumnCount == 4 ? 0 : conditionGridSpacing * Double(conditionColumnCount == 2 ? 1 : 3))

        // 1080p Home keeps the top bar, hero, Upcoming, and Launch Weather Conditions
        // inside the safe area with a uniform 36 pt rhythm and no dead fold gap.
        let estimatedCurrentHomeHeight =
            verticalMargin * 2
            + size(56)
            + heroTopGap
            + type(18) + space(12) + type(72) + space(12) + type(28) + space(8) + type(22)
            + space(8)
            + size(56)
            + homeBlockSpacing
            + upcomingSectionReservedHeight
            + homeBlockSpacing
            + conditionsSectionReservedHeight

        let fits = estimatedCurrentHomeHeight <= height + 1
        let contentHeight = rawContentHeight
        let prefersScrolling = !fits

        return HomeLayoutMetrics(
            screenWidth: width,
            screenHeight: height,
            safeAreaTop: topSafe,
            safeAreaLeading: leadingSafe,
            safeAreaBottom: bottomSafe,
            safeAreaTrailing: trailingSafe,
            scale: layoutScale,
            verticalCompression: verticalCompression,
            horizontalMargin: horizontalMargin,
            verticalMargin: verticalMargin,
            contentLeadingInset: max(0, horizontalMargin - leadingSafe),
            contentTrailingInset: max(0, horizontalMargin - trailingSafe),
            contentTopInset: max(0, verticalMargin - topSafe),
            contentBottomInset: max(0, verticalMargin - bottomSafe),
            contentWidth: contentWidth,
            contentHeight: contentHeight,
            sectionSpacing: sectionSpacing,
            homeBlockSpacing: homeBlockSpacing,
            heroTopGap: heroTopGap,
            brandMarkSize: size(56),
            conditionsReadoutFontSize: type(24),
            utilityCaptionFontSize: type(19),
            headerStackSpacing: space(4),
            heroStackSpacing: space(10),
            actionRowSpacing: space(20),
            streamRowSpacing: space(20),
            conditionGridSpacing: conditionGridSpacing,
            upcomingGridSpacing: upcomingGridSpacing,
            brandFontSize: type(36),
            locationFontSize: type(23),
            countdownFontSize: type(72),
            launchNameFontSize: type(28),
            netFontSize: type(22),
            statusFontSize: type(18),
            watchLiveFontSize: type(26),
            aboutFontSize: type(23),
            sectionFontSize: type(29),
            streamTitleFontSize: type(28),
            streamBadgeFontSize: type(12),
            tileTitleFontSize: type(22),
            tileValueFontSize: type(32),
            tileLineFontSize: type(24),
            tileFreshnessFontSize: type(19),
            watchLiveMinWidth: size(220),
            watchLiveMinHeight: size(56),
            aboutMinWidth: size(32),
            aboutMinHeight: size(32),
            refreshMinWidth: size(32),
            streamMinWidth: size(148),
            streamMinHeight: size(44),
            streamFocusPadding: space(14),
            conditionColumnCount: conditionColumnCount,
            conditionAdaptiveMinimum: conditionMinCardWidth,
            conditionCardMinHeight: round(conditionCardMinHeight * 10) / 10,
            conditionCardPadding: space(12),
            conditionCardCornerRadius: size(22),
            upcomingColumnCount: upcomingColumnCount,
            upcomingAdaptiveMinimum: upcomingMinCardWidth,
            upcomingCardMinHeight: round(upcomingCardMinHeight * 10) / 10,
            upcomingSectionReservedHeight: round(upcomingSectionReservedHeight * 10) / 10,
            upcomingLaunchCount: visibleUpcomingCount,
            estimatedCurrentHomeHeight: round(estimatedCurrentHomeHeight * 10) / 10,
            fitsCurrentHomeWithoutScrolling: fits,
            prefersVerticalScrolling: prefersScrolling
        )
    }

    private static func uncompressedEstimate(scale: Double) -> Double {
        // Height of the live Home dashboard at this type scale, excluding margins
        // and the below-the-fold Upcoming row.
        (56 + 152 + 18 + 12 + 72 + 12 + 28 + 8 + 22 + 8 + 56 + 36 + 22 + 8 + 168 + 36 + 22 + 8 + 150) * scale
    }
}
