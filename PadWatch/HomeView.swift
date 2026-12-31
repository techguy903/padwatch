import AVFoundation
import PadWatchCore
import SwiftUI
import UIKit

enum HomeFocus: Hashable {
    case watchLive
    case settings
    case refresh
    case stream(String)
    case upcoming(String)
    case condition(String)
    case standbyWatchNASA
    case standbyBack
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var focus: HomeFocus?
    @Namespace private var homeFocusNamespace
    @State private var showPlayer = false
    @State private var showSettings = false
    @State private var showStandbyModal = false
    /// The Home control that opened the player. Dismissal returns focus here.
    @State private var playerOrigin: HomeFocus = .watchLive
    @StateObject private var homeLivePlayback = HomeLiveBackdropPlayback()

    @ScaledMetric(relativeTo: .largeTitle) private var countdownMetric: CGFloat = 72
    @ScaledMetric(relativeTo: .title2) private var launchNameMetric: CGFloat = 28
    @ScaledMetric(relativeTo: .title3) private var netMetric: CGFloat = 22
    @ScaledMetric(relativeTo: .caption) private var statusMetric: CGFloat = 18
    @ScaledMetric(relativeTo: .title3) private var watchLiveMetric: CGFloat = 26
    @ScaledMetric(relativeTo: .title2) private var sectionMetric: CGFloat = 22
    @ScaledMetric(relativeTo: .caption) private var tileTitleMetric: CGFloat = 22
    @ScaledMetric(relativeTo: .title3) private var tileValueMetric: CGFloat = 32
    @ScaledMetric(relativeTo: .footnote) private var tileLineMetric: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) private var tileFreshnessMetric: CGFloat = 19
    @ScaledMetric(relativeTo: .title3) private var upcomingNameMetric: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var upcomingSummaryMetric: CGFloat = 19

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Theme.background.ignoresSafeArea()
                HomeHeroBackdrop(
                    livePlayer: homeLivePlayback.player,
                    showsLiveVideo: showsHomeLiveVideo
                )
                GeometryReader { geo in
                    let upcoming = upcomingItems
                    let metrics = HomeLayoutMetrics.make(
                        geometry: geo,
                        horizontalSizeClass: horizontalSizeClass,
                        verticalSizeClass: verticalSizeClass,
                        upcomingLaunchCount: upcoming.count
                    )
                    homeCanvas(metrics, upcoming: upcoming)
                }
                if showStandbyModal {
                    SpaceXStandbyModal(
                        copy: standbyCopy,
                        countdownSize: 56,
                        focus: $focus,
                        onWatchNASA: watchNASAFromStandby,
                        onBack: dismissStandbyModal
                    )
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
        .onAppear {
            focus = playerOrigin
            syncHomeLiveBackdrop()
        }
        .onChange(of: showPlayer) { _, isPresented in
            if !isPresented {
                restorePlayerOrigin()
            }
            syncHomeLiveBackdrop()
        }
        .onChange(of: spaceXLive) { _, _ in
            syncHomeLiveBackdrop()
        }
        .onChange(of: spaceXStream?.hlsURL) { _, _ in
            syncHomeLiveBackdrop()
        }
        .onChange(of: showStandbyModal) { _, presented in
            if presented {
                focus = .standbyWatchNASA
            } else if !showPlayer {
                restorePlayerOrigin()
            }
        }
        .modifier(StandbyMenuModifier(isPresented: showStandbyModal, onExit: dismissStandbyModal))
        .defaultFocus($focus, playerOrigin)
    }

    private var upcomingItems: [HomeUpcomingItem] {
        HomeUpcomingCopy.items(
            launches: UpcomingSelection.followOnLaunches(
                in: model.launches,
                excluding: model.hero,
                now: Date()
            ),
            nasaEvents: model.nasaPlusEvents,
            now: Date(),
            timeZone: .autoupdatingCurrent
        )
    }

    private var spaceXStream: StreamSource? {
        model.streams.first { $0.id == HomeStreamID.spaceX }
    }

    private var nasaPlusStream: StreamSource? {
        model.streams.first { $0.id == HomeStreamID.nasaPlus }
    }

    private var spaceXLive: Bool {
        spaceXStream?.badge == .live
    }

    /// Home plays the SpaceX HLS feed only while that stream is live and the
    /// full-screen player is closed. NASA+ staying live does not replace Pad 2.
    private var homeLiveVideoURL: URL? {
        guard spaceXLive, !showPlayer else { return nil }
        return StreamURLPolicy.directHLS(spaceXStream?.hlsURL)
    }

    private var showsHomeLiveVideo: Bool {
        homeLiveVideoURL != nil
    }

    private func syncHomeLiveBackdrop() {
        if let url = homeLiveVideoURL {
            homeLivePlayback.play(url)
        } else {
            homeLivePlayback.stop()
        }
    }

    private var standbyCopy: SpaceXStandbyCopy {
        SpaceXStandbyCopy.make(
            launch: model.hero,
            countdown: model.countdown,
            nasaPlus: nasaPlusStream,
            nasaEvents: model.nasaPlusEvents,
            linearNowPlayingTitle: model.nasaPlusLinearNowPlayingTitle
        )
    }

    @ViewBuilder
    private func homeCanvas(
        _ metrics: HomeLayoutMetrics,
        upcoming: [HomeUpcomingItem]
    ) -> some View {
        let padded = homeStack(metrics, upcoming: upcoming)
            .padding(.leading, metrics.contentLeadingInset)
            .padding(.trailing, metrics.contentTrailingInset)
            .padding(.top, metrics.contentTopInset)
            .padding(.bottom, metrics.contentBottomInset)
            .environment(\.homeLayout, metrics)
            .focusScope(homeFocusNamespace)
            .foregroundStyle(Theme.primaryText)

        ScrollView(.vertical, showsIndicators: false) {
            padded
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollClipDisabled()
        .disabled(showStandbyModal)
    }

    private func homeStack(
        _ metrics: HomeLayoutMetrics,
        upcoming: [HomeUpcomingItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar(metrics)
                .focusSection()
            Color.clear
                .frame(height: CGFloat(metrics.heroTopGap))
                .accessibilityHidden(true)
            heroBlock(metrics)
            if !upcoming.isEmpty {
                upcomingGrid(metrics, items: upcoming)
                    .focusSection()
                    .padding(.top, metrics.homeBlockSpacing)
            }
            conditionsStrip(metrics)
                .focusSection()
                .padding(.top, metrics.homeBlockSpacing)
        }
    }

    private func topBar(_ metrics: HomeLayoutMetrics) -> some View {
        HomeTopBar(
            streams: model.streams,
            conditionsLine: StarbaseReadout.topBarLine(
                conditions: model.conditions,
                site: model.launchSite,
                padName: LaunchSiteResolver.shortPadName(model.hero?.pad)
            ),
            nasaPreview: NASAPlusPreviewCopy.make(
                stream: nasaPlusStream,
                events: model.nasaPlusEvents,
                linearNowPlayingTitle: model.nasaPlusLinearNowPlayingTitle
            ),
            nasaFocused: focus == .stream(HomeStreamID.nasaPlus),
            spaceXPreview: SpaceXPreviewCopy.make(
                stream: spaceXStream,
                launch: model.hero ?? model.launches.first
            ),
            spaceXFocused: focus == .stream(HomeStreamID.spaceX),
            refreshFeedback: model.refreshFeedback,
            focus: $focus,
            onSelectStream: selectStream,
            onRefresh: { Task { await model.refresh() } },
            onAbout: { showSettings = true }
        )
    }

    private func heroBlock(_ metrics: HomeLayoutMetrics) -> some View {
        HomeHeroBlock(
            countdown: model.countdown,
            spaceXLive: spaceXLive,
            launchName: model.hero?.name ?? "No orbital launch in the schedule",
            padLine: padLine,
            countdownSize: homeFontSize(countdownMetric, layout: metrics),
            launchNameSize: homeFontSize(launchNameMetric, layout: metrics),
            padSize: homeFontSize(netMetric, layout: metrics),
            statusSize: homeFontSize(statusMetric, layout: metrics),
            watchLiveSize: homeFontSize(watchLiveMetric, layout: metrics),
            focus: $focus,
            onWatchLive: handleWatchLive
        )
    }

    private var padLine: String {
        guard let hero = model.hero else { return "The schedule has not loaded." }
        let place = [hero.pad, hero.location].compactMap { value -> String? in
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if place.isEmpty { return model.countdown.netLocalText }
        return place.joined(separator: " · ")
    }

    private func upcomingGrid(_ metrics: HomeLayoutMetrics, items: [HomeUpcomingItem]) -> some View {
        HomeUpcomingGrid(
            items: items,
            nameSize: homeFontSize(upcomingNameMetric, layout: metrics),
            summarySize: homeFontSize(upcomingSummaryMetric, layout: metrics),
            sectionSize: homeFontSize(sectionMetric, layout: metrics),
            focus: $focus
        )
    }

    private func conditionsStrip(_ metrics: HomeLayoutMetrics) -> some View {
        HomeConditionsGrid(
            conditions: model.conditions,
            site: model.launchSite,
            padName: model.hero?.pad,
            sectionSize: homeFontSize(sectionMetric, layout: metrics),
            titleSize: homeFontSize(16, layout: metrics),
            valueSize: homeFontSize(24, layout: metrics),
            lineSize: homeFontSize(16, layout: metrics),
            freshnessSize: homeFontSize(14, layout: metrics),
            surfaceLines: surfaceLines,
            windsLines: windsLines,
            thirdTileLines: thirdTileLines,
            visibilityLines: visibilityLines,
            tileFallback: tileFallback,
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

    private var thirdTileLines: [String] {
        LaunchWeatherConditionsCopy.thirdTileLines(
            site: model.launchSite,
            beach: model.conditions.beachAccess.value,
            airspace: model.conditions.airspace.value
        )
    }

    private var visibilityLines: [String] {
        guard let weather = model.conditions.surface.value else {
            if let station = model.launchSite.nwsStationID {
                return ["NWS \(station)"]
            }
            return ["NWS"]
        }
        return [weather.visibilityStatusLine]
    }

    private func handleWatchLive() {
        if spaceXLive {
            openPlayer(from: .watchLive)
            model.activateStream(HomeStreamID.spaceX)
        } else {
            playerOrigin = .watchLive
            showStandbyModal = true
        }
    }

    private func selectStream(_ stream: StreamSource) {
        if stream.id == HomeStreamID.spaceX, stream.badge != .live {
            playerOrigin = .stream(stream.id)
            showStandbyModal = true
            return
        }
        openPlayer(from: .stream(stream.id))
        model.activateStream(stream.id)
    }

    private func watchNASAFromStandby() {
        showStandbyModal = false
        openPlayer(from: .watchLive)
        if let nasa = nasaPlusStream {
            model.activateStream(nasa.id)
        } else {
            model.watchPreferred()
        }
    }

    private func dismissStandbyModal() {
        showStandbyModal = false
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

private struct StandbyMenuModifier: ViewModifier {
    var isPresented: Bool
    var onExit: () -> Void

    func body(content: Content) -> some View {
        if isPresented {
            content.onExitCommand(perform: onExit)
        } else {
            content
        }
    }
}

private struct HomeTopBar: View {
    var streams: [StreamSource]
    var conditionsLine: String
    var nasaPreview: NASAPlusPreview
    var nasaFocused: Bool
    var spaceXPreview: SpaceXPreview
    var spaceXFocused: Bool
    var refreshFeedback: AppModel.RefreshFeedback
    var focus: FocusState<HomeFocus?>.Binding
    var onSelectStream: (StreamSource) -> Void
    var onRefresh: () -> Void
    var onAbout: () -> Void
    @Environment(\.homeLayout) private var layout

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image("BrandMark")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: layout.brandMarkSize, height: layout.brandMarkSize)
                .accessibilityLabel("Liftoff TV")
                .accessibilityIdentifier("home.brandMark")

            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1, height: layout.brandMarkSize * 34 / 54)

            HStack(spacing: 10) {
                ForEach(streams) { stream in
                    Button {
                        onSelectStream(stream)
                    } label: {
                        StreamSwitcherPill(stream: stream)
                    }
                    .liquidGlassCapsuleButton()
                    .focused(focus, equals: .stream(stream.id))
                    .accessibilityIdentifier("home.stream.\(stream.id)")
                    .accessibilityLabel("\(stream.title), \(stream.badge == .live ? "LIVE" : "STANDBY")")
                }
            }

            Spacer(minLength: 16)

            Text(conditionsLine)
                .font(.system(size: layout.conditionsReadoutFontSize, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.65), radius: 4, y: 1)
                .accessibilityIdentifier("home.conditionsReadout")

            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1, height: layout.brandMarkSize * 34 / 54)

            utilityButton(
                systemName: "arrow.clockwise",
                focusValue: .refresh,
                identifier: "home.refresh",
                accessibility: refreshAccessibilityLabel,
                label: refreshVisibleLabel,
                captionAlignment: .bottom,
                action: {
                    guard refreshFeedback != .refreshing else { return }
                    onRefresh()
                }
            )

            utilityButton(
                systemName: "info.circle",
                focusValue: .settings,
                identifier: "home.settings",
                accessibility: "About",
                label: "About",
                captionAlignment: .bottomTrailing,
                action: onAbout
            )
        }
        .overlay(alignment: .topLeading) {
            if spaceXFocused {
                SpaceXPreviewCard(preview: spaceXPreview)
                    .padding(.top, 66)
                    .padding(.leading, CGFloat(layout.brandMarkSize) + 33)
                    .allowsHitTesting(false)
            } else if nasaFocused {
                NASAPlusPreviewCard(preview: nasaPreview)
                    .padding(.top, 66)
                    .padding(.leading, 196)
                    .allowsHitTesting(false)
            }
        }
    }

    private func utilityButton(
        systemName: String,
        focusValue: HomeFocus,
        identifier: String,
        accessibility: String,
        label: String,
        captionAlignment: Alignment,
        action: @escaping () -> Void
    ) -> some View {
        let isFocused = focus.wrappedValue == focusValue
        let showCaption = isFocused || (focusValue == .refresh && refreshFeedback != .idle)
        return Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 32, height: 32)
        }
        .liquidGlassUtilityButton()
        .focused(focus, equals: focusValue)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(accessibility)
        .frame(width: 32, height: 32)
        .overlay(alignment: captionAlignment) {
            Text(label)
                .font(.system(size: layout.utilityCaptionFontSize, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.58), in: Capsule())
                .fixedSize()
                .opacity(showCaption ? 1 : 0)
                .alignmentGuide(.bottom) { dimensions in
                    dimensions[.top] - 9
                }
                .accessibilityIdentifier("\(identifier).caption")
                .accessibilityHidden(!showCaption)
        }
        .animation(.easeOut(duration: 0.16), value: showCaption)
        .animation(.easeOut(duration: 0.16), value: label)
    }

    private var refreshVisibleLabel: String {
        switch refreshFeedback {
        case .idle: return "Refresh"
        case .refreshing: return "Refreshing…"
        case .updatedJustNow: return "Updated just now"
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

private struct StreamSwitcherPill: View {
    var stream: StreamSource

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(stream.badge == .live ? Theme.liveGreen : Theme.standbyRed)
                .frame(width: 8, height: 8)
            Text(stream.title)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(1)
        }
    }
}

