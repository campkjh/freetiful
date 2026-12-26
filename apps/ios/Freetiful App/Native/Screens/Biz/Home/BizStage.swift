import AVKit
import SwiftUI

/// ⑪ 무대(웹 SceneStage) — 넓은 화면은 검은 모양이 자라 송년회 무대로 들어가는 고정 장면, 폰(움직임 줄이기 포함)은 검은 판 + 사진 카드 세 장
struct BizStageScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Group { if box.wide, !still { BizStageWide(act: act) } else { list } }.bizAnchor("dock-stage")
    }
    private func act(_ i: Int) { if i == 0 { BizVideo.show(BizCopy.Stage.fullVideo) } else { nav.push("/biz/inquiry") } }

    // MARK: 폰 배치

    private var list: some View {
        let wide = box.wide, size: CGFloat = wide ? 48 : 36
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(BizCopy.Stage.overlay.enumerated()), id: \.offset) { _, l in Text(BZ.keep(l.now)).ft(size, .bold, .white, lh: 1.28, ls: -0.02 * size) }
                }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                let row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(spacing: 60))
                row { ForEach(0..<3, id: \.self) { i in BizStageCard(index: i, narrow: wide) { act(i) } } }.padding(.top, wide ? 64 : 38)
            }
            .frame(maxWidth: 1140, alignment: .leading).frame(maxWidth: .infinity)
            .padding(.horizontal, wide ? 40 : 20).padding(.top, wide ? 160 : 120)
            .background { UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous).fill(.black).ftUnderRail() }
            .bizShade("stage")
            LinearGradient(stops: Self.band.map { .init(color: Color(ft: $0.0), location: $0.1) }, startPoint: .top, endPoint: .bottom).ftUnderRail().frame(height: 160)
        }
        // 앞 장면의 회색 위로 검은 판이 올라온다 — 위 모서리 밖이 회색
        .background { (wide ? Color.white : BizClientsScene.paper).ftUnderRail() }
    }
    /// 다음 장면(흰색)으로 — 검정 → 남색 → 흰색
    private static let band: [(UInt32, CGFloat)] = [(0x000000, 0.02), (0x050B1B, 0.06), (0x0F1C3C, 0.14), (0x182C51, 0.21), (0x1D3A66, 0.29), (0x29497A, 0.36), (0x3D5E93, 0.44), (0x5475A8, 0.51),
                                                    (0x6D8FBF, 0.59), (0x93AAD3, 0.66), (0xBCCBE8, 0.74), (0xDCE6F2, 0.81), (0xF5F6FB, 0.89), (0xFFFFFF, 0.96)]
}

private struct BizStageCard: View {
    let index: Int
    /// 세 칸으로 나란히 — 칩을 글 위에
    let narrow: Bool
    let act: () -> Void
    @Environment(\.bizBox) private var box
    private static let photos = ["biz-stage-01", "biz-stage-13", "biz-stage-51"]
    var body: some View {
        let b = BizCopy.Stage.blocks[index], row = narrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 26))
        BizInView(0.05, shift: 80) { on in
            VStack(alignment: .leading, spacing: 24) {
                BizPicture(name: Self.photos[index], side: box.w * 2, placeholder: Color(ft: 0x15171A)).aspectRatio(350 / 420, contentMode: .fit).clipShape(.rect(cornerRadius: 32, style: .continuous))
                row {
                    Text(b.label).ft(14, .medium, Color(ft: 0x888D97), lh: 1.6, ls: -0.14).fixedSize()
                        .padding(.horizontal, 12).frame(height: 36).overlay { Capsule().strokeBorder(Color(ft: 0xD3E0F3, 0.42), lineWidth: 1) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(b.title.now).ft(18, .bold, Color(ft: 0xDADFE9), lh: 1.48, ls: -0.36).accessibilityAddTraits(.isHeader)
                        Text(b.desc.now).ft(14, .regular, Color(ft: 0x888D97), lh: 1.6, ls: -0.28).padding(.top, 8)
                        BizPill(b.cta.now, .night, action: act).padding(.top, 28)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .bizRise(on, y: 80, .bizLift(0.45))
        }
    }
}

// MARK: - 전체 화면 영상

/// 검은 바탕 가운데 영상 한 편(웹 VideoOverlay) — ✕ · 바깥 누르기로 닫는다
@MainActor
enum BizVideo {
    private final class Host: UIHostingController<Screen> {
        override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    }
    static func show(_ path: String) {
        guard let top = FTNav.shared.top, !(top is Host), let url = URL(string: FTAPI.webBase + path) else { return }
        weak var shown: UIViewController?
        let host = Host(rootView: Screen(url: url) { shown?.dismiss(animated: false) })
        host.modalPresentationStyle = .overFullScreen
        host.modalPresentationCapturesStatusBarAppearance = true
        host.view.backgroundColor = .clear
        shown = host
        top.present(host, animated: false)
    }

    fileprivate struct Screen: View {
        let done: () -> Void
        @State private var player: AVPlayer
        @State private var on = false
        @Environment(\.accessibilityReduceMotion) private var still
        init(url: URL, done: @escaping () -> Void) { self.done = done; _player = State(initialValue: AVPlayer(url: url)) }
        var body: some View {
            GeometryReader { g in
                let w = min(1280, g.size.width - 48, max(200, g.size.height - 144) * 16 / 9)
                ZStack(alignment: .topTrailing) {
                    Color.black.opacity(0.92).ignoresSafeArea().onTapGesture(perform: close)
                    VideoPlayer(player: player).frame(width: w, height: w * 9 / 16).background(.black).clipShape(.rect(cornerRadius: 20, style: .continuous))
                        .scaleEffect(on || still ? 1 : 0.96).animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5), value: on)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button { FTHaptic.tap(); close() } label: {
                        BizGlyph(d: "M6 6l12 12M18 6 6 18", box: 24, size: 22, line: 2).frame(width: 48, height: 48).ftPhotoGlass(.white.opacity(0.12), in: .circle).contentShape(.circle)
                    }
                    .buttonStyle(FTPress()).padding(16).accessibilityLabel(BizCopy.Stage.close.now)
                }
            }
            .opacity(on ? 1 : 0)
            .accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.3)) { on = true }
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                player.play()
            }
        }
        private func close() {
            guard on else { return }
            player.pause()
            withAnimation(.easeInOut(duration: 0.24)) { on = false } completion: {
                done()
                // 듣던 음악이 이어지게 놓아 준다
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}
