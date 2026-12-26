import SwiftUI

/// 줄 판의 틀 — 폰은 아래에서 올라오는 시트, 넓은 화면은 오른쪽 판
struct WsPanel<Content: View, Footer: View>: View {
    let side: Bool
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    var body: some View {
        if side {
            VStack(spacing: 0) {
                ScrollViewReader { reader in
                    ScrollView { content().padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 24) }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                        .environment(\.ftReveal) { field, on in
                            guard on else { return }
                            Task { try? await Task.sleep(for: .milliseconds(330)); withAnimation(.ftOut(0.25)) { reader.scrollTo(field) } }
                        }
                }
                footer().padding(.horizontal, 20).padding(.bottom, 16)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.white)
        } else { FTSheet(content: content, footer: footer) }
    }
}

/// 판 머리 — 작은 글 · 제목 · 오른쪽 아이콘
private struct WsPanelHead<Actions: View>: View {
    let kicker: String
    let title: String
    @ViewBuilder let actions: () -> Actions
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kicker).ft(13, .medium, .ftHint).lineLimit(1)
                Text(title).ft(20, .bold, .ftInk, lh: 1.35, ls: -0.4).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 8)
            HStack(spacing: 0) { actions() }.padding(.trailing, -10).padding(.top, -4)
        }
        .padding(.bottom, 8)
    }
}
private struct WsIconButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: { OfIcon(icon, 21, .ftHint).frame(width: 40, height: 44).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel(label).help(label)
    }
}
/// '빈 칸 3개 더 적기'
private struct WsMore: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); withAnimation(.ftOut(0.3)) { action() } } label: {
            HStack(spacing: 4) { Text(title).ft(15, .semibold, .ftHint); OfIcon("arrowDown", 15, .ftHint) }.frame(maxWidth: .infinity).frame(height: 50).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
    }
}

/// 줄 하나 보고 고치기 — 저장 단추가 없다. 누르는 대로 저장된다
struct WsRowDetail: View {
    let file: WsFile
    let sheet: WsSheet
    let row: WsRow
    let saver: WsSaver
    let side: Bool
    let canDelete: Bool
    var openSheet: (() -> Void)?
    /// 지웠거나 줄이 밀렸다 — 다시 읽는다
    let gone: () -> Void
    let close: () -> Void
    @State private var more = false
    @State private var busy = false

    var body: some View {
        let cols = sheet.shown, s = WsSummary(sheet, row), number = cols.first { sheet.op($0) == .auto }.map(row.trimmed) ?? ""
        let quick = cols.filter { [.check, .choice, .day].contains(sheet.op($0)) }, texts = cols.filter { sheet.op($0) == .text }
        let filled = texts.filter { !row.trimmed($0).isEmpty }, blank = texts.count - filled.count, shown = more ? texts : filled
        WsPanel(side: side) {
            VStack(alignment: .leading, spacing: 0) {
                WsPanelHead(kicker: [sheet.name, number.isEmpty ? nil : "\(number)번"].compactMap { $0 }.joined(separator: " · "), title: s.title.ofNil ?? "\(row.r)행") {
                    if let openSheet { WsIconButton(icon: "listLines", label: "시트 전체 보기", action: openSheet) }
                    WsIconButton(icon: "share", label: "구글 시트로 열기") { ofOpenGoogle(file.url) }
                    if side { WsIconButton(icon: "close", label: "닫기", action: close) }
                }
                let phones = sheet.phones(row)
                if !phones.isEmpty { call(phones) }
                lines(quick)
                if !quick.isEmpty, !shown.isEmpty { Color(ft: 0xF4F6F8).frame(height: 10).padding(.horizontal, side ? -20 : -24) }
                lines(shown)
                if !more, blank > 0 { WsMore(title: "빈 칸 \(blank)개 더 적기") { more = true } }
            }
        } footer: {
            if !side || canDelete {
                HStack(spacing: FT.buttonGap) {
                    if canDelete { OfTrash(label: "줄 지우기") { Task { await erase() } }.disabled(busy).opacity(busy ? 0.4 : 1) }
                    if side { Spacer() } else { FTButton("닫기", .secondary, action: close) }
                }
            }
        }
    }
    private func lines(_ cols: [Int]) -> some View {
        ForEach(cols, id: \.self) { c in WsFieldLine(sheet: sheet, row: row, c: c, last: c == cols.last) { saver.put(file.id, sheet, row, $0, $1) } }
    }

