import SwiftUI

/// 시트 한 장 — 탭 · 찾기 · 상태 거르기 · 줄(카드 또는 표). 줄을 누르면 고치기 창
struct WsFileScreen: View {
    private let hint: String?
    /// 바로 열 줄(캘린더 · 홈 목록 · 채팅 바로가기)
    private let focus: (sheet: String, r: Int)?
    @State private var model: WsFileModel
    @State private var found = false
    /// 캘린더에서 왔다 — 그 줄 창을 닫으면 캘린더로 돌아간다
    @State private var back: Bool
    @State private var table = FTStore.bool("office.ws.table")
    @Environment(\.ftScreen) private var screen
    @Environment(\.ftNav) private var nav

    init(id: String, query: [String: String]) {
        hint = query["title"]
        let r = Int(query["r"] ?? "") ?? 0
        focus = query["sheet"].flatMap { r > 0 ? ($0, r) : nil }
        _model = State(initialValue: WsFileModel(id, tab: query["sheet"]))
        _back = State(initialValue: query["back"] == "1")
    }

    var body: some View {
        ScrollViewReader { reader in
            VStack(spacing: 0) {
                head
                if let e = model.error {
                    ScrollView { WsFailed(text: e) { Task { await model.retry() } }.padding(16).ftReadable(760) }
                } else if let sheet = model.sheet {
                    if table { tools(sheet).padding(.horizontal, 16).padding(.top, 12); grid(sheet) } else { cards(sheet) }
                } else { waiting }
            }
            .onChange(of: model.view == nil ? 0 : model.fresh ? 2 : 1, initial: true) { arrive(reader) }
            .onChange(of: model.tab) { reader.scrollTo("top", anchor: .top) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white)
        .overlay(alignment: .bottomTrailing) { if model.sheet?.canEdit == true { plus.transition(.scale(scale: 0.6).combined(with: .opacity)) } }
        .ftBar(model.view?.file.title.ofNil ?? hint ?? "시트", items: items) { leave() }
        .task {
            // 캘린더에서 바로 오면 내 이름 · 직함을 아직 모른다(내 줄 판정에 쓴다)
            async let me: Void = WsStore.shared.home == nil ? WsStore.shared.loadHome() : ()
            await model.load()
            await me
        }
        .onDisappear { model.stop() }
    }

    private var items: [FTBarItem] {
        guard let url = model.view?.file.url.ofNil else { return [] }
        return [FTBarItem("look", .icon(table ? "of-listLines" : "of-tableHorizontal"), table ? "카드로 보기" : "표로 보기") {
            withAnimation(.ftOut(0.3)) { table.toggle() }
            FTStore.set("office.ws.table", table)
        }, FTBarItem("open", .icon("of-share"), "구글 시트로 열기") { ofOpenGoogle(url) }]
    }

    // MARK: 머리

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let f = model.view?.file {
                (Text(f.role).font(.ft(12, .bold)).foregroundStyle(Color.ftPrimary)
                    + Text([f.folder, WsText.ago(f.updated).map { "\($0) 수정" }].compactMap { $0 }.map { " · \($0)" }.joined()).font(.ft(12)).foregroundStyle(Color.ftHint))
                    .lineLimit(1).padding(.horizontal, 20)
            }
            if let sheets = model.view?.sheets, sheets.count > 1 {
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) { ForEach(sheets) { s in WsChip(title: s.name, count: s.rows.count, on: s.name == model.tab) { model.tab = s.name }.id(s.name) } }
                        .ftGlassGroup(4).padding(.horizontal, 16)
                    }
                    .ftChipScroll()
                    .scrollIndicators(.hidden)
                    .onChange(of: model.tab, initial: true) { _, next in if let next { withAnimation(.ftSnappy) { reader.scrollTo(next) } } }
                }
            }
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tools(_ sheet: WsSheet) -> some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 10) {
            WsSearch(hint: "\(sheet.name)에서 찾기", text: $model.q)
            if !sheet.statuses.isEmpty || model.doneCount > 0 {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        WsChip(title: "전체", on: model.status == nil) { model.status = nil }
                        ForEach(sheet.statuses, id: \.self) { s in
                            WsChip(title: s, on: model.status == s, fg: WsText.tone(s).fg) { model.status = model.status == s ? nil : s }
                        }
                    }
                    .ftGlassGroup(4)
                    .padding(.horizontal, 16)
                }
                .ftChipScroll()
                .scrollIndicators(.hidden).padding(.horizontal, -16)
            }
            if !sheet.canEdit { WsNote(icon: "info", text: "\(model.view?.file.role ?? "") 시트라 보기만 할 수 있어요. 담당자가 나인 줄은 고칠 수 있어요.") }
        }
    }

    // MARK: 줄

    private func cards(_ sheet: WsSheet) -> some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                tools(sheet).padding(.top, 12).padding(.bottom, 2).id("top")
                if model.rows.isEmpty { nothing(sheet) }
                ForEach(model.rows) { row in
                    WsRowCard(sheet: sheet, row: row, mine: model.mine(row), flash: model.flash == row.r) { edit(row, sheet) }.id(row.r)
                }
                foot(sheet).padding(.top, 6)
            }
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.bottom, 96)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.load() }
    }
    private func grid(_ sheet: WsSheet) -> some View {
        VStack(spacing: 0) {
            if model.rows.isEmpty { ScrollView { nothing(sheet).padding(16) } } else {
                WsTable(sheet: sheet, rows: model.rows, flash: model.flash) { row, col in edit(row, sheet, at: col) }
                    .ignoresSafeArea(edges: .bottom)
            }
            foot(sheet).padding(.vertical, 10).padding(.trailing, sheet.canEdit ? 84 : 0)
        }
        .padding(.top, 12)
    }
    private func nothing(_ sheet: WsSheet) -> some View {
        Text(sheet.rows.isEmpty ? "아직 줄이 없어요" : "맞는 줄이 없어요").ft(14.5, .regular, .ftHint).padding(18).frame(maxWidth: .infinity).wsCard()
    }
    private func foot(_ sheet: WsSheet) -> some View {
        HStack(spacing: 12) {
            Text("\(model.rows.count)줄\(sheet.truncated ? " · 줄이 많아 앞부분만 보여요" : "")").ft(13, .regular, .ftMute)
            if model.doneCount > 0, model.status == nil {
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.3)) { model.showDone.toggle() } } label: {
                    Text("끝난 \(model.doneCount)줄 \(model.showDone ? "숨기기" : "보기")").ft(13, .semibold, .ftBlue).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.96))
            }
        }
        .frame(maxWidth: .infinity)
    }
    private var waiting: some View {
        VStack(spacing: 10) { ForEach(0..<4, id: \.self) { _ in FTSkeleton(nil, 96, radius: 18) } }
            .frame(maxWidth: 760).frame(maxWidth: .infinity).padding(16)
    }
    private var plus: some View {
        Button { FTHaptic.tap(); add() } label: {
            OfIcon("plus", 26, .white).frame(width: 56, height: 56).ftButtonGlass(Color.ftPrimary, in: Circle())
        }
        .buttonStyle(FTPress(scale: 0.93)).accessibilityLabel("줄 추가").padding(18)
    }

    // MARK: 하는 일

    /// 가리킨 줄로 가서 고치기 창을 연다(한 번만)
    private func arrive(_ reader: ScrollViewProxy) {
        guard let focus, !found, model.view != nil else { return }
        guard let row = target else {
            // 보관해 둔 내용에 없으면 새로 읽은 다음에 다시 본다
            if model.fresh { found = true; lost() }
            return
        }
        found = true
        // 끝난 줄을 숨겨 두었어도 가리킨 줄은 보인다
        if !model.rows.contains(where: { $0.r == row.r }) { model.showDone = true }
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            reader.scrollTo(row.r, anchor: .center)
            model.shine(row.r)
            // 화면이 다 밀려 들어오고 새로 읽은 다음에 창을 올린다(답이 늦으면 보관해 둔 내용으로)
            for _ in 0..<50 where screen?.isVisible == false || !model.fresh { try? await Task.sleep(for: .milliseconds(50)) }
            try? await Task.sleep(for: .milliseconds(140))
            guard let sheet = model.sheet, sheet.name == focus.sheet else { return }
            if let now = target { edit(now, sheet) } else { lost() }
        }
    }
    private var target: WsRow? { model.sheet.flatMap { s in s.name == focus?.sheet ? s.rows.first { $0.r == focus?.r } : nil } }
    private func lost() { ofToast("그 줄을 찾지 못했어요 — 줄이 옮겨졌을 수 있어요") }
    private func edit(_ row: WsRow, _ sheet: WsSheet, at col: Int? = nil) {
        guard screen?.isVisible != false, let file = model.view?.file else { return }
        let home = back && row.r == focus?.r && sheet.name == focus?.sheet
        FTDialog.present(onDismiss: { if home { calendar() } }) { close in
            WsRowEditor(file: file.id, url: file.url, sheet: sheet, row: row, editable: sheet.canEdit || model.mine(row), canDelete: sheet.canEdit, start: col) { act in took(act, sheet, close) }
        }
    }
    private func add() {
        guard let sheet = model.sheet, let file = model.view?.file else { return }
        FTDialog.present { close in WsRowEditor(file: file.id, url: file.url, sheet: sheet, row: nil, editable: true, canDelete: false) { act in took(act, sheet, close) } }
    }
    private func took(_ act: WsRowEditor.Act, _ sheet: WsSheet, _ close: ((() -> Void)?) -> Void) {
        switch act {
        case .close: close(nil)
        case .saved(let row): model.patch(sheet.name, row); close { model.shine(row.r) }
        case .fresh(let row): model.patch(sheet.name, row)
        case .reload: Task { await model.load() }; close(nil)
        }
    }

    /// ← 와 밀어서 뒤로 — 물러나는 일은 공용이 하고, 캘린더에서 왔으면 밑에 깔린 칸만 캘린더로 맞춰 둔다
    private func leave() -> Bool {
        if back { toCalendar() }
        return true
    }
    private func toCalendar() {
        // 채팅 바로가기로 들어왔으면 밑에 워크스페이스가 깔려 있다
        if ChatOffice.shared.section != .schedule { ChatOffice.shared.open(["office": "schedule"]) }
    }
    private func calendar() {
        back = false
        toCalendar()
        nav.pop()
    }
}