private struct NASAPlusPreviewCard: View {
    var preview: NASAPlusPreview

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(preview.isLive ? Theme.liveGreen : Theme.standbyRed)
                    .frame(width: 8, height: 8)
                    .padding(.top, 8)
                Text(preview.nowPlayingLine)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !preview.detail.isEmpty {
                Text(preview.detail)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let upNextLine = preview.upNextLine, !upNextLine.isEmpty {
                Text(upNextLine)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(preview.hint)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.quiet)
        }
        .padding(18)
        .frame(width: 540, alignment: .leading)
        .liquidGlassCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.nasaPreview")
    }
}

private struct SpaceXPreviewCard: View {
    var preview: SpaceXPreview

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(preview.isLive ? Theme.liveGreen : Theme.standbyRed)
                    .frame(width: 8, height: 8)
                    .padding(.top, 8)
                Text(preview.headline)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = preview.detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(preview.hint)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.quiet)
        }
        .padding(18)
        .frame(width: 540, alignment: .leading)
        .liquidGlassCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.spaceXPreview")
    }
}

private struct HomeHeroBlock: View {
    var countdown: CountdownSnapshot
    var spaceXLive: Bool
    var launchName: String
    var padLine: String
    var countdownSize: CGFloat
    var launchNameSize: CGFloat
    var padSize: CGFloat
    var statusSize: CGFloat
    var watchLiveSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    var onWatchLive: () -> Void
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.heroStackSpacing + 6) {
            HStack(spacing: 10) {
                Circle()
                    .fill(spaceXLive ? Theme.liveGreen : Theme.standbyRed)
                    .frame(width: 9, height: 9)
                Text(HomeHeroCopy.statusLabel(spaceXLive: spaceXLive))
                    .font(.system(size: statusSize, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .tracking(1.1)
                    .accessibilityIdentifier("home.statusPill")
                    .accessibilityLabel(HomeHeroCopy.statusLabel(spaceXLive: spaceXLive))
            }
            Text(HomeHeroCopy.inlineCountdown(countdown))
                .font(.system(size: countdownSize, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("home.countdown")
                .accessibilityLabel(countdown.heroText)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(launchName)
                    .font(.system(size: launchNameSize, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("·")
                    .foregroundStyle(Theme.quiet)
                Text(padLine)
                    .font(.system(size: padSize))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("home.net")
            }
            Button(action: onWatchLive) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: watchLiveSize * 0.7, weight: .bold))
                    Text("Watch Live")
                        .font(.system(size: watchLiveSize, weight: .semibold))
                }
                .frame(minWidth: layout.watchLiveMinWidth, minHeight: layout.watchLiveMinHeight)
            }
            .liquidGlassCapsuleButton()
            .focused(focus, equals: .watchLive)
            .accessibilityIdentifier("home.watchLive")
            .padding(.top, 8)
        }
        .focusSection()
    }
}

