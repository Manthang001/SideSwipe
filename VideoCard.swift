import AVFoundation
import Photos
import SwiftUI

/// Plays one video inside the viewer, starting as soon as it appears. No system player,
/// no separate screen: tap to pause or play, drag the bar to scrub.
final class VideoModel: ObservableObject {
    @Published var player: AVPlayer?
    @Published var isPlaying = false
    @Published var progress: Double = 0

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var requestID: PHImageRequestID?
    private var duration: Double = 0

    func load(_ asset: PHAsset) {
        unload()
        duration = asset.duration
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        requestID = PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { [weak self] item, _ in
            guard let item = item else { return }
            DispatchQueue.main.async { self?.start(with: item) }
        }
    }

    private func start(with item: AVPlayerItem) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)

        let p = AVPlayer(playerItem: item)
        player = p

        timeObserver = p.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self = self, self.duration > 0 else { return }
            let fraction = time.seconds / self.duration
            if fraction.isFinite { self.progress = min(max(fraction, 0), 1) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.isPlaying = false
            self?.progress = 1
        }

        p.play()
        isPlaying = true
    }

    func toggle() {
        guard let p = player else { return }
        if isPlaying {
            p.pause()
            isPlaying = false
        } else {
            if progress >= 0.99 {
                p.seek(to: .zero)
                progress = 0
            }
            p.play()
            isPlaying = true
        }
    }

    func seek(to fraction: Double) {
        guard let p = player, duration > 0 else { return }
        progress = fraction
        p.seek(
            to: CMTime(seconds: fraction * duration, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func unload() {
        if let id = requestID { PHImageManager.default().cancelImageRequest(id) }
        requestID = nil
        if let obs = timeObserver { player?.removeTimeObserver(obs) }
        timeObserver = nil
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs) }
        endObserver = nil
        player?.pause()
        player = nil
        isPlaying = false
        progress = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    deinit { unload() }
}

/// Bare video layer with no controls of its own.
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        view.playerLayer.player = player
    }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct VideoCard: View {
    let asset: PHAsset
    let posterSize: CGSize
    @StateObject private var model = VideoModel()

    var body: some View {
        ZStack {
            // Still frame shows right away while the video loads.
            AssetImageView(asset: asset, targetSize: posterSize)

            if let player = model.player {
                PlayerLayerView(player: player)
                    .allowsHitTesting(false)
            }

            if !model.isPlaying && model.player != nil {
                Image(systemName: "play.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white)
                    .frame(width: 68, height: 68)
                    .background(.black.opacity(0.4), in: Circle())
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.toggle() }
        .overlay(alignment: .bottom) { scrubber }
        .onAppear { model.load(asset) }
        .onDisappear { model.unload() }
    }

    private var scrubber: some View {
        HStack(spacing: 10) {
            Button { model.toggle() } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14))
                    .frame(width: 20)
            }
            Slider(
                value: Binding(get: { model.progress }, set: { model.seek(to: $0) }),
                in: 0...1
            )
            .tint(.primary)
            Text(Format.duration(asset.duration * model.progress))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .opacity(model.player == nil ? 0 : 1)
    }
}
