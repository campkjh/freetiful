import SwiftUI

/// 매칭 · 새요청 · 플래너 · 견적서 · 퀵매칭 — 주소 등록
@MainActor
enum MatchRoutes {
    static func register() {
        FTRoutes.register("/inquiries", login: true, tab: "match") { _ in MatchScreen() }
        FTRoutes.register("/pro-dashboard", login: true, tab: "match") { _ in ProDashboardScreen() }
        FTRoutes.register("/pro-dashboard/inquiries", login: true, tab: "match") { _ in RequestsScreen() }
        FTRoutes.register("/pro-dashboard/auto-reply", login: true, tab: "match") { _ in AutoReplyScreen() }
        FTRoutes.register("/quick-match", full: true) { QuickScreen($0) }
    }
}

/// 옛 주소 /pro-dashboard — 새요청으로 보낸다
private struct ProDashboardScreen: View {
    @Environment(\.ftNav) private var nav
    var body: some View { Color.white.ftBar("").task { nav.replace("/pro-dashboard/inquiries") } }
}
