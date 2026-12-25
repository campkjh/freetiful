import Observation
import SwiftUI

// 업체 상세 랜딩의 바탕 부품 — 등장 · 절 머리 · 가로 카드 줄 · 화면에 보일 때만 움직이는 칸

enum PartnerInk {
    /// 파랑 → 보라(웹 --pl-grad)
    static let gradient = LinearGradient(stops: [.init(color: Color(ft: 0x4A7CF7), location: 0), .init(color: Color(ft: 0x6370F6), location: 0.48), .init(color: Color(ft: 0x8A6DF2), location: 1)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let card = Color(ft: 0xF6F8FB)
    static let line = Color(ft: 0xE9EDF2)
    static func name(_ s: String) -> Text { Text(s).foregroundStyle(gradient) }
}

/// 화면 아래 12% 안쪽으로 들어오면 한 번 제자리로 온다
struct PartnerRise: ViewModifier {
    enum Edge { case up, left, right, scale }
    let from: Edge
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still
    /// 안 떠오른 칸은 화면 읽기에도 안 잡힌다 — 켜져 있으면 처음부터 보인다
    @Environment(\.accessibilityVoiceOverEnabled) private var reads
    func body(content: Content) -> some View {
        let on = shown || still || reads
        content
            .opacity(on ? 1 : 0)
            .offset(x: on ? 0 : from == .left ? -40 : from == .right ? 40 : 0, y: on || from != .up ? 0 : 28)
            .scaleEffect(on || from != .scale ? 1 : 0.93)
            .modifier(PartnerSeen(line: 0.88) { withAnimation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.85)) { shown = true } })
    }
}

/// 위끝이 화면 높이의 `line` 위로 올라오면 한 번 부른다
struct PartnerSeen: ViewModifier {
    let line: CGFloat
    let action: () -> Void
    @State private var done = false
    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { box in
            box.frame(in: .scrollView(axis: .vertical)).minY < (box.bounds(of: .scrollView(axis: .vertical))?.height ?? 800) * line
        } action: { near in
            guard near, !done else { return }
            done = true
            action()
        }
    }
}

extension View {
    func partnerRise(_ from: PartnerRise.Edge = .up) -> some View { modifier(PartnerRise(from: from)) }
    func partnerSeen(_ line: CGFloat = 0.88, _ action: @escaping () -> Void) -> some View { modifier(PartnerSeen(line: line, action: action)) }
}

/// 끝없이 도는 그림은 화면에 보일 때만 돈다('동작 줄이기'면 늘 멈춤)
struct PartnerAlive<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @Environment(\.ftScreen) private var screen
    var body: some View {
        content(visible && !still && phase == .active && (screen?.isVisible ?? true))
            .onScrollVisibilityChange(threshold: 0.02) { visible = $0 }
    }
}

/// 절 머리 — 작은 영문 · 제목 24 · 덧붙임
struct PartnerHead<Title: View>: View {
    let eyebrow: String
    var lead: String?
    var center = true
    @ViewBuilder let title: () -> Title
    var body: some View {
        VStack(alignment: center ? .center : .leading, spacing: 0) {
            PartnerEyebrow(eyebrow)
            title().ft(24, .bold, .ftInk, lh: 1.42, ls: -0.6).padding(.top, 8).accessibilityAddTraits(.isHeader)
            if let lead { Text(lead).ft(15, .regular, .ftSub, lh: 1.65, ls: -0.2).padding(.top, 10) }
        }
        .multilineTextAlignment(center ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: center ? .center : .leading)
        .partnerRise()
    }
}

struct PartnerEyebrow: View {
    let text: String
    var size: CGFloat = 13
    var color: Color = .ftHint
    init(_ text: String, size: CGFloat = 13, color: Color = .ftHint) { self.text = text; self.size = size; self.color = color }
    var body: some View { Text(text.uppercased()).ft(size, .regular, color, lh: 1.4, ls: 0.7) }
}

