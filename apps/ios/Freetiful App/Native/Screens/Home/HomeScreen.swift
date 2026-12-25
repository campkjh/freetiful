import SwiftUI

/// 홈 — 웹 (main)/main 과 같은 배치. 위 네 칸(전체 · 남성 · 여성 · 외국어)은 손가락을 따라 옆으로 넘어간다
struct HomeScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @Environment(\.scenePhase) private var phase
    @State private var store = HomeStore.shared
    @State private var entry = HomeEntry()
    @State private var tab: HomeTab = .all
    @State private var reviews: FTPro?

    var body: some View {
        GeometryReader { box in
            let safe = box.safeAreaInsets
            ZStack(alignment: .top) {
                FTPager(ids: HomeTab.allCases, selection: $tab) { item in
                    switch item {
                    case .all: HomeAll(store: store, safe: safe, quietBubble: entry.hinting)
                    default: HomeProList(tab: item, safe: safe, onReviews: { reviews = $0 }, onAll: { withAnimation(.ftSnappy) { tab = .all } })
                    }
                }
                .ignoresSafeArea(.container, edges: .vertical)
                HomeHeader(tab: $tab, buttons: !(screen?.barInRail ?? false), dot: FTBadges.shared.bell > 0,
                           onBell: { nav.push("/notifications") }, onSearch: { nav.push("/search") })
            }
            .background { HomeBizPull(enabled: tab == .all) }
        }
        .background(Color.white.ignoresSafeArea())
        .ftSheet(item: $reviews, large: true) { FTProReviewsSheet(pro: $0) }
        .ftBar(style: .hidden, items: [.bell(dot: FTBadges.shared.bell > 0) { nav.push("/notifications") }, .search { nav.push("/search") }])
        .task {
            entry.begin(screen: screen)
            await store.load()
        }
        .task(id: screen?.isVisible) {
            // 보이는 동안 가끔 새로 — 관리자가 순서를 바꾸거나 새 사회자가 들어오면 저절로
            while !Task.isCancelled, screen?.isVisible == true {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled, phase == .active { await store.load(force: true) }
            }
        }
        .onChange(of: phase) { _, next in if next == .active { Task { await store.load() } } }
        .onChange(of: tab) { _, next in if next != .all { Task { await FTPro.feed.load(fresh: 60) } } }
    }
}

// MARK: - 머리줄(로고 · 네 칸 · 종 · 돋보기)

struct HomeHeader: View {
    static let height: CGFloat = 64
    @Binding var tab: HomeTab
    /// 듀오 기둥에 단추가 가 있으면 숨긴다
    let buttons: Bool
    let dot: Bool
    let onBell: () -> Void
    let onSearch: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button { FTHaptic.tap(); withAnimation(.ftSnappy) { tab = .all } } label: {
                Image("web-logo-freetiful-wordmark").resizable().scaledToFit().frame(height: 24)
            }
            .buttonStyle(FTPress())
            .accessibilityLabel("프리티풀 홈")
            tabs
            if buttons {
                button("ic-HeaderBell", "알림", dot: dot, onBell)
                button("ic-HeaderSearch", "검색", onSearch)
            }
        }
        .frame(height: 42)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .padding(.leading, 10)
        .padding(.trailing, buttons ? 6 : 10)
        .background(Color.white.ignoresSafeArea(edges: [.top, .horizontal]))
        .animation(.easeOut(duration: 0.2), value: buttons)
    }

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(HomeTab.allCases) { item in
                        Button {
                            guard item != tab else { return }
                            FTHaptic.select()
                            withAnimation(.ftSnappy) { tab = item }
                        } label: {
                            Text(item.title).ft(16, tab == item ? .bold : .semibold, tab == item ? .ftInk : .ftMute, ls: -0.4)
                                .frame(height: 42).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(item)
                        .accessibilityAddTraits(tab == item ? .isSelected : [])
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 48)
            }
            .overlay(alignment: .trailing) {
                LinearGradient(colors: [.white.opacity(0), .white], startPoint: .leading, endPoint: .trailing).frame(width: 48).allowsHitTesting(false)
            }
            .overlay(alignment: .leading) {
                LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 14).allowsHitTesting(false)
            }
            .onChange(of: tab) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
        }
    }

    private func button(_ icon: String, _ label: String, dot: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            FTIcon(icon, 26)
                .overlay(alignment: .topTrailing) { if dot { Circle().fill(Color(ft: 0xEC6964)).frame(width: 7, height: 7).offset(x: 1, y: 1) } }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.9))
        .accessibilityLabel(label)
        .accessibilityValue(dot ? "새 소식 있음" : "")
    }
}

// MARK: - 남성 · 여성 · 외국어 사회자 목록

private struct HomeProList: View {
    let tab: HomeTab
    let safe: EdgeInsets
    let onReviews: (FTPro) -> Void
    let onAll: () -> Void
    private var feed: FTResource<[FTPro]> { FTPro.feed }

    var body: some View {
        let list = tab.pick(feed.value ?? [])
        let columns = FTLayout.shared.isRoomy ? 2 : 1
        ScrollView {
            if feed.showsSkeleton {
                FTProFeedSkeleton(count: 4)
            } else if let error = feed.error, feed.value == nil {
                FTErrorView(message: error) { Task { await feed.load(force: true) } }.frame(minHeight: 420)
            } else if list.isEmpty {
                FTEmpty("사회자가 없습니다", "다른 탭에서 찾아보세요", icon: "ic-User").padding(.top, 120)
            } else if columns == 1 {
                LazyVStack(spacing: 0) { ForEach(list) { FTProFeedCard(pro: $0, onReviews: onReviews) } }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: columns), spacing: 0) {
                    ForEach(list) { FTProFeedCard(pro: $0, onReviews: onReviews) }
                }
            }
        }
        .contentMargins(.top, safe.top + HomeHeader.height, for: .scrollContent)
        .contentMargins(.bottom, safe.bottom + 72, for: .scrollContent)
        .refreshable { await feed.load(force: true) }
        .overlay(alignment: .bottom) {
            Button { FTHaptic.tap(); onAll() } label: {
                HStack(spacing: 5) {
                    FTIcon("lu-ArrowLeft", 15, .white)
                    Text("홈 전체").ft(13.5, .bold, .white)
                }
                .padding(.horizontal, 15).frame(height: 40)
                .ftGlass(Capsule(), tint: Color(ft: 0x191F28, 0.72), interactive: true)
            }
            .buttonStyle(FTPress(scale: 0.95))
            .padding(.bottom, safe.bottom + 14)
        }
        .task { await feed.load(fresh: 60) }
    }
}
