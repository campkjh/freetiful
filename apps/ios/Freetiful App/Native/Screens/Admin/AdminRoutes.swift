import SwiftUI

/// 어드민 — 주소 등록. 메뉴의 화면은 묶음 파일(…Pages.swift)에서 AdPages.add 로 채운다
@MainActor
enum AdminRoutes {
    static func register() {
        FTRoutes.register("/admin", login: true, full: true) { _ in AdminTabsScreen() }
        FTRoutes.register("/admin/search", login: true, full: true) { _ in AdSearchScreen() }
        FTRoutes.register("/admin/issues", login: true, full: true) { _ in AdIssuesScreen() }
        FTRoutes.register("/admin/detail/:id", login: true, full: true) { c in
            if let seed = c.seed as? AdDetailSeed { seed.view } else { FTEmpty("다시 열어 주세요", paper: 0).ftBar("상세") }
        }
        pages()
        // 메뉴의 주소마다 한 번 — 채워지지 않은 화면은 저절로 웹으로 열린다
        for item in AdMenu.items where !item.path.contains("?") && AdPages.has(item.path) {
            FTRoutes.register(item.path, login: true, full: true) { c in
                // 한 화면을 ?p= · ?t= 로 나눈 칸이면 그 칸으로(다른 메뉴에 있을 수도 있다)
                let path = ["p", "t"].lazy.map { "\(item.path)?\($0)=\(c[$0])" }.first { p in AdMenu.items.contains { $0.path == p } } ?? item.path
                if let group = AdMenu.group(of: path) {
                    AdPageScreen(group: group, path: path, open: AdOpen(query: c.query))
                        .onAppear { FTStore.set("ad-recent", Array(([path] + FTStore.list("ad-recent").filter { $0 != path }).prefix(6))) }
                }
            }
        }
    }
    private static func pages() {
        MembersPages.register()
        DealsPages.register()
        TmPages.register()
        OpsPages.register()
        ContentPages.register()
    }
}
