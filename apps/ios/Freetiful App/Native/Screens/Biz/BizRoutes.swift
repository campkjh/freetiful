import SwiftUI

/// 비즈 · 커리어 — 주소 등록
@MainActor
enum BizRoutes {
    static func register() {
        FTRoutes.register("/biz", full: true) { _ in BizTabsScreen("home") }
        // 뉴스 · 기업소개는 비즈 아래 탭 칸
        FTRoutes.register("/biz/news", full: true) { c in
            let _ = BizNews.open(from: c.path)
            BizTabsScreen("news")
        }
        FTRoutes.register("/biz/news/:id", full: true) { BizNewsArticle($0["id"]) }
        FTRoutes.register("/biz/ceo", full: true) { _ in BizTabsScreen("company") }
        FTRoutes.register("/biz/inquiry", full: true) { _ in BizAskScreen() }
        // 읽는 화면
        FTRoutes.register("/biz/faq", full: true) { _ in BizFaqScreen() }
        FTRoutes.register("/biz/history", full: true) { _ in BizHistoryScreen() }
        FTRoutes.register("/biz/clients", full: true) { _ in BizClientsScreen() }
        FTRoutes.register("/biz/complete", full: true) { _ in BizCompleteScreen() }
        FTRoutes.register("/careers", full: true) { _ in CareersScreen() }
    }
}
