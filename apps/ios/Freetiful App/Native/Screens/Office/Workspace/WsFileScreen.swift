import SwiftUI

/// 시트 한 장(주소로 여는 화면) — 좁으면 목록, 넓으면 표 · 보드
struct WsFileScreen: View {
    private let hint: String?
    @State private var model: WsFileModel
    @State private var width: CGFloat = 0
    init(id: String, query: [String: String]) {
        hint = query["title"]
        _model = State(initialValue: WsFileModel(id, tab: query["sheet"]))
    }
    var body: some View {
        Group { if width > 0 { WsSheetPane(model: model, wide: width >= WsLook.wide, embed: false, hint: hint) } else { Color.white } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.white)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .ftBar(model.view?.file.title.ofNil ?? hint ?? "시트", items: items)
            .onAppear { model.changed = { WsStore.shared.soon() } }
    }
    private var items: [FTBarItem] {
        guard let url = model.view?.file.url.ofNil else { return [] }
        return [FTBarItem("open", .icon("of-share"), "구글 시트로 열기") { ofOpenGoogle(url) }]
    }
}

enum WsLook {
    /// 이만큼 넓으면 PC 판(펼친 듀오 · 맥)
    static let wide: CGFloat = 700
    /// 오른쪽 줄 판
    static func side(_ width: CGFloat) -> CGFloat { width >= 1000 ? 372 : 332 }
}

/// 시트 한 장의 속 — 폰은 한 줄에 하나씩 깔끔한 목록, 넓으면 그 자리에서 고치는 표나 보드 + 오른쪽 줄 판
struct WsSheetPane: View {
    @Bindable var model: WsFileModel
    let wide: Bool
    /// 워크스페이스 오른쪽 칸 — 제목 줄을 스스로 그린다
    let embed: Bool
    let hint: String?
    /// 오른쪽 줄 판이 열렸다(왼쪽 목록을 접을 때)
    var sideOpen: (Bool) -> Void = { _ in }
    enum Open: Equatable { case row(Int), new }
    @State private var open: Open?
    @State private var board = FTStore.string("office.ws.look") == "board"
    @State private var width: CGFloat = 0

    var body: some View {
        Group { if wide { desk } else { phone } }
            .task { await model.load() }
            .onDisappear { model.stop() }
            .onChange(of: model.tab) { open = nil }
            .onChange(of: open != nil) { _, on in sideOpen(on) }
            .onChange(of: wide) { _, now in if !now { open = nil } }
    }
    private var file: WsFile? { model.view?.file }

    // MARK: 폰

    private var phone: some View {
        VStack(spacing: 0) {
            tabs
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        if let sheet = model.sheet {
                            if !model.live.isEmpty {
                                WsSearch(hint: "이름, 번호, 메모 찾기", text: $model.q).padding(.horizontal, 20).padding(.top, 14)
                                filters(sheet).padding(.top, 4).padding(.bottom, 4)
                            }
                            if model.rows.isEmpty { nothing.padding(.top, 72) }
                            ForEach(model.rows) { row in
                                WsRowLine(sheet: sheet, row: row, main: model.main, done: model.done.contains(row.r)) { show(row) }
                            }
                            if !model.rows.isEmpty { Text("\(model.rows.count)줄\(sheet.truncated ? " · 줄이 많아 앞부분만 보여요" : "")").ft(13, .regular, .ftMute).frame(maxWidth: .infinity).padding(.top, 18) }
                        } else { waiting }
                    }
                    .padding(.bottom, 96)
                }
                .scrollDismissesKeyboard(.immediately)
                .ftRefresh { await model.load() }
                .onChange(of: model.tab) { reader.scrollTo("top", anchor: .top) }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if model.canAdd {
                Button { FTHaptic.tap(); add() } label: { OfIcon("plus", 26, .white).frame(width: 56, height: 56).ftButtonGlass(Color.ftPrimary, in: Circle()) }
                    .buttonStyle(FTPress(scale: 0.93)).accessibilityLabel("새 줄").padding(18).transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
    }
    private func show(_ row: WsRow) {
        FTDialog.present { close in WsLiveRow(model: model, r: row.r) { close(nil) } }
    }
    private func add() {
        if wide { withAnimation(.ftOut(0.28)) { open = .new }; return }
        guard let sheet = model.sheet else { return }
        FTDialog.present { close in WsNewRow(file: model.id, sheet: sheet, side: false, saved: saved) { close(nil) } }
    }
    private func saved(_ row: WsRow) { if let sheet = model.sheet { withAnimation(.ftSnappy) { model.patch(sheet.name, row) } }; model.changed() }

    // MARK: 넓은 화면

