import SwiftUI

/// 비즈 묶음의 뿌리 — 아래 탭 네 칸 가운데 홈 · 뉴스·소식 · 기업소개는 이 화면 안에서 갈아 끼우고(본 화면은 그대로 남는다),
/// '비즈문의'는 상담 채팅을 위로 민다. ← 는 비즈 묶음을 한 번에 나간다
struct BizTabsScreen: View {
    /// home · news · company
    @State private var tab: String
    @State private var seen: Set<String>
    /// 지금 칸을 다시 누르면 그 칸만 1씩 는다 — 화면은 이걸 보고 맨 위로(칸을 옮겨 다니는 것으로는 바뀌지 않는다)
    @State private var toTop: [String: Int] = [:]
    @Environment(\.ftNav) private var nav

    init(_ tab: String) {
        _tab = State(initialValue: tab)
        _seen = State(initialValue: [tab])
    }

    private var items: [LiquidNavItem] {
        [LiquidNavItem(id: "home", title: bt("홈", "Home", "ホーム", "首页"), path: "/biz", iconAssetName: "nav-biz-home"),
         LiquidNavItem(id: "news", title: bt("뉴스·소식", "News", "ニュース", "新闻资讯"), path: "/biz/news", iconAssetName: "nav-biz-news"),
         LiquidNavItem(id: "inquiry", title: bt("비즈문의", "Biz inquiry", "ビズお問合せ", "企业咨询"), path: "/biz/inquiry", iconAssetName: "nav-biz-inquiry"),
         LiquidNavItem(id: "company", title: bt("기업소개", "About", "会社紹介", "公司介绍"), path: "/biz/ceo", iconAssetName: "nav-biz-company")]
    }

    var body: some View {
        ZStack {
            ForEach(["home", "news", "company"].filter(seen.contains), id: \.self) { id in
                page(id)
                    .opacity(id == tab ? 1 : 0)
                    .allowsHitTesting(id == tab)
                    .accessibilityHidden(id != tab)
                    .environment(\.bizTab, BizTabState(on: id == tab, toTop: toTop[id, default: 0], select: select))
            }
        }
        .background(Color.white.ignoresSafeArea())
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(style: .hidden)
        .ftDock("/biz", items, selected: tab, action: select)
    }

    @ViewBuilder private func page(_ id: String) -> some View {
        switch id {
        case "news": BizNewsPage()
        case "company": BizCompanyPage()
        default: BizHomePage()
        }
    }

    private func select(_ id: String) {
        if id == "inquiry" { nav.push("/biz/inquiry"); return }
        guard ["home", "news", "company"].contains(id) else { return }
        if id == tab { toTop[id, default: 0] += 1; return }
        FTHaptic.select()
        seen.insert(id)
        withAnimation(.easeOut(duration: 0.18)) { tab = id }
    }
}

/// 탭 칸 화면이 읽는 값 — 지금 보이는가(장면 · 영상은 이때만 돈다) · 맨 위로 · 다른 칸으로
struct BizTabState {
    var on = true
    var toTop = 0
    var select: (String) -> Void = { _ in }
}
extension EnvironmentValues { @Entry var bizTab = BizTabState() }
