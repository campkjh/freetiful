import SwiftUI

/// TM 상담 — TM 홈 · 상담 채팅 · 고객 · 결제 · 정산 · 직원 · 알림톡 · 챗봇 · 사회자
@MainActor
enum TmPages {
    static func register() {
        _ = TmStore.shared   // 로그아웃 신호를 처음부터 듣는다 — TM 을 열지 않았어도 남은 토큰을 지우게
        AdPages.add("/admin/tm") { TmHomePage($0) }
        AdPages.add("/admin/tm/chat") { TmChatPage($0) }
        AdPages.add("/admin/tm/customers") { TmCustomersPage($0) }
        AdPages.add("/admin/tm/payments") { TmPaymentsPage($0) }
        AdPages.add("/admin/tm/settlements") { TmSettlementsPage($0) }
        AdPages.add("/admin/tm/staff") { TmStaffPage($0) }
        AdPages.add("/admin/tm/alimtalk") { TmAlimtalkPage($0) }
        AdPages.add("/admin/tm/bot") { TmBotPage($0) }
        AdPages.add("/admin/tm/mcs") { TmMcsPage($0) }
        FTRoutes.register("/admin/tm/room/:id", login: true, full: true) { c in TmRoomScreen(Int(c["id"]) ?? 0) }
    }
}
