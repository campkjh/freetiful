import SwiftUI

// 목록 화면 하나 — 머리(찾기 · ⋯) + 유리 거르기 + 요약 + 줄들, 줄을 누르면 상세.
//   보통 아이폰 · 접은 듀오: 상세가 옆에서 밀려 들어온다(밀어서 뒤로).
//   펼친 듀오: 왼쪽 목록 | 오른쪽 상세. 아무것도 안 골랐으면 오른쪽에 요약(달력 · 숫자)이 온다.
//
//   AdListPage("결제 조회", list: list, key: [status, q].joined(separator: "|"), fetch: { p, n in … }, search: ("이름 · 전화", $q), open: open["open"]) {
//       AdFilterBar { AdMenuChip(…); AdRangeChip($range) }
//   } summary: { MoneyCalendar… } row: { p in AdRow(…) } detail: { id in PaymentDetail(id: id, list: list) }

/// 여럿 골라 한 번에 처리
struct AdBulk: Identifiable {
    let id: String
    let run: ([String]) async -> Void
    init(_ title: String, _ run: @escaping ([String]) async -> Void) { id = title; self.run = run }
}

struct AdListPage<Row: Identifiable, Filters: View, Summary: View, Cell: View, Detail: View>: View where Row.ID == String {
    let title: String
    let list: AdList<Row>
    let key: String
    let fetch: AdList<Row>.Fetch
    var unit = "건"
    var search: (placeholder: String, text: Binding<String>)?
    /// 처음부터 열어 둘 줄(?open=)
    var opening: String = ""
    /// ⋯ 메뉴(엑셀 · 새로 만들기 …)
    var menu: [FTMenuItem] = []
    /// 머리에 바로 보일 단추(＋ 등)
    var items: [FTBarItem] = []
    var bulk: [AdBulk] = []
    var empty = "아직 아무것도 없어요"
    /// 빈 화면에 설명이나 단추까지 둘 때
    var blank: FTEmpty?
    /// 맥의 표 칸(비면 줄을 통째로 그린다)
    var cols: [AdCol<Row>] = []
    /// 흐리게 보일 줄
    var off: (Row) -> Bool = { _ in false }
    var railName = "거르기"
    var hidesCount = false
    /// 넓은 폭에서 숫자 묶음 아래에도 'n건' 줄을 둔다(웹 ad3-listtop)
    var counted = false
    /// 맥의 [내려받기] 옆 ⓘ (거르기와 상관없이 모두 받는 화면은 비운다)
    var excelHelp: String? = "지금 거르기 그대로 모두 받아요."
    func plainExcel() -> Self { var p = self; p.excelHelp = nil; return p }
    var aside: AnyView?
    var tableHead: AnyView?
    var deskTap: ((Row) -> Void)?
    /// 맥 — 상세 판의 폭 · 줄이 아닌 상세를 밖에서 여는 길(새로 만들기)
    var panelWidth: CGFloat = 440
    var panelAsk: Binding<String?>?
    /// 맥 — 표 아래에 붙는 묶음(직원의 '내 TM 계정')
    var tableFoot: AnyView?
    func foot(_ view: AnyView) -> Self { var p = self; p.tableFoot = view; return p }
    /// 맥 — [내려받기] ⓘ 글을 화면에 맞게
    func excel(_ help: String) -> Self { var p = self; p.excelHelp = help; return p }
    @ViewBuilder let filters: () -> Filters
    @ViewBuilder let summary: () -> Summary
    @ViewBuilder let row: (Row) -> Cell
    @ViewBuilder let detail: (String) -> Detail

