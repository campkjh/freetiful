import SwiftUI

/// 비즈 · 커리어 — 주소 등록
@MainActor
enum BizRoutes {
    static func register() {
        FTRoutes.register("/biz/faq") { _ in BizFaqScreen() }
        FTRoutes.register("/biz/history") { _ in BizHistoryScreen() }
        FTRoutes.register("/biz/clients") { _ in BizClientsScreen() }
        FTRoutes.register("/biz/complete") { _ in BizCompleteScreen() }
    }
}
