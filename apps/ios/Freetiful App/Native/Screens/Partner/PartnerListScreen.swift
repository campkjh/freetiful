import SwiftUI

/// 웨딩파트너 목록 — 웹 (main)/businesses. 분류 칩 → (웨딩홀이면 빌라드지디 특집) → 배너 → 사진 색 카드.
/// 정렬 · 지역 · 상세 필터는 머리줄 단추에서 시트로. 듀오를 펼치면 PC 처럼 왼쪽 분야 카드 | 큰 제목 · 검색칸 · 칩 · 카드 격자
struct PartnerListScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var category: String
    @State private var filter = PartnerFilter()
    @State private var searching = false
    @State private var filtering = false
    @State private var far = false
    @State private var room: CGFloat = 0
    @Namespace private var pill
    private var store: PartnerStore { .shared }
    private var wide: Bool { FTLayout.shared.isWide }

    init(_ c: FTRoutes.Context) {
        let wanted = c["category"]
        let start = PartnerStore.categories.contains(wanted) ? wanted : PartnerStore.all
        _category = State(initialValue: start)
        let q = c["q"]
        if !q.isEmpty { _filter = State(initialValue: PartnerFilter(text: q)); _searching = State(initialValue: true) }
        PartnerStore.shared.warm(start)
    }

    var body: some View {
        let found = store.list(category).map { filter.apply($0.items) }
        HStack(alignment: .top, spacing: 0) {
            if wide { side }
            list(found)
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("웨딩파트너", style: wide && FTLayout.shared.hasRail ? .hidden : .title, items: wide ? [] : [searchItem, filterItem])
        .ftSheet(isPresented: $filtering) { PartnerFilterSheet(filter: $filter) }
        .task(id: category) { await store.load(category) }
        .task { await store.loadBanners() }
        // 거른 결과가 화면을 못 채우면 다음 쪽을 이어 받는다 — 앞쪽 24곳에만 없을 뿐인데 '없어요' 로 끝나지 않게
        .task(id: "\(category)|\(filter)|\(store.list(category)?.page ?? 0)") {
            guard !filter.isEmpty, (found?.count ?? 0) < 8, store.hasMore(category) else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await store.more(category)
        }
    }

    // MARK: 목록

    private func list(_ found: [FTPartner]?) -> some View {
        let card = FTLayout.shared.hasRail
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("top")
                    if wide { wideHead(found) }
                    if category == "웨딩홀", !wide, room > 200 {
                        // 듀오는 옆 기둥 때문에 화면 폭을 못 채우니 아래 카드들과 같은 모양으로
                        PartnerVilladegd(height: room)
                            .clipShape(RoundedRectangle(cornerRadius: card ? 20 : 0, style: .continuous))
                            .padding(.horizontal, card ? FT.gutter : 0).padding(.top, card ? 4 : 0).padding(.bottom, 12)
                            .transition(.opacity)
                    }
                    if !store.banners.isEmpty {
                        PartnerBannerView(items: store.banners).frame(maxWidth: 1170)
                            .padding(.horizontal, FT.gutter).padding(.top, wide ? 24 : 4).padding(.bottom, 12)
                            .transition(.opacity)
                    }
                    rows(found).padding(.horizontal, FT.gutter).padding(.top, wide ? 16 : 8)
                }
                .padding(.bottom, 32)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await store.load(category, fresh: 0); await store.loadBanners() }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 700 } action: { _, next in withAnimation(.ftSnappy) { far = next } }
            .overlay(alignment: .bottomTrailing) { if far { toTop { withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } } } }
            .onChange(of: category) { proxy.scrollTo("top", anchor: .top) }
            .onChange(of: filter) { old, next in if old.sort != next.sort || old.region != next.region { proxy.scrollTo("top", anchor: .top) } }
            .onChange(of: screen?.scrollToTop) { withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !wide {
                    VStack(spacing: 0) {
                        if searching {
                            FTSearchField("업체 이름, 지역, 분위기로 검색", text: $filter.text, autofocus: filter.text.isEmpty)
                                .padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 8)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        chips
                    }
                    .background(Color.white)
                }
            }
        }
    }

    @ViewBuilder
    private func rows(_ found: [FTPartner]?) -> some View {
        let more = store.hasMore(category)
        if let found, !found.isEmpty {
            grid {
                ForEach(Array(found.enumerated()), id: \.element.id) { i, partner in
                    FTPartnerToneCard(partner: partner, zoom: "partners-\(partner.id)")
                        .ftRise(Double(i % 10) * 0.04)
                        .onAppear { if i >= found.count - 4, more { Task { await store.more(category) } } }
                }
                if more, store.loadingMore.contains(category), !wide { FTToneCardSkeleton(ratio: 16 / 9) }
            }
            .id("\(category)|\(filter.region)|\(filter.sort.rawValue)")
            .transition(.opacity)
            if more, wide {
                Text("파트너를 더 불러오는 중").ft(14, .medium, .ftHint).padding(.vertical, 28).opacity(store.loadingMore.contains(category) ? 1 : 0)
            }
        } else if found == nil, let error = store.errors[category] {
            FTErrorView(message: error) { Task { await store.load(category, fresh: 0) } }.frame(minHeight: 360)
        } else if found == nil || more {
            grid { ForEach(0..<(wide ? 6 : 3), id: \.self) { _ in FTToneCardSkeleton(ratio: 16 / 9) } }
        } else {
            FTEmpty("조건에 맞는 업체가 없어요", wide ? "분야나 지역, 상세 필터를 바꿔 다시 찾아보세요" : nil, icon: "ic-HeaderSearch", button: wide ? "조건 초기화" : "전체 보기") {
                withAnimation(.ftSnappy) { filter = PartnerFilter(); category = PartnerStore.all; searching = false }
            }
            .padding(.vertical, 80)
            .ftRise(distance: 8)
        }
    }

    private func grid<Cards: View>(@ViewBuilder _ cards: () -> Cards) -> some View {
        let columns = wide ? (FTLayout.shared.width >= 1100 ? 3 : 2) : FTLayout.shared.isRoomy ? 2 : 1
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: wide ? 16 : 12, alignment: .top), count: columns), spacing: wide ? 16 : 12, content: cards)
    }

    // MARK: 머리줄 단추

    private var searchItem: FTBarItem {
        FTBarItem("search", searching ? .symbol("xmark") : .icon("ic-HeaderSearch"), searching ? "검색 닫기" : "검색") {
            withAnimation(.ftOut(0.34)) {
                searching.toggle()
                if !searching { filter.text = "" }
            }
        }
    }
    private var filterItem: FTBarItem {
        FTBarItem("filter", .symbol("slider.horizontal.3"), filter.count > 0 ? "정렬 · 필터, \(filter.count)개 켜짐" : "정렬 · 필터", strong: filter.count > 0 || filter.sort != .popular) { filtering = true }
    }

    private func pick(_ next: String) {
        guard next != category else { return }
        FTHaptic.select()
        store.warm(next)
        withAnimation(.ftSnappy) { category = next }
    }

    /// 분류 칩(고른 칩이 가운데로 온다)
    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PartnerStore.categories, id: \.self) { name in
                        let on = name == category
                        Button { pick(name) } label: {
                            Text(name).ft(16, .semibold, on ? .white : .ftSub, ls: -0.3)
                                .padding(.horizontal, 14).frame(height: 42)
                                .ftButtonGlass(on ? Color.ftInk3 : Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(FTPress())
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(name)
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, FT.gutter)
            }
            .ftChipScroll()
            .onAppear { if category != PartnerStore.all { proxy.scrollTo(category, anchor: .center) } }
            .onChange(of: category) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
        }
        .mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 32) } }
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    private func toTop(_ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Image(systemName: "chevron.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftInk3).frame(width: 44, height: 44).ftGlass(Circle(), interactive: true)
        }
        .buttonStyle(FTPress(scale: 0.92))
        .padding(.trailing, FT.gutter).padding(.bottom, 16)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
        .accessibilityLabel("맨 위로")
    }

    // MARK: 펼친 듀오(PC 배치)

    /// 왼쪽 분야 카드 — 고른 분야의 회색 알약이 미끄러진다
    private var side: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text("웨딩파트너").ft(19, .bold, .ftInk, ls: -0.3).padding(.horizontal, 14).padding(.bottom, 10)
                VStack(spacing: 2) {
                    ForEach(PartnerStore.categories, id: \.self) { name in
                        let on = name == category
                        Button { pick(name) } label: {
                            HStack(spacing: 10) {
                                Group {
                                    if name == PartnerStore.all { PartnerAllIcon() } else { Image(FTPartnerKind.image(name)).resizable().scaledToFit() }
                                }
                                .frame(width: 24, height: 24)
                                Text(name).ft(15, on ? .bold : .medium, on ? .ftInk : .ftInk3, ls: -0.3).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14).frame(height: 42)
                            .background { if on { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.ftFill).matchedGeometryEffect(id: "pill", in: pill) } }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.985))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Button { FTHaptic.tap(); nav.push("/biz") } label: {
                    HStack {
                        Text("우리 업체도 입점하기").ft(14, .semibold, .ftBlue, ls: -0.2)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ftBlue)
                    }
                    .padding(.horizontal, 14).frame(height: 44)
                    .ftButtonGlass(Color(ft: 0xF2F7FF), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(FTPress())
                .padding(.top, 12)
            }
            .padding(.horizontal, 12).padding(.top, 24).padding(.bottom, 12)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .shadow(color: Color(ft: 0x111827, 0.06), radius: 24, y: 12)
            .shadow(color: Color(ft: 0x111827, 0.025), radius: 5, y: 2)
            .padding(.leading, FT.gutter).padding(.trailing, 12).padding(.top, 20).padding(.bottom, 32)
        }
        .frame(width: 252)
    }

    private func wideHead(_ found: [FTPartner]?) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(category == PartnerStore.all ? "웨딩파트너" : category).ft(30, .bold, .ftInk, lh: 1.3, ls: -0.6).lineLimit(1).accessibilityAddTraits(.isHeader)
                    if let found {
                        (Text("파트너 ") + Text(found.count.comma).font(.ft(15, .semibold)).foregroundStyle(Color.ftInk3) + Text("곳\(store.hasMore(category) ? " 이상" : "")"))
                            .ft(15, .regular, .ftHint, ls: -0.2).contentTransition(.numericText(value: Double(found.count)))
                    } else { Text("파트너를 불러오고 있어요").ft(15, .regular, .ftHint, ls: -0.2) }
                }
                .id(category)
                .transition(.opacity)
                Spacer(minLength: 0)
                FTSearchField("업체 이름, 지역, 분위기로 검색", text: $filter.text).frame(maxWidth: 300)
            }
            HStack(spacing: 8) {
                Menu {
                    Picker("정렬", selection: $filter.sort) { ForEach(PartnerFilter.Sort.allCases) { sort in Label { Text(sort.title) } icon: { if let image = FTGlyph.image(sort.icon, 22) { Image(uiImage: image) } }.tag(sort) } }
                } label: { chip(filter.sort.title, "arrow.up.arrow.down") }
                    .accessibilityLabel("정렬 \(filter.sort.title)")
                Rectangle().fill(Color.ftLine).frame(width: 1, height: 20).padding(.horizontal, 2)
                Menu {
                    Picker("지역", selection: $filter.region) { ForEach(PartnerFilter.regions, id: \.self) { Text($0).tag($0) } }
                } label: { chip(filter.region == "전국" ? "지역 전체" : filter.region, "chevron.down") }
                    .accessibilityLabel("지역 \(filter.region)")
                Button { FTHaptic.tap(); filtering = true } label: {
                    let on = !filter.picked.isEmpty
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                        Text("상세 필터\(on ? " \(filter.picked.count)" : "")").font(.ft(16, .semibold)).tracking(-0.3).contentTransition(.numericText())
                    }
                    .foregroundStyle(on ? Color.white : .ftInk2)
                    .padding(.horizontal, 14).frame(height: 42)
                    .ftButtonGlass(on ? Color.ftInk3 : Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(FTPress())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, FT.gutter)
        .padding(.top, 24)
    }

    private func chip(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Text(title).ft(16, .semibold, .ftInk2, ls: -0.3)
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftHint)
        }
        .padding(.horizontal, 14).frame(height: 42)
        .ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// '전체' 아이콘 — 네 칸
