import PadWatchCore
import SwiftUI

extension HomeLayoutMetrics {
    /// Builds metrics from the live Apple TV viewport. `geometry.size` is treated
    /// as the safe-area-adjusted canvas; adding the reported insets recovers the
    /// full screen bounds used by the pure layout helper.
    static func make(
        geometry: GeometryProxy,
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalSizeClass: UserInterfaceSizeClass?,
        upcomingLaunchCount: Int = 0
    ) -> HomeLayoutMetrics {
        let insets = geometry.safeAreaInsets
        let screenWidth = Double(geometry.size.width + insets.leading + insets.trailing)
        let screenHeight = Double(geometry.size.height + insets.top + insets.bottom)
        return make(
            screenWidth: screenWidth,
            screenHeight: screenHeight,
            safeAreaTop: Double(insets.top),
            safeAreaLeading: Double(insets.leading),
            safeAreaBottom: Double(insets.bottom),
            safeAreaTrailing: Double(insets.trailing),
            horizontalSizeClassIsCompact: horizontalSizeClass == .compact,
            verticalSizeClassIsCompact: verticalSizeClass == .compact,
            upcomingLaunchCount: upcomingLaunchCount
        )
    }

    var conditionGridItems: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: CGFloat(conditionGridSpacing), alignment: .top),
            count: max(conditionColumnCount, 1)
        )
    }

    var upcomingGridItems: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: CGFloat(upcomingGridSpacing), alignment: .top),
            count: max(upcomingColumnCount, 1)
        )
    }
}

private struct HomeLayoutMetricsKey: EnvironmentKey {
    static let defaultValue = HomeLayoutMetrics.reference1080p
}

extension EnvironmentValues {
    var homeLayout: HomeLayoutMetrics {
        get { self[HomeLayoutMetricsKey.self] }
        set { self[HomeLayoutMetricsKey.self] = newValue }
    }
}

/// Viewport scale multiplied by Dynamic Type (`@ScaledMetric` lives on the caller).
func homeFontSize(_ scaledMetric: CGFloat, layout: HomeLayoutMetrics) -> CGFloat {
    scaledMetric * CGFloat(layout.scale)
}
