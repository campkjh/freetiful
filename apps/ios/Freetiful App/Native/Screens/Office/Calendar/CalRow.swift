import SwiftUI

/// 대략 일정('다음 주 중')은 빗금 — 색 5 · 옅은 색 4 를 비스듬히 되풀이
enum CalHatch {
    static func paint(_ c: CGContext, _ r: CGRect, _ color: UIColor) {
        c.saveGState()
        c.clip(to: r)
        c.setFillColor(color.withAlphaComponent(0.45).cgColor)
        c.fill(r)
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(5)
        let gap = 9 * CGFloat(2).squareRoot()
        var x = r.minX - r.height
        while x < r.maxX + r.height {
            c.move(to: CGPoint(x: x - 4, y: r.maxY + 4)); c.addLine(to: CGPoint(x: x + r.height + 4, y: r.minY - 4))
            x += gap
        }
        c.strokePath()
        c.restoreGState()
    }
}

/// 일정 색 바탕 — 대략이면 빗금
struct CalFill: View {
    let item: CalItem
    var body: some View {
        if item.approximate { Canvas { ctx, size in ctx.withCGContext { CalHatch.paint($0, CGRect(origin: .zero, size: size), UIColor(ft: item.hex)) } } } else { item.color }
    }
}

/// 할 일 동그라미
struct CalCheck: View {
    let on: Bool
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.ftMute, lineWidth: 1.5).opacity(on ? 0 : 1)
            Circle().fill(Color(ft: CalKind.todo.hex)).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0)
            OfIcon("check", size * 0.62, .white).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
    }
}

/// 일정 한 줄 — 날 시트 · 목록 · 할 일 · 종일 줄이 함께 쓴다
struct CalRow: View {
    let item: CalItem
    var index = 0
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void

    var body: some View {
        ZStack {
            Button { if !item.isHoliday { open(item) } } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(FTRowPress())
                .disabled(item.isHoliday)
                .accessibilityLabel([item.title, item.sub].joined(separator: ", "))
            HStack(spacing: 10) {
                mark
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(item.title).ft(16, .semibold, item.done ? .ftHint : item.isHoliday ? .ftRed : .ftInk, ls: -0.4)
                            .strikethrough(item.done).lineLimit(1)
                        if item.ai { OfTag(text: "푸리링", icon: "twinkle") }
                        if let e = item.ev, e.isSheet { OfTag(text: e.row?.role.ofNil ?? "시트", icon: "excel", fg: Color(ft: 0x03A66A), bg: Color(ft: 0x03A66A, 0.14)) }
                    }
                    Text(item.sub).ft(12.5, .regular, .ftHint, ls: -0.3).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                if let m = item.ev?.messageId {
                    OfLinePill(title: "채팅 원문", icon: "chat", trailing: true) { ChatOffice.shared.open(["office": "chat", "m": m]) }
                }
            }
            .padding(.leading, 40).padding(.trailing, 16).padding(.vertical, 8)
        }
        .frame(minHeight: 68)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .leading) {
            CalFill(item: item).frame(width: 4.5).clipShape(Capsule()).opacity(item.done ? 0.4 : 1)
                .padding(.vertical, 4).padding(.leading, 18).allowsHitTesting(false)
        }
        .ftRise(Double(min(index, 8)) * 0.035, distance: 8)
    }

    @ViewBuilder private var mark: some View {
        if item.kind == .todo {
            Button { toggle(item) } label: { CalCheck(on: item.done).padding(8).contentShape(Rectangle()) }
                .buttonStyle(FTPress(scale: 0.86)).padding(-8).padding(.horizontal, 1)
                .accessibilityLabel(item.done ? "안 한 일로" : "한 일로")
        } else {
            OfIcon(item.glyph, 15, item.color).frame(width: 26, height: 26).background(item.color.opacity(0.22), in: Circle()).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// 비었을 때(날 시트)
struct CalDayEmpty: View {
    let add: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Text("등록된 일정이 없어요").ft(15, .regular, .ftHint)
            OfLinePill(title: "일정 추가", icon: "plus", height: 34, size: 13.5, action: add)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 34)
        .ftRise(0, distance: 8)
    }
}
