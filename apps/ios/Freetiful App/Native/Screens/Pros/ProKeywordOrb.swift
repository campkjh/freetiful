import SwiftUI
import UIKit

/// 리뷰 '언급 키워드' 원 — 웹 components/pros/ReviewKeywordOrb 와 같은 좌표 · 색 · 등장 차례.
/// 칩은 실제 글자 폭을 재서 원 테두리에 걸치고, 칸 밖으로 나가면 안으로 당긴다
struct ProKeywordOrb: View {
    let name: String
    let keywords: [String]
    let count: Int
    @State private var width: CGFloat = 0
    @State private var seen = false
    @State private var alive = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        // 560 이 안 되면 폰 판 — 그보다 조금 넓은 칸(듀오 펼침의 왼쪽)에서는 400 까지만 키운다
        let board = width >= 560 ? Board.wide : .narrow
        let w = width >= 560 ? width : min(width, 400), k = w / board.w
        ZStack(alignment: .topLeading) { if width > 0 { draw(board, k, w) } }
            .frame(width: width > 0 ? w : nil, height: board.h * max(k, 0.001))
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onGeometryChange(for: Bool.self) { box in
                box.frame(in: .scrollView(axis: .vertical)).minY < (box.bounds(of: .scrollView(axis: .vertical))?.height ?? 900) * 0.78
            } action: { near in
                guard near, !seen else { return }
                seen = true
                Task { try? await Task.sleep(for: .seconds(1.3)); alive = true }
            }
            .accessibilityElement()
            .accessibilityLabel("\(top) \(who) 사회자의 이런 점에 만족했어요 — \(keywords.prefix(8).joined(separator: ", "))")
    }

    private var who: String { name.isEmpty ? "이" : name }
    private var top: String { count > 0 ? "리뷰 \(count)건을 모아 보니," : "고객 리뷰를 모아 보니," }

    @ViewBuilder
    private func draw(_ b: Board, _ k: CGFloat, _ w: CGFloat) -> some View {
        let cx = b.cx * k, cy = b.cy * k, r = b.r * k, on = seen || still
        let strong = "\(who) 사회자의 이런 점", rest = "에 만족했어요"
        let title = Self.fit([top, strong + rest], b.title.font * k, b.title.ls * k, into: w - 12)
        let inner = Self.fit(["리뷰로 본", "\(who) 사회자"], b.orb.font * k, b.orb.ls * k, into: r * (b.w > 600 ? 1.4 : 1.22))

        EllipticalGradient(stops: [.init(color: Color(ft: 0x7868F6, 0.075), location: 0), .init(color: Color(ft: 0x7868F6, 0.035), location: 0.45), .init(color: Color(ft: 0x7868F6, 0), location: 1)])
            .frame(width: r * 4.2, height: r * 3.8).position(x: cx, y: cy)

        ForEach(Array(b.dots.enumerated()), id: \.offset) { i, dot in
            Circle().fill(Color(ft: [0xB4B4B8, 0xD3D3D7, 0xE5E4E9][i])).frame(width: dot.d * k, height: dot.d * k)
                .opacity(on ? 1 : 0).animation(.easeOut(duration: 0.4).delay(0.05 + Double(i) * 0.08), value: seen)
                .position(x: cx, y: dot.y * k)
        }

        line(Text(top).foregroundStyle(Color(ft: 0x9E9DA3)), b.title.font * k * title, b.title.ls * k * title, 0.12, on).position(x: w / 2, y: b.title.y1 * k)
        line(Text(strong).foregroundStyle(Color(ft: 0x0E0D12)) + Text(rest).foregroundStyle(Color(ft: 0x9E9DA3)), b.title.font * k * title, b.title.ls * k * title, 0.24, on).position(x: w / 2, y: b.title.y2 * k)

        Orb().frame(width: r * 2, height: r * 2)
            .scaleEffect(alive && !still ? 1.018 : 1).animation(still ? nil : .easeInOut(duration: 2.75).repeatForever(autoreverses: true), value: alive)
            .scaleEffect(on ? 1 : 0.86).opacity(on ? 1 : 0).animation(.ftOut(0.9).delay(0.3), value: seen)
            .position(x: cx, y: cy)
        line(Text("리뷰로 본").foregroundStyle(.white), b.orb.font * k * inner, b.orb.ls * k * inner, 0.55, on).position(x: cx, y: b.orb.y1 * k)
        line(Text("\(who) 사회자").foregroundStyle(.white), b.orb.font * k * inner, b.orb.ls * k * inner, 0.63, on).position(x: cx, y: b.orb.y2 * k)

        spark(0.52 * r, 0.75, on).position(x: cx - 0.123 * r, y: cy + 0.104 * r)
        spark(0.275 * r, 0.9, on).position(x: cx + 0.251 * r, y: cy - 0.136 * r)

        Chips(board: b, k: k) {
            ForEach(Array(keywords.prefix(8).enumerated()), id: \.element) { i, word in
                chip(word, i, b, k, on).layoutValue(key: SlotKey.self, value: i)
            }
        }
        .frame(width: w, height: b.h * k)
    }

    private func line(_ text: Text, _ size: CGFloat, _ ls: CGFloat, _ delay: Double, _ on: Bool) -> some View {
        text.font(.ft(size, .bold)).tracking(ls).lineLimit(1).fixedSize()
            .opacity(on ? 1 : 0).offset(y: on ? 0 : 14).animation(.ftOut(0.6).delay(delay), value: seen)
    }

    private func spark(_ size: CGFloat, _ delay: Double, _ on: Bool) -> some View {
        Spark().fill(.white).stroke(.white, style: StrokeStyle(lineWidth: size * 0.08, lineJoin: .round))
            .frame(width: size * 100 / 112, height: size * 100 / 112)
            .shadow(color: .white.opacity(0.45), radius: 3)
            .scaleEffect(alive && !still ? 0.92 : 1).animation(still ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true).delay(delay - 0.55), value: alive)
            .scaleEffect(on ? 1 : 0.2).rotationEffect(.degrees(on ? 0 : -30)).opacity(on ? 1 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.62).delay(delay), value: seen)
    }

    private func chip(_ word: String, _ i: Int, _ b: Board, _ k: CGFloat, _ on: Bool) -> some View {
        let main = i < 4, s = main ? b.main : b.sub
        return Text(word).font(.ft(s.font * k, main ? .bold : .medium)).tracking(s.ls * k).lineLimit(1)
            .foregroundStyle(main ? Color(ft: 0x6345CF) : Color(ft: 0xA7A6AB))
            .padding(.horizontal, s.pad * k).frame(height: s.h * k).fixedSize()
            .background {
                Capsule().fill(.white.opacity(main ? 1 : 0.78))
                    .shadow(color: Color(ft: 0x463896, main ? 0.08 : 0.045), radius: (main ? 8 : 6) * k, y: (main ? 4 : 2) * k)
            }
            .overlay { if main { Capsule().strokeBorder(Color(ft: 0x3C3278, 0.04), lineWidth: 0.5) } }
            .overlay(alignment: Board.slots[i].side == .left ? .topLeading : .topTrailing) {
                if main {
                    let d = b.badge * k, shift = b.inset * k - d / 2
                    Circle().fill(Color(ft: 0x7048E9)).frame(width: d, height: d)
                        .overlay { Image(systemName: "checkmark").font(.system(size: d * 0.5, weight: .bold)).foregroundStyle(.white) }
                        .scaleEffect(on ? 1 : 0.01).opacity(on ? 1 : 0)
                        .animation(.spring(response: 0.36, dampingFraction: 0.6).delay(1.25 + Double(i) * 0.09), value: seen)
                        .offset(x: Board.slots[i].side == .left ? shift : -shift, y: shift)
                }
            }
            .scaleEffect(on ? 1 : 0.7).opacity(on ? 1 : 0)
            .animation(.spring(response: 0.42, dampingFraction: 0.68).delay(0.95 + Double(i) * 0.09), value: seen)
            .offset(y: alive && !still ? -3 : 0)
            .animation(still ? nil : .easeInOut(duration: (4.2 + Double(i) * 0.37) / 2).repeatForever(autoreverses: true).delay(0.6 + Double(i) * 0.21), value: alive)
    }

    /// 긴 이름이면 글자를 줄인다(넘치지 않으면 1 · 최소 0.6)
    private static func fit(_ lines: [String], _ size: CGFloat, _ ls: CGFloat, into width: CGFloat) -> CGFloat {
        let font = UIFont.ft(size, .bold)
        let longest = lines.map { ($0 as NSString).size(withAttributes: [.font: font, .kern: ls]).width }.max() ?? 0
        return longest > 0 ? max(0.6, min(1, width / longest)) : 1
    }
}

