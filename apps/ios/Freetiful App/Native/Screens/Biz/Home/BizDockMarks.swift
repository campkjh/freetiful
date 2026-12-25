import SwiftUI
import UIKit

/// 왼쪽 눈금(웹 DockIndicator) — 웹과 같이 넓은 배치에서만. 장면마다 한 줄, 닿은 곳이 길어지며 이름이 뜨고 놓으면 그 장면으로
struct BizDockMarks: View {
    let scroll: BizScroll
    @State private var active = 0
    @State private var light = false
    /// 손가락이 얹힌 높이
    @State private var touch: CGFloat?
    @Environment(\.bizBox) private var box
    @Environment(\.bizAwake) private var awake
    private static let row: CGFloat = 12
    private var list: [(id: String, label: BizText)] { BizCopy.dock }

    var body: some View {
        let hot = touch.map { min(list.count - 1, max(0, Int($0 / Self.row))) }
        let on: Color = light ? .white : Color(ft: 0x1C1F25), off: Color = light ? .white.opacity(0.25) : Color(ft: 0x1C1F25, 0.18)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, item in
                Rectangle().fill(i == active || i == hot ? on : off).frame(width: 40, height: 2)
                    .scaleEffect(x: width(i), anchor: .leading).animation(.interpolatingSpring(duration: 0.22, bounce: 0), value: touch)
                    .frame(width: 72, height: Self.row, alignment: .leading)
                    .overlay(alignment: .leading) {
                        if i == hot { Text(item.label.now).ft(15, .semibold, on, lh: 1.4, ls: 0).fixedSize().offset(x: 56).transition(.opacity) }
                    }
                    .accessibilityElement().accessibilityLabel(item.label.now).accessibilityAddTraits(i == active ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { scroll.go(item.id) }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: light).animation(.easeOut(duration: 0.18), value: hot).animation(.easeInOut(duration: 0.3), value: active)
        // 눈금이 가늘어 둘레까지 손가락을 받는다
        .padding(.vertical, 16).padding(.trailing, 8).contentShape(.rect).padding(.vertical, -16).padding(.trailing, -8)
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            let i = Int(g.location.y / Self.row)
            if touch == nil || hot != min(list.count - 1, max(0, i)) { FTHaptic.select() }
            touch = g.location.y
        }.onEnded { _ in if let hot { scroll.go(list[hot].id) }; touch = nil })
        .padding(.leading, 24)
        .onAppear { scroll.onMove = { y, _ in update(y) }; update(scroll.y) }
        .onDisappear { scroll.onMove = nil }
        .task(id: awake) {
            // 스크롤 없이도 무대 색이 바뀌는 때가 있다(장면이 뒤늦게 붙을 때)
            while awake, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(400)); update(scroll.y) }
        }
    }
    private func width(_ i: Int) -> CGFloat {
        guard let touch else { return 0.35 }
        let d = touch - (CGFloat(i) * Self.row + 6)
        return 0.35 + 0.65 * exp(-(d * d) / (2 * 34 * 34))
    }
    /// 지금 장면 = 화면 가운데를 지나는 장면 · 색 = 그 자리가 어두운 무대인가
    private func update(_ y: CGFloat) {
        let mid = y + box.h / 2
        var hit = -1, above = 0
        for (i, d) in list.enumerated() {
            guard let f = scroll.anchors[d.id] else { continue }
            if f.minY <= mid { above = i; if f.maxY >= mid { hit = i } }
        }
        let next = hit >= 0 ? hit : above, dark = scroll.isDark(at: box.h / 2)
        if next != active { active = next }
        if dark != light { light = dark }
    }
}
