import SwiftUI

/// 회원 관리 묶음 — 유저 · 사회자 · 사회자 랭킹
@MainActor
enum MembersPages {
    static func register() {
        AdPages.add("/admin/users") { open in UsersPage(open) }
        AdPages.add("/admin/pros") { open in MbProsPage(open) }
        AdPages.add("/admin/pro-ranking") { _ in MbRankingPage() }
        routes()
    }
    private static func routes() {
        FTRoutes.register("/admin/users/:id", login: true, full: true) { c in UserDetail(id: c["id"], users: MbUsers()) }
        FTRoutes.register("/admin/pros/:id/edit", login: true, full: true) { c in MbProEditScreen(id: c["id"]) }
    }
}
