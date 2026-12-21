import PadWatchCore
import SwiftUI

enum PlayerOverlay: Equatable {
    case switcher
    case hud
}

enum PlayerFocus: Hashable {
    case video
    case backup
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
            if overlay == nil {
                gestureHint
            }
        }
        .onAppear {
            playback.onFailed = { model.notePlaybackFailure() }
            playback.onEnded = { model.notePlaybackEnded() }
            syncPlayback()
            focus = isSlate ? .backup : .video
        }
        .onDisappear {
            hideHUD?.cancel()
            playback.stop()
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
            Text(model.countdown.signText)
                .font(.system(size: 76, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.amber)
            if !model.countdown.digitsText.isEmpty {
                Text(model.countdown.digitsText)
                    .font(.system(size: 68, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            Text(slateReason)
                .font(.title3)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Text(nowPlaying)
                .font(.title3.weight(.semibold))
                .accessibilityIdentifier("player.nowPlaying")
            Button {
                model.switchToBackup()
            } label: {
                Text("Switch to Backup")
                    .font(.title2.weight(.bold))
                    .frame(minWidth: 420, minHeight: 68)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.amber)
            .focused($focus, equals: .backup)
            .accessibilityIdentifier("player.switchToBackup")
        }
        .padding(48)
        .frame(maxWidth: 920)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.fallbackSlate")
    }

    private var streamSwitcher: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 16) {
                Text("Streams")
                    .font(.title2.weight(.bold))
                ForEach(model.streams) { stream in
                    Button {
                        model.activateStream(stream.id)
                        closeOverlay()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(stream.title)
                                    .font(.title3.weight(.semibold))
                                Text(stream.subtitle ?? "")
                                    .font(.callout)
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text(stream.badge.rawValue)
                                .font(.headline.weight(.heavy))
                        }
                        .padding(.horizontal, 8)
                    }
                    .buttonStyle(.card)
                    .focused($focus, equals: .stream(stream.id))
                    .accessibilityIdentifier("player.stream.\(stream.id)")
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial)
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
                    Text("Starbase Launch HUD")
                        .font(.title2.weight(.bold))
                    Spacer()
                    Button {
                        miniPinned.toggle()
                    } label: {
                        Text(miniPinned ? "Unpin Mini HUD" : "Pin Mini HUD")
                            .font(.headline.weight(.semibold))
                    }
                    .buttonStyle(.card)
                    .focused($focus, equals: .pin)
                    .accessibilityIdentifier("player.pinMiniHUD")
                }
                HStack(spacing: 16) {
                    hudFact("Surface", model.conditions.surface.value?.temperatureLine ?? "Unavailable", model.conditions.surface)
                    hudFact("Winds", model.conditions.upperWinds.value?.surfaceLine ?? "Unavailable", model.conditions.upperWinds)
                    hudFact("Beach", model.conditions.beachAccess.value?.summaryLine ?? "Unavailable", model.conditions.beachAccess)
                    hudFact("Airspace", model.conditions.airspace.value?.summary ?? "Unavailable", model.conditions.airspace)
                }
            }
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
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
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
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

    private var nowPlaying: String {
        let title = model.machine.current?.title ?? "No stream"
        return "Now playing: \(title)"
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
        let beach = model.conditions.beachAccess.value?.beach.label ?? "Beach —"
        let air = model.conditions.airspace.value?.summary ?? "Airspace —"
        return "\(temp)  ·  \(wind)  ·  Beach \(beach)  ·  \(air)"
    }

    private func hudFact<Value: Equatable & Sendable>(_ title: String, _ value: String, _ snapshot: FeedSnapshot<Value>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.amber)
            Text(value)
                .font(.headline)
                .lineLimit(3)
            Text(Freshness.label(lastUpdated: snapshot.lastUpdated, now: Date(), timeZone: StarbaseSite.timeZone))
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
