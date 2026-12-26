import Observation
import SwiftUI

// 워크스페이스 — 칸을 무엇으로 고치고 어떻게 저장하나(웹 cells.ts · fields.tsx 와 같은 규칙)

/// 이 칸을 고치는 방법
enum WsOp { case check, choice, day, text, auto }

extension WsSheet {
    func op(_ c: Int) -> WsOp {
        if isDay(c) { return .day }
        switch uses[c] {
        case .check: return .check
        case .choice: return .choice
        case .auto: return .auto
        default: return kinds[c] == .status ? .choice : .text
        }
    }
    func isDay(_ c: Int) -> Bool {
        if kinds[c] == .date || kinds[c] == .endDate { return true }
        if case .day = uses[c] { return true }
        return false
    }
    func isDateKind(_ c: Int) -> Bool { kinds[c] == .date || kinds[c] == .endDate }
    /// 화면에 보일 칸
    var shown: [Int] { headers.indices.filter { uses[$0] != .skip } }
    func options(_ c: Int) -> [String] {
        if case .choice(let list) = uses[c] { return list }
        return kinds[c] == .status ? statuses : []
    }
    func locked(_ r: Int, _ c: Int) -> Bool { formulas.contains("\(r),\(c)") }
    /// 줄의 지금 상태를 말해 주는 고르기 칸 — 목록 오른쪽 · 보드 · 거르기에서 먼저 쓴다
    var mainChoice: Int? {
        let all = headers.indices.filter { op($0) == .choice }
        return all.first { kinds[$0] == .status } ?? all.first { c in ["상태", "단계", "진행", "결과"].contains { headers[c].contains($0) } }
    }

    func pair(_ c: Int) -> (on: String, off: String) {
        if case .check(let on, let off) = uses[c] { return (on, off) }
        return ("O", "")
    }
    private static let yes: Set<String> = ["true", "o", "○", "◯", "⭕", "⭕️", "v", "✓", "✔", "✔️", "✅", "☑", "☑️", "y", "yes", "완료", "완", "함", "했음"]
    func isOn(_ c: Int, _ v: String) -> Bool {
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return false }
        if Self.yes.contains(t.lowercased()) { return true }
        if case .check(let on, _) = uses[c] { return t == on }
        return false
    }

    /// 짧은 칸 이름(괄호 설명은 뺀다)
    func short(_ c: Int) -> String {
        let t = title(c).replacing(/\s*\(.*$/, with: "").replacing(/\s+/, with: " ")
        return String((t.isEmpty ? title(c) : t).prefix(14))
    }

    // MARK: 날짜

    /// 연도 없이 적은 날짜('12/5')인가 — 화면에 해와 요일을 지어 붙이지 않는다
    func noYear(_ row: WsRow, _ c: Int) -> Bool { row.d[c] == nil && WsText.date(row.cell(c)) == nil }
    /// 그 칸의 날짜 'YYYY-MM-DD(THH:mm)' — 연도를 안 적었으면 두 달 뒤까지에서 가장 늦은 해로(기록은 대개 지난 날짜다)
    func day(_ row: WsRow, _ c: Int, _ today: CalDay = .today) -> String? {
        if let iso = row.d[c] ?? WsText.date(row.cell(c)) { return iso }
        guard let m = row.trimmed(c).wholeMatch(of: /(\d{1,2})\s*[.\/월\-]\s*(\d{1,2})\s*일?/), let mm = Int(m.1), let dd = Int(m.2), (1...12).contains(mm), (1...31).contains(dd) else { return nil }
        let y = today.parts.y, at = { (y: Int) in String(format: "%04d-%02d-%02d", y, mm, dd) }
        return [y + 1, y, y - 1].map(at).first { CalDay($0).map { $0 <= today + 60 } == true } ?? at(y)
    }
    /// 고른 날짜를 시트에 보낼 글로 — 적던 모양이 있으면 그 모양 그대로
    func dayCell(_ c: Int, _ iso: String) -> String {
        guard case .day(let fmt) = uses[c], let p = CalDay(iso)?.parts else { return iso }
        return fmt.replacing(/yyyy|yy|MM|M|dd|d/) { m in
            switch String(m.output) {
            case "yyyy": String(p.y)
            case "yy": String(format: "%02d", p.y % 100)
            case "MM": String(format: "%02d", p.m)
            case "M": "\(p.m)"
            case "dd": String(format: "%02d", p.d)
            default: "\(p.d)"
            }
        }
    }
    /// 이 칸은 시각까지 적나
    func withTime(_ row: WsRow, _ c: Int) -> Bool {
        row.cell(c).firstMatch(of: /\d{1,2}:\d{2}/) != nil || rows.prefix(40).contains { ($0.d[c]?.count ?? 0) > 10 }
    }

    /// 화면에 보일 글
    func text(_ row: WsRow, _ c: Int, short: Bool = false, _ today: CalDay = .today) -> String {
        let raw = row.trimmed(c)
        guard !raw.isEmpty, isDay(c), let iso = day(row, c, today) else { return raw }
        if noYear(row, c), let p = CalDay(iso)?.parts { return short ? "\(p.m).\(p.d)" : "\(p.m)월 \(p.d)일" }
        return WsText.day(iso, short: short, today)
    }
}

