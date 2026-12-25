import SwiftUI

/// 새 줄 규칙 — 제목 · 날짜는 필수, 순번 · id 는 자동(다음 값을 미리 채운다), 나머지는 선택
struct WsAddRules {
    enum Need { case must, maybe, auto }
    let need: [Need], auto: [String]
    /// 시트 끝에 순번만 매겨 둔 빈 줄(배정표) — 있으면 그 첫 줄을 채운다
    let blank: WsRow?

    init(_ sheet: WsSheet, _ columns: Int) {
        var need = [Need](repeating: .maybe, count: columns), auto = [String](repeating: "", count: columns)
        for c in 0..<columns {
            let head = (sheet.headers[safe: c] ?? "").filter { !$0.isWhitespace }.lowercased()
            guard ["순번", "번호", "연번", "no", "no.", "#", "id"].contains(head) else { continue }
            need[c] = .auto
            if head == "id" { auto[c] = "ws" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<3).map { _ in "0123456789abcdefghijklmnopqrstuvwxyz".randomElement()! }); continue }
            let numbers = sheet.rows.compactMap { row -> Int? in
                let t = row.trimmed(c)
                if t.isEmpty { return 0 }
                return Double(t).flatMap { $0 >= 0 && $0 < 1e15 && $0 == $0.rounded() ? Int($0) : nil }
            }
            auto[c] = "\((numbers.max() ?? sheet.rows.count) + 1)"
        }
        func col(_ k: WsKind) -> Int? { sheet.kinds.filter { $0.value == k && $0.key < columns && need[$0.key] != .auto }.keys.min() }
        let title = col(.title) ?? (0..<columns).first { need[$0] != .auto && ![.date, .endDate, .time, .status, .amount].contains(sheet.kinds[$0] ?? .text) }
        let date = col(.date)
        for c in [title, date].compactMap({ $0 }) { need[c] = .must }
        self.need = need
        self.auto = auto
        let empty = { (r: WsRow) in (0..<columns).allSatisfy { need[$0] == .auto || r.trimmed($0).isEmpty } }
        let last = sheet.rows.lastIndex { !empty($0) } ?? -1
        blank = sheet.rows[safe: last + 1]
    }
}

/// 줄 고치기 · 새 줄 — 저장은 고친 칸만, 고치기 전 값과 함께 보낸다(그새 누가 고쳤으면 서버가 최신 내용을 돌려준다)
struct WsRowEditor: View {
    enum Act {
        case close, saved(WsRow)
        /// 다른 분이 먼저 고쳤다 — 창은 두고 뒤 목록만 최신으로
        case fresh(WsRow)
        /// 줄이 밀렸거나 지웠다 — 통째로 다시 읽는다
        case reload
    }
    let file: String, url: String, sheet: WsSheet, row: WsRow?, editable: Bool, canDelete: Bool
    /// 표에서 누른 칸
    let start: Int?
    let kicker: String?, addTitle: String, added: String?
    let done: (Act) -> Void
    private let columns: Int, rules: WsAddRules?, opening: [String]

    @State private var base: WsRow?
    @State private var draft: [String]
    @State private var tried = false
    @State private var busy = false
    @State private var asking = false
    @State private var conflict = false

    init(file: String, url: String, sheet: WsSheet, row: WsRow?, editable: Bool, canDelete: Bool, start: Int? = nil,
         preset: [Int: String] = [:], kicker: String? = nil, addTitle: String = "새 줄 추가", added: String? = nil, done: @escaping (Act) -> Void) {
        self.file = file; self.url = url; self.sheet = sheet; self.row = row; self.editable = editable; self.canDelete = canDelete
        self.start = start; self.kicker = kicker; self.addTitle = addTitle; self.added = added; self.done = done
        columns = max(sheet.headers.count, row?.cells.count ?? 0, 1)
        let rules = row == nil ? WsAddRules(sheet, columns) : nil
        self.rules = rules
        _base = State(initialValue: row)
        opening = (0..<columns).map { c in
            if let row { return Self.first(sheet, row, c) }
            guard let rules else { return "" }
            return preset[c] ?? (rules.need[c] == .auto ? rules.blank?.trimmed(c).ofNil : nil) ?? rules.auto[c]
        }
        _draft = State(initialValue: opening)
    }

