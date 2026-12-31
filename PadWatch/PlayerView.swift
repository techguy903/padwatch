import PadWatchCore
import SwiftUI

enum PlayerOverlay: Equatable {
    case switcher
    case hud
}

enum PlayerFocus: Hashable {
    case video
    case backup
    case home
    case stream(String)
    case pin
}

struct PlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @StateObject private var playback = PlaybackController()
    @FocusState private var focus: PlayerFocus?
    @State private var overlay: PlayerOverlay?
    @AppStorage("com.padwatch.miniHUDPinned") private var miniPinned = false
    @State private var hideHUD: Task<Void, Never>?
    @State private var showGestureHint = true
    @State private var hideHint: Task<Void, Never>?
    @State private var visibleFallbackNotice: StreamFallbackNotice?
    @State private var hideFallbackNotice: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerControllerView(player: playback.player)
                .ignoresSafeArea()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusable(overlay == nil && !isSlate)
                .focused($focus, equals: .video)
                .accessibilityIdentifier("player.video")
                .accessibilityLabel("Video player")

            if isSlate {
                fallbackSlate
            }
            if overlay == .switcher {
                streamSwitcher
            }
            if overlay == .hud {
                launchHUD
            }
            if miniPinned, overlay != .hud {
                miniHUD
            }
            if let notice = visibleFallbackNotice {
                fallbackNoticePill(notice)
            }
            if overlay == nil && showGestureHint {
                gestureHint
            }
        }
        .onPlayPauseCommand {
            playback.togglePlayPause()
        }
        .onAppear {
            playback.onFailed = { model.notePlaybackFailure() }
            playback.onEnded = { model.notePlaybackEnded() }
            playback.onStalled = { model.notePlaybackStalled() }
            syncPlayback()
            focus = isSlate ? .backup : .video
            fadeGestureHint()
            presentFallbackNotice(model.fallbackNotice)
        }
        .onDisappear {
            hideHUD?.cancel()
            hideHint?.cancel()
            hideFallbackNotice?.cancel()
            playback.stop()
        }
        .onChange(of: model.fallbackNotice) { _, notice in
            presentFallbackNotice(notice)
        }
        .onChange(of: overlay) { _, newOverlay in
            if newOverlay == nil {
                fadeGestureHint()
            } else {
                hideHint?.cancel()
                showGestureHint = false
            }
        }
        .onChange(of: model.machine.phase) { _, _ in
            syncPlayback()
            if overlay == nil {
                focus = isSlate ? .backup : .video
            }
        }
        .onMoveCommand { direction in
            guard overlay == nil else { return }
            switch direction {
            case .up:
                openSwitcher()
            case .down:
                openHUD()
            default:
                break
            }
        }
        .onExitCommand {
            if overlay != nil {
                closeOverlay()
            } else {
                dismiss()
            }
        }
    }

    private var isSlate: Bool {
        if case .countdownSlate = model.machine.phase { return true }
        return false
    }

    private var fallbackSlate: some View {
        VStack(spacing: 22) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(model.countdown.signText)
                    .font(.system(size: 50, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !model.countdown.digitsText.isEmpty {
                    Text(model.countdown.digitsText)
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("player.countdown")
            .accessibilityLabel(model.countdown.heroText)
            Text(slateReason)
                .font(.title3)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Text(statusLabel)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("player.nowPlaying")
            HStack(spacing: 18) {
                Button {
                    switchFromStandby()
                } label: {
                    Text(backupButtonTitle)
                        .font(.title2.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(minWidth: 300, minHeight: 68)
                }
                .liquidGlassProminentButton()
                .focused($focus, equals: .backup)
                .accessibilityIdentifier("player.switchToBackup")
                Button {
                    dismiss()
                } label: {
                    Text("Back to Home")
                        .font(.title2.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(minWidth: 280, minHeight: 68)
                }
                .liquidGlassSecondaryButton()
                .focused($focus, equals: .home)
                .accessibilityIdentifier("player.backToHome")
            }
        }
        .padding(48)
        .frame(maxWidth: 980)
        .liquidGlassCard(cornerRadius: 32)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.fallbackSlate")
    }

    private var streamSwitcher: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                Text("Streams")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.primaryText)
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        ForEach(model.streams) { stream in
                            Button {
                                model.activateStream(stream.id)
                                closeOverlay()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(stream.badge.rawValue)
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(stream.badge == .live ? Theme.go : Theme.muted)
                                    Text(stream.title)
                                        .font(.headline.weight(.semibold))
                                        .foregroundStyle(Theme.primaryText)
                                        .lineLimit(2)
                                }
                                .frame(width: 320, alignment: .leading)
                                .padding(.vertical, 6)
                            }
                            .liquidGlassSecondaryButton()
                            .focused($focus, equals: .stream(stream.id))
                            .accessibilityIdentifier("player.stream.\(stream.id)")
                        }
                    }
                    .padding(.vertical, 20)
                    .padding(.horizontal, 16)
                }
                .scrollClipDisabled()
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 28)
            .padding(.horizontal, TVOverscan.horizontal)
            .padding(.bottom, TVOverscan.vertical)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.switcher")
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var launchHUD: some View {
        VStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Launch HUD")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    Button {
                        miniPinned.toggle()
                    } label: {
                        Text(miniPinned ? "Unpin Mini HUD" : "Pin Mini HUD")
                            .font(.headline.weight(.semibold))
                    }
                    .liquidGlassSecondaryButton()
                    .focused($focus, equals: .pin)
                    .accessibilityIdentifier("player.pinMiniHUD")
                }
                HStack(spacing: 16) {
                    hudFact("Surface", model.conditions.surface.value?.temperatureLine ?? "Unavailable", model.conditions.surface)
                    hudFact("Winds", model.conditions.upperWinds.value?.surfaceLine ?? "Unavailable", model.conditions.upperWinds)
                    if model.launchSite.isStarbase {
                        hudFact("Beach", model.conditions.beachAccess.value?.summaryLine ?? "Unavailable", model.conditions.beachAccess)
                    } else {
                        hudFact(
                            "Pad",
                            LaunchSiteResolver.shortPadName(model.hero?.pad) ?? model.launchSite.displayName,
                            model.conditions.airspace
                        )
                    }
                    hudFact("Airspace", model.conditions.airspace.value?.summary ?? "Unavailable", model.conditions.airspace)
                }
            }
            .padding(28)
            .liquidGlassCard(cornerRadius: 28)
            .padding(.horizontal, TVOverscan.horizontal)
            .padding(.top, TVOverscan.vertical)
            Spacer()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.hud")
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var miniHUD: some View {
        VStack {
            HStack {
                Spacer()
                Text(miniLine)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .liquidGlassCapsule(tint: Theme.card)
                    .accessibilityIdentifier("player.miniHUD")
            }
            .padding(.horizontal, TVOverscan.horizontal)
            .padding(.top, TVOverscan.vertical)
            Spacer()
        }
    }

    private var gestureHint: some View {
        VStack {
            Spacer()
            Text("Swipe up for streams   ·   Swipe down for conditions   ·   Menu back")
                .font(.callout)
                .foregroundStyle(Color.white.opacity(0.78))
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.35), in: Capsule())
                .padding(.bottom, TVOverscan.vertical)
        }
    }

    /// Top-leading so the pinned conditions HUD on the trailing edge stays clear.
    /// The pill is not focusable and does not take Siri Remote input.
    private func fallbackNoticePill(_ notice: StreamFallbackNotice) -> some View {
        VStack {
            HStack {
                Text(notice.message)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .liquidGlassCapsule(tint: Theme.card)
                    .accessibilityIdentifier("player.fallbackNotice")
                    .accessibilityLabel(notice.message)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, TVOverscan.horizontal)
            .padding(.top, TVOverscan.vertical)
            Spacer()
        }
        .allowsHitTesting(false)
        .focusable(false)
        .transition(.opacity)
    }

    private var statusLabel: String {
        PlayerStatusCopy.label(phase: model.machine.phase, title: model.machine.current?.title)
    }

    private var backupButtonTitle: String {
        PlayerStatusCopy.backupButtonTitle(liveFallbackTitle: model.machine.liveFallback?.title)
    }

    private func switchFromStandby() {
        if let fallback = model.machine.liveFallback {
            model.activateStream(fallback.id)
        } else {
            model.switchToBackup()
        }
    }

    private var slateReason: String {
        guard case .countdownSlate(let reason) = model.machine.phase else {
            return "Standing by"
        }
        switch reason {
        case .noLiveStream:
            return "This stream is not live yet. The countdown stays on screen."
        case .playbackFailed:
            return "The stream dropped. Pick a backup or wait for the next source."
        case .playbackEnded:
            return "Playback ended. The countdown stays on screen."
        }
    }

    private var miniLine: String {
        let temp = model.conditions.surface.value?.temperatureLine ?? "Surface —"
        let wind = model.conditions.upperWinds.value?.surfaceLine ?? "Wind —"
        let air = model.conditions.airspace.value?.summary ?? "Airspace —"
        if model.launchSite.isStarbase {
            let beach = model.conditions.beachAccess.value?.beach.label ?? "Beach —"
            return "\(temp)  ·  \(wind)  ·  Beach \(beach)  ·  \(air)"
        }
        let pad = LaunchSiteResolver.shortPadName(model.hero?.pad) ?? model.launchSite.shortName
        return "\(temp)  ·  \(wind)  ·  \(pad)  ·  \(air)"
    }

    private func hudFact<Value: Equatable & Sendable>(_ title: String, _ value: String, _ snapshot: FeedSnapshot<Value>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.headline)
                .foregroundStyle(Theme.primaryText)
                .lineLimit(3)
            Text(Freshness.label(lastUpdated: snapshot.lastUpdated, now: Date(), timeZone: .autoupdatingCurrent))
                .font(.caption)
                .foregroundStyle(Theme.quiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func presentFallbackNotice(_ notice: StreamFallbackNotice?) {
        hideFallbackNotice?.cancel()
        guard let notice else {
            withAnimation(.easeOut(duration: 0.25)) {
                visibleFallbackNotice = nil
            }
            return
        }
        withAnimation(.easeIn(duration: 0.2)) {
            visibleFallbackNotice = notice
        }
        hideFallbackNotice = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                visibleFallbackNotice = nil
            }
            model.clearFallbackNotice()
        }
    }

    private func fadeGestureHint() {
        hideHint?.cancel()
        showGestureHint = true
        hideHint = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            showGestureHint = false
        }
    }

    private func openSwitcher() {
        hideHUD?.cancel()
        overlay = .switcher
        focus = .stream(model.machine.current?.id ?? model.streams.first?.id ?? "")
    }

    private func openHUD() {
        overlay = .hud
        focus = .pin
        hideHUD?.cancel()
        hideHUD = Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            guard !Task.isCancelled else { return }
            if overlay == .hud {
                closeOverlay()
            }
        }
    }

    private func closeOverlay() {
        hideHUD?.cancel()
        overlay = nil
        focus = isSlate ? .backup : .video
    }

    private func syncPlayback() {
        switch model.machine.phase {
        case .liveHLS(let source):
            if let url = StreamURLPolicy.directHLS(source.hlsURL) {
                playback.play(url)
            } else {
                playback.stop()
            }
        case .replayOrStandby(let source):
            let url = StreamURLPolicy.directHLS(source.standbyURL) ?? StreamURLPolicy.directHLS(source.hlsURL)
            if let url {
                playback.play(url)
            } else {
                playback.stop()
            }
        case .countdownSlate:
            playback.stop()
        }
    }
}