    private var desk: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                head
                tabs
                if let sheet = model.sheet {
                    if !model.live.isEmpty { tools(sheet) }
                    if model.rows.isEmpty { nothing.frame(maxHeight: .infinity) }
                    else if board, let by { WsBoard(model: model, sheet: sheet, rows: model.rows, by: by, selected: selected) { go(.row($0)) } }
                    else {
                        WsTable(model: model, sheet: sheet, rows: model.rows, sort: model.sort, selected: selected, busy: model.saver.busy) { go(.row($0)) }
                            .overlay(alignment: .top) { Color(ft: 0xEEF0F3).frame(height: 1) }
                            .ignoresSafeArea(.container, edges: .bottom)
                    }
                } else { waiting; Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity)
            if let sheet = model.sheet, let file, open != nil {
                Color(ft: 0xEEF0F3).frame(width: 1).ignoresSafeArea(.container, edges: .bottom)
                Group {
                    if case .row(let r) = open, let row = sheet.rows.first(where: { $0.r == r }) {
                        WsRowDetail(file: file, sheet: sheet, row: row, saver: model.saver, side: true, canDelete: model.canAdd, gone: { Task { await model.load() }; model.changed() }) { go(nil) }.id(r)
                    } else if open == .new { WsNewRow(file: model.id, sheet: sheet, side: true, saved: saved) { go(nil) } }
                }
                .frame(width: WsLook.side(width)).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .clipped()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
    private var selected: Int? { if case .row(let r) = open { r } else { nil } }
    private var by: Int? { model.boardBy.flatMap { model.choices.contains($0) ? $0 : nil } ?? model.choices.first }
    private func go(_ next: Open?) { withAnimation(.ftOut(0.28)) { open = next } }

    private var head: some View {
        HStack(spacing: 10) {
            if embed {
                VStack(alignment: .leading, spacing: 2) {
                    Text(file?.title ?? hint ?? "시트").ft(20, .bold, .ftInk, ls: -0.4).lineLimit(1)
                    Text([file?.folder, WsText.ago(file?.updated).map { "\($0) 수정" }].compactMap { $0 }.joined(separator: " · ").ofNil ?? " ").ft(13, .regular, .ftHint).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if !model.choices.isEmpty { look }
            if embed, let url = file?.url.ofNil {
                Button { FTHaptic.tap(); ofOpenGoogle(url) } label: { OfIcon("share", 20, .ftHint).frame(width: 40, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel("구글 시트로 열기").help("구글 시트로 열기")
            }
            if model.canAdd {
                Button { FTHaptic.tap(); add() } label: {
                    HStack(spacing: 5) { OfIcon("plus", 17, .white); Text("새 줄").ft(15, .semibold, .white) }
                        .padding(.leading, 12).padding(.trailing, 16).frame(height: 40).ftButtonGlass(Color.ftBlue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.96)).keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }
        .padding(.horizontal, 20).padding(.top, embed ? 18 : 6).padding(.bottom, 6)
    }
    /// 표 | 보드
    private var look: some View {
        Picker("보는 방법", selection: Binding { board } set: { v in FTHaptic.select(); withAnimation(.ftOut(0.25)) { board = v }; FTStore.set("office.ws.look", v ? "board" : "table") }) {
            Text("표").tag(false)
            Text("보드").tag(true)
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 124)
    }
    private func tools(_ sheet: WsSheet) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                WsSearch(hint: "이름, 번호, 메모 찾기", text: $model.q, height: 40).frame(width: 240)
                filters(sheet, inset: 0)
            }
            .padding(.leading, 20).padding(.vertical, 10)
            if board, model.choices.count > 1 {
                HStack(spacing: 14) {
                    ForEach(model.choices, id: \.self) { c in
                        Button { FTHaptic.select(); withAnimation(.ftOut(0.25)) { model.boardBy = c } } label: { Text("\(sheet.short(c))별").ft(14, .semibold, by == c ? .ftInk : .ftMute).frame(height: 28).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.96))
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
    }

    // MARK: 같이 쓰는 것

    @ViewBuilder private var tabs: some View {
        if let sheets = model.view?.sheets, sheets.count > 1, let tab = model.tab {
            FTUnderTabs(items: sheets.map { ($0.name, $0.name) }, now: tab, size: 16, height: 46) { t in FTHaptic.select(); model.tab = t }
                .overlay(alignment: .bottom) { Color(ft: 0xEEF0F3).frame(height: 1) }
        }
    }
    /// 고르는 칸마다 하나씩 + 끝난 일 보기
    private func filters(_ sheet: WsSheet, inset: CGFloat = 20) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(model.choices.prefix(5), id: \.self) { c in filter(sheet, c) }
                if !model.done.isEmpty, model.pick.isEmpty {
                    Button { FTHaptic.select(); withAnimation(.ftOut(0.25)) { model.showDone.toggle() } } label: { word("끝난 일 \(model.done.count)", model.showDone, arrow: false) }
                        .buttonStyle(FTPress(scale: 0.96)).accessibilityAddTraits(model.showDone ? .isSelected : [])
                }
            }
            .padding(.leading, inset).padding(.trailing, 20)
        }
        .scrollIndicators(.hidden)
    }
    private func filter(_ sheet: WsSheet, _ c: Int) -> some View {
        let count = Dictionary(model.live.map { ($0.trimmed(c), 1) }, uniquingKeysWith: +), now = model.pick[c]
        return Menu {
            Picker(sheet.title(c), selection: Binding { now ?? "\u{0}" } set: { v in FTHaptic.select(); withAnimation(.ftOut(0.25)) { model.pick[c] = v == "\u{0}" ? nil : v } }) {
                Text("전체").tag("\u{0}")
                ForEach(sheet.options(c).filter { count[$0] != nil }, id: \.self) { o in Text("\(o) (\(count[o] ?? 0))").tag(o) }
                if let n = count[""] { Text("비어 있음 (\(n))").tag("") }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: { word(now.map { $0.isEmpty ? "\(sheet.short(c)) 비어 있음" : $0 } ?? sheet.short(c), now != nil, arrow: true) }
    }
    private func word(_ t: String, _ on: Bool, arrow: Bool) -> some View {
        HStack(spacing: 3) {
            Text(t).ft(14.5, .semibold, on ? .ftPrimary : .ftHint, ls: -0.2).lineLimit(1).fixedSize()
            if arrow { OfIcon("arrowDown", 13, on ? .ftPrimary : .ftHint) }
        }
        .frame(height: 38).contentShape(Rectangle())
    }
    private var nothing: some View {
        VStack(spacing: 6) {
            Text(model.live.isEmpty ? "아직 적힌 줄이 없어요" : "맞는 줄이 없어요").ft(16.5, .semibold, .ftInk2)
        }
        .frame(maxWidth: .infinity)
    }
    @ViewBuilder private var waiting: some View {
        if let e = model.error {
            VStack(spacing: 16) {
                Text(e).ft(16.5, .semibold, .ftInk2)
                FTPill(title: "다시 불러오기", height: 40) { Task { await model.retry() } }
            }
            .frame(maxWidth: .infinity).padding(.top, 90)
        } else {
            VStack(alignment: .leading, spacing: 0) { ForEach([0.92, 0.7, 0.84, 0.96, 0.64, 0.88, 0.76], id: \.self) { w in FTSkeleton(330 * w, 22, radius: 7).padding(.vertical, 20) } }.padding(.horizontal, 20).padding(.top, 8)
        }
    }
}

/// 시트 위에 뜬 줄 — 자료가 바뀌면 따라 바뀐다. 줄이 없어지면 닫는다
private struct WsLiveRow: View {
    let model: WsFileModel
    let r: Int
    let close: () -> Void
    var body: some View {
        if let sheet = model.sheet, let file = model.view?.file, let row = sheet.rows.first(where: { $0.r == r }) {
            WsRowDetail(file: file, sheet: sheet, row: row, saver: model.saver, side: false, canDelete: model.canAdd, gone: { Task { await model.load() }; model.changed() }, close: close)
        } else { Color.white.frame(height: 200).onAppear(perform: close) }
    }
}

/// 폰 목록 한 줄 — 제목 · 날짜와 담당 · 오른쪽에 상태(없으면 체크 진행)
private struct WsRowLine: View {
    let sheet: WsSheet
    let row: WsRow
    let main: Int?
    let done: Bool
    let action: () -> Void
    var body: some View {
        let s = WsSummary(sheet, row), today = CalDay.today, cells = row.cells.indices
        let day = cells.first { sheet.op($0) == .day && !row.trimmed($0).isEmpty }
        let late = day.map { !done && sheet.col(.status) != nil && CalDay(sheet.day(row, $0, today)).map { $0 < today } == true } ?? false
        let checks = sheet.headers.indices.filter { sheet.op($0) == .check }
        let choice = main ?? (checks.isEmpty ? cells.first { sheet.op($0) == .choice && sheet.kinds[$0] != .owner && !row.trimmed($0).isEmpty } : nil)
        let state = choice.map(row.trimmed) ?? ""
        let extra = cells.filter { $0 != s.titleCol && $0 != day && $0 != choice && !s.used.contains($0) && sheet.op($0) == .text && sheet.uses[$0] != .link && sheet.uses[$0] != .phone && !row.trimmed($0).isEmpty }.prefix(day == nil ? 2 : 1).map(row.trimmed)
        let rest = ([s.owner] + extra).filter { !$0.isEmpty }.joined(separator: " · "), when = day.map { sheet.text(row, $0, short: true, today) } ?? ""
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.title.ofNil ?? "\(row.r)행").ft(16.5, .semibold, done ? .ftMute : .ftInk, lh: 1.4, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                    if !when.isEmpty || !rest.isEmpty {
                        (Text(when).foregroundStyle(late ? Color.ftRed : .ftHint) + Text(when.isEmpty || rest.isEmpty ? rest : " · \(rest)").foregroundStyle(Color.ftHint)).font(.ft(14)).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !state.isEmpty { WsState(text: state, faint: done) }
                else if main == nil, !checks.isEmpty { Text("\(checks.count { sheet.isOn($0, row.cell($0)) })/\(checks.count)").ft(14.5, .semibold, .ftHint).monospacedDigit() }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .buttonStyle(FTRowPress())
    }
}

/// 상태 글자(알약 없이)
struct WsState: View {
    let text: String
    var faint = false
    var body: some View {
        let fg = WsText.tone(text).fg
        Text(text).ft(14.5, .semibold, faint ? .ftMute : fg == .ftInk2 ? .ftHint : fg, ls: -0.2).lineLimit(1).frame(maxWidth: 116, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
    }
}
