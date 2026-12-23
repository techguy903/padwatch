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
                HorizonGlow()
                    .ignoresSafeArea()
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
                .foregroundStyle(Theme.primaryText)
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
                    .foregroundStyle(Theme.primaryText)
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
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accent)
                    if !model.countdown.digitsText.isEmpty {
                        Text(model.countdown.digitsText)
                            .font(.system(size: 50, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.primaryText)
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
                    .foregroundStyle(Theme.primaryText)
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
            .liquidGlassSecondaryButton()
            .focused($focus, equals: .settings)
            .accessibilityIdentifier("home.settings")
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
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
        .liquidGlassProminentButton()
        .focused($focus, equals: .watchLive)
        .accessibilityIdentifier("home.watchLive")
    }

    private var streamsShelf: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Streams")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("home.streams")
            ScrollView(.horizontal) {
                HStack(spacing: 20) {
                    ForEach(model.streams) { stream in
                        Button {
                            openPlayer(from: .stream(stream.id))
                            model.activateStream(stream.id)
                        } label: {
                            StreamCard(stream: stream)
                        }
                        .liquidGlassProminentButton()
                        .focused($focus, equals: .stream(stream.id))
                        .accessibilityIdentifier("home.stream.\(stream.id)")
                        .accessibilityLabel("\(stream.title), \(stream.badge.rawValue)")
                    }
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 12)
            }
        }
    }

    private var conditionsStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Starbase Conditions")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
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
                    identifier: "home.condition.visibility",
                    title: "Visibility",
                    value: model.conditions.surface.value?.visibilityHeadline ?? tileFallback(model.conditions.surface.state),
                    lines: visibilityLines,
                    snapshot: model.conditions.surface.lastUpdated,
                    state: model.conditions.surface.state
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

struct StatusPill: View {
    var status: LaunchStatus

    var body: some View {
        Text(status.pillText)
            .font(.system(size: 26, weight: .heavy))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .foregroundStyle(StatusStyle.color(for: status))
            .liquidGlassCapsule(tint: StatusStyle.color(for: status))
            .accessibilityIdentifier("home.statusPill")
            .accessibilityLabel(status.pillText)
    }
}

struct StreamCard: View {
    var stream: StreamSource
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var isLive: Bool { stream.badge == .live }

    var body: some View {
        HStack(spacing: 12) {
            Text(stream.title)
                .font(.system(size: 28, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            HStack(spacing: 6) {
                Circle()
                    .fill(isLive ? Theme.liveDot : Color.white.opacity(0.45))
                    .frame(width: 8, height: 8)
                    .opacity(isLive && pulse && !reduceMotion ? 0.45 : 1)
                    .scaleEffect(isLive && pulse && !reduceMotion ? 0.86 : 1)
                Text(isLive ? "LIVE" : "STANDBY")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.72), in: Capsule())
        }
        .frame(minWidth: 320, minHeight: 72)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            Text(freshness)
                .font(.caption)
                .foregroundStyle(state == .staleFallback ? Theme.hold : Theme.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("\(identifier).updated")
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 175, alignment: .topLeading)
        .liquidGlassCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var freshness: String {
        let label = Freshness.label(lastUpdated: snapshot, now: Date(), timeZone: StarbaseSite.timeZone)
        if state == .staleFallback { return "\(label) · cached" }
        return label
    }
}