    private func call(_ phones: [WsPhone]) -> some View {
        HStack(spacing: 8) {
            #if targetEnvironment(macCatalyst)
            tile("copy", "번호 복사", phones) { UIPasteboard.general.string = $0; ofToast("번호를 복사했어요") }
            #else
            tile("call", "전화", phones) { open("tel:\($0)") }
            tile("chat", "문자", phones) { open("sms:\($0)") }
            #endif
        }
        .padding(.top, 4).padding(.bottom, 8)
    }
    /// 번호가 둘이면(신랑 · 신부) 누구인지 고르게 한다
    @ViewBuilder private func tile(_ icon: String, _ title: String, _ phones: [WsPhone], _ run: @escaping (String) -> Void) -> some View {
        let face = HStack(spacing: 6) { OfIcon(icon, 18, .ftBlueDeep); Text(title).ft(15.5, .semibold, .ftBlueDeep) }
            .frame(maxWidth: .infinity).frame(height: 44).ftButtonGlass(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle()) // 맥 메뉴는 유리 바깥에도 있어야 글자 옆 빈 곳까지 눌린다
        if phones.count > 1 {
            Menu { ForEach(phones) { p in Button([p.who, p.no].filter { !$0.isEmpty }.joined(separator: "  ")) { FTHaptic.tap(); run(p.tel) } } } label: { face }
                .buttonStyle(.plain).accessibilityLabel(title)
        } else {
            Button { FTHaptic.tap(); run(phones[0].tel) } label: { face }.buttonStyle(FTPress(scale: 0.97))
        }
    }
    private func open(_ s: String) { if let u = URL(string: s) { UIApplication.shared.open(u) } }

    private func erase() async {
        let title = WsSummary(sheet, row).title.ofNil ?? "\(row.r)행"
        guard !busy, await FTDialog.ask("이 줄을 지울까요?", "\(title) — 구글 시트에서도 지워져요", ok: "지우기") else { return }
        busy = true
        let r = await OfficeAPI.call("ws_row_delete", ["file_id": file.id, "sheet": sheet.name, "r": row.r, "expect": row.cells], timeout: 45)
        busy = false
        if r.j != nil { FTHaptic.success(); ofToast("줄을 지웠어요"); gone(); close(); return }
        guard !r.cancelled else { return }
        FTHaptic.error()
        if r.fail?.code == "CONFLICT" { ofToast("다른 분이 방금 고쳐서 지우지 않았어요 — 다시 확인해 주세요", error: true); gone(); close() } else { ofToast(r.fail?.say("지우지 못했어요") ?? "지우지 못했어요", error: true) }
    }
}

/// 홈 · 캘린더에서 누른 줄
struct WsAt: Equatable, Identifiable {
    let file: String, sheet: String, r: Int, title: String
    /// 캘린더에서 왔다 — 닫으면 캘린더로 돌아간다
    var back = false
    var id: String { "\(file):\(sheet):\(r)" }
}
/// 큰 시트를 받지 않고 그 줄만 읽어 바로 연다
struct WsHomeRow: View {
    let at: WsAt
    let side: Bool
    let openSheet: (WsFile, String) -> Void
    let changed: () -> Void
    let close: () -> Void
    @State private var got: (file: WsFile, sheet: WsSheet, limited: Bool)?
    @State private var error: String?
    @State private var saver = WsSaver()

