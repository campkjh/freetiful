import SwiftUI

/// 비즈 · 커리어 — 주소 등록
@MainActor
enum BizRoutes {
    static func register() {
        FTRoutes.register("/biz", full: true) { _ in BizTabsScreen("home") }
    }
}