private struct SpaceXStandbyModal: View {
    var copy: SpaceXStandbyCopy
    var countdownSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    var onWatchNASA: () -> Void
    var onBack: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Theme.standbyRed)
                        .frame(width: 8, height: 8)
                    Text(copy.pill)
                        .font(.system(size: 14, weight: .bold))
                        .tracking(0.8)
                }
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Theme.restFill, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.restBorder, lineWidth: 1))

                Text(copy.title)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                Text(copy.subtitle)
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Text(copy.countdown)
                    .font(.system(size: countdownSize, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.primaryText)
                    .padding(.top, 4)

                if let nasaLiveLine = copy.nasaLiveLine {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 1)
                        .padding(.vertical, 4)
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.liveGreen)
                            .frame(width: 8, height: 8)
                        Text(nasaLiveLine)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                    }
                }

                HStack(spacing: 16) {
                    Button(action: onWatchNASA) {
                        HStack(spacing: 8) {
                            if copy.fallbackIsLive {
                                Circle()
                                    .fill(Theme.liveGreen)
                                    .frame(width: 8, height: 8)
                            }
                            Text(copy.watchFallbackTitle)
                                .font(.system(size: 22, weight: .semibold))
                        }
                        .frame(minWidth: 280, minHeight: 56)
                    }
                    .liquidGlassProminentButton()
                    .focused(focus, equals: .standbyWatchNASA)
                    .accessibilityIdentifier("home.watchNASA")

                    Button(action: onBack) {
                        Text(copy.backTitle)
                            .font(.system(size: 22, weight: .semibold))
                            .frame(minWidth: 220, minHeight: 56)
                    }
                    .liquidGlassSecondaryButton()
                    .focused(focus, equals: .standbyBack)
                    .accessibilityIdentifier("home.backHome")
                }
                .padding(.top, 8)

                Text(copy.menuHint)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.quiet)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 48)
            .padding(.vertical, 40)
            .frame(maxWidth: 760)
            .liquidGlassCard(cornerRadius: 28)
            .focusSection()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.standbyModal")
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
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(isFocused ? Color.white : Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .allowsTightening(true)
            Text(value)
                .font(.system(size: valueSize, weight: .semibold))
                .foregroundStyle(isFocused ? Color.white : Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(lines.prefix(2).enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: lineSize))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .allowsTightening(true)
            }
            Spacer(minLength: 0)
            Text(freshness)
                .font(.system(size: freshnessSize))
                .foregroundStyle(state == .staleFallback ? Theme.hold : Theme.quiet)
                .lineLimit(1)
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

