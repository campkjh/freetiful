import SwiftUI

/// 매칭 · 새요청 · 플래너 · 견적서 · 퀵매칭 — 주소 등록
@MainActor
enum MatchRoutes {
    static func register() {
        FTRoutes.register("/inquiries", login: true, tab: "match") { _ in MatchScreen() }
    }
}
