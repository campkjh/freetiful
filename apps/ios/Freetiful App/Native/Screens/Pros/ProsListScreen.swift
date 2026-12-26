import SwiftUI

/// 사회자 목록 — 웹 (main)/pros. 정렬은 시스템 메뉴 · 성별 칩 · 검색칸은 머리줄 아래로 펼쳐진다.
/// 듀오를 펼치면 PC 처럼 큰 제목(분류 메뉴) + 검색칸 + 사진 색 카드 격자
struct ProsListScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var filter: ProsFilter
    @State private var searching: Bool
    @State private var reviews: FTPro?
    @State private var far = false

    init(_ c: FTRoutes.Context) {
        let start = ProsFilter(c)
        _filter = State(initialValue: start)
        _searching = State(initialValue: !start.text.isEmpty)
    }

    private var feed: FTResource<[FTPro]> { FTPro.feed }
    private var wide: Bool { FTLayout.shared.isWide }

    var body: some View {
        let list = filter.apply(feed.value ?? [])
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("top")
                    if wide { wideHead(list.count) }
                    chips
                    content(list)
                }
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await feed.load(force: true) }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 900 } action: { _, next in withAnimation(.ftSnappy) { far = next } }
            .overlay(alignment: .bottomTrailing) { if far { toTop { withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } } } }
            .onChange(of: filter) { _, _ in proxy.scrollTo("top", anchor: .top) }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if searching, !wide {
                FTSearchField("이름, 소개로 검색", text: $filter.text, autofocus: filter.text.isEmpty)
                    .padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 8)
                    .background(Color.white)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(Color.white.ignoresSafeArea())
        .ftSheet(item: $reviews, large: true) { FTProReviewsSheet(pro: $0) }
        .ftBar(filter.title, style: wide && FTLayout.shared.hasRail ? .hidden : .title, items: wide ? [] : [searchItem])
        .task { await feed.load(fresh: 60) }
    }

    private var searchItem: FTBarItem {
        FTBarItem("search", searching ? .symbol("xmark") : .icon("ic-HeaderSearch"), searching ? "검색 닫기" : "검색") {
            withAnimation(.ftOut(0.34)) {
                searching.toggle()
                if !searching { filter.text = "" }
            }
        }
    }

    // MARK: 정렬 · 성별

    private var chips: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("정렬", selection: $filter.sort) { ForEach(ProsFilter.Sort.allCases) { Label($0.title, image: $0.icon).tag($0) } }
            } label: {
                HStack(spacing: 4) {
                    Text(filter.sort.title).ft(16, .semibold, .ftInk2, ls: -0.3)
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftHint)
                }
                .padding(.horizontal, 14).frame(height: 42)
                .ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .accessibilityLabel("정렬 \(filter.sort.title)")
            if wide { Rectangle().fill(Color.ftLine).frame(width: 1, height: 20).padding(.horizontal, 2) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ProsFilter.Gender.allCases) { g in
                        let on = filter.gender == g
                        Button {
                            guard !on else { return }
                            FTHaptic.select()
                            withAnimation(.ftSnappy) { filter.gender = g }
                        } label: {
                            Text(g.title).ft(16, .semibold, on ? .white : .ftSub, ls: -0.3)
                                .padding(.horizontal, 14).frame(height: 42)
                                .ftButtonGlass(on ? Color.ftInk3 : Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(FTPress())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .ftGlassGroup(4)
                .padding(.trailing, FT.gutter)
            }
            .ftChipScroll()
            .mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24) } }
        }
        .padding(.leading, FT.gutter)
        .padding(.top, 8)
        .padding(.bottom, wide ? 18 : 4)
    }

    // MARK: 목록

    @ViewBuilder
    private func content(_ list: [FTPro]) -> some View {
        if feed.showsSkeleton {
            if wide { grid { ForEach(0..<8, id: \.self) { _ in FTToneCardSkeleton() } } } else { FTProFeedSkeleton(count: 4) }
        } else if feed.value == nil, let error = feed.error {
            FTErrorView(message: error) { Task { await feed.load(force: true) } }.frame(minHeight: 420)
        } else if list.isEmpty {
            FTEmpty("조건에 맞는 사회자가 없어요", "검색어나 조건을 바꿔 다시 찾아보세요", icon: "ic-HeaderSearch", button: "조건 초기화") {
                withAnimation(.ftSnappy) { filter = ProsFilter(); searching = false }
            }
            .padding(.vertical, 90)
            .ftRise(distance: 8)
        } else {
            Group {
                if wide {
                    grid { ForEach(Array(list.enumerated()), id: \.element.id) { i, pro in FTProToneCard(pro: pro, zoom: "pros-\(pro.id)").ftRise(Double(min(i, 9)) * 0.035) } }
                } else if FTLayout.shared.isRoomy {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: 2), spacing: 0) {
                        ForEach(list) { FTProFeedCard(pro: $0, onReviews: { reviews = $0 }) }
                    }
                } else {
                    LazyVStack(spacing: 0) { ForEach(list) { FTProFeedCard(pro: $0, onReviews: { reviews = $0 }) } }
                }
            }
            .id(filter.signature)
            .transition(.opacity)
            VStack(spacing: 12) {
                if list.count > 10 { Text("모든 사회자를 확인했어요").ft(14, .regular, .ftMute) }
                Button { FTHaptic.tap(); nav.push("/pro-register") } label: {
                    HStack(spacing: 2) {
                        Text("사회자로 활동하고 싶다면 등록하기").ft(14, .semibold, .ftSub)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ftSub)
                    }
                    .padding(8)
                }
                .buttonStyle(FTPress())
            }
            .padding(.vertical, 28)
        }
    }

    private func grid<Cards: View>(@ViewBuilder _ cards: () -> Cards) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: FTLayout.shared.columns(min: 184, max: 5, gap: 14)), spacing: 16, content: cards)
            .padding(.horizontal, FT.gutter)
    }

    // MARK: 펼친 듀오(PC 배치) 머리

    private func wideHead(_ count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Menu {
                    Picker("분류", selection: $filter.kind) { ForEach(ProsFilter.Kind.menu) { Text($0.menuTitle).tag($0) } }
                } label: {
                    HStack(spacing: 6) {
                        Text(filter.kind.menuTitle).ft(28, .bold, .ftInk, lh: 1.3, ls: -0.8)
                        Image(systemName: "chevron.down").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.ftHint)
                    }
                }
                .accessibilityLabel("분류 \(filter.kind.menuTitle)")
                (Text("사회자 ") + Text(count.comma).font(.ft(15, .semibold)).foregroundStyle(Color.ftInk3) + Text("명\(filter.gender == .all ? "" : " · " + (filter.gender == .male ? "남성" : "여성"))"))
                    .ft(15, .regular, .ftHint)
            }
            Spacer(minLength: 0)
            FTSearchField("이름, 소개, 전문 분야로 검색", text: $filter.text).frame(maxWidth: 320)
        }
        .padding(.horizontal, FT.gutter)
        .padding(.top, 24)
        .padding(.bottom, 10)
    }

    private func toTop(_ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Image(systemName: "chevron.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftInk3).frame(width: 44, height: 44)
                .ftGlass(Circle(), interactive: true)
        }
        .buttonStyle(FTPress(scale: 0.92))
        .padding(.trailing, FT.gutter).padding(.bottom, 16)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
        .accessibilityLabel("맨 위로")
    }
}