private struct HomeConditionsGrid: View {
    var conditions: StarbaseConditions
    var site: LaunchSite
    var padName: String?
    var sectionSize: CGFloat
    var titleSize: CGFloat
    var valueSize: CGFloat
    var lineSize: CGFloat
    var freshnessSize: CGFloat
    var surfaceLines: [String]
    var windsLines: [String]
    var thirdTileLines: [String]
    var visibilityLines: [String]
    var tileFallback: (FeedLoadState) -> String
    var focus: FocusState<HomeFocus?>.Binding
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.headerStackSpacing * 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(LaunchWeatherConditionsCopy.sectionTitle)
                    .font(.system(size: sectionSize, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text("· \(site.displayName)")
                    .font(.system(size: sectionSize, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            .minimumScaleFactor(0.75)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home.conditionsHeading")
            .accessibilityLabel(LaunchWeatherConditionsCopy.heading(site: site))
            Grid(alignment: .topLeading, horizontalSpacing: layout.conditionGridSpacing, verticalSpacing: layout.conditionGridSpacing) {
                GridRow {
                conditionButton(id: "surface") {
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
                }
                conditionButton(id: "winds") {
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
                }
                conditionButton(id: "beach") {
                    ConditionTile(
                        identifier: "home.condition.beach",
                        title: LaunchWeatherConditionsCopy.thirdTileTitle(site: site),
                        value: LaunchWeatherConditionsCopy.thirdTileValue(
                            site: site,
                            pad: padName,
                            beach: conditions.beachAccess.value,
                            airspace: conditions.airspace.value,
                            fallback: tileFallback(site.isStarbase ? conditions.beachAccess.state : conditions.airspace.state)
                        ),
                        lines: thirdTileLines,
                        snapshot: site.isStarbase ? conditions.beachAccess.lastUpdated : conditions.airspace.lastUpdated,
                        state: site.isStarbase ? conditions.beachAccess.state : conditions.airspace.state,
                        titleSize: titleSize,
                        valueSize: valueSize,
                        lineSize: lineSize,
                        freshnessSize: freshnessSize
                    )
                }
                conditionButton(id: "visibility") {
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
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.conditions")
    }

    private func conditionButton<Content: View>(id: String, @ViewBuilder content: () -> Content) -> some View {
        Button(action: {}) {
            content()
        }
        .liquidGlassCardButton(cornerRadius: CGFloat(layout.conditionCardCornerRadius))
        .focused(focus, equals: .condition(id))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.condition.\(id)")
    }
}

private struct HomeUpcomingGrid: View {
    var items: [HomeUpcomingItem]
    var nameSize: CGFloat
    var summarySize: CGFloat
    var sectionSize: CGFloat
    var focus: FocusState<HomeFocus?>.Binding
    @Environment(\.homeLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout.headerStackSpacing * 2) {
            Text("Upcoming Launches")
                .font(.system(size: sectionSize, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("home.upcoming")
            LazyVGrid(columns: layout.upcomingGridItems, alignment: .leading, spacing: layout.upcomingGridSpacing) {
                ForEach(items) { item in
                    Button(action: {}) {
                        UpcomingLaunchCard(item: item, nameSize: nameSize, summarySize: summarySize)
                    }
                    .liquidGlassCardButton(cornerRadius: CGFloat(layout.conditionCardCornerRadius))
                    .focused(focus, equals: .upcoming(item.id))
                    .accessibilityIdentifier("home.upcoming.\(item.id)")
                    .accessibilityLabel(upcomingAccessibilityLabel(item))
                }
            }
        }
    }

    private func upcomingAccessibilityLabel(_ item: HomeUpcomingItem) -> String {
        if let subtitle = item.subtitle, !subtitle.isEmpty {
            return "\(item.eyebrow), \(item.title), \(subtitle)"
        }
        return "\(item.eyebrow), \(item.title)"
    }
}

private struct UpcomingLaunchCard: View {
    var item: HomeUpcomingItem
    var nameSize: CGFloat
    var summarySize: CGFloat
    @Environment(\.homeLayout) private var layout
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.eyebrow)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isFocused ? Color.white : Theme.muted)
                .tracking(0.2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(item.title)
                .font(.system(size: nameSize, weight: .semibold))
                .foregroundStyle(isFocused ? Color.white : Theme.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: summarySize, weight: .regular))
                    .foregroundStyle(isFocused ? Color.white.opacity(0.86) : Color.white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)
                    .accessibilityIdentifier("home.upcoming.\(item.id).summary")
            }
        }
        .padding(layout.conditionCardPadding)
        .frame(maxWidth: .infinity, minHeight: layout.upcomingCardMinHeight, alignment: .topLeading)
        .solidHomeCard(cornerRadius: layout.conditionCardCornerRadius)
    }
}

/// Full-bleed Home hero: Pad 2 at Midnight while idle, live SpaceX HLS while that
/// stream is actively playing. Readability scrims sit above either layer.
private struct HomeHeroBackdrop: View {
    var livePlayer: AVPlayer
    var showsLiveVideo: Bool

    var body: some View {
        ZStack {
            if showsLiveVideo {
                HomeMutedVideoView(player: livePlayer)
                    .accessibilityIdentifier("home.liveBackdrop")
            } else {
                Image("StandbyBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .clipped()
                    .accessibilityIdentifier("home.standbyBackground")
            }

            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.45), location: 0),
                    .init(color: Color.clear, location: 0.45)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0),
                    .init(color: Color.clear, location: 0.52),
                    .init(color: Color.black.opacity(0.55), location: 0.78),
                    .init(color: Color.black, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
    }
}

@MainActor
private final class HomeLiveBackdropPlayback: ObservableObject {
    let player = AVPlayer()
    private var currentURL: URL?

    init() {
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func play(_ url: URL) {
        player.isMuted = true
        guard currentURL != url else {
            if player.timeControlStatus != .playing {
                player.play()
            }
            return
        }
        currentURL = url
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentURL = nil
    }
}

private struct HomeMutedVideoView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> HomePlayerLayerView {
        let view = HomePlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: HomePlayerLayerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        view.playerLayer.videoGravity = .resizeAspectFill
    }
}

private final class HomePlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