    /// 입력칸에 처음 넣는 값 — 날짜 칸은 'YYYY-MM-DD', 나머지는 보이는 글자
    private static func first(_ sheet: WsSheet, _ row: WsRow?, _ c: Int) -> String {
        guard let row else { return "" }
        let k = sheet.kinds[c]
        return k == .date || k == .endDate ? row.d[c] ?? WsText.date(row.cell(c)) ?? row.cell(c) : row.cell(c)
    }
    private func formula(_ c: Int) -> Bool { row.map { sheet.formulas.contains("\($0.r),\(c)") } ?? false }
    private var changed: [Int] { (0..<columns).filter { !formula($0) && draft[$0] != Self.first(sheet, base, $0) } }
    private func blankField(_ c: Int) -> Bool { draft[c].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var heading: String {
        guard let row else { return addTitle }
        let now = base ?? row
        return now.cell(WsSummary(sheet, now).titleCol ?? 0).ofNil ?? "\(row.r)행"
    }

    var body: some View {
        let changed = changed
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text((kicker ?? sheet.name) + (row.map { " · \($0.r)행" } ?? "")).ft(12.5, .semibold, .ftHint).lineLimit(1)
                        Text(heading).ft(20, .bold, .ftInk, lh: 1.35, ls: -0.4).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    WsChip(title: "시트", icon: "excel") { ofOpenGoogle(url) }.padding(.top, 2).accessibilityLabel("구글 시트로 열기")
                }
                if !editable { WsNote(icon: "lock", text: "보기만 할 수 있는 줄이에요.").padding(.top, 14) }
                if conflict { WsNote(icon: "warning", text: "다른 분이 먼저 고친 최신 내용이에요. 확인하고 다시 저장해 주세요.", warn: true).padding(.top, 14).transition(.opacity) }
                ForEach(0..<columns, id: \.self) { c in
                    WsField(label: sheet.title(c), kind: sheet.kinds[c] ?? .text, text: $draft[c], shown: base?.cell(c) ?? "", statuses: sheet.statuses,
                            locked: !editable || formula(c), formula: formula(c), changed: row != nil && changed.contains(c), need: rules?.need[c],
                            missing: tried && rules?.need[c] == .must && blankField(c), start: start == c)
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                if asking {
                    FTButton("취소", .secondary, enabled: !busy) { withAnimation(.ftSnappy) { asking = false } }
                    FTButton("지우기", loading: busy) { Task { await erase() } }
                } else {
                    if row != nil, canDelete, editable { OfTrash(label: "줄 지우기") { withAnimation(.ftSnappy) { asking = true } } }
                    FTButton("닫기", .secondary) { done(.close) }
                    if editable { FTButton(row == nil ? "추가하기" : "저장", loading: busy, enabled: row == nil || !changed.isEmpty) { Task { await save() } } }
                }
            }
        }
        // 고친 것이 있을 때 쓸어내려 잃지 않게
        .interactiveDismissDisabled(busy || (row == nil ? draft != opening : !changed.isEmpty))
    }

    // MARK: 보내기

    private func save() async {
        guard !busy else { return }
        guard let row else { await add(); return }
        let edits = changed
        guard !edits.isEmpty else { done(.close); return }
        busy = true
        let cells: [[String: Any]] = edits.map { ["c": $0, "v": draft[$0], "expect": base?.cell($0) ?? ""] }
        let r = await OfficeAPI.call("ws_row_save", ["file_id": file, "sheet": sheet.name, "r": row.r, "cells": cells], timeout: 45)
        busy = false
        if let f = r.fail, f.code == "CONFLICT" {
            let now = f.body.current.arr.map(\.str)
            // 줄이 밀렸거나(지움 · 끼움) 내 담당 줄이 아니게 됐다
            guard !now.isEmpty else { ofToast("시트 줄이 바뀌었어요 — 새로 불러올게요", error: true); done(.reload); return }
            let latest = WsRow(r: row.r, cells: now, in: sheet)
            withAnimation(.ftSnappy) { base = latest; draft = (0..<columns).map { Self.first(sheet, latest, $0) }; conflict = true }
            done(.fresh(latest))
            FTHaptic.warn()
            ofToast("다른 분이 방금 고쳤어요 — 최신 내용으로 바꿨어요", error: true)
            return
        }
        guard let j = r.j, j.row.isObject else { failed(r, "저장하지 못했어요"); return }
        FTHaptic.success()
        ofToast("저장했어요 · 구글 시트에도 바로 반영돼요")
        done(.saved(WsRow(j.row)))
    }

    private func add() async {
        guard let rules else { return }
        let missing = (0..<columns).filter { rules.need[$0] == .must && blankField($0) }
        guard missing.isEmpty else {
            withAnimation(.ftSnappy) { tried = true }
            FTHaptic.warn()
            ofToast("필수 칸을 채워 주세요 — \(missing.map(sheet.title).joined(separator: ", "))", error: true)
            return
        }
        let cells = (0..<columns).filter { !blankField($0) }.map { (c: $0, v: draft[$0].trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard !cells.isEmpty else { ofToast("한 칸 이상 적어 주세요"); return }
        busy = true
        // 빈 줄 채우기 — 바뀐 칸만. 그새 누가 채웠으면 맨 아래에 붙인다
        if let blank = rules.blank {
            let edits: [[String: Any]] = cells.filter { $0.v != blank.trimmed($0.c) }.map { ["c": $0.c, "v": $0.v, "expect": blank.cell($0.c)] }
            if !edits.isEmpty, let j = await OfficeAPI.call("ws_row_save", ["file_id": file, "sheet": sheet.name, "r": blank.r, "cells": edits], timeout: 45).j, j.row.isObject {
                finish(j, added ?? "구글 시트 \(blank.r)행에 넣었어요")
                return
            }
        }
        let sent = rules.blank == nil ? cells : cells.filter { rules.need[$0.c] != .auto } + (0..<columns).filter { rules.need[$0] == .auto && !rules.auto[$0].isEmpty }.map { (c: $0, v: rules.auto[$0]) }
        let r = await OfficeAPI.call("ws_row_add", ["file_id": file, "sheet": sheet.name, "cells": sent.map { ["c": $0.c, "v": $0.v] as [String: Any] }], timeout: 45)
        guard let j = r.j, j.row.isObject else { busy = false; failed(r, "추가하지 못했어요"); return }
        finish(j, added ?? "구글 시트에 줄을 추가했어요")
    }
    private func finish(_ j: J, _ say: String) {
        busy = false
        FTHaptic.success()
        ofToast(say)
        done(.saved(WsRow(j.row)))
    }

    private func erase() async {
        guard let row, !busy else { return }
        busy = true
        let r = await OfficeAPI.call("ws_row_delete", ["file_id": file, "sheet": sheet.name, "r": row.r, "expect": (base ?? row).cells], timeout: 45)
        busy = false
        if r.fail?.code == "CONFLICT" { ofToast("다른 분이 방금 고쳐서 지우지 않았어요 — 다시 확인해 주세요", error: true); done(.reload); return }
        guard r.j != nil else { failed(r, "지우지 못했어요"); return }
        FTHaptic.success()
        ofToast("줄을 지웠어요")
        done(.reload)
    }
    private func failed(_ r: Result<J, OfficeAPI.Fail>, _ fallback: String) {
        guard !r.cancelled else { return }
        FTHaptic.error()
        ofToast(r.fail?.say(fallback) ?? fallback, error: true)
    }
}
