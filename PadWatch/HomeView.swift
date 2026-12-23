import PadWatchCore
import SwiftUI

enum HomeFocus: Hashable {
    case watchLive
    case settings
    case stream(String)
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focus: HomeFocus?
    @Namespace private var homeFocusNamespace
    @State private var showPlayer = false
    @State private var showSettings = false
    /// The Home control that opened the player. Dismissal returns focus here.
    @State private var playerOrigin: HomeFocus = .watchLive

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Theme.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 18) {
                    header
                    heroBlock
                    watchButton
                        .focusSection()
                    streamsShelf
                        .focusSection()
                    conditionsStrip
                        .focusSection()
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, TVOverscan.horizontal)
                .padding(.vertical, TVOverscan.vertical)
                .ignoresSafeArea()
                .focusScope(homeFocusNamespace)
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

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PadWatch")
                    .font(.system(size: 36, weight: .bold))
                Text(model.hero?.location ?? "Starbase conditions and direct HLS")
                    .font(.title3)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer()
        }
    }

    private var heroBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(model.countdown.signText)
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.amber)
                    if !model.countdown.digitsText.isEmpty {
                        Text(model.countdown.digitsText)
                            .font(.system(size: 68, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("home.countdown")
                .accessibilityLabel(model.countdown.heroText)

                StatusPill(status: model.hero?.status ?? .unknown)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(model.hero?.name ?? "No orbital launch in the schedule")
                    .font(.system(size: 32, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(netLine)
                    .font(.title3)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .accessibilityIdentifier("home.net")
            }
        }
    }

    private var netLine: String {
        guard let hero = model.hero else { return "The schedule has not loaded." }
        let place = [hero.pad, hero.location].compactMap { $0 }.joined(separator: " · ")
        if place.isEmpty { return model.countdown.netLocalText }
        return "\(model.countdown.netLocalText)   ·   \(place)"
    }

    private var watchButton: some View {
        HStack(alignment: .center, spacing: 20) {
            watchLiveButton
            Button {
                showSettings = true
            } label: {
                Text("About")
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 220, minHeight: 64)
            }
            .buttonStyle(.card)
            .focused($focus, equals: .settings)
            .accessibilityIdentifier("home.settings")
            Spacer(minLength: 0)
        }
    }

    private var watchLiveButton: some View {
        Button {
            openPlayer(from: .watchLive)
            model.watchPreferred()
        } label: {
            Text("Watch Live")
                .font(.system(size: 32, weight: .bold))
                .frame(minWidth: 420, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.amber)
        .focused($focus, equals: .watchLive)
        .accessibilityIdentifier("home.watchLive")
    }

    private var streamsShelf: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Streams")
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("home.streams")
            ScrollView(.horizontal) {
                HStack(spacing: 18) {
                    ForEach(model.streams) { stream in
                        Button {
                            openPlayer(from: .stream(stream.id))
                            model.activateStream(stream.id)
                        } label: {
                            StreamCard(stream: stream)
                        }
                        .buttonStyle(.card)
                        .focused($focus, equals: .stream(stream.id))
                        .accessibilityIdentifier("home.stream.\(stream.id)")
                        .accessibilityLabel("\(stream.title), \(stream.badge.rawValue)")
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var conditionsStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Starbase Conditions")
                .font(.title2.weight(.semibold))
            HStack(alignment: .top, spacing: 18) {
                ConditionTile(
                    identifier: "home.condition.surface",
                    title: "Surface",
                    value: model.conditions.surface.value?.temperatureHeadline ?? tileFallback(model.conditions.surface.state),
                    lines: surfaceLines,
                    snapshot: model.conditions.surface.lastUpdated,
                    state: model.conditions.surface.state
                )
                ConditionTile(
                    identifier: "home.condition.winds",
                    title: "Upper winds",
                    value: model.conditions.upperWinds.value?.surfaceLine ?? tileFallback(model.conditions.upperWinds.state),
                    lines: windsLines,
                    snapshot: model.conditions.upperWinds.lastUpdated,
                    state: model.conditions.upperWinds.state
                )
                ConditionTile(
                    identifier: "home.condition.beach",
                    title: "Beach & road",
                    value: model.conditions.beachAccess.value?.summaryLine ?? tileFallback(model.conditions.beachAccess.state),
                    lines: beachLines,
                    snapshot: model.conditions.beachAccess.lastUpdated,
                    state: model.conditions.beachAccess.state
                )
                ConditionTile(
                    identifier: "home.condition.airspace",
                    title: "Airspace",
                    value: model.conditions.airspace.value?.summary ?? tileFallback(model.conditions.airspace.state),
                    lines: airspaceLines,
                    snapshot: model.conditions.airspace.lastUpdated,
                    state: model.conditions.airspace.state
                )
            }
        }
        .accessibilityIdentifier("home.conditions")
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
        var lines = ["Road \(access.road.label)"]
        if let window = access.windows.first, !window.isEmpty {
            lines.append(window)
        }
        return lines
    }

    private var airspaceLines: [String] {
        guard let detail = model.conditions.airspace.value?.notices.first?.detail, !detail.isEmpty else {
            return ["FAA TFR list"]
        }
        return [detail]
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

struct StatusPill: View {
    var status: LaunchStatus

    var body: some View {
        Text(status.pillText)
            .font(.system(size: 26, weight: .heavy))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(StatusStyle.color(for: status).opacity(0.18), in: Capsule())
            .overlay(Capsule().stroke(StatusStyle.color(for: status), lineWidth: 2))
            .foregroundStyle(StatusStyle.color(for: status))
            .accessibilityIdentifier("home.statusPill")
            .accessibilityLabel(status.pillText)
    }
}

struct StreamCard: View {
    var stream: StreamSource

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(stream.badge.rawValue)
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(stream.badge == .live ? Theme.go.opacity(0.2) : Color.white.opacity(0.12), in: Capsule())
                    .foregroundStyle(stream.badge == .live ? Theme.go : Theme.muted)
                Spacer()
            }
            Text(stream.title)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(stream.subtitle ?? providerLabel)
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 360, height: 136, alignment: .topLeading)
        .padding(6)
    }

    private var providerLabel: String {
        switch stream.provider {
        case .xBroadcast: return "Configured broadcast"
        case .publicPlaylist: return "Public playlist"
        case .nasaPlus: return "Official public HLS"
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.amber)
            Text(value)
                .font(.title3.weight(.semibold))
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.callout)
                    .foregroundStyle(Theme.muted)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(freshness)
                .font(.caption)
                .foregroundStyle(state == .staleFallback ? Theme.hold : Theme.muted)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifier).updated")
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 175, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var freshness: String {
        let label = Freshness.label(lastUpdated: snapshot, now: Date(), timeZone: StarbaseSite.timeZone)
        if state == .staleFallback { return "\(label) · cached" }
        return label
    }
}
