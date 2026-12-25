import Observation
import SwiftUI

/// 피드가 지금 보고 있는 것 — 접고 펴도, 다른 탭에 갔다 와도 그대로
@MainActor
@Observable
final class CommunityFeed {
    static let shared = CommunityFeed()
    enum Mine { case posts, comments }

    private(set) var filter = CommunityFilter()
    private(set) var mine: Mine?
    var searching = false
    var query = ""
    /// 피드 위 글쓰기 칸이 펼쳐졌나
    var composing = false
    /// 펼친 듀오의 오른쪽 칸에 열어 둔 글
    var reading: CommunityPost?
    /// 검색어를 치는 동안엔 앞 결과를 그대로 두고, 새 결과가 오면 바꾼다
    private var last = CommunityFilter()
    private var store: CommunityStore { .shared }

    var group: CommunityGroup? { store.group(filter.group) }
    var major: CommunityGroup? { store.major(of: filter.group) }
    /// 내 글 · 내 댓글 거르기는 전체 카테고리 · 검색 없을 때만
    var activeMine: Mine? { filter.group.isEmpty && filter.query.isEmpty ? mine : nil }
    var sortTitle: String {
        switch activeMine {
        case .posts: "내가 쓴 글"
        case .comments: "내가 쓴 댓글"
        case nil: filter.popular ? "인기순" : "최신순"
        }
    }

    func pick(_ id: String) {
        guard id != filter.group else { return }
        FTHaptic.select()
        filter.group = id
        filter.tag = ""
    }
    func pick(tag id: String) { FTHaptic.select(); filter.tag = filter.tag == id ? "" : id }
    func sort(popular: Bool) { FTHaptic.select(); filter.popular = popular; mine = nil }
    func choose(_ next: Mine) { FTHaptic.select(); mine = next; Task { await store.loadMyComments() } }
    func toggleSearch() {
        withAnimation(.ftSlide(0.34)) { searching.toggle(); if !searching { query = "" } }
    }
    func applyQuery() async {
        let next = CommunityText.trim(query)
        guard next != filter.query else { return }
        if !next.isEmpty { do { try await Task.sleep(for: .seconds(0.3)) } catch { return } }
        filter.query = next
    }
    func load(fresh: TimeInterval = 0) async {
        let f = filter
        await store.load(f, fresh: fresh)
        if store.lists[f] != nil { last = f }
        if mine == .comments { await store.loadMyComments(force: true) }
    }

    /// nil = 아직 못 받음(뼈대)
    var posts: [CommunityPost]? {
        guard let list = store.lists[filter] ?? (filter.query.isEmpty && last.query.isEmpty ? nil : store.lists[last]) else { return nil }
        switch activeMine {
        case .posts:
            let me = FTSession.shared.user?.id ?? ""
            return list.filter { !me.isEmpty && $0.userId == me }
        case .comments: return list.filter { store.myComments?[$0.id] != nil }
        case nil: return list
        }
    }
    var emptyText: String {
        if activeMine != nil, !FTSession.shared.isLoggedIn { return "로그인하면 내 글과 댓글을 모아볼 수 있어요." }
        switch activeMine {
        case .posts: return "내가 쓴 글이 아직 없어요."
        case .comments: return store.myComments == nil ? "불러오는 중이에요." : "댓글을 남긴 글이 아직 없어요."
        case nil: return "아직 게시글이 없습니다."
        }
    }
}

