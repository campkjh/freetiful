import SwiftUI

/// 콘텐츠 묶음 — 커뮤니티 · 운영 콘텐츠 · 웨딩런
@MainActor
enum ContentPages {
    static func register() {
        AdPages.add("/admin/community") { CnPostsPage($0) }
        AdPages.add("/admin/community/comments") { CnCommentsPage($0) }
        AdPages.add("/admin/community/reports") { CnReportsPage($0) }
        AdPages.add("/admin/community/members") { CnMembersPage($0) }
        AdPages.add("/admin/operator") { CnOpPostsPage($0) }
        AdPages.add("/admin/operator/profiles") { CnProfilesPage($0) }
        AdPages.add("/admin/operator/metrics") { CnMetricsPage($0) }
        AdPages.add("/admin/operator/history") { CnHistoryPage($0) }
        // 메뉴에 없는 글 쓰기 화면
        FTRoutes.register("/admin/operator/posts/:id", login: true, full: true) { c in CnOpEditScreen(id: c["id"], profile: c["profile"]) }
        AdPages.add("/admin/wedding-run") { CnRunPage($0) }
    }
}