    init(_ title: String, list: AdList<Row>, key: String, fetch: @escaping AdList<Row>.Fetch, unit: String = "건",
         search: (String, Binding<String>)? = nil, open: String = "", menu: [FTMenuItem] = [], items: [FTBarItem] = [], bulk: [AdBulk] = [], empty: String = "아직 아무것도 없어요", blank: FTEmpty? = nil, cols: [AdCol<Row>] = [],
         @ViewBuilder filters: @escaping () -> Filters = { EmptyView() }, @ViewBuilder summary: @escaping () -> Summary = { EmptyView() },
         @ViewBuilder row: @escaping (Row) -> Cell, @ViewBuilder detail: @escaping (String) -> Detail) {
        self.title = title; self.list = list; self.key = key; self.fetch = fetch; self.unit = unit
        self.search = search.map { (placeholder: $0.0, text: $0.1) }
        opening = open; self.menu = menu; self.items = items; self.bulk = bulk; self.empty = empty; self.blank = blank; self.cols = cols
        self.filters = filters; self.summary = summary; self.row = row; self.detail = detail
    }

    /// 흐리게 보일 줄(쉬는 사회자 · 숨긴 글 …) — 맥의 표에서
    func dim(_ off: @escaping (Row) -> Bool) -> Self { var p = self; p.off = off; return p }
    /// 맥 — 막대 단추 이름(보기 · 달) · 표 오른쪽에 붙는 칸(휴대폰 미리보기) · 표 위 제목과 단추 · 줄을 눌렀을 때 상세 대신 할 일
    func desk(rail: String? = nil, hidesCount: Bool = false, counted: Bool = false, aside: AnyView? = nil, head: AnyView? = nil, tap: ((Row) -> Void)? = nil) -> Self {
        var p = self
        if let rail { p.railName = rail }
        p.hidesCount = hidesCount; p.counted = counted
        p.aside = aside; p.tableHead = head; p.deskTap = tap
        return p
    }

    /// 맥 — 상세 판의 폭(웹 Split detailWidth) · ask 에 이름을 넣으면 그 상세가 열린다(새로 만들기)
    func panel(_ width: CGFloat = 440, ask: Binding<String?>? = nil) -> Self { var p = self; p.panelWidth = width; p.panelAsk = ask; return p }

    @Environment(\.adWide) private var wide
    @Environment(\.adTop) private var top
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var chosen: String?
    /// 상세 안에서 앞뒤로 넘어가 지금 보고 있는 줄
    @State private var marked: String?
    @State private var turn = 0
    @State private var unsaved = AdUnsaved()
    private var current: String? { marked ?? chosen }
    @State private var searching = false
    @State private var picking = false
    @State private var working: String?
    @State private var opened = false

    private var hasSummary: Bool { Summary.self != EmptyView.self }

