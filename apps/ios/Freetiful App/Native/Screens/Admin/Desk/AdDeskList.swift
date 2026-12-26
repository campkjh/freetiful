import SwiftUI

/// 목록 화면(맥) — 웹 ad3/split.tsx 와 같은 배치.
///   넓으면 [조절 칸 278 | 표], 좁으면 위에 [거르기] 막대가 서고 누르면 조절 칸이 옆에 펼쳐진다. 줄을 누르면 상세 440 이 오른쪽에서 밀려 나오고 표는 그만큼 좁아진다.
struct AdDeskList<Row: Identifiable, Filters: View, Summary: View, Cell: View, Detail: View>: View where Row.ID == String {
    let page: AdListPage<Row, Filters, Summary, Cell, Detail>
    private var list: AdList<Row> { page.list }

    @Environment(\.adTop) private var top
    @Environment(\.ftScreen) private var screen
    @State private var width: CGFloat = 0
    @State private var chosen: String?
    @State private var turn = 0
    @State private var unsaved = AdUnsaved()
    @State private var railOpen = false
    @State private var sets = 0
    @State private var working: String?
    @State private var opened = false
    @State private var hidden: Set<String> = []

    private var wide: Bool { width >= 999 }
    private var excel: FTMenuItem? { page.menu.first { $0.title.contains("엑셀") } }
    private var others: [FTMenuItem] { page.menu.filter { !$0.title.contains("엑셀") } }
    private var hasFilters: Bool { Filters.self != EmptyView.self }
    private var hasRail: Bool { hasFilters || page.search != nil }
    private var cols: [AdCol<Row>] { page.cols }
    private var toggles: [AdCol<Row>] { AdCol.fit(cols, viewWidth).filter { !($0.name ?? $0.head).isEmpty && !$0.fixed && $0.id != cols.first?.id } }
    private var showsRail: Bool { hasRail && (wide || railOpen && chosen == nil) }
    private var detailWidth: CGFloat { min(page.panelWidth, width * 0.62) }
    private var viewWidth: CGFloat { max(200, width - (showsRail ? 278 : 0) - (chosen == nil ? 0 : detailWidth)) }
    private var gutter: CGFloat { viewWidth <= 620 ? 14 : 24 }
    private var viewIn: CGFloat { viewWidth - gutter * 2 - (sideBy ? 304 + 34 : 0) }
    /// 옆 칸이 표 오른쪽에 나란히 서는 폭인가(좁으면 표 아래로)
    private var sideBy: Bool { page.aside != nil && viewWidth > 860 }
    private var store: String { "ad3-cols:" + page.title }