/// 목록 조건 — 주소(?category= · gender= · region= · q=)에서 만들고, 웹과 같은 규칙으로 거른다
struct ProsFilter: Equatable {
    enum Sort: String, CaseIterable, Identifiable {
        case popular, rating, reviews, career
        var id: Self { self }
        var title: String { switch self { case .popular: "추천순"; case .rating: "평점순"; case .reviews: "리뷰순"; case .career: "경력순" } }
        var icon: String { switch self { case .popular: "icon-toss-medal-check"; case .rating: "icon-toss-star"; case .reviews: "icon-toss-chat"; case .career: "icon-toss-calendar-check" } }
    }
    enum Gender: String, CaseIterable, Identifiable {
        case all, male, female
        var id: Self { self }
        var title: String { switch self { case .all: "전체"; case .male: "남성사회자"; case .female: "여성사회자" } }
    }
    enum Kind: String, Identifiable {
        case all, mc, wedding, event, foreign, showhost, music
        var id: Self { self }
        static let menu: [Kind] = [.all, .wedding, .event, .foreign, .showhost]
        var menuTitle: String {
            switch self { case .all, .mc: "전체 사회자"; case .wedding: "결혼식 사회자"; case .event: "행사 사회자"; case .foreign: "외국어 사회자"; case .showhost: "쇼호스트"; case .music: "축가 · 연주" }
        }
        /// 홈 섹션과 같은 낱말 — 빼지 않고 앞으로만 올린다
        var words: [String] { switch self { case .wedding: ["결혼식"]; case .event: ["행사", "기업", "컨퍼런스", "컨벤션", "쇼호스트", "event"]; default: [] } }
    }

