import AVFoundation
import SwiftUI

/// 소리 없이 되풀이되는 배경 영상 하나 — freetiful.com 에서 흘려 받는다. 보일 때만 돈다.
/// 두 칸(첫 화면 · 채팅 카드)이 한 영상을 나눠 쓰므로 재생기는 바깥에 두고, 화면에는 BizFilmView 를 붙인다
@MainActor
final class BizFilm {
    private lazy var player: AVQueuePlayer = {
        let p = AVQueuePlayer()
        p.isMuted = true
        p.allowsExternalPlayback = false
        p.preventsDisplaySleepDuringVideoPlayback = false
        return p
    }()
    private var looper: AVPlayerLooper?
    private var src = ""
    private var playing = false
    /// 지금 이 재생기를 보여 주는 칸
    private weak var screen: AVPlayerLayer?

    /// 웹 주소(/images/…) — 바뀌면 보던 시각에서 이어 간다
    func load(_ path: String) {
        guard path != src, let url = URL(string: FTAPI.webBase + path) else { return }
        let at = src.isEmpty ? CMTime.zero : player.currentTime()
        src = path
        looper?.disableLooping()
        player.removeAllItems()
        let item = AVPlayerItem(asset: AVURLAsset(url: url))
        item.preferredForwardBufferDuration = 6
        looper = AVPlayerLooper(player: player, templateItem: item)
        if at.seconds > 0.1 { player.seek(to: at, toleranceBefore: .zero, toleranceAfter: .positiveInfinity) }
        if playing { player.play() }
    }
    func play(_ on: Bool, restart: Bool = false) {
        if restart, !src.isEmpty { player.seek(to: .zero) }
        guard on != playing else { return }
        playing = on
        guard on else { player.pause(); return }
        Task { await Self.mix(); if playing { player.play() } }
    }
    /// 듣던 음악이 끊기지 않게 — 시스템에 물어보는 느린 일이라 화면 그리는 줄 밖에서 한다(스크롤이 멈칫했다)
    private nonisolated static func mix() async { try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers) }
    fileprivate func attach(_ layer: AVPlayerLayer) {
        guard screen !== layer else { return }
        screen?.player = nil
        layer.player = player
        screen = layer
    }
    fileprivate func detach(_ layer: AVPlayerLayer) {
        guard screen === layer else { return }
        layer.player = nil
        screen = nil
    }
}

/// 영상이 비치는 칸 — own 인 동안만 재생기를 붙인다. 영상이 오기 전에는 투명해서 밑의 포스터가 보인다
struct BizFilmView: UIViewRepresentable {
    let film: BizFilm
    var own = true
    func makeUIView(context: Context) -> Pane { let v = Pane(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Pane, context: Context) { if own { film.attach(v.screen) } else { film.detach(v.screen) } }
    static func dismantleUIView(_ v: Pane, coordinator: ()) { v.screen.player = nil }
    final class Pane: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var screen: AVPlayerLayer { layer as! AVPlayerLayer }
        override init(frame: CGRect) { super.init(frame: frame); screen.videoGravity = .resizeAspectFill }
        required init?(coder: NSCoder) { nil }
    }
}

/// 포스터 + 영상(웹 object-fit: cover · object-position). ratio = 영상 가로/세로
struct BizFilmBox: View {
    let film: BizFilm
    let poster: String?
    let ratio: CGFloat
    var anchor: UnitPoint = .center
    var own = true
    var side: CGFloat = 720
    var load: Bool?
    var body: some View {
        GeometryReader { g in
            let s = BizPicture.cover(CGSize(width: ratio, height: 1), g.size)
            ZStack {
                if let poster { BizPicture(name: poster, side: side, load: load) }
                BizFilmView(film: film, own: own)
            }
            .frame(width: s.width, height: s.height)
            .offset(x: (g.size.width - s.width) * anchor.x, y: (g.size.height - s.height) * anchor.y)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