    var body: some View {
        Group {
            if let got, let row = got.sheet.rows.first {
                WsRowDetail(file: got.file, sheet: got.sheet, row: row, saver: saver, side: side, canDelete: !got.limited, openSheet: { openSheet(got.file, got.sheet.name) }, gone: changed, close: close)
            } else { waiting }
        }
        .task {
            saver.onRow = { _, row in got?.sheet.rows = [row]; changed() }
            saver.onReload = { Task { await load() } }
            await load()
        }
    }
    private var waiting: some View {
        WsPanel(side: side) {
            VStack(alignment: .leading, spacing: 0) {
                WsPanelHead(kicker: at.sheet, title: at.title) { if side { WsIconButton(icon: "close", label: "닫기", action: close) } }
                if let error {
                    VStack(spacing: 18) {
                        Text(error).ft(15.5, .medium, .ftInk2)
                        FTButton("다시 불러오기", .secondary) { self.error = nil; Task { await load() } }
                    }
                    .padding(.top, 28).padding(.bottom, 8)
                } else { ForEach([1, 0.84, 0.92, 0.7, 0.88], id: \.self) { w in FTSkeleton(290 * w, 20, radius: 7).padding(.vertical, 17) } }
            }
        } footer: { EmptyView() }
    }
    private func load() async {
        let r = await OfficeAPI.call("ws_row", ["file_id": at.file, "sheet": at.sheet, "r": at.r], timeout: 30)
        if let j = r.j {
            error = nil
            withAnimation(.ftOut(0.25)) { got = (WsFile(j.file), WsSheet(j.sheet), j.limited.bool) }
        } else if !r.cancelled {
            error = switch r.fail?.code { case "FORBIDDEN": "이 줄은 볼 수 없어요"; case "NOT_FOUND": "줄이 옮겨졌거나 지워졌어요"; default: r.fail?.say("불러오지 못했어요") ?? "불러오지 못했어요" }
        }
    }
}

/// 새 줄 규칙 — 제목 · 날짜는 필수, 순번은 저절로, 시트 끝에 순번만 매겨 둔 빈 줄이 있으면 그 줄을 채운다
struct WsNewRules {
    let cols: [Int], auto: [Int: String], need: [Int], blank: WsRow?
    init(_ s: WsSheet) {
        let cols = s.shown
        var auto: [Int: String] = [:]
        for c in cols {
            let head = (s.headers[safe: c] ?? "").filter { !$0.isWhitespace }.lowercased()
            guard s.uses[c] == .auto || ["순번", "번호", "연번", "no", "no.", "#", "id"].contains(head) else { continue }
            if head == "id" { auto[c] = "ws" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<3).map { _ in "0123456789abcdefghijklmnopqrstuvwxyz".randomElement()! }); continue }
            let most = s.rows.compactMap { Int($0.trimmed(c)) }.filter { $0 >= 0 }.max()
            auto[c] = "\((most ?? s.rows.count) + 1)"
        }
        let kind = { (k: WsKind) in cols.first { s.kinds[$0] == k && auto[$0] == nil } }
        let title = kind(.title) ?? cols.first { auto[$0] == nil && s.op($0) == .text }
        self.cols = cols; self.auto = auto
        need = [title, kind(.date)].compactMap { $0 }
        let empty = { (r: WsRow) in r.cells.indices.allSatisfy { auto[$0] != nil || r.trimmed($0).isEmpty || r.trimmed($0).lowercased() == "false" } }
        let last = s.rows.lastIndex { !empty($0) } ?? -1
        blank = s.rows[safe: last + 1]
    }
}

struct WsNewRow: View {
    let file: String
    let sheet: WsSheet
    let side: Bool
    var kicker: String?
    var title = "새 줄"
    var added: String?
    let saved: (WsRow) -> Void
    let close: () -> Void
    private let rules: WsNewRules
    @State private var draft: [Int: String]
    @State private var more = false
    @State private var tried = false
    @State private var busy = false

