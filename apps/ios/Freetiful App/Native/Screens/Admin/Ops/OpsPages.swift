import SwiftUI

/// 운영 · 분석 — 알림톡 발송 · 5,000원 신청 · 시크릿 미션 · 페이지별 유입 분석 · 리뷰 관리
@MainActor
enum OpsPages {
    static func register() {
        AdPages.add("/admin/alimtalk") { AlimtalkPage($0) }
        AdPages.add("/admin/welcome-mission") { ClaimsPage($0) }
        AdPages.add("/admin/welcome-mission/secret") { SecretPage($0) }
        AdPages.add("/admin/landing-analytics") { InsightsPage($0) }
        for page in OpsLanding.allCases { AdPages.add("/admin/landing-analytics?p=\(page.rawValue)") { LandingPage(page, $0) } }
        AdPages.add("/admin/reviews") { ReviewsPage($0) }
        FTRoutes.register("/admin/reviews/new", login: true, full: true) { _ in ReviewWriteScreen() }
    }
}