/// 줄 하나 = 카드 — 제목 · 상태 · 날짜 · 담당 · 그 밖의 칸 셋
private struct WsRowCard: View {
    let sheet: WsSheet
    let row: WsRow
    let mine: Bool
    let flash: Bool
    let action: () -> Void

    var body: some View {
        let s = WsSummary(sheet, row), today = CalDay.today, late = s.date.map { $0 < today } == true && !s.done
        Button { FTHaptic.tap(); action() } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Text(s.title.ofNil ?? "\(row.r)행 (제목 없음)").strikethrough(s.done, color: .ftMute)
                        .ft(16, .bold, s.title.isEmpty ? .ftMute : .ftInk, lh: 1.38, ls: -0.3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    WsStatus(text: s.status)
                }
                if s.date != nil || !s.dateText.isEmpty || !s.owner.isEmpty || !s.priority.isEmpty || mine {
                    FTFlow(gap: 12, lineGap: 6) {
                        if s.date != nil || !s.dateText.isEmpty { when(s, late ? .ftRed : s.date == today ? .ftBlue : .ftInk2, strong: late || s.date == today, today) }
                        if !s.owner.isEmpty { meta("user", s.owner) }
                        if !s.priority.isEmpty { meta("flag", s.priority) }
                        if mine { Text("내 업무").ft(13.5, .bold, .ftBlue) }
                    }
                }
                let extra = rest(s.used)
                if !extra.isEmpty {
                    Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 3) {
                        ForEach(extra, id: \.0) { c, v in
                            GridRow {
                                Text(sheet.title(c)).ft(13, .regular, .ftHint, lh: 1.45).lineLimit(1).fixedSize()
                                Text(v).ft(13, .regular, .ftInk2, lh: 1.45).lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 15).padding(.horizontal, 16)
            .opacity(s.done ? 0.62 : 1)
            .wsCard(18)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.ftBlue, lineWidth: 2).opacity(flash ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
    }
    private func when(_ s: WsSummary, _ color: Color, strong: Bool, _ today: CalDay) -> some View {
        let day = s.date.map { "\($0.dot)(\(CalDate.dow[$0.dow]))" } ?? s.dateText
        let end = s.end.flatMap { $0 != s.date ? " ~ \($0.dot)" : nil } ?? "", time = WsText.time(s.time).map { " \($0)" } ?? ""
        return HStack(spacing: 4) {
            OfIcon("calendarLine", 14, color)
            Text(day + end + time).font(.ft(13.5, strong ? .semibold : .regular)).foregroundStyle(color)
                + Text(s.date.map { " · \(WsText.rel($0, today))" } ?? "").font(.ft(13.5, strong ? .semibold : .regular)).foregroundStyle(color.opacity(0.75))
        }
    }
    private func meta(_ icon: String, _ text: String) -> some View { HStack(spacing: 4) { OfIcon(icon, 14, .ftInk2); Text(text).ft(13.5, .regular, .ftInk2).lineLimit(1) } }
    /// 위에서 안 쓴 칸 가운데 앞의 셋
    private func rest(_ used: Set<Int>) -> [(Int, String)] {
        var out: [(Int, String)] = []
        for c in row.cells.indices where out.count < 3 && !used.contains(c) { let v = row.trimmed(c); if !v.isEmpty { out.append((c, v)) } }
        return out
    }
}
