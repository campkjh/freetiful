import SwiftUI

/// 화면마다 적어 둔 새로 고침(.ftRefresh)을 ⌘R 과 메뉴가 부른다 — 보이는 화면만
struct MacRefresh: ViewModifier {
    let action: @Sendable () async -> Void
    @State private var shown = false
    @State private var busy = false

    func body(content: Content) -> some View {
        content
            .onAppear { shown = true }
            .onDisappear { shown = false }
            .onReceive(NotificationCenter.default.publisher(for: .macReload)) { _ in
                guard shown, !busy else { return }
                busy = true
                Task { await action(); busy = false }
            }
    }
}
