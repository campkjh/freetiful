import SwiftUI

/// 매칭 · 새요청 · 플래너 · 견적서 · 퀵매칭 — 주소 등록
@MainActor
enum MatchRoutes {
    static func register() {
        FTRoutes.register("/inquiries", login: true, tab: "match") { _ in MatchScreen() }
        FTRoutes.register("/pro-dashboard", login: true, tab: "match") { _ in ProDashboardScreen() }
        FTRoutes.register("/pro-dashboard/inquiries", login: true, tab: "match") { _ in RequestsScreen() }
        FTRoutes.register("/pro-dashboard/auto-reply", login: true, tab: "match") { _ in AutoReplyScreen() }
        FTRoutes.register("/planner", login: true, tab: "match") { _ in PlannerScreen() }
        // 웹에는 없는 주소 — 듀오를 펼쳤을 때 고객을 오른쪽 칸에 여는 용도
        FTRoutes.register("/planner/customers/:id", login: true, tab: "match") { PlannerCustomerScreen(store: $0.seed as? PlannerStore ?? PlannerStore(), id: $0["id"]) }
        FTRoutes.register("/quick-match", full: true) { QuickScreen($0) }
        FTRoutes.register("/quote/:id", login: true) { QuoteOpenScreen(id: $0["id"]) }
        FTRoutes.register("/safe-payment") { _ in SafePaymentScreen() }
    }
}

/// 옛 주소 /pro-dashboard — 새요청으로 보낸다
private struct ProDashboardScreen: View {
    @Environment(\.ftNav) private var nav
    var body: some View { Color.white.ftBar("").task { nav.replace("/pro-dashboard/inquiries") } }
}
