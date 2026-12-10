import AVFoundation
import Combine

@MainActor
final class PlayerEngine: ObservableObject {
    @Published private(set) var current: Song?
    @Published private(set) var isPlaying = false
    @Published private(set) var time: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var lyrics: [LyricLine] = []
    @Published var errorText: String?

    private let player = AVPlayer()
    private var progressTimer: Timer?

    init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)

        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.syncProgress()
            }
        }
    }

    deinit {
        progressTimer?.invalidate()
    }

    func play(_ song: Song, url: URL) {
        current = song
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
        time = 0
        duration = 0
        lyrics = []
    }

    func toggle() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: target)
        time = max(0, seconds)
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        current = nil
        time = 0
        duration = 0
    }

    private func syncProgress() {
        guard let item = player.currentItem else { return }
        time = player.currentTime().seconds
        let total = item.duration.seconds
        if total.isFinite && total > 0 {
            duration = total
        }
        if item.status == .failed {
            errorText = item.error?.localizedDescription ?? "播放失败"
            isPlaying = false
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}