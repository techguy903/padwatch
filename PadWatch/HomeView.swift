import PadWatchCore
import SwiftUI

enum HomeFocus: Hashable {
    case watchLive
    case settings
    case refresh
    case stream(String)
    case upcoming(String)
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var focus: HomeFocus?
    @Namespace private var homeFocusNamespace
    @State private var showPlayer = false
    @State private var showSettings = false
    /// The Home control that opened the player. Dismissal returns focus here.
    @State private var playerOrigin: HomeFocus = .watchLive

    @ScaledMetric(relativeTo: .title) private var brandMetric: CGFloat = 36
    @ScaledMetric(relativeTo: .title3) private var locationMetric: CGFloat = 23
    @ScaledMetric(relativeTo: .largeTitle) private var countdownMetric: CGFloat = 50
    @ScaledMetric(relativeTo: .title2) private var launchNameMetric: CGFloat = 32
    @ScaledMetric(relativeTo: .title3) private var netMetric: CGFloat = 23
    @ScaledMetric(relativeTo: .title3) private var statusMetric: CGFloat = 26
    @ScaledMetric(relativeTo: .title2) private var watchLiveMetric: CGFloat = 32
    @ScaledMetric(relativeTo: .title3) private var aboutMetric: CGFloat = 23
    @ScaledMetric(relativeTo: .title2) private var sectionMetric: CGFloat = 29
    @ScaledMetric(relativeTo: .title3) private var streamTitleMetric: CGFloat = 28
    @ScaledMetric(relativeTo: .caption2) private var streamBadgeMetric: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var tileTitleMetric: CGFloat = 22
    @ScaledMetric(relativeTo: .title3) private var tileValueMetric: CGFloat = 32
    @ScaledMetric(relativeTo: .footnote) private var tileLineMetric: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) private var tileFreshnessMetric: CGFloat = 19
    @ScaledMetric(relativeTo: .title3) private var upcomingNameMetric: CGFloat = 28

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Theme.background.ignoresSafeArea()
                HorizonGlow()
                    .ignoresSafeArea()
                GeometryReader { geo in
                    let upcoming = upcomingLaunches
                    let metrics = HomeLayoutMetrics.make(
                        geometry: geo,
                        horizontalSizeClass: horizontalSizeClass,
                        verticalSizeClass: verticalSizeClass,
                        upcomingLaunchCount: upcoming.count
                    )
                    homeCanvas(metrics, upcoming: upcoming)
                }
            }
            .navigationDestination(isPresented: $showSettings) {
                SettingsView()
            }
        }
        .fullScreenCover(isPresented: $showPlayer, onDismiss: restorePlayerOrigin) {
            PlayerView()
                .environmentObject(model)
        }
        .onAppear { focus = playerOrigin }
        .onChange(of: showPlayer) { _, isPresented in
            if !isPresented {
                restorePlayerOrigin()
            }
        }
        .defaultFocus($focus, playerOrigin)
    }

    private var upcomingLaunches: [Launch] {
        UpcomingSelection.followOnLaunches(
            in: model.launches,
            excluding: model.hero,
            now: Date()
        )
    }

    @ViewBuilder
    private func homeCanvas(_ metrics: HomeLayoutMetrics, upcoming: [Launch]) -> some View {
        let padded = homeStack(metrics, upcoming: upcoming)
            .padding(.leading, metrics.contentLeadingInset)
            .padding(.trailing, metrics.contentTrailingInset)
            .padding(.top, metrics.contentTopInset)
            .padding(.bottom, metrics.contentBottomInset)
            .environment(\.homeLayout, metrics)
            .focusScope(homeFocusNamespace)
            .foregroundStyle(Theme.primaryText)

        if metrics.prefersVerticalScrolling {
            ScrollView(.vertical, showsIndicators: false) {
                padded
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollClipDisabled()
        } else {
            padded
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func homeStack(_ metrics: HomeLayoutMetrics, upcoming: [Launch]) -> some View {
        VStack(alignment: .leading, spacing: metrics.sectionSpacing) {
            header(metrics)
            heroBlock(metrics)
            watchButton(metrics)
                .focusSection()
            streamsShelf(metrics)
                .focusSection()
            conditionsStrip(metrics)
                .focusSection()
            if !upcoming.isEmpty {
                upcomingGrid(metrics, launches: upcoming)
                    .focusSection()
            }
            if !metrics.prefersVerticalScrolling {
                Spacer(minLength: 0)
            }
        }
    }

    private func header(_ metrics: HomeLayoutMetrics) -> some View {
        HomeHeader(
            location: model.hero?.location ?? "Starbase conditions and direct HLS",
            brandSize: homeFontSize(brandMetric, layout: metrics),
            locationSize: homeFontSize(locationMetric, layout: metrics)
        )
    }

    private func heroBlock(_ metrics: HomeLayoutMetrics) -> some View {
        HomeHeroBlock(
            countdown: model.countdown,
            status: model.hero?.status ?? .unknown,
            launchName: model.hero?.name ?? "No orbital launch in the schedule",
            netLine: netLine,
            countdownSize: homeFontSize(countdownMetric, layout: metrics),
            launchNameSize: homeFontSize(launchNameMetric, layout: metrics),
            netSize: homeFontSize(netMetric, layout: metrics),
            statusSize: homeFontSize(statusMetric, layout: metrics)
        )
    }

    private var netLine: String {
        guard let hero = model.hero else { return "The schedule has not loaded." }
        let place = [hero.pad, hero.location].compactMap { $0 }.joined(separator: " · ")
        if place.isEmpty { return model.countdown.netLocalText }
        return "\(model.countdown.netLocalText)   ·   \(place)"
    }

    private func watchButton(_ metrics: HomeLayoutMetrics) -> some View {
        HomeActionRow(
            watchLiveSize: homeFontSize(watchLiveMetric, layout: metrics),
            aboutSize: homeFontSize(aboutMetric, layout: metrics),
            focus: $focus,
            onWatchLive: {
                openPlayer(from: .watchLive)
                model.watchPreferred()
            },
            onAbout: { showSettings = true },
            refreshFeedback: model.refreshFeedback,
            onRefresh: {
                Task { await model.refresh() }
            }
        )
    }

    private func streamsShelf(_ metrics: HomeLayoutMetrics) -> some View {
        HomeStreamsShelf(
            streams: model.streams,
            sectionSize: homeFontSize(sectionMetric, layout: metrics),
            titleSize: homeFontSize(streamTitleMetric, layout: metrics),
            badgeSize: homeFontSize(streamBadgeMetric, layout: metrics),
            focus: $focus,
            onSelect: { stream in
                openPlayer(from: .stream(stream.id))
                model.activateStream(stream.id)
            }
        )
    }

    private func conditionsStrip(_ metrics: HomeLayoutMetrics) -> some View {
        HomeConditionsGrid(
            conditions: model.conditions,
            sectionSize: homeFontSize(sectionMetric, layout: metrics),
            titleSize: homeFontSize(tileTitleMetric, layout: metrics),
            valueSize: homeFontSize(tileValueMetric, layout: metrics),
            lineSize: homeFontSize(tileLineMetric, layout: metrics),
            freshnessSize: homeFontSize(tileFreshnessMetric, layout: metrics),
            surfaceLines: surfaceLines,
            windsLines: windsLines,
            beachLines: beachLines,
            visibilityLines: visibilityLines,
            tileFallback: tileFallback
        )
    }

    private func upcomingGrid(_ metrics: HomeLayoutMetrics, launches: [Launch]) -> some View {
        HomeUpcomingGrid(
            launches: launches,
            sectionSize: homeFontSize(sectionMetric, layout: metrics),
            timingSize: homeFontSize(tileTitleMetric, layout: metrics),
            nameSize: homeFontSize(upcomingNameMetric, layout: metrics),
            lineSize: homeFontSize(tileLineMetric, layout: metrics),
            statusSize: homeFontSize(tileTitleMetric, layout: metrics),
            focus: $focus
        )
    }

    private var surfaceLines: [String] {
        guard let weather = model.conditions.surface.value else { return [] }
        var lines = [weather.conditionLine, weather.windLine, weather.humidityLine]
        if !weather.alerts.isEmpty {
            lines.append(weather.alertLine)
        }
        return lines
    }

    private var windsLines: [String] {
        guard let profile = model.conditions.upperWinds.value else { return ["1000–500 hPa"] }
        let levels = profile.upperLevels.prefix(2).map(\.line)
        return levels.isEmpty ? ["1000–500 hPa"] : Array(levels)
    }

    private var beachLines: [String] {
        guard let access = model.conditions.beachAccess.value else { return [] }
        var lines = [access.roadLine]
        if let window = access.compactWindowLine {
            lines.append(window)
        }
        return lines
    }

    private var visibilityLines: [String] {
        guard let weather = model.conditions.surface.value else { return ["NWS KBRO"] }
        return [weather.visibilityStatusLine]
    }

    private func openPlayer(from origin: HomeFocus) {
        playerOrigin = origin
        showPlayer = true
    }

    private func restorePlayerOrigin() {
        focus = playerOrigin
    }

    private func tileFallback(_ state: FeedLoadState) -> String {
        switch state {
        case .loading: return "Loading"
        case .unavailable: return "Unavailable"
        case .fresh, .revalidated, .staleFallback: return "No report"
        }
    }
}

private struct HomeHeader: View {
    var location: String
    var brandSize: CGFloat
    var locationSize: CGFloat
    @Environment(\.homeLayout) private var layout

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: layout.headerStackSpacing) {
                Text("Liftoff TV")
                    .font(.system(size: brandSize, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .allowsTightening(true)
                Text(location)
                    .font(.system(size: locationSize))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
    }
}

private struct HomeHeroBlock: View {
    var countdown: CountdownSnapshot
    var status: LaunchStatus
    var launchName: String
    var netLine: String
    var countdownSize: CGFloat
    var launchNameSize: CGFloat
    var netSize: CGFloat
    var statusSize: CGFloat
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.heroStackSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: layout.actionRowSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: layout.streamFocusPadding) {
                    Text(countdown.signText)
                        .font(.system(size: countdownSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !countdown.digitsText.isEmpty {
                        Text(countdown.digitsText)
                            .font(.system(size: countdownSize, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("home.countdown")
                .accessibilityLabel(countdown.heroText)

                StatusPill(status: status, fontSize: statusSize)
                Spacer()
            }
            VStack(alignment: .leading, spacing: layout.headerStackSpacing + 2) {
                Text(launchName)
                    .font(.system(size: launchNameSize, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
                Text(netLine)
                    .font(.system(size: netSize))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home.net")
            }
        }
        .padding(layout.conditionCardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidHomeCard(cornerRadius: layout.conditionCardCornerRadius)
    }
}

private struct HomeActionRow: View {
    var watchLiveSize: CGFloat
    var aboutSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    var onWatchLive: () -> Void
    var onAbout: () -> Void
    var refreshFeedback: AppModel.RefreshFeedback
    var onRefresh: () -> Void
    @Environment(\.homeLayout) private var layout

    var body: some View {
        HStack(alignment: .center, spacing: layout.actionRowSpacing) {
            Button(action: onWatchLive) {
                Text("Watch Live")
                    .font(.system(size: watchLiveSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: layout.watchLiveMinWidth, minHeight: layout.watchLiveMinHeight)
            }
            .liquidGlassProminentButton()
            .focused(focus, equals: .watchLive)
            .accessibilityIdentifier("home.watchLive")

            Button(action: onAbout) {
                Text("About")
                    .font(.system(size: aboutSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: layout.aboutMinWidth, minHeight: layout.aboutMinHeight)
            }
            .liquidGlassSecondaryButton()
            .focused(focus, equals: .settings)
            .accessibilityIdentifier("home.settings")

            Button {
                guard refreshFeedback != .refreshing else { return }
                onRefresh()
            } label: {
                refreshLabel
                    .font(.system(size: aboutSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: layout.refreshMinWidth, minHeight: layout.aboutMinHeight)
            }
            .liquidGlassSecondaryButton()
            .focused(focus, equals: .refresh)
            .accessibilityIdentifier("home.refresh")
            .accessibilityLabel(refreshAccessibilityLabel)
            Spacer(minLength: 0)
        }
        .padding(.vertical, layout.headerStackSpacing * 2)
    }

    @ViewBuilder
    private var refreshLabel: some View {
        switch refreshFeedback {
        case .idle:
            Text("Refresh")
        case .refreshing:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.primaryText)
                Text("Refreshing…")
            }
        case .updatedJustNow:
            Text("Updated just now")
        }
    }

    private var refreshAccessibilityLabel: String {
        switch refreshFeedback {
        case .idle: return "Refresh"
        case .refreshing: return "Refreshing"
        case .updatedJustNow: return "Updated just now"
        }
    }
}

private struct HomeStreamsShelf: View {
    var streams: [StreamSource]
    var sectionSize: CGFloat
    var titleSize: CGFloat
    var badgeSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    var onSelect: (StreamSource) -> Void
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.headerStackSpacing * 2) {
            Text("Streams")
                .font(.system(size: sectionSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("home.streams")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: layout.streamRowSpacing) {
                    ForEach(streams) { stream in
                        Button {
                            onSelect(stream)
                        } label: {
                            StreamCard(stream: stream, titleSize: titleSize, badgeSize: badgeSize)
                        }
                        .liquidGlassProminentButton()
                        .focused(focus, equals: .stream(stream.id))
                        .accessibilityIdentifier("home.stream.\(stream.id)")
                        .accessibilityLabel("\(stream.title), \(stream.badge.rawValue)")
                    }
                }
                .padding(.vertical, layout.streamFocusPadding)
                .padding(.horizontal, layout.streamFocusPadding * 0.85)
            }
            .scrollClipDisabled()
        }
    }
}

private struct HomeConditionsGrid: View {
    var conditions: StarbaseConditions
    var sectionSize: CGFloat
    var titleSize: CGFloat
    var valueSize: CGFloat
    var lineSize: CGFloat
    var freshnessSize: CGFloat
    var surfaceLines: [String]
    var windsLines: [String]
    var beachLines: [String]
    var visibilityLines: [String]
    var tileFallback: (FeedLoadState) -> String
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.headerStackSpacing * 2) {
            Text("Starbase Conditions")
                .font(.system(size: sectionSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            LazyVGrid(columns: layout.conditionGridItems, alignment: .leading, spacing: layout.conditionGridSpacing) {
                ConditionTile(
                    identifier: "home.condition.surface",
                    title: "Surface",
                    value: conditions.surface.value?.temperatureHeadline ?? tileFallback(conditions.surface.state),
                    lines: surfaceLines,
                    snapshot: conditions.surface.lastUpdated,
                    state: conditions.surface.state,
                    titleSize: titleSize,
                    valueSize: valueSize,
                    lineSize: lineSize,
                    freshnessSize: freshnessSize
                )
                ConditionTile(
                    identifier: "home.condition.winds",
                    title: "Upper winds",
                    value: conditions.upperWinds.value?.surfaceLine ?? tileFallback(conditions.upperWinds.state),
                    lines: windsLines,
                    snapshot: conditions.upperWinds.lastUpdated,
                    state: conditions.upperWinds.state,
                    titleSize: titleSize,
                    valueSize: valueSize,
                    lineSize: lineSize,
                    freshnessSize: freshnessSize
                )
                ConditionTile(
                    identifier: "home.condition.beach",
                    title: "Beach & road",
                    value: conditions.beachAccess.value?.summaryLine ?? tileFallback(conditions.beachAccess.state),
                    lines: beachLines,
                    snapshot: conditions.beachAccess.lastUpdated,
                    state: conditions.beachAccess.state,
                    titleSize: titleSize,
                    valueSize: valueSize,
                    lineSize: lineSize,
                    freshnessSize: freshnessSize
                )
                ConditionTile(
                    identifier: "home.condition.visibility",
                    title: "Visibility",
                    value: conditions.surface.value?.visibilityHeadline ?? tileFallback(conditions.surface.state),
                    lines: visibilityLines,
                    snapshot: conditions.surface.lastUpdated,
                    state: conditions.surface.state,
                    titleSize: titleSize,
                    valueSize: valueSize,
                    lineSize: lineSize,
                    freshnessSize: freshnessSize
                )
            }
        }
        .accessibilityIdentifier("home.conditions")
    }
}

struct StatusPill: View {
    var status: LaunchStatus
    var fontSize: CGFloat = 26
    var compact: Bool = false
    var accessibilityIdentifier: String = "home.statusPill"

    var body: some View {
        Text(status.pillText)
            .font(.system(size: fontSize, weight: .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 5 : 8)
            .foregroundStyle(StatusStyle.color(for: status))
            .liquidGlassCapsule(tint: StatusStyle.color(for: status))
            .accessibilityIdentifier(accessibilityIdentifier)
            .accessibilityLabel(status.pillText)
    }
}

struct StreamCard: View {
    var stream: StreamSource
    var titleSize: CGFloat = 28
    var badgeSize: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeLayout) private var layout
    @State private var pulse = false

    private var isLive: Bool { stream.badge == .live }

    var body: some View {
        HStack(spacing: 12) {
            Text(stream.title)
                .font(.system(size: titleSize, weight: .bold))
                .lineLimit(2)
                .minimumScaleFactor(0.65)
                .allowsTightening(true)
            HStack(spacing: 6) {
                Circle()
                    .fill(isLive ? Theme.liveDot : Color.white.opacity(0.45))
                    .frame(width: 8, height: 8)
                    .opacity(isLive && pulse && !reduceMotion ? 0.45 : 1)
                    .scaleEffect(isLive && pulse && !reduceMotion ? 0.86 : 1)
                Text(isLive ? "LIVE" : "STANDBY")
                    .font(.system(size: badgeSize, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.72), in: Capsule())
        }
        .frame(minWidth: layout.streamMinWidth, minHeight: layout.streamMinHeight)
        .onAppear(perform: updatePulse)
        .onChange(of: stream.badge) { _, _ in
            updatePulse()
        }
    }

    private func updatePulse() {
        guard isLive, !reduceMotion else {
            pulse = false
            return
        }
        pulse = false
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

struct ConditionTile: View {
    var identifier: String
    var title: String
    var value: String
    var lines: [String]
    var snapshot: Date?
    var state: FeedLoadState
    var titleSize: CGFloat = 22
    var valueSize: CGFloat = 32
    var lineSize: CGFloat = 24
    var freshnessSize: CGFloat = 19
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(Theme.accent)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .allowsTightening(true)
            Text(value)
                .font(.system(size: valueSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: lineSize))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(3)
                    .minimumScaleFactor(0.72)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(freshness)
                .font(.system(size: freshnessSize))
                .foregroundStyle(state == .staleFallback ? Theme.hold : Theme.quiet)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .accessibilityIdentifier("\(identifier).updated")
        }
        .padding(layout.conditionCardPadding)
        .frame(maxWidth: .infinity, minHeight: layout.conditionCardMinHeight, alignment: .topLeading)
        .solidHomeCard(cornerRadius: layout.conditionCardCornerRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var freshness: String {
        let label = Freshness.label(lastUpdated: snapshot, now: Date(), timeZone: .autoupdatingCurrent)
        if state == .staleFallback { return "\(label) · cached" }
        return label
    }
}

private struct HomeUpcomingGrid: View {
    var launches: [Launch]
    var sectionSize: CGFloat
    var timingSize: CGFloat
    var nameSize: CGFloat
    var lineSize: CGFloat
    var statusSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.headerStackSpacing * 2) {
            Text("Upcoming")
                .font(.system(size: sectionSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("home.upcoming")
            LazyVGrid(columns: layout.upcomingGridItems, alignment: .leading, spacing: layout.upcomingGridSpacing) {
                ForEach(launches) { launch in
                    Button(action: {}) {
                        UpcomingLaunchCard(
                            launch: launch,
                            timingSize: timingSize,
                            nameSize: nameSize,
                            lineSize: lineSize,
                            statusSize: statusSize
                        )
                    }
                    .liquidGlassCardButton(cornerRadius: CGFloat(layout.conditionCardCornerRadius))
                    .focused(focus, equals: .upcoming(launch.id))
                    .accessibilityIdentifier("home.upcoming.\(launch.id)")
                    .accessibilityLabel(upcomingAccessibilityLabel(launch))
                }
            }
        }
        .padding(.bottom, layout.streamFocusPadding)
    }

    private func upcomingAccessibilityLabel(_ launch: Launch) -> String {
        let timing = UpcomingLaunchFormatting.timingTag(
            net: launch.net,
            now: Date(),
            timeZone: .autoupdatingCurrent
        )
        let net = UpcomingLaunchFormatting.netLine(launch: launch, timeZone: .autoupdatingCurrent)
        return "\(timing), \(launch.name), \(launch.status.pillText), \(net)"
    }
}

private struct UpcomingLaunchCard: View {
    var launch: Launch
    var timingSize: CGFloat
    var nameSize: CGFloat
    var lineSize: CGFloat
    var statusSize: CGFloat
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text(timingTag)
                    .font(.system(size: timingSize, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .allowsTightening(true)
                Spacer(minLength: 8)
                StatusPill(
                    status: launch.status,
                    fontSize: statusSize,
                    compact: true,
                    accessibilityIdentifier: "home.upcoming.\(launch.id).status"
                )
            }
            Text(launch.name)
                .font(.system(size: nameSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .allowsTightening(true)
            Text(netLine)
                .font(.system(size: lineSize))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .allowsTightening(true)
        }
        .padding(layout.conditionCardPadding)
        .frame(maxWidth: .infinity, minHeight: layout.upcomingCardMinHeight, alignment: .topLeading)
        .solidHomeCard(cornerRadius: layout.conditionCardCornerRadius)
    }

    private var timingTag: String {
        UpcomingLaunchFormatting.timingTag(
            net: launch.net,
            now: Date(),
            timeZone: .autoupdatingCurrent
        )
    }

    private var netLine: String {
        UpcomingLaunchFormatting.netLine(launch: launch, timeZone: .autoupdatingCurrent)
    }
}