/// 웨딩숲 — 토스 커뮤니티식 피드. 펼친 듀오는 왼쪽에 카테고리 · 실시간 인기글, 오른쪽에 피드(웹 PC 배치)
struct CommunityScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @Environment(\.scenePhase) private var phase
    @State private var feed = CommunityFeed.shared
    @State private var comments: CommunityPost?
    @State private var stuck = false
    @State private var filterHeight: CGFloat = 0
    @State private var entrance = CommunityEntrance()
    private var store: CommunityStore { .shared }
    private var wide: Bool { FTLayout.shared.isWide }
    /// 왼쪽에 카테고리 칸이 서 있나(글을 열면 그 자리를 글이 쓴다)
    private var sided: Bool { wide && feed.reading == nil }
    private struct LoadKey: Hashable { let filter: CommunityFilter; let generation: Int; let visible: Bool }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if sided { side.transition(.move(edge: .leading).combined(with: .opacity)) }
            list
            if wide, let post = feed.reading {
                ZStack { CommunityPanel(post: post) { read(nil) }.id(post.id).transition(.opacity) }
                    .frame(width: max(420, FTLayout.shared.width * 0.54))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Color.white.ignoresSafeArea())
        .onChange(of: wide) { _, now in
            // 접으면 읽던 글을 상세 화면으로 이어 본다(쓰던 댓글도 그대로)
            guard !now, let post = feed.reading else { return }
            DispatchQueue.main.async { FTNav.shared.push(post.path, seed: post, animated: false); feed.reading = nil }
        }
        .ftBar(style: .hidden, items: [searchItem])
        .task(id: LoadKey(filter: feed.filter, generation: store.generation, visible: screen?.isVisible ?? true)) {
            guard screen?.isVisible ?? true else { return }
            await feed.load(fresh: 20)
        }
        .task(id: store.generation) {
            async let a: Void = store.loadGroups()
            async let b: Void = CommunityMe.shared.load(force: true)
            _ = await (a, b)
        }
        .task(id: feed.query) { await feed.applyQuery() }
        .onChange(of: phase) { _, next in if next == .active, screen?.isVisible == true { Task { await feed.load(fresh: 60) } } }
        .sheet(item: $comments) { CommunityCommentSheet(post: $0) }
    }

    private var searchItem: FTBarItem {
        FTBarItem("search", feed.searching ? .symbol("xmark") : .icon("ic-HeaderSearch"), feed.searching ? "검색 닫기" : "웨딩숲 검색") { feed.toggleSearch() }
    }

    // MARK: 가운데 목록

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: feed.composing ? [] : [.sectionHeaders]) {
                    Color.clear.frame(height: 0).id("top")
                    if let major = feed.major {
                        CommunityFilterBar(major: major, feed: feed, showsSubs: !sided)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { filterHeight = $0 }
                            .transition(.opacity)
                    }
                    Section {
                        sortBar.communityEnter(entrance, 0.38)
                        rows
                    } header: {
                        composer(proxy)
                    }
                }
                .padding(.horizontal, FT.gutter)
                .padding(.bottom, 24)
                .animation(.ftSnappy, value: feed.major?.id)
            }
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await store.refresh(feed.filter) }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top > (feed.major == nil ? 0 : filterHeight) + 6
            } action: { _, now in
                withAnimation(.easeOut(duration: 0.3)) { stuck = now }
            }
            .onChange(of: screen?.scrollToTop) { if feed.reading != nil { read(nil) } else { withAnimation(.ftSlide()) { proxy.scrollTo("top", anchor: .top) } } }
            .onChange(of: feed.filter) { old, next in
                if old.group != next.group || old.popular != next.popular { proxy.scrollTo("top", anchor: .top) }
            }
        }
        .frame(maxWidth: wide ? 640 : 720)
        .frame(maxWidth: .infinity)
    }

    private func composer(_ proxy: ScrollViewProxy) -> some View {
        CommunityComposer(feed: feed) {
            // 목록 중간에서 누르면 맨 위로 올린 뒤 제자리에서 펼친다 — 펼친 칸이 화면에 붙어 있으면 키보드에 올리기 단추가 가려진다
            guard stuck else { return 0 }
            withAnimation(.ftSlide(0.36)) { proxy.scrollTo("top", anchor: .top) }
            return 0.3
        } onPosted: { Task { await feed.load() } }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Color.white.padding(.horizontal, -FT.gutter))
        .overlay(alignment: .bottom) {
            LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0.82), location: 0.38), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 30).padding(.horizontal, -FT.gutter).offset(y: 30)
                .opacity(stuck && !feed.composing ? 1 : 0)
                .allowsHitTesting(false)
        }
        .communityEnter(entrance, 0.34)
    }

    private var sortBar: some View {
        Menu {
            Picker("정렬", selection: Binding(get: { feed.activeMine != nil ? 2 : feed.filter.popular ? 1 : 0 }, set: { if $0 < 2 { feed.sort(popular: $0 == 1) } })) {
                Label { Text("최신순") } icon: { glyph("icon-toss-clock") }.tag(0)
                Label { Text("인기순") } icon: { glyph("icon-toss-star") }.tag(1)
            }
            .pickerStyle(.inline).labelsHidden()
            if feed.filter.group.isEmpty, feed.filter.query.isEmpty {
                Section {
                    Toggle(isOn: Binding(get: { feed.activeMine == .posts }, set: { _ in feed.choose(.posts) })) { Label { Text("내가 쓴 글") } icon: { glyph("icon-toss-pencil") } }
                    Toggle(isOn: Binding(get: { feed.activeMine == .comments }, set: { _ in feed.choose(.comments) })) { Label { Text("내가 쓴 댓글") } icon: { glyph("icon-toss-chat") } }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(feed.sortTitle).ft(17, .semibold, .ftInk2, ls: -0.3)
                FTIcon("wf-SortArrows", 20, .ftInk2)
            }
            .padding(.horizontal, 14).frame(height: 42)
            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .accessibilityLabel("정렬 \(feed.sortTitle)")
        .padding(.top, 10)
        .padding(.bottom, 2)
    }
    @ViewBuilder private func glyph(_ name: String) -> some View { if let image = FTGlyph.image(name, 22) { Image(uiImage: image) } }

    @ViewBuilder private var rows: some View {
        if let posts = feed.posts {
            if posts.isEmpty {
                FTEmpty(feed.emptyText, image: "icon-toss-sleeping").padding(.vertical, 90)
            } else {
                ForEach(Array(posts.enumerated()), id: \.element.id) { i, post in
                    CommunityCard(post: post, onOpen: { open(post) }, onComments: { comments = post })
                        .background { if wide, feed.reading === post { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.ftFillSoft).padding(.horizontal, -10).transition(.opacity) } }
                        .ftZoomSource(post.zoomId, radius: 20)
                        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1) }
                        .communityEnter(entrance, 0.42 + Double(min(i, 5)) * 0.06, x: 22)
                }
            }
        } else if let error = store.errors[feed.filter] {
            FTErrorView(message: error) { Task { await feed.load() } }.frame(minHeight: 360)
        } else {
            ForEach(0..<4, id: \.self) { _ in CommunityCardSkeleton() }
        }
    }

    private func open(_ post: CommunityPost) {
        ftHideKeyboard()
        if wide { FTHaptic.tap(); read(post) } else { nav.push(post.path, zoom: post.zoomId, seed: post) }
    }
    private func read(_ post: CommunityPost?) { withAnimation(.ftSlide(0.38)) { feed.reading = post } }

    // MARK: 머리줄

    private var header: some View {
        let inRail = screen?.barInRail ?? false
        return VStack(spacing: 0) {
            if !(sided && inRail) {
                HStack(spacing: 0) {
                    Button { FTHaptic.tap(); ftHideKeyboard(); CommunityDrawer.open(feed) } label: {
                        HStack(spacing: 4) {
                            Text(feed.group?.name ?? "웨딩숲").ft(20, .bold, .ftInk, ls: -0.4).lineLimit(1).contentTransition(.opacity)
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ftHint).padding(.top, 2)
                        }
                        .frame(height: 42).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.98))
                    .accessibilityLabel("\(feed.group?.name ?? "웨딩숲"), 카테고리 고르기")
                    Spacer(minLength: 8)
                    if !inRail {
                        Button { FTHaptic.tap(); feed.toggleSearch() } label: {
                            ZStack {
                                FTIcon("ic-HeaderSearch", 26).opacity(feed.searching ? 0 : 1).rotationEffect(.degrees(feed.searching ? 90 : 0)).scaleEffect(feed.searching ? 0.6 : 1)
                                Image(systemName: "xmark").font(.system(size: 19, weight: .semibold)).foregroundStyle(Color.ftInk)
                                    .opacity(feed.searching ? 1 : 0).rotationEffect(.degrees(feed.searching ? 0 : -90)).scaleEffect(feed.searching ? 1 : 0.6)
                            }
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.9))
                        .accessibilityLabel(feed.searching ? "검색 닫기" : "웨딩숲 검색")
                    }
                }
                .padding(.leading, FT.gutter)
                .padding(.trailing, 6)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .communityEnter(entrance, 0)
            }
            if feed.searching {
                FTSearchField(feed.group.map { "\($0.name)에서 검색" } ?? "웨딩숲 검색", text: $feed.query, autofocus: true) { ftHideKeyboard() }
                    .padding(.horizontal, FT.gutter)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color.white.ignoresSafeArea(edges: [.top, .horizontal]))
    }

    // MARK: 펼친 듀오 왼쪽 칸

    private var side: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("웨딩숲").ft(19, .bold, .ftInk, ls: -0.3).padding(.horizontal, 14).padding(.bottom, 12)
                CommunityCategoryList(feed: feed) { feed.pick($0) }
                CommunityTrend { open($0) }
            }
            .padding(EdgeInsets(top: 24, leading: 14, bottom: 18, trailing: 14))
            .background(Color.white, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .shadow(color: Color(ft: 0x111827, 0.06), radius: 24, y: 12)
            .shadow(color: Color(ft: 0x111827, 0.025), radius: 5, y: 2)
            .padding(EdgeInsets(top: 14, leading: 18, bottom: 30, trailing: 18))
        }
        .scrollIndicators(.hidden)
        .frame(width: 300)
    }
}

// MARK: - 처음 들어올 때 한 번

/// 웨딩숲에 처음 들어온 순간 위에서부터 차례로 들어온다(앱을 켠 뒤 한 번)
@MainActor
final class CommunityEntrance {
    private static var played = false
    let on = !played
    init() { Self.played = true }
}
private struct CommunityEnter: ViewModifier {
    let on: Bool, delay: Double, x: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = false
    func body(content: Content) -> some View {
        let hide = on && !shown && !still
        content.opacity(hide ? 0 : 1).offset(x: hide ? x : 0, y: hide && x == 0 ? 10 : 0)
            .onAppear { guard on, !shown else { return }; withAnimation(.ftOut(0.5).delay(delay)) { shown = true } }
    }
}
extension View {
    func communityEnter(_ e: CommunityEntrance, _ delay: Double, x: CGFloat = 0) -> some View { modifier(CommunityEnter(on: e.on, delay: delay, x: x)) }
}