// MARK: - 치수(웹에서 그림을 픽셀로 잰 값)

private struct Board {
    struct Line { let y1, y2, font, ls: CGFloat }
    struct Chip { let font, h, pad, ls: CGFloat }
    enum Side { case left, right, center }
    /// dy = 칩 가운데 높이(반지름 단위) · ov = 테두리 안으로 걸치는 깊이 · dx = 가운데 칩의 x
    struct Slot { let side: Side; let dy: CGFloat; var ov: CGFloat = 0; var dx: CGFloat = 0 }
    let w, h, cx, cy, r: CGFloat
    let dots: [(y: CGFloat, d: CGFloat)]
    let title, orb: Line
    let main, sub: Chip
    let badge, inset, margin: CGFloat

    static let wide = Board(w: 1120, h: 720, cx: 560, cy: 472, r: 191, dots: [(3, 6), (27, 5), (51, 4)],
                            title: Line(y1: 132, y2: 183, font: 40.8, ls: 1), orb: Line(y1: 348, y2: 382, font: 25.2, ls: 0.6),
                            main: Chip(font: 24.5, h: 65, pad: 28, ls: 1.05), sub: Chip(font: 21.25, h: 50, pad: 22, ls: 0.55), badge: 23, inset: 8.5, margin: 6)
    static let narrow = Board(w: 335, h: 364, cx: 167.5, cy: 237, r: 92, dots: [(2.5, 5), (14.5, 4.2), (26.5, 3.4)],
                              title: Line(y1: 68.5, y2: 95.5, font: 20, ls: 0.45), orb: Line(y1: 176.5, y2: 195, font: 13.7, ls: 0.3),
                              main: Chip(font: 14.8, h: 38, pad: 15, ls: 0.55), sub: Chip(font: 13.2, h: 32, pad: 12, ls: 0.3), badge: 14, inset: 5, margin: 4)
    static let slots: [Slot] = [
        Slot(side: .left, dy: -0.547, ov: 0.24), Slot(side: .right, dy: -0.626, ov: 0.073), Slot(side: .left, dy: 0.513, ov: 0.482), Slot(side: .right, dy: 0.435, ov: 0.272),
        Slot(side: .left, dy: 0.005, ov: -0.419), Slot(side: .right, dy: -0.052, ov: -0.342), Slot(side: .center, dy: 1, dx: -0.772), Slot(side: .center, dy: 0.958, dx: 1.026),
    ]
}

