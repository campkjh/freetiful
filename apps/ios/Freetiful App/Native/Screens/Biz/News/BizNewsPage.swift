import SwiftUI

/// 비즈 뉴스·소식(비즈 탭 칸) — 웹 biz/news. 큰 제목 한 줄 + 거르기 칩 + 뉴스룸 카드
struct BizNewsPage: View {
    @Environment(\.bizTab) private var tab
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var scrolled = false
    @State private var position = ScrollPosition(edge: .top)
    @State private var filter = BizNews.filter
    /// 칩을 바꾼 뒤엔 기다림 없이 바로 차례 등장
    @State private var changed = false
    @Namespace private var pill

    var body: some View {
        let wide = BizWidth.wide, roomy = BizWidth.roomy
        let items = BizNews.items.filter { filter == "all" || $0.tag == filter }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(BizNewsCopy.title.now).ft(wide ? 60 : 34, .bold, .ftInk, lh: 1.3, ls: wide ? -2 : -1)
                    .bizSubRise(28).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, roomy ? 32 : 24).padding(.top, wide ? 64 : 36).padding(.bottom, wide ? 44 : 28)
                chips.padding(.bottom, wide ? 32 : 20)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: wide ? 24 : 20, alignment: .top), count: roomy ? 2 : 1), spacing: wide ? 24 : roomy ? 20 : 16) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, n in
                        FTNewsCard(art: n.cardArt, tag: n.tagName, date: n.date, title: n.title.now) { nav.push("/biz/news/\(n.id)", zoom: "biz-news-\(n.id)") }
                            .ftZoomSource("biz-news-\(n.id)", radius: 28)
                            .mySlide(i, from: changed ? 0.04 : 0.22, step: 0.05)
                    }
                }
                .padding(.horizontal, BizWidth.gutter)
                .id(filter)
            }
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
            BizPageFooter(current: "news")
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, on in scrolled = on }
        .onChange(of: tab.toTop) { withAnimation(.ftOut(0.5)) { position.scrollTo(edge: .top) } }
        .safeAreaInset(edge: .top, spacing: 0) { BizHeader(scrolled: scrolled) { tab.select("home") } }
        .onChange(of: screen?.isVisible, initial: true) { openPending() }
        .onChange(of: tab.on) { openPending() }
    }

    private var chips: some View {
        let wide = BizWidth.wide
        return ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BizNews.tags) { c in
                        let on = c.id == filter
                        Button {
                            guard !on else { return }
                            FTHaptic.select()
                            BizNews.filter = c.id
                            changed = true
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) { filter = c.id }
                            withAnimation(.ftOut(0.4)) { row.scrollTo(c.id, anchor: .center) }
                        } label: {
                            Text(c.label.now).ft(wide ? 16 : 15, .semibold, on ? .white : .ftInk3, ls: -0.2).lineLimit(1)
                                .padding(.horizontal, wide ? 18 : 14).frame(height: wide ? 42 : 38)
                                .background {
                                    Capsule().fill(Color.ftFill).opacity(on ? 0 : 1)
                                    if on { Capsule().fill(Color.ftInk).matchedGeometryEffect(id: "biz-news-chip", in: pill) }
                                }
                        }
                        .buttonStyle(FTPress(scale: 0.96))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(c.id)
                    }
                }
                .padding(.horizontal, BizWidth.gutter)
            }
            .scrollClipDisabled()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BizNewsCopy.filter.now)
        .modifier(BizNewsChipsIn())
    }

    /// 주소 #기사id 로 들어왔으면 목록이 자리 잡은 뒤 그 기사를 연다
    private func openPending() {
        guard tab.on, screen?.isVisible == true, let id = BizNews.pending else { return }
        BizNews.pending = nil
        nav.push("/biz/news/\(id)", zoom: "biz-news-\(id)")
    }
}

/// 칩 줄 — 큰 제목 바로 뒤에 아래에서 위로
private struct BizNewsChipsIn: ViewModifier {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(shown || still ? 1 : 0).offset(y: shown || still ? 0 : 16)
            .onAppear { withAnimation(.mySoft(0.5).delay(0.14)) { shown = true } }
    }
}
