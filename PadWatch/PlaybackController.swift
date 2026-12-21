import AVFoundation
import AVKit
import SwiftUI
import UIKit

@MainActor
final class PlaybackController: ObservableObject {
    let player = AVPlayer()
    var onFailed: (() -> Void)?
    var onEnded: (() -> Void)?

    private var currentURL: URL?
    private var didFailCurrent = false
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?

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
        let item = AVPlayerItem(url: url)
        observe(item)
        player.replaceCurrentItem(with: item)
        player.play()
    }

    func stop() {
        tearDownObservers()
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentURL = nil
        UIApplication.shared.isIdleTimerDisabled = false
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
        UIApplication.shared.isIdleTimerDisabled = false
        onFailed?()
    }

    private func tearDownObservers() {
        statusObservation?.invalidate()
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
            self.failObserver = nil
        }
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
