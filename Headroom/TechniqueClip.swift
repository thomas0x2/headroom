import AVFoundation
import HeadroomKit
import SwiftUI

/// Loops one silent clip.
@MainActor @Observable
final class ClipPlayer {
    private(set) var isPlaying = false
    private(set) var time = 0.0
    var isSlow = false { didSet { if isPlaying { player.rate = rate } } }

    @ObservationIgnored let player = AVQueuePlayer()
    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var url: URL?
    private var rate: Float { isSlow ? 0.5 : 1 }

    init() {
        // Lets the lifter's music keep playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
    }

    func load(_ url: URL) {
        guard url != self.url else { return }
        self.url = url
        looper?.disableLooping()
        player.removeAllItems()
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        time = 0
        if isPlaying { player.rate = rate }
    }

    func play() { isPlaying = true; player.rate = rate }
    func pause() { isPlaying = false; player.pause() }

    /// Follows the clip until the calling task ends, so that the cue matches the movement.
    func followTime() async {
        while !Task.isCancelled {
            let seconds = player.currentTime().seconds
            if seconds.isFinite { time = seconds }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

private struct ClipLayer: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        let layer = view.layer as! AVPlayerLayer
        layer.player = player
        layer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {}
}

/// The clips have a light background of their own, in dark mode too.
private let clipBackground = Color(red: 235 / 255, green: 238 / 255, blue: 241 / 255)

/// The small looping clip on a workout card.
struct ClipThumbnail: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let url: URL
    @State private var clip = ClipPlayer()
    @State private var isVisible = false

    var body: some View {
        ClipLayer(player: clip.player)
            .background(clipBackground)
            .clipShape(.rect(cornerRadius: 10))
            .allowsHitTesting(false)
            .onAppear { clip.load(url) }
            .onChange(of: url) { clip.load(url) }
            .onScrollVisibilityChange(threshold: 0.1) { isVisible = $0 }
            .onChange(of: isVisible && scenePhase == .active && !reduceMotion, initial: true) { _, plays in
                if plays { clip.play() } else { clip.pause() }
            }
            .onDisappear { clip.pause() }
    }
}

/// The large clip, with a choice of view, a pause button, slow motion and a cue that follows the movement.
struct TechniquePlayer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let clips: [TechniqueFiles.Clip]
    let technique: Technique?
    @State private var clip = ClipPlayer()
    @State private var chosen: TechniqueFiles.Clip?

    var body: some View {
        let current = chosen ?? clips[0]
        VStack(alignment: .leading, spacing: 12) {
            ClipLayer(player: clip.player)
                .background(clipBackground)
                .aspectRatio(4 / 3, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 14))
                .accessibilityElement()
                .accessibilityLabel("Animation, \(current.name.lowercased()) view")
            if let cue = technique?.cue(at: clip.time) {
                Text(cue).font(.headline).accessibilityHidden(true)
            }
            HStack(spacing: 10) {
                if clips.count > 1 {
                    Picker("View", selection: Binding(get: { current }, set: { chosen = $0 })) {
                        ForEach(clips, id: \.self) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } else {
                    Spacer()
                }
                control(clip.isPlaying ? "Pause" : "Play", icon: clip.isPlaying ? "pause.fill" : "play.fill", isOn: false) {
                    if clip.isPlaying { clip.pause() } else { clip.play() }
                }
                control("Slow motion", icon: "tortoise.fill", isOn: clip.isSlow) { clip.isSlow.toggle() }
                    .accessibilityAddTraits(clip.isSlow ? .isSelected : [])
            }
        }
        .onAppear {
            clip.load(current.url)
            if !reduceMotion { clip.play() }
        }
        .onChange(of: current) { clip.load(current.url) }
        .onChange(of: scenePhase) { if scenePhase != .active { clip.pause() } }
        .onDisappear { clip.pause() }
        .task { await clip.followTime() }
    }

    private func control(_ label: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 48, height: 44)
                .foregroundStyle(isOn ? Color.onBlue : .plateBlue)
                .background(isOn ? Color.plateBlue : .surface, in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
