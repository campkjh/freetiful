import SwiftUI

/// 토스식 말풍선(꼬리 + 둥근 몸통 한 장) — 웹 components/home/TossBubble.tsx 와 같은 윤곽
struct FTBubbleShape: Shape {
    enum Tail: Equatable {
        /// 위로 난 꼬리 — 꼬리 끝의 가로 자리
        case top(CGFloat)
        /// 왼쪽으로 난 꼬리(세로 가운데)
        case left
    }
    let tail: Tail
    static let tailHeight: CGFloat = 13
    static let radius: CGFloat = 26

    func path(in rect: CGRect) -> Path {
        let t = Self.tailHeight, w = rect.width, h = rect.height
        var p = Path()
        switch tail {
        case .top(let want):
            let r = min(Self.radius, (h - t) / 2)
            let x = min(max(want, r + 14), w - r - 14)
            p.move(to: CGPoint(x: r, y: t))
            p.addLine(to: CGPoint(x: x - 14, y: t))
            p.addCurve(to: CGPoint(x: x - 9.8, y: t - 2.9), control1: CGPoint(x: x - 11.4, y: t), control2: CGPoint(x: x - 10.7, y: t - 1.8))
            p.addLine(to: CGPoint(x: x - 3.9, y: t - 10.2))
            p.addQuadCurve(to: CGPoint(x: x + 3.9, y: t - 10.2), control: CGPoint(x: x, y: t - 14.6))
            p.addLine(to: CGPoint(x: x + 9.8, y: t - 2.9))
            p.addCurve(to: CGPoint(x: x + 14, y: t), control1: CGPoint(x: x + 10.7, y: t - 1.8), control2: CGPoint(x: x + 11.4, y: t))
            p.addLine(to: CGPoint(x: w - r, y: t))
            p.addArc(center: CGPoint(x: w - r, y: t + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: w, y: h - r))
            p.addArc(center: CGPoint(x: w - r, y: h - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: r, y: h))
            p.addArc(center: CGPoint(x: r, y: h - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            p.addLine(to: CGPoint(x: 0, y: t + r))
            p.addArc(center: CGPoint(x: r, y: t + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        case .left:
            let r = max(8, min(Self.radius, (h - 28) / 2, (w - t) / 2))
            let y = h / 2
            p.move(to: CGPoint(x: t + r, y: 0))
            p.addLine(to: CGPoint(x: w - r, y: 0))
            p.addArc(center: CGPoint(x: w - r, y: r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: w, y: h - r))
            p.addArc(center: CGPoint(x: w - r, y: h - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: t + r, y: h))
            p.addArc(center: CGPoint(x: t + r, y: h - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            p.addLine(to: CGPoint(x: t, y: y + 14))
            p.addCurve(to: CGPoint(x: t - 2.9, y: y + 9.8), control1: CGPoint(x: t, y: y + 11.4), control2: CGPoint(x: t - 1.8, y: y + 10.7))
            p.addLine(to: CGPoint(x: t - 10.2, y: y + 3.9))
            p.addQuadCurve(to: CGPoint(x: t - 10.2, y: y - 3.9), control: CGPoint(x: t - 14.6, y: y))
            p.addLine(to: CGPoint(x: t - 2.9, y: y - 9.8))
            p.addCurve(to: CGPoint(x: t, y: y - 14), control1: CGPoint(x: t - 1.8, y: y - 10.7), control2: CGPoint(x: t, y: y - 11.4))
            p.addLine(to: CGPoint(x: t, y: r))
            p.addArc(center: CGPoint(x: t + r, y: r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        p.closeSubpath()
        return p
    }
}

/// 아이콘 · 제목 · 설명 · × 가 든 말풍선. 꼬리 쪽은 유리처럼 비치고 몸통에서 흰색이 된다
struct FTBubble<Icon: View, Title: View, Sub: View>: View {
    let tail: FTBubbleShape.Tail
    var onClose: (() -> Void)?
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let title: () -> Title
    @ViewBuilder let sub: () -> Sub

    private var isTop: Bool { if case .top = tail { true } else { false } }

    var body: some View {
        let shape = FTBubbleShape(tail: tail)
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 15) {
                icon()
                VStack(alignment: .leading, spacing: 4) {
                    title()
                    sub().lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 21).padding(.trailing, 40).padding(.vertical, 14)
            .padding(isTop ? .top : .leading, FTBubbleShape.tailHeight)
            .frame(maxWidth: isTop ? .infinity : nil)
            .background {
                shape.fill(.ultraThinMaterial).environment(\.colorScheme, .light)
                shape.fill(LinearGradient(stops: isTop
                    ? [.init(color: Color(ft: 0xFAFCFF, 0.72), location: 0), .init(color: Color(ft: 0xFAFCFF, 0.76), location: 0.14), .init(color: Color(ft: 0xFCFDFF, 0.9), location: 0.27), .init(color: Color(ft: 0xFEFEFE), location: 0.35)]
                    : [.init(color: Color(ft: 0xF6FBFF, 0.76), location: 0), .init(color: Color(ft: 0xFAFDFF, 0.92), location: 0.06), .init(color: Color(ft: 0xFEFEFF), location: 0.1)],
                    startPoint: isTop ? .top : .leading, endPoint: isTop ? .bottom : .trailing))
            }
            .compositingGroup()
            .shadow(color: Color(ft: 0x162648, 0.14), radius: 14, y: 12)
            .contentShape(shape)
        }
        .buttonStyle(FTPress(scale: 0.985))
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button { FTHaptic.tap(); onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Color(ft: 0x9398A3))
                        .frame(width: 20, height: 20).ftButtonGlass(Color(ft: 0xE0E3E9), in: Circle())
                        .padding(10).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, isTop ? 15 : 2).padding(.trailing, 2)
                .accessibilityLabel("말풍선 닫기")
            }
        }
    }
}

/// 말풍선 제목 — 앞쪽 강조 말이 색에서 검정으로 짙어진다
struct FTBubbleTitle: View {
    let text: String
    let colors: [Gradient.Stop]
    static let blue: [Gradient.Stop] = [.init(color: Color(ft: 0x2955B5), location: 0), .init(color: Color(ft: 0x223E7C), location: 0.2), .init(color: Color(ft: 0x1C2E50), location: 0.36), .init(color: .ftInk, location: 0.48), .init(color: .ftInk, location: 1)]
    static let sky: [Gradient.Stop] = [.init(color: Color(ft: 0x2F8FEA), location: 0), .init(color: Color(ft: 0x2063AB), location: 0.2), .init(color: Color(ft: 0x1A3A60), location: 0.36), .init(color: .ftInk, location: 0.44), .init(color: .ftInk, location: 1)]
    init(_ text: String, colors: [Gradient.Stop]) { self.text = text; self.colors = colors }
    var body: some View {
        Text(text).font(.ft(17, .bold)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(LinearGradient(stops: colors, startPoint: .leading, endPoint: .trailing))
            .frame(height: 24)
    }
}

/// 푸른 불꽃(사장 아이콘 세트 emoji-fire)
struct FTFlame: View {
    @State private var up = false
    var body: some View {
        GeometryReader { box in
            let k = box.size.width / 24
            Self.outer.applying(CGAffineTransform(scaleX: k, y: k))
                .fill(LinearGradient(colors: [Color(ft: 0x62A0F8), Color(ft: 0x4A82EA), Color(ft: 0x3566DA)], startPoint: .top, endPoint: .bottom))
            Self.inner.applying(CGAffineTransform(scaleX: k, y: k))
                .fill(LinearGradient(colors: [Color(ft: 0xEAF4FF), Color(ft: 0xB6D5FA)], startPoint: UnitPoint(x: 0.5, y: 0.5), endPoint: UnitPoint(x: 0.5, y: 0.9)))
                .scaleEffect(up ? 1.06 : 0.94, anchor: UnitPoint(x: 0.51, y: 0.88))
        }
        .rotationEffect(.degrees(up ? 2 : -2), anchor: .bottom)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: up)
        .onAppear { up = true }
        .accessibilityHidden(true)
    }
    private static let outer = Path { p in
        p.move(to: CGPoint(x: 19, y: 6.5))
        p.addCurve(to: CGPoint(x: 18.4, y: 9.1), control1: CGPoint(x: 19.2, y: 8.1), control2: CGPoint(x: 19.5, y: 9.1))
        p.addCurve(to: CGPoint(x: 14.1, y: 3.2), control1: CGPoint(x: 16.8, y: 9.1), control2: CGPoint(x: 16.8, y: 5.3))
        p.addCurve(to: CGPoint(x: 9.4, y: 1.6), control1: CGPoint(x: 11.4, y: 1), control2: CGPoint(x: 9.5, y: 1.5))
        p.addCurve(to: CGPoint(x: 8.9, y: 7.3), control1: CGPoint(x: 11.6, y: 3.5), control2: CGPoint(x: 10.4, y: 6.5))
        p.addCurve(to: CGPoint(x: 6.8, y: 4.7), control1: CGPoint(x: 7.5, y: 8.1), control2: CGPoint(x: 6, y: 7.1))
        p.addCurve(to: CGPoint(x: 3.4, y: 13.3), control1: CGPoint(x: 5, y: 7.2), control2: CGPoint(x: 3.4, y: 10.3))
        p.addCurve(to: CGPoint(x: 12.3, y: 22.2), control1: CGPoint(x: 3.4, y: 18.2), control2: CGPoint(x: 7.4, y: 22.2))
        p.addCurve(to: CGPoint(x: 21.2, y: 13.3), control1: CGPoint(x: 17.2, y: 22.2), control2: CGPoint(x: 21.2, y: 18.2))
        p.addCurve(to: CGPoint(x: 19, y: 6.5), control1: CGPoint(x: 21.3, y: 10.9), control2: CGPoint(x: 20.3, y: 8.6))
        p.closeSubpath()
    }
    private static let inner = Path { p in
        p.move(to: CGPoint(x: 12.3, y: 11.9))
        p.addCurve(to: CGPoint(x: 16.2, y: 17.3), control1: CGPoint(x: 12.3, y: 11.9), control2: CGPoint(x: 16.2, y: 14.1))
        p.addCurve(to: CGPoint(x: 12.3, y: 21.2), control1: CGPoint(x: 16.2, y: 19.4), control2: CGPoint(x: 14.5, y: 21.2))
        p.addCurve(to: CGPoint(x: 8.4, y: 17.3), control1: CGPoint(x: 10.1, y: 21.2), control2: CGPoint(x: 8.4, y: 19.5))
        p.addCurve(to: CGPoint(x: 12.3, y: 11.9), control1: CGPoint(x: 8.4, y: 14.1), control2: CGPoint(x: 12.3, y: 11.9))
        p.closeSubpath()
    }
}

private struct FTBubblePop: ViewModifier {
    let x: CGFloat, y: CGFloat, alpha: Double
    let anchor: UnitPoint
    func body(content: Content) -> some View { content.scaleEffect(x: x, y: y, anchor: anchor).opacity(alpha) }
}

extension AnyTransition {
    /// 꼬리 끝에서 톡 튀어나왔다가, 사라질 땐 꼬리로 접힌다
    static func ftBubble(_ anchor: UnitPoint) -> AnyTransition {
        let flat = anchor.y == 0
        return .asymmetric(
            insertion: .modifier(active: FTBubblePop(x: flat ? 0.53 : 0.16, y: flat ? 0.16 : 0.53, alpha: 0, anchor: anchor), identity: FTBubblePop(x: 1, y: 1, alpha: 1, anchor: anchor)),
            removal: .modifier(active: FTBubblePop(x: flat ? 0.9 : 0.7, y: flat ? 0.7 : 0.9, alpha: 0, anchor: anchor), identity: FTBubblePop(x: 1, y: 1, alpha: 1, anchor: anchor)))
    }
}
