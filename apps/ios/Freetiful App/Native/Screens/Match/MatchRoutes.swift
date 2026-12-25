import SwiftUI

/// 매칭 · 새요청 · 플래너 · 견적서 · 퀵매칭 — 주소 등록
@MainActor
enum MatchRoutes {
    static func register() {
        FTRoutes.register("/inquiries", login: true, tab: "match") { _ in MatchScreen() }
        FTRoutes.register("/pro-dashboard/inquiries", login: true, tab: "match") { _ in RequestsScreen() }
        FTRoutes.register("/pro-dashboard/auto-reply", login: true, tab: "match") { _ in AutoReplyScreen() }
    }
}
