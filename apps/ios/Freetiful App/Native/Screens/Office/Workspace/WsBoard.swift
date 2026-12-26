import SwiftUI

/// 보드 — 고르는 칸(상태 · 담당 …)별로 세로 줄. 카드를 끌어 옮기면 그 값으로 바뀐다
struct WsBoard: View {
    let model: WsFileModel
    let sheet: WsSheet
    let rows: [WsRow]
    let by: Int
    let selected: Int?
    let open: (Int) -> Void

    private var lanes: [(name: String, rows: [WsRow])] {
        var order = sheet.options(by), map: [String: [WsRow]] = [:]
        for r in rows {
            let v = r.trimmed(by)
            if !v.isEmpty, !order.contains(v) { order.append(v) }
            map[v, default: []].append(r)
        }
        return (map[""] == nil ? [] : [""] + []).map { ($0, map[$0] ?? []) } + order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        let lanes = lanes, names = lanes.map(\.name)
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(lanes, id: \.name) { l in
                    WsLane(sheet: sheet, by: by, name: l.name, rows: l.rows, names: names, selected: selected, open: open) { r, v in move(r, v) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
        }
        .scrollIndicators(.automatic)
    }
    private func move(_ r: Int, _ v: String) {
        guard let row = sheet.rows.first(where: { $0.r == r }), row.trimmed(by) != v, !sheet.locked(r, by) else { return }
        FTHaptic.select()
        withAnimation(.ftSnappy) { model.put(row, by, v) }
    }
}

private struct WsLane: View {
    let sheet: WsSheet
    let by: Int
    let name: String
    let rows: [WsRow]
    let names: [String]
    let selected: Int?
    let open: (Int) -> Void
    let move: (Int, String) -> Void
    @State private var over = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(name.ofNil ?? "비어 있음").ft(15, .bold, name.isEmpty ? .ftInk2 : WsText.tone(name).fg, ls: -0.2).lineLimit(1)
                Text("\(rows.count)").ft(13.5, .medium, .ftHint).contentTransition(.numericText())
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 6) { ForEach(rows) { card($0) } }.padding(.horizontal, 8).padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: 264).frame(maxHeight: .infinity, alignment: .top)
        .background(Color(ft: 0xF6F7F9), in: shape)
        .overlay(shape.strokeBorder(Color.ftPrimary, lineWidth: 2).opacity(over ? 1 : 0))
        .contentShape(shape)
        .dropDestination(for: String.self) { items, _ in
            guard let r = items.first.flatMap({ $0.hasPrefix("ws-row:") ? Int($0.dropFirst(7)) : nil }) else { return false }
            move(r, name)
            return true
        } isTargeted: { on in withAnimation(.easeOut(duration: 0.15)) { over = on } }
        .accessibilityElement(children: .contain).accessibilityLabel(name.ofNil ?? "비어 있음")
    }

    private func card(_ row: WsRow) -> some View {
        let s = WsSummary(sheet, row), shape = RoundedRectangle(cornerRadius: 12, style: .continuous), on = selected == row.r
        let day = row.cells.indices.first { sheet.op($0) == .day && !row.trimmed($0).isEmpty }
        let extra = row.cells.indices.filter { $0 != by && $0 != day && !s.used.contains($0) && sheet.op($0) == .text && !row.trimmed($0).isEmpty }.prefix(1).map(row.trimmed)
        let sub = ([day.map { sheet.text(row, $0, short: true) } ?? "", sheet.col(.owner) == by ? "" : s.owner] + extra).filter { !$0.isEmpty }
        return Button { FTHaptic.tap(); open(row.r) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(s.title.ofNil ?? "\(row.r)행").ft(15, .semibold, .ftInk, lh: 1.4, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                ForEach(Array(sub.enumerated()), id: \.offset) { Text($0.element).ft(13, .regular, .ftHint).lineLimit(1) }
            }
            .padding(.horizontal, 13).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: shape)
            .overlay(shape.strokeBorder(on ? Color.ftPrimary : Color(ft: 0xEEF0F3), lineWidth: on ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(FTPress(scale: 0.985))
        .draggable("ws-row:\(row.r)") { Text(s.title.ofNil ?? "\(row.r)행").ft(15, .semibold, .ftInk).lineLimit(1).padding(.horizontal, 14).frame(height: 44).background(Color.white, in: shape) }
        .contextMenu { Section("옮길 곳") { ForEach(names.filter { $0 != name }, id: \.self) { n in Button(n.ofNil ?? "비어 있음") { move(row.r, n) } } } }
    }
}
