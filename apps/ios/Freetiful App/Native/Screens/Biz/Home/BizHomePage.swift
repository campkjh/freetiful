import SwiftUI

/// 비즈 탭 '홈' 칸(웹 /biz) — 장면 열 개 · 연혁 · 자료실 · 오시는길 · 바닥글을 위에서부터 쌓는다
struct BizHomePage: View {
    @Environment(\.bizTab) private var tab
    @Environment(\.ftScreen) private var screen
    @Environment(\.accessibilityReduceMotion) private var still
    /// 앱이 앞에 있나 — UIKit 이 담은 화면이라 scenePhase 는 오지 않는다(늘 background).
    /// 완전히 뒤로 갈 때까지 몇 초를 더 돌지 않게, 앞에서 물러나는 순간 멈춘다
    @State private var front = UIApplication.shared.applicationState != .background
    @State private var scroll = BizScroll()
    @State private var position = ScrollPosition(edge: .top)
    @State private var scrolled = false
    /// 몇 장면까지 붙였나 — 화면이 밀려 들어오는 동안은 첫 장면만 그린다
    @State private var ready = 1
    private static let count = 14

    var body: some View {
        let layout = FTLayout.shared
        VStack(spacing: 0) {
            BizHeader(scrolled: scrolled) { tab.select("home") }.zIndex(1)
            GeometryReader { g in
                let box = BizBox(w: g.size.width, h: g.size.height + g.safeAreaInsets.bottom, bottom: g.safeAreaInsets.bottom, rail: layout.railWidth)
                page(box)
                    .overlay(alignment: .leading) { if box.wide { BizDockMarks(scroll: scroll) } }
                    .environment(\.bizBox, box)
                    .onChange(of: box) { old, new in if old.w != new.w { keepPlace() } }
            }
        }
        .environment(\.bizScroll, scroll)
        .environment(\.bizAwake, tab.on && front && screen?.isVisible ?? true)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in front = false }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in front = true }
        .task {
            scroll.glide = { y, seconds in
                if still { position.scrollTo(y: y) } else { withAnimation(.ftOut(seconds)) { position.scrollTo(y: y) } }
            }
            try? await Task.sleep(for: .milliseconds(420))
            while ready < Self.count, !Task.isCancelled {
                ready += 1
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        .onChange(of: tab.toTop) { withAnimation(.ftOut(0.8)) { position.scrollTo(edge: .top) } }
    }

    private func page(_ box: BizBox) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // 웨딩홀 무대는 예약 장면 위에, 예약의 완료 알림은 행사 장면 위에 떠 있는다
                ForEach(0..<ready, id: \.self) { i in scene(i).bizAnchor("#\(i)").zIndex(i == 3 ? 2 : i == 4 ? 1 : 0) }
            }
            .frame(width: box.w)
            .coordinateSpace(.named(BizScroll.space))
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .onScrollGeometryChange(for: CGPoint.self) { CGPoint(x: $0.containerSize.height, y: $0.contentOffset.y + $0.contentInsets.top) } action: { _, v in
            scroll.move(y: v.y, view: v.x)
            if scrolled != (v.y > 4) { scrolled = v.y > 4 }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    @ViewBuilder private func scene(_ i: Int) -> some View {
        switch i {
        case 0: BizIntroScene()
        case 1: BizMatchScene()
        case 2: BizCareerScene()
        case 3: BizDoorScene()
        case 4: BizBookScene()
        case 5: BizEventsScene()
        case 6: BizScaleScene()
        case 7: BizClientsScene()
        case 8: BizStageScene()
        case 9: BizMomentsScene()
        case 10: BizHistoryScene()
        case 11: BizResourcesScene()
        case 12: BizLocationScene()
        default: BizFooterScene()
        }
    }

    /// 접고 펴면 배치가 통째로 바뀐다 — 보던 섹션의 같은 몫으로 돌려놓는다
    private func keepPlace() {
        guard let mark = scroll.mark() else { return }
        Task {
            for wait in [30, 120, 260] {
                try? await Task.sleep(for: .milliseconds(wait))
                if let y = scroll.place(of: mark) { position.scrollTo(y: y) }
            }
        }
    }
}