    var sort: Sort = .popular
    var gender: Gender = .all
    var kind: Kind = .all
    var region = "전체"
    var text = ""

    init() {}
    @MainActor init(_ c: FTRoutes.Context) {
        let category = c["category"].filter { !$0.isWhitespace && !"/·-".contains($0) }
        switch category {
        case "결혼식사회자", "전문결혼식사회자": kind = .wedding
        case "전문행사사회자", "행사MC", "행사사회자": kind = .event
        case "외국어사회자": kind = .foreign
        case "쇼호스트": kind = .showhost
        case "축가연주": kind = .music
        case "사회자", "MC": kind = .mc
        default: break
        }
        let g = c["gender"].lowercased()
        if g == "male" || category == "남성사회자" { gender = .male } else if g == "female" || category == "여성사회자" { gender = .female }
        if c.has("region") { region = c["region"] }
        text = c.has("q") ? c["q"] : c["keyword"]
    }

    var title: String {
        switch gender { case .male: return "남성 사회자"; case .female: return "여성 사회자"; case .all: break }
        switch kind {
        case .foreign: return "외국어 사회자 통번역"
        case .wedding, .event, .showhost: return kind.menuTitle
        case .music: return "축가/연주"
        case .all, .mc: return region == "전체" ? "사회자" : "\(region) 사회자"
        }
    }
    var signature: String { "\(sort.rawValue)|\(gender.rawValue)|\(kind.rawValue)|\(region)" }

    func apply(_ all: [FTPro]) -> [FTPro] {
        let q = text.lowercased().filter { !$0.isWhitespace }
        let areas = Self.aliases(region)
        var list = all.filter { p in
            switch kind {
            case .foreign: if p.languages.isEmpty { return false }
            case .showhost: if !Self.has(p, ["쇼호스트"]) { return false }
            case .music: if !p.categories.contains("축가/연주") { return false }
            default: break
            }
            if gender != .all, !p.isGender(gender == .male) { return false }
            if !areas.isEmpty, !p.isNationwide, !p.regions.contains(where: { areas.contains($0) }) { return false }
            guard !q.isEmpty else { return true }
            return ([p.name, p.intro] + p.categories + p.tags + p.languages).contains { $0.lowercased().filter { !$0.isWhitespace }.contains(q) }
        }
        switch sort {
        case .popular: break   // 받은 순서 = 순위
        case .rating: list.sort { ($0.rating, -$0.rank) > ($1.rating, -$1.rank) }
        case .reviews: list.sort { ($0.reviews, -$0.rank) > ($1.reviews, -$1.rank) }
        case .career: list.sort { ($0.career, -$0.rank) > ($1.career, -$1.rank) }
        }
        let words = kind.words
        if !words.isEmpty { list = list.filter { Self.has($0, words) } + list.filter { !Self.has($0, words) } }
        return list
    }

    private static func has(_ p: FTPro, _ words: [String]) -> Bool {
        (p.categories + p.tags).contains { v in let low = v.lowercased(); return words.contains { low.contains($0) } }
    }
    private static func aliases(_ region: String) -> Set<String> {
        switch region {
        case "전체", "": []
        case "서울/경기": ["서울/경기", "서울", "경기", "인천", "수도권"]
        case "충청": ["충청", "충북", "충남", "대전", "세종"]
        case "경상": ["경상", "경북", "경남", "부산", "대구", "울산"]
        case "전라": ["전라", "전북", "전남", "광주"]
        default: [region]
        }
    }
}
