import SwiftUI

/// 사회자 목록 · 상세 · 리뷰 · 검색 — 주소 등록
@MainActor
enum ProsRoutes {
    static func register() {
        FTRoutes.register("/pros", tab: "home") { ProsListScreen($0) }
        FTRoutes.register("/pros/search", tab: "home") { ProsListScreen($0) }
        FTRoutes.register("/pros/:id", tab: "home") { ProDetailScreen($0) }
        FTRoutes.register("/pros/:id/reviews", tab: "home") { ProReviewsScreen($0) }
        FTRoutes.register("/pros/:id/reviews/write", tab: "home") { ProReviewWriteScreen($0) }
        FTRoutes.register("/search", tab: "home") { SearchScreen($0) }
    }
}
