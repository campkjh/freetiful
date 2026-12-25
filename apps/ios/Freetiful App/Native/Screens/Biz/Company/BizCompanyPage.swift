import SwiftUI

/// 비즈 탭 '기업소개' 칸(웹 /biz/ceo) — 첫 장면 · 인사말 · 경영 철학 · 이사진 · 조직도 · 맺음 · 밤하늘 바닥글
struct BizCompanyPage: View {
    @Environment(\.bizTab) private var tab
    @Environment(\.ftScreen) private var screen
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var position = ScrollPosition(edge: .top)
    @State private var place = BizCeoPlace()
    @State private var scrolled = false
    /// 듀오 기둥의 시계 뒤로 밤 장면이 왔는가(맺음 · 바닥글 / 넓은 첫 장면) — 그때만 시계를 흰 글자로
    @State private var night = false
    @State private var stage = false
    /// 몇 장면까지 붙였나 — 화면이 밀려 들어오는 동안은 첫 장면만 그린다
    @State private var ready = 1
    private static let count = 7

    var body: some View {
        VStack(spacing: 0) {
            BizHeader(scrolled: scrolled) { tab.select("home") }.zIndex(1)
            GeometryReader { g in
                let box = BizCeoBox(w: g.size.width, h: g.size.height + g.safeAreaInsets.bottom, bottom: g.safeAreaInsets.bottom)
                page.environment(\.ceoBox, box).onChange(of: box.w) { _, w in keep(w) }
            }
        }
        .environment(\.ceoAwake, tab.on && phase == .active && screen?.isVisible ?? true)
        .environment(\.ceoScroll, place.scroll)
        .environment(\.ceoNight, place.tell)
        .task {
            place.stage = { stage = $0 }
            place.go = { y, seconds in
                if still || seconds == 0 { position.scrollTo(y: y) } else { withAnimation(.ftOut(seconds)) { position.scrollTo(y: y) } }
            }
            try? await Task.sleep(for: .milliseconds(420))
            while ready < Self.count, !Task.isCancelled {
                ready += 1
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
        .onChange(of: tab.toTop) { withAnimation(.ftOut(0.8)) { position.scrollTo(edge: .top) } }
        .onChange(of: (night || stage) && tab.on && FTLayout.shared.hasRail) { _, on in screen?.bar.lightStatusBar = on }
    }

    private var page: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<ready, id: \.self) { i in
                    scene(i).onGeometryChange(for: CGRect.self) { $0.frame(in: .named("ceo")) } action: { place.frames[i] = $0 }
                }
            }
            .frame(maxWidth: .infinity)
            .coordinateSpace(.named("ceo"))
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .onScrollGeometryChange(for: CGPoint.self) { CGPoint(x: $0.containerSize.width, y: $0.contentOffset.y + $0.contentInsets.top) } action: { _, v in
            place.move(v.y, width: v.x)
            if scrolled != (v.y > 4) { scrolled = v.y > 4 }
            let dark = place.night(v.y)
            if night != dark { night = dark }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    @ViewBuilder private func scene(_ i: Int) -> some View {
        switch i {
        case 0: BizCeoHero()
        case 1: BizCeoLetter()
        case 2: BizCeoValues()
        case 3: BizCeoLeaders()
        case 4: BizCeoOrg()
        case 5: BizCeoClosing()
        default: BizNightFooter()
        }
    }

    /// 접고 펴면 배치가 통째로 바뀐다 — 보던 장면의 같은 몫으로 돌려놓는다
    private func keep(_ w: CGFloat) {
        let mark = place.mark
        Task {
            for wait in [30, 120, 260] {
                try? await Task.sleep(for: .milliseconds(wait))
                if let mark, let f = place.frames[mark.scene] { position.scrollTo(y: f.minY + f.height * mark.part) }
            }
            place.width = w
        }
    }
}

/// 지금 자리 — 매 프레임 바뀌므로 화면이 읽지 않는 곳에 둔다
@MainActor
private final class BizCeoPlace {
    var frames: [Int: CGRect] = [:]
    var width: CGFloat = 0
    var go: ((CGFloat, Double) -> Void)?
    private(set) var mark: (scene: Int, part: CGFloat)?
    private var y: CGFloat = 0
    /// 장면이 쓰는 손잡이 — 늘 같은 것이라 페이지가 굴러도 장면이 다시 그려지지 않는다
    private(set) lazy var scroll: (CGFloat, Double) -> Void = { [weak self] dy, seconds in
        guard let self else { return }
        go?(max(0, y + dy), seconds)
    }

    /// 시계 · 와이파이 높이(기둥 가림 영역 아래 끝에서 조금 위 — 머리줄 56 은 뺀다)에 남색이 닿았나
    func night(_ y: CGFloat) -> Bool {
        guard let first = frames[5]?.minY else { return false }
        return y + FTLayout.shared.railClear - 30 - 56 > first + 140
    }
    var stage: ((Bool) -> Void)?
    private(set) lazy var tell: (Bool) -> Void = { [weak self] in self?.stage?($0) }
    func move(_ y: CGFloat, width w: CGFloat) {
        self.y = y
        if width == 0 { width = w }
        // 접고 펴는 동안에는 흔들린 자리를 적지 않는다
        guard w == width, let hit = frames.first(where: { $0.value.minY <= y && y < $0.value.maxY }) else { return }
        mark = (hit.key, (y - hit.value.minY) / max(1, hit.value.height))
    }
}