    var body: some View {
        VStack(spacing: 0) {
            if hasRail, !wide { chips }
            HStack(spacing: 0) {
                if showsRail { rail.transition(.move(edge: .leading).combined(with: .opacity)) }
                view.frame(width: viewWidth, alignment: .top)
                Spacer(minLength: 0)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)   // 창을 줄여도 폭이 따라 줄게
        .overlay(alignment: .trailing) { panel }
        .clipped()
        .background(Color.white)
        .animation(DA.ease, value: chosen == nil).animation(DA.ease, value: showsRail)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .adBar(page.title, items: page.items + (others.isEmpty ? [] : [.more(others)]))
        .task(id: page.key) { await list.reload(page.fetch) }
        .onChange(of: screen?.isVisible ?? true, initial: true) { _, on in if on { openFirst() } }
        .onChange(of: page.panelAsk?.wrappedValue) { _, id in if let id { page.panelAsk?.wrappedValue = nil; if chosen != id { change { chosen = id; turn += 1 } } } }
        .onAppear { hidden = Set((UserDefaults.standard.stringArray(forKey: store) ?? [])) }
        .onChange(of: takesKeys, initial: true) { _, on in on ? AdKeys.shared.put(keyId, on: screen, step: { step($0) }, close: { close() }) : AdKeys.shared.drop(keyId) }
        .onDisappear { AdKeys.shared.drop(keyId) }
    }

    // MARK: 좁은 폭 — 거르기 막대 52

    private var chips: some View {
        HStack(spacing: 6) {
            Button { railOpen.toggle(); if railOpen { close() } } label: {
                HStack(spacing: 5) { Mo("filter", 16, DA.text); Text(page.railName).ft(13, railOpen ? .semibold : .medium, railOpen ? DA.ink : DA.text); if sets > 0 { Text("\(sets)").ft(13, .bold, .ftBlue).monospacedDigit() } }
            }
            .buttonStyle(DAChipStyle(on: railOpen))
            setChips
            Spacer(minLength: 8)
            count.opacity(list.loaded && chosen == nil && !page.hidesCount ? 1 : 0)
        }
        .padding(.horizontal, 16).frame(height: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
        .zIndex(1)
    }
    private var count: some View {
        HStack(spacing: 0) { Text(list.total.comma).ft(13, .semibold, DA.ink).monospacedDigit().contentTransition(.numericText()); Text(page.unit).ft(13, .regular, DA.mute) }.fixedSize()
    }
    /// 지금 걸린 것들 — 거르기 묶음을 '걸린 칩' 모양으로 한 번 더 그린다
    private var setChips: some View {
        HStack(spacing: 6) {
            if let q = page.search?.text, !q.wrappedValue.isEmpty { DASetChip("‘\(q.wrappedValue)’") { q.wrappedValue = "" } }
            page.filters().environment(\.adFilterLook, .set).environment(\.adRailOpen) { railOpen = true; close() }
        }
        .onPreferenceChange(DASetCount.self) { n in MainActor.assumeIsolated { sets = n } }
    }

    // MARK: 조절 칸 278

    private var rail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if let search = page.search { DAGroup("찾기") { DASearch(search.placeholder, search.text) } }
                page.filters().environment(\.adFilterLook, .rail)
                if !toggles.isEmpty {
                    DAGroup("보일 칸") {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(toggles) { c in DACheckRow(title: c.name ?? c.head, on: !hidden.contains(c.id)) { flip(c.id) } }
                        }
                        .padding(.top, -3)
                    }
                }
                if let excel { DAGroup("내려받기", help: page.excelHelp) { DAWide("엑셀 내려받기", icon: "excel", .green, action: excel.action) } }
            }
            .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .frame(width: 278)
        .overlay(alignment: .trailing) { Rectangle().fill(DA.line).frame(width: 1) }
        // 넓은 폭에는 위 막대가 없으니 걸린 수를 셀 곳만 숨겨 둔다
    }
    private func flip(_ id: String) {
        if hidden.contains(id) { hidden.remove(id) } else { hidden.insert(id) }
        UserDefaults.standard.set(Array(hidden), forKey: store)
    }

    // MARK: 오른쪽 — 숫자 · 표

    private var view: some View {
        let shown = AdCol.fit(cols, viewWidth).filter { !hidden.contains($0.id) }
        let picks = !page.bulk.isEmpty
        let widths = AdCol.widths(shown, viewIn - (picks ? 38 : 0))
        let narrow = viewWidth <= 540, pad: CGFloat = narrow ? 6 : 10
        let now = chosen, picked = list.picked
        return ScrollViewReader { reader in
            ScrollView {
                HStack(alignment: .top, spacing: 34) {
                VStack(alignment: .leading, spacing: 0) {
                    if Summary.self != EmptyView.self { page.summary().padding(.bottom, 20) }
                    if wide, Summary.self == EmptyView.self || page.counted, !page.hidesCount {
                        HStack { count.opacity(list.loaded ? 1 : 0); Spacer() }.frame(minHeight: 36).padding(.bottom, 4)
                    }
                    if let head = page.tableHead { head.frame(minHeight: 36).padding(.bottom, 4) }
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                        Section {
                            rows(shown, widths, pad, narrow, now, picks ? picked : nil)
                        } header: {
                            if !cols.isEmpty { AdDeskHeadRow(cols: shown, widths: widths, pad: pad, pick: picks ? (list.rows.count > 0 && picked.count >= list.rows.count, !picked.isEmpty, pickAll) : nil) }
                        }
                    }
                    if let foot = page.tableFoot { foot }
                    if let aside = page.aside, !sideBy { aside.frame(width: 304).frame(maxWidth: .infinity).padding(.top, 34) }
                }
                if let aside = page.aside, sideBy { aside.frame(width: 304) }
                }
                .padding(.horizontal, gutter).padding(.top, viewWidth <= 620 ? 14 : 20).padding(.bottom, 116).id("위")
            }
            .environment(\.daWidth, viewWidth)
            .modifier(DAOrbSeat())
            .ftRefresh { await list.again() }
            .overlay(alignment: .bottom) { if !picked.isEmpty { pickBar(picked).padding(.bottom, 22).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .animation(.ftSpring, value: picked.isEmpty)
            .onChange(of: top) { _, _ in withAnimation(DA.ease) { reader.scrollTo("위", anchor: .top) } }
            .onChange(of: page.key) { _, _ in reader.scrollTo("위", anchor: .top) }
            .onChange(of: turn) { _, _ in if let id = chosen { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id) } } }
        }
    }

    @ViewBuilder private func rows(_ shown: [AdCol<Row>], _ widths: [CGFloat], _ pad: CGFloat, _ narrow: Bool, _ now: String?, _ picked: Set<String>?) -> some View {
        if list.showsSkeleton {
            ForEach(0..<8, id: \.self) { AdDeskRowSkeleton(widths: widths.isEmpty ? [viewIn] : widths, pad: pad, n: $0) }
        } else if let error = list.error, list.rows.isEmpty {
            FTErrorView(message: error) { Task { await list.again() } }.frame(maxWidth: .infinity, minHeight: 300)
        } else if list.rows.isEmpty {
            (page.blank ?? FTEmpty(page.empty, page.search?.text.wrappedValue.isEmpty == false ? "찾는 말을 바꿔 보세요" : nil)).frame(maxWidth: .infinity, minHeight: 300)
        } else {
            ForEach(list.rows) { item in
                Group {
                    if cols.isEmpty {
                        AdDeskPlainRow(on: now == item.id, picked: picked?.contains(item.id), tap: { choose(item.id) }, pick: { flipPick(item.id) }) { page.row(item) }
                    } else {
                        AdDeskRow(item: item, cols: shown, widths: widths, pad: pad, narrow: narrow, on: now == item.id, picked: picked?.contains(item.id), off: page.off(item), tap: { choose(item.id) }, pick: { flipPick(item.id) })
                    }
                }
                .id(item.id)
                .opacity(list.busy ? 0.45 : 1)
                .onAppear { if item.id == list.rows.last?.id { Task { await list.more() } } }
            }
            if list.hasMore {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("\(list.rows.count.comma) / \(list.total.comma)\(page.unit)").ft(12.5, .regular, DA.mute).monospacedDigit() }.frame(maxWidth: .infinity).frame(height: 56)
            }
        }
    }

    // MARK: 여럿 처리

    private func pickAll() { FTHaptic.select(); list.picked = list.picked.count >= list.rows.count ? [] : Set(list.rows.map(\.id)) }
    private func flipPick(_ id: String) { FTHaptic.select(); if list.picked.contains(id) { list.picked.remove(id) } else { list.picked.insert(id) } }
    private func pickBar(_ picked: Set<String>) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) { Text("\(picked.count)\(page.unit)").ft(14, .bold, .white).monospacedDigit().contentTransition(.numericText()); Text("고름").ft(14, .medium, .white) }.padding(.trailing, 10)
            ForEach(page.bulk) { job in
                Button {
                    Task {
                        working = job.id
                        let before = list.changes
                        await job.run(Array(picked))
                        working = nil
                        if list.changes != before { list.picked = [] }
                    }
                } label: {
                    Text(job.id).ft(13, .semibold, DA.ink).opacity(working == job.id ? 0 : 1).overlay { if working == job.id { ProgressView().controlSize(.small) } }
                        .padding(.horizontal, 12).frame(height: 34).background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(DAPress()).disabled(working != nil)
            }
            Button { list.picked = [] } label: { Mo("x", 16, .white).frame(width: 34, height: 34).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }.buttonStyle(DAPress()).accessibilityLabel("고르기 풀기")
        }
        .padding(8).padding(.leading, 10)
        .ftGlass(RoundedRectangle(cornerRadius: 18, style: .continuous), tint: DA.ink.opacity(0.92), interactive: true)
        .shadow(color: Color(ft: 0x14183C).opacity(0.24), radius: 25, y: 18)
    }

    // MARK: 상세 440

    @ViewBuilder private var panel: some View {
        if let id = chosen {
            VStack(spacing: 0) {
                page.detail(id).id("\(turn) \(id)")
                    .environment(\.adPane, AdPane(close: close, mark: { chosen = $0 }, unsaved: unsaved, step: step, can: can))
                    .environment(\.adWide, false).environment(\.daWidth, detailWidth).environment(\.daDetail, true)
                    .transition(.opacity)
            }
            .frame(width: detailWidth).frame(maxHeight: .infinity)
            .background(Color.white)
            .overlay(alignment: .leading) { Rectangle().fill(DA.line).frame(width: 1) }
            .background { Rectangle().fill(.white).shadow(color: Color(ft: 0x14183C).opacity(0.10), radius: 28, x: -14) }
            .transition(.move(edge: .trailing))
            .zIndex(2)
        }
    }
    private func choose(_ id: String) {
        if let tap = page.deskTap, let row = list[id] { return tap(row) }
        guard chosen != id else { return close() }
        change { chosen = id; turn += 1 }
    }
    private func close() { if chosen != nil { change { chosen = nil } } }
    /// 다른 줄로 바꾸거나 닫는다 — 고치던 것이 있으면 먼저 묻는다
    private func change(_ go: @escaping () -> Void) {
        func move() { unsaved.ask = nil; withAnimation(DA.ease) { go() } }
        guard let ask = unsaved.ask else { return move() }
        Task { if await ask() { move() } }
    }
    private func can(_ n: Int) -> Bool { chosen.flatMap { id in list.rows.firstIndex { $0.id == id } }.map { list.rows.indices.contains($0 + n) } ?? false }
    private func step(_ n: Int) {
        guard let id = chosen, let i = list.rows.firstIndex(where: { $0.id == id }), list.rows.indices.contains(i + n) else { return }
        change { chosen = list.rows[i + n].id; turn += 1 }
    }
    private func openFirst() {
        guard !opened else { return }
        opened = true
        guard !page.opening.isEmpty else { return }
        DispatchQueue.main.async { chosen = page.opening }
    }
    /// ↑ ↓ 앞뒤 줄 · Esc 닫기 — 상세가 열려 있고 이 화면이 보일 때만
    @Environment(\.adActive) private var active
    @State private var keyId = UUID()
    private var takesKeys: Bool { chosen != nil && active && screen?.isVisible ?? true }
}

