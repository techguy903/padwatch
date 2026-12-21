import AVFoundation
import AVKit
import PadWatchCore
import SwiftUI
import UIKit

@MainActor
final class PlaybackController: ObservableObject {
    let player = AVPlayer()
    var onFailed: (() -> Void)?
    var onEnded: (() -> Void)?
    var onStalled: (() -> Void)?

    private var currentURL: URL?
    private var didFailCurrent = false
    private var didStallCurrent = false
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var stallTask: Task<Void, Never>?

    func play(_ url: URL) {
        guard currentURL != url else {
            if player.timeControlStatus != .playing {
                player.play()
            }
            return
        }
        tearDownObservers()
        currentURL = url
        didFailCurrent = false
        didStallCurrent = false
        let item = AVPlayerItem(url: url)
        observe(item)
        observeTimeControl()
        player.replaceCurrentItem(with: item)
        player.play()
    }

    func togglePlayPause() {
        guard player.currentItem != nil else { return }
        if player.timeControlStatus == .playing {
            player.pause()
        } else {
            player.play()
        }
    }

    func stop() {
        tearDownObservers()
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentURL = nil
        allowIdleSleep()
    }

    private func observe(_ item: AVPlayerItem) {
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            Task { @MainActor in
                self?.handle(status: status)
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.allowIdleSleep()
                self?.onEnded?()
            }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.failOnce()
            }
        }
    }

    private func handle(status: AVPlayerItem.Status) {
        switch status {
        case .readyToPlay:
            UIApplication.shared.isIdleTimerDisabled = true
        case .failed:
            failOnce()
        default:
            break
        }
    }

    private func failOnce() {
        guard !didFailCurrent else { return }
        didFailCurrent = true
        disarmStallTimer()
        allowIdleSleep()
        onFailed?()
    }

    private func observeTimeControl() {
        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in
                self?.handleTimeControl(status)
            }
        }
    }

    private func handleTimeControl(_ status: AVPlayer.TimeControlStatus) {
        switch status {
        case .waitingToPlayAtSpecifiedRate:
            armStallTimer()
        case .playing, .paused:
            disarmStallTimer()
        @unknown default:
            disarmStallTimer()
        }
    }

    private func armStallTimer() {
        guard stallTask == nil, !didStallCurrent else { return }
        let timeout = RebufferWatch.timeout
        stallTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate else {
                self.stallTask = nil
                return
            }
            self.stallTask = nil
            self.stallOnce()
        }
    }

    private func disarmStallTimer() {
        stallTask?.cancel()
        stallTask = nil
    }

    private func stallOnce() {
        guard !didStallCurrent else { return }
        didStallCurrent = true
        disarmStallTimer()
        allowIdleSleep()
        onStalled?()
    }

    private func allowIdleSleep() {
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func tearDownObservers() {
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
        disarmStallTimer()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
            self.failObserver = nil
        }
        allowIdleSleep()
    }
}

struct PlayerControllerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = false
        controller.videoGravity = .resizeAspect
        controller.view.backgroundColor = .black
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}