    var body: some View {
        if AdLook.desk { AdDeskList(page: self) } else { phone }
    }
    private var phone: some View {
        Group {
            if wide {
                HStack(spacing: 0) {
                    column.frame(width: 400)
                    side.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else { column }
        }
        .adBar(title, items: barItems)
        .task(id: key) { await list.reload(fetch) }
        .onChange(of: screen?.isVisible ?? true, initial: true) { _, on in if on { openFirst() } }
        .onChange(of: wide) { _, now in if !now, let id = current { chosen = nil; marked = nil; push(id) } }
    }

    // MARK: 머리 단추

    private var barItems: [FTBarItem] {
        var out: [FTBarItem] = []
        if picking {
            return [FTBarItem("pick-done", .symbol("xmark"), "고르기 끝내기") { withAnimation(.ftSpring) { picking = false; list.picked = [] } }]
        }
        if search != nil { out.append(FTBarItem("search", .icon("ic-HeaderSearch"), "찾기", dot: !(search?.text.wrappedValue ?? "").isEmpty) { withAnimation(.ftSpring) { searching.toggle() } }) }
        out += items
        var more = menu
        if !bulk.isEmpty { more.append(FTMenuItem("여러 개 고르기", symbol: "checkmark.circle") { withAnimation(.ftSpring) { picking = true } }) }
        if !more.isEmpty { out.append(.more(more)) }
        return out
    }

    // MARK: 목록 칸

    private var column: some View {
        // 스크롤 안에서만 읽는 값은 바뀌어도 화면이 다시 그려지지 않는다 → 여기서 읽어 넘긴다
        let now = current
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    Color.clear.frame(height: 0).id("위")
                    if hasSummary, !wide { summary() }
                    rows(now)
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.immediately)
            .ftRefresh { await list.again() }
            .adTopBar {
                VStack(spacing: 0) {
                    if searching || !(search?.text.wrappedValue ?? "").isEmpty, let search {
                        AdSearchBar(search.placeholder, search.text, autofocus: searching) { withAnimation(.ftSpring) { searching = false } }
                            .padding(.top, 2).padding(.bottom, 4)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if Filters.self != EmptyView.self { filters() }
                }
            }
            .adBottomBar { if picking { pickBar.transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
            .onChange(of: key) { _, _ in reader.scrollTo("위", anchor: .top) }
            .onChange(of: now) { _, id in if marked != nil, let id { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id) } } }
        }
    }

    @ViewBuilder private func rows(_ now: String?) -> some View {
        if list.showsSkeleton {
            VStack(spacing: 0) { ForEach(0..<7, id: \.self) { _ in AdRowSkeleton() } }.modifier(AdPanel())
        } else if let error = list.error, list.rows.isEmpty {
            FTErrorView(message: error) { Task { await list.again() } }.frame(minHeight: 300).modifier(AdPanel())
        } else if list.rows.isEmpty {
            (blank ?? FTEmpty(empty, key.contains("|") && search?.text.wrappedValue.isEmpty == false ? "찾는 말을 바꿔 보세요" : nil)).frame(minHeight: 300)
        } else {
            VStack(spacing: 8) {
                HStack { Text("\(list.total.comma)\(unit)").ft(14, .semibold, .ftSub).contentTransition(.numericText()); Spacer() }.padding(.horizontal, 6)
                LazyVStack(spacing: 0) {
                    ForEach(list.rows) { item in
                        cell(item, on: wide && now == item.id).onAppear { if item.id == list.rows.last?.id { Task { await list.more() } } }
                    }
                    if list.hasMore { ProgressView().frame(maxWidth: .infinity).frame(height: 56) }
                }
                .modifier(AdPanel())
                .opacity(list.busy ? 0.45 : 1).animation(.easeOut(duration: 0.18), value: list.busy)
            }
        }
    }

    private func cell(_ item: Row, on: Bool) -> some View {
        Button { tap(item.id) } label: {
            HStack(spacing: 12) {
                if picking {
                    Image(systemName: list.picked.contains(item.id) ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                        .foregroundStyle(list.picked.contains(item.id) ? Color.ftBlue : .ftDash).transition(.move(edge: .leading).combined(with: .opacity))
                }
                row(item).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(on && !picking ? Color.ftBlueSoft.opacity(0.7) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }

    private func tap(_ id: String) {
        if picking { FTHaptic.select(); if list.picked.contains(id) { list.picked.remove(id) } else { list.picked.insert(id) }; return }
        guard wide else { push(id); return }
        guard current != id else { return }
        change { chosen = id; turn += 1 }
    }
    /// 오른쪽 칸을 다른 줄로 바꾸거나 닫는다 — 고치던 것이 있으면 먼저 묻는다
    private func change(_ go: @escaping () -> Void) {
        func move() { unsaved.ask = nil; withAnimation(.easeOut(duration: 0.18)) { marked = nil; go() } }
        guard let ask = unsaved.ask else { return move() }
        Task { if await ask() { move() } }
    }
    private func push(_ id: String) {
        nav.push("/admin/detail/\(FTRoutes.escape(id))", seed: AdDetailSeed(view: AnyView(detail(id))))
    }
    private func openFirst() {
        guard !opened else { return }
        opened = true
        guard !opening.isEmpty else { return }
        // 화면이 다 들어온 다음에(펼친 듀오면 오른쪽 칸, 아니면 밀어서)
        DispatchQueue.main.async { if wide { chosen = opening } else { push(opening) } }
    }

    // MARK: 오른쪽 칸(펼친 듀오)

    @ViewBuilder private var side: some View {
        if let chosen {
            detail(chosen).id("\(turn) \(chosen)")
                .environment(\.adPane, AdPane(close: { change { self.chosen = nil } }, mark: { id in withAnimation(.easeOut(duration: 0.18)) { marked = id } }, unsaved: unsaved))
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.trailing, 12).padding(.vertical, 10)
                .transition(.opacity)
        } else if hasSummary {
            ScrollView { summary().padding(.trailing, FT.gutter).padding(.vertical, 12) }
        } else {
            FTEmpty("왼쪽에서 골라 주세요").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: 여럿 처리 막대

    private var pickBar: some View {
        HStack(spacing: 8) {
            Text("\(list.picked.count)\(unit)").ft(16, .bold, .ftInk).monospacedDigit().contentTransition(.numericText()).padding(.leading, 8)
            Spacer(minLength: 4)
            ForEach(bulk) { job in
                Button {
                    Task {
                        working = job.id
                        let before = list.changes
                        await job.run(Array(list.picked))
                        working = nil
                        // 묻는 창에서 그만뒀으면 고른 것을 그대로 둔다
                        if list.changes != before { withAnimation(.ftSpring) { picking = false; list.picked = [] } }
                    }
                } label: {
                    Text(job.id).ft(15, .semibold, .white).opacity(working == job.id ? 0 : 1).overlay { if working == job.id { ProgressView().tint(.white) } }
                        .padding(.horizontal, 16).frame(height: 40).background(Color.ftBlue, in: Capsule())
                }
                .buttonStyle(FTPress()).disabled(list.picked.isEmpty || working != nil).opacity(list.picked.isEmpty ? 0.45 : 1)
            }
        }
        .padding(8).ftGlass(Capsule(), interactive: true).padding(.horizontal, FT.gutter).padding(.bottom, 8)
    }
}

/// 줄들을 담는 흰 판
struct AdPanel: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.vertical, 6).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
struct AdRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            FTSkeleton(44, 44, radius: 22)
            VStack(alignment: .leading, spacing: 8) { FTSkeleton(120, 16); FTSkeleton(190, 13) }
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

// MARK: - 상세

struct AdDetailSeed { let view: AnyView }

/// 상세 한 장 — 밀려 들어온 화면이면 머리줄 · 아래 단추, 두 칸 배치면 오른쪽 판의 유리 머리.
///   AdDetail("결제", menu: […]) { AdSec… } foot: { FTButton("환불하기") { … } }
struct AdDetail<Content: View, Foot: View>: View {
    let title: String
    var items: [FTBarItem]
    var menu: [FTMenuItem]
    /// 상세 안에서 앞뒤 줄로 넘어가는 화면이면 지금 보는 줄
    var follow: String
    let content: Content
    let foot: Foot
    @Environment(\.adPane) private var pane

    init(_ title: String, items: [FTBarItem] = [], menu: [FTMenuItem] = [], follow: String = "", @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot = { EmptyView() }) {
        self.title = title; self.items = items; self.menu = menu; self.follow = follow; self.content = content(); self.foot = foot()
    }
    private var all: [FTBarItem] { menu.isEmpty ? items : items + [.more(menu)] }

    var body: some View {
        if AdLook.desk, let pane { desk(pane) } else if let pane {
            page.adTopBar(.white) {
                HStack(spacing: 8) {
                    Text(title).ft(18, .bold, .ftInk).lineLimit(1)
                    Spacer(minLength: 8)
                    ForEach(FTSlot.all(all)) { AdGlassButton($0.item) }
                    AdGlassButton(FTBarItem("close", .symbol("xmark"), "닫기") { pane.close() })
                }
                .padding(.leading, 22).padding(.trailing, 12).padding(.vertical, 10)
            }
            // 줄마다 새 화면으로 바뀌는 상세(.id)도 있어 처음 뜰 때도 알린다
            .onChange(of: follow, initial: true) { _, id in if !id.isEmpty { pane.mark(id) } }
        } else {
            page.background(Color.white.ignoresSafeArea()).ftBar(title, items: all)
        }
    }
    /// 맥 — 웹 상세 판과 같은 머리 52 · 묶음 사이 금 · 아래 단추
    private func desk(_ pane: AdPane) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(title).ft(14, .semibold, DA.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                ForEach(FTSlot.all(all)) { DABarButton(item: $0.item, plain: true) }
                if let step = pane.step {
                    DAIcon("arrow-up-2", "앞 줄  ↑", size: 15, enabled: pane.can(-1)) { step(-1) }
                    DAIcon("arrow-down-2", "다음 줄  ↓", size: 15, enabled: pane.can(1)) { step(1) }
                }
                DAIcon("x", "닫기  Esc", size: 16) { pane.close() }
            }
            .padding(.leading, 20).padding(.trailing, 10).frame(height: 52)
            ScrollView { DADetailStack { content }.padding(.horizontal, 20).padding(.bottom, 24) }
                .scrollDismissesKeyboard(.interactively)
            if Foot.self != EmptyView.self {
                Group(subviews: foot) { subs in
                    if !subs.isEmpty {
                        HStack(spacing: FT.buttonGap) { ForEach(subs) { $0 } }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 16)
                            .frame(maxWidth: .infinity).background(Color.white).overlay(alignment: .top) { Rectangle().fill(DA.line).frame(height: 1) }
                    }
                }
            }
        }
        .environment(\.daDetail, true)
        .onChange(of: follow, initial: true) { _, id in if !id.isEmpty { pane.mark(id) } }
    }
    @ViewBuilder private var page: some View {
        let scroll = ScrollView {
            VStack(alignment: .leading, spacing: 28) { content }
                .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        if Foot.self == EmptyView.self { scroll } else { scroll.ftBottomBar { HStack(spacing: FT.buttonGap) { foot } } }
    }
}

/// 두 칸 배치에서 머리줄 대신 쓰는 동그란 유리 단추(메뉴면 시스템 메뉴)
struct AdGlassButton: View {
    let item: FTBarItem
    private let fresh = FTFresh()
    init(_ item: FTBarItem) { self.item = item }
    var body: some View {
        if AdLook.desk { DABarButton(item: item, plain: true) } else { phone }
    }
    private var phone: some View {
        Group {
            if item.menu.isEmpty { Button { FTHaptic.tap(); item.action() } label: { face } } else {
                Menu {
                    ForEach(FTSlot.all(item.menu)) { slot in
                        let m = slot.item
                        if m.separated { Divider() }
                        Button(role: m.danger ? .destructive : nil, action: m.action) {
                            if let symbol = m.on ? "checkmark" : m.symbol { Label(m.title, systemImage: symbol) } else { Text(m.title) }
                        }
                    }
                } label: { face }
            }
        }
        .buttonStyle(.plain).disabled(!item.enabled).accessibilityLabel(item.label)
    }
    private var face: some View {
        Group { if let image = item.image { Image(uiImage: image) } else { Text(item.label).ft(15, .semibold, .ftInk) } }
            .frame(width: 40, height: 40).ftGlass(Circle(), interactive: true).contentShape(Circle())
    }
}

/// 상세 자료를 받는 동안
struct AdDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) { FTSkeleton(56, 56, radius: 28); VStack(alignment: .leading, spacing: 8) { FTSkeleton(140, 18); FTSkeleton(200, 13) } }
            ForEach(0..<6, id: \.self) { i in HStack(spacing: 14) { FTSkeleton(76, 15); FTSkeleton(CGFloat(210 - (i % 3) * 40), 15) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