/// 상세 판이 받는 키 — 맥에서는 스크롤과 '뒤로'가 먼저 가져가서 앱이 직접 건네준다(MacApp.keyCommands)
@MainActor @Observable
final class AdKeys {
    static let shared = AdKeys()
    struct Hand { let id: UUID; let screen: FTScreenModel?; let step: (Int) -> Void; let close: () -> Void }
    private var hands: [Hand] = []
    /// 그 화면에 열려 있는 상세 — 새 창으로 띄운 화면의 것과 섞이지 않게 화면으로 찾는다
    func hand(on screen: FTScreenModel?) -> Hand? { screen.flatMap { s in hands.last { $0.screen === s } } }
    func put(_ id: UUID, on screen: FTScreenModel?, step: @escaping (Int) -> Void, close: @escaping () -> Void) { drop(id); hands.append(Hand(id: id, screen: screen, step: step, close: close)) }
    func drop(_ id: UUID) { hands.removeAll { $0.id == id } }
}

/// 칸 정의가 없는 목록 — 줄 하나를 통째로
struct AdDeskPlainRow<Content: View>: View {
    let on: Bool
    var picked: Bool?
    let tap: () -> Void
    let pick: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var over = false
    var body: some View {
        HStack(spacing: 0) {
            if let picked { Button(action: pick) { DACheck(on: picked).padding(.leading, 10).frame(width: 38, alignment: .leading).frame(maxHeight: .infinity).contentShape(Rectangle()) }.buttonStyle(.plain) }
            content().padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 11).frame(minHeight: 62)
        .background(on ? Color(ft: 0xF4F4F7) : over ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottom) { Rectangle().fill(DA.hair).frame(height: 1).opacity(on || over ? 0 : 1) }
        .contentShape(Rectangle()).onTapGesture(perform: tap).onHover { over = $0 }
    }
}

/// 오른쪽 아래 AI 구슬 — 목록을 내리면 비켜나고(오른쪽 단추를 가리지 않게), 올리거나 끝에 닿으면 돌아온다. 구슬은 맥 프로그램이 그린다
@MainActor @Observable
final class DAOrb {
    static let shared = DAOrb()
    private(set) var away = false
    @ObservationIgnored private var at: CGFloat = 0
    func moved(_ y: CGFloat, left: CGFloat) {
        guard abs(y - at) >= 6 else { return }
        let next = y > at && y > 24 && left > 60
        at = y
        if away != next { away = next }
    }
    func back() { at = 0; if away { away = false } }
}
struct DAOrbSeat: ViewModifier {
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: [CGFloat].self) { g in [(g.contentOffset.y + g.contentInsets.top).rounded(), (g.contentSize.height - g.visibleRect.maxY).rounded()] } action: { _, v in DAOrb.shared.moved(v[0], left: v[1]) }
            .onAppear { DAOrb.shared.back() }
    }
}