struct PartnerAllIcon: View {
    var body: some View {
        Canvas { g, size in
            let k = size.width / 24
            for (x, y, color) in [(3.5, 3.5, 0xC5CBD3), (13.5, 3.5, 0xDDE1E6), (3.5, 13.5, 0xDDE1E6), (13.5, 13.5, 0xC5CBD3)] as [(CGFloat, CGFloat, UInt32)] {
                g.fill(Path(roundedRect: CGRect(x: x * k, y: y * k, width: 7 * k, height: 7 * k), cornerRadius: 2 * k), with: .color(Color(ft: color)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// 정렬 · 지역 · 상세 필터 시트 — 고르는 대로 목록이 바로 바뀐다
struct PartnerFilterSheet: View {
    @Binding var filter: PartnerFilter
    @Environment(\.ftDismissSheet) private var close
    private var wide: Bool { FTLayout.shared.isWide }

    var body: some View {
        FTSheet(wide ? "상세 필터" : "정렬 · 필터") {
            VStack(alignment: .leading, spacing: 24) {
                if !wide {
                    group("정렬") { ForEach(PartnerFilter.Sort.allCases) { s in chip(s.title, on: filter.sort == s) { filter.sort = s } } }
                    group("지역") { ForEach(PartnerFilter.regions, id: \.self) { r in chip(r, on: filter.region == r) { filter.region = r } } }
                }
                ForEach(PartnerFilter.groups) { g in
                    group(g.title) {
                        ForEach(g.options, id: \.self) { option in
                            let key = "\(g.title)|\(option)"
                            chip(option, on: filter.picked.contains(key)) { if filter.picked.remove(key) == nil { filter.picked.insert(key) } }
                        }
                    }
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("초기화", .secondary, enabled: filter.count > 0 || filter.sort != .popular) {
                    withAnimation(.ftSnappy) { filter.picked = []; filter.region = "전국"; filter.sort = .popular }
                }
                FTButton("적용") { close() }
            }
        }
    }

    private func group<Chips: View>(_ title: String, @ViewBuilder _ chips: () -> Chips) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).ft(15, .semibold, .ftInk3, ls: -0.2)
            FTFlow(gap: 6, lineGap: 8) { chips() }
            .ftGlassGroup(4)
        }
    }
    private func chip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); withAnimation(.ftSnappy) { action() } } label: {
            Text(title).ft(15, .semibold, on ? .white : .ftSub, ls: -0.2)
                .padding(.horizontal, 13).frame(height: 38)
                .ftButtonGlass(on ? Color.ftInk3 : Color.ftFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(FTPress())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
