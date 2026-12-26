import SwiftUI

/// TM 상담의 화면들 — 메뉴에서는 같은 일을 하는 프리티풀 화면 옆에 놓인다(AdMenu)
@MainActor
enum TmPages {
    static func register() {
        _ = TmStore.shared   // 로그아웃 신호를 처음부터 듣는다 — TM 을 열지 않았어도 남은 토큰을 지우게
        AdPages.add("/admin/tm") { TmHomePage($0) }
        AdPages.add("/admin/tm?t=traffic") { TmHomePage($0, traffic: true) }
        AdPages.add("/admin/tm/chat") { TmChatPage($0) }
        AdPages.add("/admin/tm/customers") { TmCustomersPage($0) }
        AdPages.add("/admin/tm/payments") { TmPaymentsPage($0) }
        AdPages.add("/admin/tm/settlements") { TmSettlementsPage($0) }
        AdPages.add("/admin/tm/settlements?t=deal") { TmSettlementsPage($0, deal: true) }
        AdPages.add("/admin/tm/staff") { TmStaffPage($0) }
        AdPages.add("/admin/tm/alimtalk") { TmAlimtalkPage($0) }
        AdPages.add("/admin/tm/alimtalk?t=tpl") { TmAlimtalkPage($0, tpl: true) }
        AdPages.add("/admin/tm/bot") { TmBotPage($0) }
        AdPages.add("/admin/tm/mcs") { TmMcsPage($0) }
        AdPages.add("/admin/tm/mcs?t=people") { TmMcsPage($0, people: true) }
        FTRoutes.register("/admin/tm/room/:id", login: true, full: true) { c in TmRoomScreen(Int(c["id"]) ?? 0) }
    }
}