    init(file: String, sheet: WsSheet, side: Bool, preset: [Int: String] = [:], kicker: String? = nil, title: String = "새 줄", added: String? = nil, saved: @escaping (WsRow) -> Void, close: @escaping () -> Void) {
        self.file = file; self.sheet = sheet; self.side = side; self.kicker = kicker; self.title = title; self.added = added; self.saved = saved; self.close = close
        rules = WsNewRules(sheet)
        _draft = State(initialValue: preset)
    }
    private func blank(_ c: Int) -> Bool { (draft[c] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let row = WsRow(r: 0, cells: sheet.headers.indices.map { draft[$0] ?? "" }, in: sheet)
        let open = rules.cols.filter { rules.auto[$0] == nil }
        let first = rules.need + open.filter { !rules.need.contains($0) && ([.choice, .day].contains(sheet.op($0)) || sheet.uses[$0] == .phone) }
        let rest = open.filter { !first.contains($0) }, shown = more ? first + rest : first
        WsPanel(side: side) {
            VStack(alignment: .leading, spacing: 0) {
                WsPanelHead(kicker: kicker ?? sheet.name, title: title) { if side { WsIconButton(icon: "close", label: "닫기", action: close) } }
                ForEach(shown, id: \.self) { c in
                    WsFieldLine(sheet: sheet, row: row, c: c, need: rules.need.contains(c), miss: tried && blank(c), last: c == shown.last) { draft[$0] = $1 }
                }
                if !more, !rest.isEmpty { WsMore(title: "\(rest.count)칸 더 적기") { more = true } }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, action: close)
                FTButton("추가", loading: busy) { Task { await add() } }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func add() async {
        ftHideKeyboard()
        // 쓰던 칸의 글이 자리를 잡은 다음에 모은다
        try? await Task.sleep(for: .milliseconds(60))
        guard !busy else { return }
        let miss = rules.need.filter(blank)
        guard miss.isEmpty else {
            withAnimation(.ftSnappy) { tried = true }
            FTHaptic.warn()
            ofToast("\(miss.map(sheet.title).joined(separator: ", ")) 칸을 채워 주세요", error: true)
            return
        }
        busy = true
        let cells = draft.filter { !blank($0.key) }.map { (c: $0.key, v: $0.value.trimmingCharacters(in: .whitespacesAndNewlines)) }, auto = rules.auto.map { (c: $0.key, v: $0.value) }
        if let empty = rules.blank {
            // 그 줄에 매겨 둔 순번은 그대로 두고, 그새 누가 채웠으면 아래에서 다음 순번으로 맨 끝에 붙인다
            let sent: [[String: Any]] = (cells + auto.filter { empty.trimmed($0.c).isEmpty }).map { ["c": $0.c, "v": $0.v, "expect": empty.cell($0.c)] }
            let r = await OfficeAPI.call("ws_row_save", ["file_id": file, "sheet": sheet.name, "r": empty.r, "cells": sent], timeout: 45)
            if let j = r.j, j.row.isObject { finish(j); return }
            guard r.fail?.code == "CONFLICT" else { failed(r); return }
        }
        let r = await OfficeAPI.call("ws_row_add", ["file_id": file, "sheet": sheet.name, "cells": (cells + auto).map { ["c": $0.c, "v": $0.v] as [String: Any] }], timeout: 45)
        if let j = r.j, j.row.isObject { finish(j) } else { failed(r) }
    }
    private func finish(_ j: J) {
        busy = false
        FTHaptic.success()
        ofToast(added ?? "구글 시트에 넣었어요")
        saved(WsRow(j.row))
        close()
    }
    private func failed(_ r: Result<J, OfficeAPI.Fail>) {
        busy = false
        guard !r.cancelled else { return }
        FTHaptic.error()
        ofToast(r.fail?.say("추가하지 못했어요") ?? "추가하지 못했어요", error: true)
    }
}
