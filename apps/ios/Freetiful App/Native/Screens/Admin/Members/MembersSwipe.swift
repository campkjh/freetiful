import SwiftUI
import UIKit

/// 목록 줄을 왼쪽으로 밀면 나오는 단추 하나
struct MbSwipeAction: Identifiable {
    let id: String
    let symbol: String
    var strong = false
    let run: () -> Void
    init(_ title: String, _ symbol: String, strong: Bool = false, run: @escaping () -> Void) { id = title; self.symbol = symbol; self.strong = strong; self.run = run }
}

/// 한 번에 한 줄만 열린다
@MainActor @Observable
final class MbSwipeHub {
    static let shared = MbSwipeHub()
    var open: String?
}

/// 줄 밀기 — 어드민 목록 틀은 List 가 아니라서(펼친 듀오 두 칸 · 요약과 한 스크롤) 시스템 밀기를 못 쓴다.
/// 오른쪽에서 왼쪽으로만 밀리므로 화면을 밀어 뒤로 가는 손짓과 부딪히지 않는다
struct MbSwipe: ViewModifier {
    let id: String
    let actions: [MbSwipeAction]
    @State private var x: CGFloat = 0
    @State private var from: CGFloat = 0

    private static let each: CGFloat = 72
    private var full: CGFloat { CGFloat(actions.count) * Self.each }
    private var hub: MbSwipeHub { .shared }

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(x == 0 ? .clear : Color.white)
            .overlay { if x != 0 { Color.clear.contentShape(Rectangle()).highPriorityGesture(TapGesture().onEnded { settle(0) }) } }
            .offset(x: x)
            .background(alignment: .trailing) { if x < 0 { buttons } }
            .clipped()
            // 글자 없는 빈 자리에서 밀어도 잡히게(안 그러면 누른 것으로 보고 상세가 열린다)
            .contentShape(Rectangle())
            .gesture(MbPan(isOpen: x != 0) { move in
                switch move {
                case .began: from = x; if hub.open != id { hub.open = id }
                case .moved(let dx): x = pulled(from + dx)
                case .ended(let speed): settle(x < -full * 0.5 && speed < 300 || speed < -400 ? -full : 0)
                }
            })
            .padding(.horizontal, -16).padding(.vertical, -13)
            .onChange(of: hub.open) { _, now in if now != id, x != 0 { settle(0) } }
            .accessibilityActions { ForEach(actions) { a in Button(a.id) { a.run() } } }
    }

    /// 끝을 넘으면 뻑뻑하게
    private func pulled(_ next: CGFloat) -> CGFloat { next >= 0 ? 0 : next < -full ? -full + (next + full) * 0.3 : next }
    private func settle(_ to: CGFloat) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { x = to }
        if to == 0, hub.open == id { hub.open = nil }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            ForEach(actions) { a in
                VStack(spacing: 5) {
                    Image(systemName: a.symbol).font(.system(size: 17, weight: .semibold))
                    Text(a.id).font(.ft(13, .semibold))
                }
                .foregroundStyle(a.strong ? .white : Color.ftBlueDeep)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(a.strong ? Color.ftBlue : .ftBlueSoft)
                .contentShape(Rectangle())
                .highPriorityGesture(TapGesture().onEnded { FTHaptic.tap(); settle(0); a.run() })
            }
        }
        .frame(width: max(0, -x))
        .clipped()
    }
}

extension View {
    func mbSwipe(_ id: String, _ actions: [MbSwipeAction]) -> some View { modifier(MbSwipe(id: id, actions: actions)) }
}

private enum MbMove { case began, moved(CGFloat), ended(CGFloat) }

private struct MbPan: UIGestureRecognizerRepresentable {
    let isOpen: Bool
    let change: (MbMove) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Side { Side() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        return g
    }
    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) { context.coordinator.isOpen = isOpen }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        switch g.state {
        case .began: g.setTranslation(.zero, in: g.view); change(.began)
        case .changed: change(.moved(g.translation(in: g.view).x))
        case .ended: change(.ended(g.velocity(in: g.view).x))
        case .cancelled, .failed: change(.ended(0))
        default: break
        }
    }

    final class Side: NSObject, UIGestureRecognizerDelegate {
        var isOpen = false
        /// 옆으로 밀 때만 — 위아래 스크롤과 뒤로 가기는 그대로
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.4 && (isOpen || v.x < 0)
        }
    }
}
