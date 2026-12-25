import SwiftUI
import UIKit

/// 화면 묶음이 스스로 갖는 아래 탭(비즈: 홈 · 뉴스·소식 · 비즈문의 · 기업소개).
/// 보통 아이폰은 그 화면 맨 아래 유리 막대(동그란 ← + 알약), 아이폰 듀오는 옆 기둥의 탭 알약이 이 묶음으로 바뀐다(FTRootController).
struct FTDock: Equatable {
    /// 이 묶음에 드는 주소 앞부분 — 위에 쌓인 화면이 여기에 들면 기둥에는 이 묶음이 그대로 남는다
    var scope: String
    var items: [LiquidNavItem]
    /// 고른 칸 id("" = 아무것도 안 고름)
    var selected: String
    var hidden = false
    let action: (String) -> Void

    static func == (a: FTDock, b: FTDock) -> Bool {
        a.scope == b.scope && a.items == b.items && a.selected == b.selected && a.hidden == b.hidden
    }
}

extension View {
    /// 묶음 뿌리 화면 맨 바깥에 한 번. 막대 높이만큼 아래 안전영역도 함께 준다
    ///   .ftDock("/biz", items, selected: tab) { id in tab = id }
    func ftDock(_ scope: String, _ items: [LiquidNavItem], selected: String, hidden: Bool = false, action: @escaping (String) -> Void) -> some View {
        modifier(FTDockModifier(dock: FTDock(scope: scope, items: items, selected: selected, hidden: hidden, action: action)))
    }
}

private struct FTDockModifier: ViewModifier {
    let dock: FTDock
    let fresh = FTFresh()
    @Environment(\.ftScreen) private var screen
    @Environment(\.ftNav) private var nav

    func body(content: Content) -> some View {
        let _ = sync()
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !FTLayout.shared.hasRail, !dock.hidden { Color.clear.frame(height: 46) }
            }
            .overlay(alignment: .bottom) {
                if !FTLayout.shared.hasRail {
                    FTDockBar(dock: dock) { nav.pop() }
                        .frame(height: 80)
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 6)
                        .offset(y: dock.hidden ? 110 : 0)
                        .animation(.ftSpring, value: dock.hidden)
                        .ignoresSafeArea(.container, edges: .bottom)
                        .ignoresSafeArea(.keyboard)
                }
            }
            .onAppear { screen?.dock = dock }
            .onChange(of: dock) { _, next in screen?.dock = next }
    }
    private func sync() {
        guard let screen else { return }
        screen.dockAction = dock.action
        if screen.dock == nil { screen.dock = dock }
    }
}

private struct FTDockBar: UIViewRepresentable {
    let dock: FTDock
    let onBack: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> LiquidGlassNavigationBar {
        let bar = LiquidGlassNavigationBar()
        bar.translatesAutoresizingMaskIntoConstraints = true   // 보통 아이폰에서 SwiftUI 가 폭을 정해 준다(꺼 두면 탭이 한 점에 뭉개진다)
        bar.delegate = context.coordinator
        return bar
    }
    func updateUIView(_ bar: LiquidGlassNavigationBar, context: Context) {
        context.coordinator.dock = dock
        context.coordinator.onBack = onBack
        bar.configure(items: dock.items, selectedPath: "", selectedItemId: dock.selected, showsModeToggle: false, isProMode: false, isBizStyle: true)
        bar.setVisible(true, animated: false)
    }
    final class Coordinator: NSObject, LiquidGlassNavigationBarDelegate {
        var dock: FTDock?
        var onBack: () -> Void = {}
        func liquidGlassNavigationBar(_ navBar: LiquidGlassNavigationBar, didSelect item: LiquidNavItem) { dock?.action(item.id) }
        func liquidGlassNavigationBarDidTapModeToggle(_ navBar: LiquidGlassNavigationBar) {}
        func liquidGlassNavigationBarDidTapBack(_ navBar: LiquidGlassNavigationBar) { onBack() }
    }
}
