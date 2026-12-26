import SwiftUI

/// 표의 칸 하나 — 웹 ad3/table.tsx 의 Col 과 같은 뜻.
///   w = 폭(px · 몫 · 나머지), p = 접히는 차례(5 먼저 … 2 마지막, 1 은 늘 보인다)
struct AdCol<Row>: Identifiable {
    enum Width { case px(CGFloat), part(CGFloat), rest }
    let id: String
    let head: String
    var w: Width
    var p: Int
    var align: HorizontalAlignment
    var help: String?
    var sort: AdSortHead?
    /// '보일 칸'에서 끌 수 있는가(머리 이름이 없거나 첫 칸이면 못 끈다)
    var fixed = false
    /// 머리가 빈 칸이 '보일 칸'에 나올 이름(처리 단추 · 화면 그림)
    var name: String?
    /// Bool = 좁은 판(접힌 칸의 값을 첫 칸에 한 줄 더 적을 때)
    let cell: (Row, Bool) -> AnyView

    init<V: View>(_ id: String, _ head: String = "", _ w: Width = .rest, p: Int = 1, align: HorizontalAlignment = .leading, help: String? = nil, sort: AdSortHead? = nil, fixed: Bool = false, @ViewBuilder cell: @escaping (Row, Bool) -> V) {
        self.id = id; self.head = head; self.w = w; self.p = p; self.align = align; self.help = help; self.sort = sort; self.fixed = fixed
        self.cell = { AnyView(cell($0, $1)) }
    }
    init<V: View>(_ id: String, _ head: String = "", _ w: Width = .rest, p: Int = 1, align: HorizontalAlignment = .leading, help: String? = nil, sort: AdSortHead? = nil, fixed: Bool = false, @ViewBuilder cell: @escaping (Row) -> V) {
        self.init(id, head, w, p: p, align: align, help: help, sort: sort, fixed: fixed) { row, _ in cell(row) }
    }

    func named(_ name: String) -> AdCol { var c = self; c.name = name; return c }
    /// 폭에 맞춰 보일 칸 — 좁아지면 덜 중요한 칸부터 접힌다(가로로 밀지 않는다)
    static func fit(_ cols: [AdCol], _ width: CGFloat) -> [AdCol] {
        cols.filter { c in switch c.p { case 5...: width > 1100; case 4: width > 880; case 3: width > 700; case 2: width > 540; default: true } }
    }
    /// 고정 폭을 먼저 주고 남은 것을 나머지 칸이 똑같이 나눈다(table-layout: fixed)
    static func widths(_ cols: [AdCol], _ total: CGFloat) -> [CGFloat] {
        var out = cols.map { c -> CGFloat in switch c.w { case .px(let n): n; case .part(let r): (total * r).rounded(); case .rest: 0 } }
        let used = out.reduce(0, +), rests = cols.indices.filter { if case .rest = cols[$0].w { true } else { false } }
        if rests.isEmpty { let k = total / max(used, 1); return out.map { $0 * k } }
        let each = max(90, (total - used) / CGFloat(rests.count))
        for i in rests { out[i] = each }
        let sum = out.reduce(0, +)
        return sum > total + 1 ? out.map { $0 * total / sum } : out
    }
}
/// 누르면 순서가 바뀌는 머리 — on = 지금 이 칸으로 줄 세웠나
struct AdSortHead {
    var on: Bool
    var up: Bool
    let tap: () -> Void
    /// 내림 → 오름 → 내림
    @MainActor static func pair(_ value: Binding<String>, down: String, up: String) -> AdSortHead {
        let now = value.wrappedValue
        return AdSortHead(on: now == down || now == up, up: now == up) { value.wrappedValue = now == down ? up : down }
    }
}

extension EnvironmentValues {
    /// 표의 이 줄에 마우스가 올라와 있나(올렸을 때만 보이는 연필)
    @Entry var daRowOver = false
}
extension HorizontalAlignment { var box: Alignment { self == .trailing ? .trailing : self == .center ? .center : .leading } }

/// 표 머리 40
struct AdDeskHeadRow<Row>: View {
    let cols: [AdCol<Row>]
    let widths: [CGFloat]
    let pad: CGFloat
    /// 여럿 고르기 — nil 이면 체크 칸이 없다
    var pick: (on: Bool, some: Bool, tap: () -> Void)?
    var body: some View {
        HStack(spacing: 0) {
            if let pick { Button(action: pick.tap) { DACheck(on: pick.on, some: pick.some).padding(.leading, pad).frame(width: 38, height: 40, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("모두 고르기") }
            ForEach(Array(cols.enumerated()), id: \.element.id) { i, c in head(c).padding(.horizontal, pad).frame(width: widths[i], height: 40, alignment: c.align.box) }
        }
        .background(Color.white.opacity(0.97))
        .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
    }
    @ViewBuilder private func head(_ c: AdCol<Row>) -> some View {
        HStack(spacing: 4) {
            if let s = c.sort {
                Button(action: s.tap) {
                    HStack(spacing: 3) {
                        Text(c.head).ft(12.5, s.on ? .semibold : .medium, s.on ? DA.ink : DA.mute)
                        Mo(s.on ? "arrow-down-2" : "arrow-up-down", 12, s.on ? DA.ink : DA.mute.opacity(0.6)).rotationEffect(.degrees(s.on && s.up ? 180 : 0)).animation(DA.ease, value: s.up)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else { Text(c.head).ft(12.5, .medium, DA.mute) }
            if let help = c.help { AdHelp(help) }
        }
        .lineLimit(1).fixedSize()
    }
}

/// 표 한 줄 62 — 올리면 옅은 회색, 고르면 조금 진한 회색(둥근 12)
struct AdDeskRow<Row: Identifiable>: View where Row.ID == String {
    let item: Row
    let cols: [AdCol<Row>]
    let widths: [CGFloat]
    let pad: CGFloat
    let narrow: Bool
    let on: Bool
    var picked: Bool?
    var off = false
    let tap: () -> Void
    var pick: () -> Void = {}
    @State private var over = false
    var body: some View {
        HStack(spacing: 0) {
            if let picked { Button(action: pick) { DACheck(on: picked).padding(.leading, pad).frame(width: 38, alignment: .leading).frame(maxHeight: .infinity).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(picked ? "고르기 풀기" : "고르기") }
            ForEach(Array(cols.enumerated()), id: \.element.id) { i, c in
                c.cell(item, narrow).padding(.horizontal, pad).frame(width: widths[i], alignment: c.align.box).clipped()
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: narrow ? 66 : 62)
        .environment(\.daOff, off)
        .background(on ? Color(ft: 0xF4F4F7) : over ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottom) { Rectangle().fill(DA.hair).frame(height: 1).opacity(on || over ? 0 : 1) }
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.14), value: over)
        .environment(\.daRowOver, over)
        .accessibilityElement(children: .contain).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
struct AdDeskRowSkeleton: View {
    let widths: [CGFloat]
    let pad: CGFloat
    let n: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(widths.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 7) { FTSkeleton(max(30, (widths[i] - pad * 2) * (i == 0 ? 0.5 : 0.62)), 13, radius: 6); if i < 3 { FTSkeleton(max(24, (widths[i] - pad * 2) * 0.4), 10, radius: 5) } }
                    .padding(.horizontal, pad).frame(width: widths[i], alignment: .leading)
            }
        }
        .frame(height: 62).opacity(1 - Double(n) * 0.09)
    }
}
