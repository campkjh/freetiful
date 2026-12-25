import AVFoundation
import SwiftUI

/// 웨딩홀 목록 맨 위 — 빌라드지디 안양 영상 특집(웹 VilladegdHero). 화면을 꽉 채우고 그 아래로 목록이 이어진다
struct PartnerVilladegd: View {
    let height: CGFloat
    private static let store = "https://jnhwlzeyberhyv7s.public.blob.vercel-storage.com/villadegd/"
    @Environment(\.ftScreen) private var screen
    @Environment(\.scenePhase) private var phase
    @State private var seen = true

    var body: some View {
        Color.black
            .overlay { PartnerLoopVideo(src: Self.store + "villadegd-hero.mp4", playing: seen && phase == .active && screen?.isVisible ?? true) }
            .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.4), location: 0), .init(color: .black.opacity(0.15), location: 0.5), .init(color: .black.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) { words }
            .frame(height: height)
            .clipped()
            .onScrollVisibilityChange(threshold: 0.05) { seen = $0 }
            .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            FTImage(Self.store + "villadegd-logo-white.png", side: 220, fit: .fit, placeholder: .clear)
                .frame(width: 220, height: 34, alignment: .leading)
                .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                .padding(.bottom, 16)
                .accessibilityLabel("빌라드지디 안양")
                .ftRise(0.05)
            Text("빛과 웨딩이 어우러지다").ft(26, .bold, .white, lh: 1.25, ls: -0.5).shadow(color: .black.opacity(0.5), radius: 4, y: 2).ftRise(0.1)
            Text("최초 미디어아트 웨딩, 신랑신부의 스토리를 빛으로 담는 안양 빌라드지디").ft(14, .regular, .white.opacity(0.85), lh: 1.375).fixedSize(horizontal: false, vertical: true).padding(.top, 6).ftRise(0.15)
            HStack(spacing: 4) {
                FTIcon("ic-PinLocation", 13, .white.opacity(0.65))
                Text("경기 안양시 동안구 관악대로 254 · 031-382-3838").ft(12, .regular, .white.opacity(0.65), ls: -0.1)
            }
            .padding(.top, 8)
            .ftRise(0.2)
            FTFlow(gap: 6, lineGap: 6) {
                ForEach(["미디어아트 웨딩", "커스터마이징 웨딩", "하우스 웨딩"], id: \.self) { tag in
                    Text(tag).ft(12, .semibold, .white, ls: -0.1)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.6) }
                        .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                }
            }
            .padding(.top, 16)
            .ftRise(0.25)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 36)
        .frame(maxWidth: 640, alignment: .leading)
    }
}

/// 소리 없이 되풀이되는 배경 영상 — 안 보이면 멈춘다. 듣던 음악을 끊지 않는다
struct PartnerLoopVideo: UIViewRepresentable {
    let src: String
    let playing: Bool

    func makeUIView(context: Context) -> Host { Host(src) }
    func updateUIView(_ v: Host, context: Context) { playing ? v.player.play() : v.player.pause() }
    static func dismantleUIView(_ v: Host, coordinator: ()) { v.player.pause(); v.loop?.disableLooping(); v.player.removeAllItems() }

    final class Host: UIView {
        let player = AVQueuePlayer()
        private(set) var loop: AVPlayerLooper?
        private var ready: NSKeyValueObservation?
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        init(_ src: String) {
            super.init(frame: .zero)
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            if let url = URL(string: src) { loop = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)) }
            guard let layer = layer as? AVPlayerLayer else { return }
            layer.player = player
            layer.videoGravity = .resizeAspectFill
            // 첫 그림이 준비되면 검은 바탕에서 스르르
            alpha = 0
            ready = layer.observe(\.isReadyForDisplay, options: [.new, .initial]) { [weak self] layer, _ in
                guard layer.isReadyForDisplay else { return }
                DispatchQueue.main.async { UIView.animate(withDuration: 0.5) { self?.alpha = 1 } }
            }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    }
}
