import SwiftUI

/// 웨딩파트너(업체) 목록 · 상세 — 주소 등록. 상세의 ?inquiry=1 은 문의 시트까지 바로 연다
@MainActor
enum PartnerRoutes {
    static func register() {
        FTRoutes.register("/businesses", tab: "home") { PartnerListScreen($0) }
        FTRoutes.register("/businesses/:id", tab: "home") { PartnerDetailScreen($0) }
    }
}
