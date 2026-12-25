import SwiftUI

/// 사회자 목록 · 상세 · 리뷰 — 주소 등록
@MainActor
enum ProsRoutes {
    static func register() {
        FTRoutes.register("/pros", tab: "home") { ProsListScreen($0) }
        FTRoutes.register("/pros/search", tab: "home") { ProsListScreen($0) }
    }
}