private struct SlotKey: LayoutValueKey { static let defaultValue = 0 }

private struct Chips: Layout {
    let board: Board
    let k: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: board.w * k, height: board.h * k) }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cx = board.cx * k, cy = board.cy * k, r = board.r * k, width = board.w * k
        for view in subviews {
            let i = min(view[SlotKey.self], Board.slots.count - 1), slot = Board.slots[i], size = view.sizeThatFits(.unspecified)
            let half = (max(0, 1 - slot.dy * slot.dy)).squareRoot() * r
            var left: CGFloat
            switch slot.side {
            case .center: left = cx + slot.dx * r - size.width / 2
            case .left: left = cx - half + min(slot.ov * r, 0.45 * size.width) - size.width
            case .right: left = cx + half - min(slot.ov * r, 0.45 * size.width)
            }
            let m = board.margin * k + (i < 4 ? board.badge * k * 0.2 : 0)
            left = max(m, min(width - m - size.width, left))
            view.place(at: CGPoint(x: b.minX + left, y: b.minY + cy + slot.dy * r - size.height / 2), proposal: ProposedViewSize(size))
        }
    }
}

/// 보라 원 — 그림에 맞춘 여섯 겹 그라데이션, 가장자리는 살짝 번진다
private struct Orb: View {
    private struct Glow { let rx, ry, x, y: CGFloat; let color: UInt32; let a, mid, at: Double }
    private static let glows: [Glow] = [
        Glow(rx: 0.498, ry: 0.53, x: 0.96, y: 0.375, color: 0x812EF7, a: 0.589, mid: 0.295, at: 0.591),
        Glow(rx: 0.476, ry: 0.433, x: 0.235, y: 0.971, color: 0xC4E1D8, a: 0.937, mid: 0.468, at: 0.338),
        Glow(rx: 0.869, ry: 0.354, x: 0.474, y: 0.022, color: 0xFFF2FF, a: 0.583, mid: 0.292, at: 0.332),
        Glow(rx: 0.201, ry: 0.326, x: 0.974, y: 0.241, color: 0x9A84F1, a: 0.693, mid: 0.347, at: 0.483),
        Glow(rx: 0.305, ry: 0.263, x: 0.174, y: 0.39, color: 0x576AFF, a: 0.381, mid: 0.19, at: 0.509),
    ]
    var body: some View {
        GeometryReader { box in
            let d = box.size.width
            ZStack {
                Color(ft: 0xDBE0F9)
                EllipticalGradient(stops: zip([0x555FED, 0x5B65F4, 0x727BF3, 0x949FF5, 0xBEC9F6, 0xDBE0F9] as [UInt32], [0, 0.2, 0.4, 0.6, 0.8, 1]).map { .init(color: Color(ft: $0), location: $1) })
                    .frame(width: d * 1.092, height: d * 1.1).position(x: d * 0.61, y: d * 0.474)
                ForEach(Array(Self.glows.enumerated()), id: \.offset) { _, g in
                    EllipticalGradient(stops: [.init(color: Color(ft: g.color, g.a), location: 0), .init(color: Color(ft: g.color, g.mid), location: g.at), .init(color: Color(ft: g.color, 0), location: 1)])
                        .frame(width: d * g.rx * 2, height: d * g.ry * 2).position(x: d * g.x, y: d * g.y)
                }
            }
            .frame(width: d, height: d)
            .mask { RadialGradient(stops: [.init(color: .black, location: 0.982), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: d / 2) }
            .drawingGroup()
        }
        .accessibilityHidden(true)
    }
}

private struct Spark: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 100 * r.width, y: r.minY + y / 100 * r.height) }
        var path = Path()
        path.move(to: p(50, 0))
        path.addCurve(to: p(100, 50), control1: p(54, 26.7), control2: p(73.3, 46))
        path.addCurve(to: p(50, 100), control1: p(73.3, 54), control2: p(54, 73.3))
        path.addCurve(to: p(0, 50), control1: p(46, 73.3), control2: p(26.7, 54))
        path.addCurve(to: p(50, 0), control1: p(26.7, 46), control2: p(46, 26.7))
        path.closeSubpath()
        return path
    }
}