/// 옆으로 넘기는 카드 줄 — 왼쪽 여백 자리에 맞춰 서고, 아래 짧은 막대가 손가락을 따라간다
struct PartnerRail<Item: Identifiable, Card: View>: View {
    let items: [Item]
    let cardWidth: CGFloat
    var top: CGFloat = 6
    var bottom: CGFloat = 10
    /// 지금 카드(왼쪽 자리에 가장 가까운 것 · 끝에 닿으면 마지막)
    @Binding var active: Int
    @ViewBuilder let card: (Int, Item) -> Card
    @State private var meter = PartnerMeter()

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in card(i, item).frame(width: cardWidth) }
                }
                .scrollTargetLayout()
                .padding(.top, top).padding(.bottom, bottom)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .modifier(PartnerRailEdge())
            .onScrollGeometryChange(for: PartnerMeter.Value.self) { [step = cardWidth + 12, count = items.count] g in
                let whole = max(1, g.contentSize.width + g.contentInsets.leading + g.contentInsets.trailing), room = whole - g.containerSize.width
                let x = g.contentOffset.x + g.contentInsets.leading
                return PartnerMeter.Value(shown: min(1, g.containerSize.width / whole), at: room > 0 ? min(1, max(0, x / room)) : 0,
                                          index: room > 2 && x >= room - 2 ? count - 1 : min(count - 1, max(0, Int((x / step).rounded()))))
            } action: { _, now in
                meter.value = now
                if active != now.index { active = now.index }
            }
            PartnerMeterBar(meter: meter)
        }
    }
}

/// 듀오: 옆 카드가 기둥(펼치면 붙박이 칸) 앞에서 잘린 듯 끊기지 않고 스르르 사라진다. 나머지 세 변은 그림자 자리만큼 넉넉히
private struct PartnerRailEdge: ViewModifier {
    func body(content: Content) -> some View {
        let l = FTLayout.shared
        if l.hasRail {
            content.mask { HStack(spacing: 0) { side(.leading, l.rail == .left); Color.black; side(.trailing, l.rail == .right || l.isWide) }.padding(.vertical, -40) }
        } else { content }
    }
    private func side(_ edge: Edge.Set, _ fades: Bool) -> some View {
        let out: UnitPoint = edge == .leading ? .leading : .trailing, inner: UnitPoint = edge == .leading ? .trailing : .leading
        return LinearGradient(colors: [fades ? .clear : .black, .black], startPoint: out, endPoint: inner)
            .frame(width: fades ? 26 : 66).padding(edge, fades ? 0 : -40)
    }
}

@MainActor
@Observable
final class PartnerMeter {
    struct Value: Equatable, Sendable { var shown: CGFloat = 0.3; var at: CGFloat = 0; var index = 0 }
    var value = Value()
}
private struct PartnerMeterBar: View {
    let meter: PartnerMeter
    var body: some View {
        Capsule().fill(Color.ftLine).frame(width: 96, height: 3)
            .overlay(alignment: .leading) { Capsule().fill(Color.ftInk2).frame(width: 96 * meter.value.shown).offset(x: 96 * (1 - meter.value.shown) * meter.value.at) }
            .accessibilityHidden(true)
    }
}

/// 연한 글자 + 〉 파란 링크
struct PartnerLink: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 1) { Text(title).ft(14.5, .semibold, .ftBlue, ls: -0.2); FTIcon("tm-TossChevronRight", 16, .ftBlue) }
                .padding(.vertical, 8).contentShape(Rectangle())
        }
        .buttonStyle(FTPress())
        .padding(.vertical, -8)
    }
}

extension View {
    /// 색 바탕 · 그림을 접은 듀오의 기둥 밑까지 잇는다(펼치면 옆에 붙박이 칸이 있어 그대로 둔다). 글에는 쓰지 않는다
    @MainActor func partnerUnderRail() -> some View {
        let l = FTLayout.shared, w = l.isWide ? 0 : -l.railWidth
        return padding(.trailing, l.rail == .right ? w : 0).padding(.leading, l.rail == .left ? w : 0)
    }
}

extension String {
    /// '300분'처럼 숫자에 붙은 단위가 다음 줄로 떨어지지 않게(웹 word-break: keep-all)
    var partnerWhole: String { replacing(#/([0-9])([가-힣])/#) { "\($0.output.1)\u{2060}\($0.output.2)" } }
}