/// 칸 하나를 고치면 그 자리에서 저장한다. 누르면 화면이 먼저 바뀌고 구글 시트에는 뒤에서 쓴다.
/// 같은 줄은 차례로 보내고, 고치기 전 값을 함께 보내 그새 누가 고쳤으면 덮지 않고 최신 내용으로 바꾼다.
@MainActor
@Observable
final class WsSaver {
    /// truth = 서버가 확인한 줄 · over = 아직 답을 못 받은 칸
    private final class Line {
        var truth: WsRow
        var over: [Int: String] = [:]
        var tail: Task<Void, Never>?
        init(_ row: WsRow) { truth = row }
        func seen(_ s: WsSheet) -> WsRow {
            var row = truth
            for (c, v) in over {
                while row.cells.count <= c { row.cells.append("") }
                row.cells[c] = v
                if s.isDateKind(c) { row.d[c] = v.isEmpty ? nil : v }
            }
            return row
        }
    }
    /// 보내는 중인 칸("파일|탭|줄|칸")
    private(set) var busy: Set<String> = []
    @ObservationIgnored private var lines: [String: Line] = [:]
    /// 줄이 바뀌었다(누른 즉시 · 저장됨 · 되돌림)
    @ObservationIgnored var onRow: (_ sheet: String, _ row: WsRow) -> Void = { _, _ in }
    /// 줄이 밀렸다 — 통째로 다시 읽어야 한다
    @ObservationIgnored var onReload: () -> Void = {}

    /// 보내는 중인 것이 없다 — 있으면 새로 읽은 것으로 덮지 않는다
    var idle: Bool { lines.isEmpty }
    func saving(_ file: String, _ sheet: String, _ r: Int, _ c: Int) -> Bool { busy.contains("\(file)|\(sheet)|\(r)|\(c)") }

    func put(_ file: String, _ sheet: WsSheet, _ row: WsRow, _ c: Int, _ v: String, quiet: Bool = false) {
        let key = "\(file)|\(sheet.name)|\(row.r)", line = lines[key] ?? Line(row)
        guard line.seen(sheet).cell(c) != v else { return }
        lines[key] = line
        let undo = (sheet.isDateKind(c) ? line.truth.d[c] : nil) ?? line.truth.cell(c)
        line.over[c] = v
        draw(key, line, sheet)
        let before = line.tail
        line.tail = Task {
            await before?.value
            await send(key, line, file, sheet, row.r, c, v, undo, quiet)
            if line.over.isEmpty, lines[key] === line { lines[key] = nil }
        }
    }
    private func draw(_ key: String, _ line: Line, _ sheet: WsSheet) {
        onRow(sheet.name, line.seen(sheet))
        let next = busy.filter { !$0.hasPrefix(key + "|") }.union(line.over.keys.map { "\(key)|\($0)" })
        if next != busy { busy = next }
    }
    private func send(_ key: String, _ line: Line, _ file: String, _ sheet: WsSheet, _ r: Int, _ c: Int, _ v: String, _ undo: String, _ quiet: Bool) async {
        guard line.over[c] == v else { return }   // 보내기 전에 같은 칸을 또 고쳤다 — 마지막 것만 보낸다
        let cell: [String: Any] = ["c": c, "v": v, "expect": line.truth.cell(c)]
        let got = await OfficeAPI.call("ws_row_save", ["file_id": file, "sheet": sheet.name, "r": r, "cells": [cell]], timeout: 45)
        let mine = line.over[c] == v
        if let j = got.j, j.row.isObject {
            line.truth = WsRow(j.row)
            if mine { line.over[c] = nil }
            draw(key, line, sheet)
            if mine, !quiet {
                let truth = line.truth
                CnUndo.show("\(sheet.short(c)) 저장했어요") { [weak self] in await self?.back(file, sheet, truth, c, undo) }
            }
            return
        }
        line.over[c] = nil
        let latest = got.fail?.code == "CONFLICT" ? got.fail?.body.current.arr.map(\.str) : nil
        if let latest, !latest.isEmpty { line.truth = WsRow(r: r, cells: latest, in: sheet) }
        draw(key, line, sheet)
        FTHaptic.error()
        if let latest {
            ofToast(latest.isEmpty ? "시트 줄이 바뀌었어요 — 새로 불러올게요" : "다른 분이 방금 고쳤어요 — 최신 내용으로 바꿨어요", error: true)
            if latest.isEmpty { onReload() }
        } else { ofToast(got.fail?.say("저장하지 못했어요") ?? "저장하지 못했어요", error: true) }
    }
    private func back(_ file: String, _ sheet: WsSheet, _ row: WsRow, _ c: Int, _ v: String) { put(file, sheet, row, c, v, quiet: true) }
}
