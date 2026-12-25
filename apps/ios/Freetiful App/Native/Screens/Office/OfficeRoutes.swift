import SwiftUI

/// 사내 톡방 · 캘린더 · 워크스페이스 · 어드민 — 주소 등록
@MainActor
enum OfficeRoutes {
    static func register() {
        // 채팅 탭의 사내 칸. 톡방은 아직 웹 화면 그대로
        ChatOffice.content = { section, query in
            switch section {
            case .schedule: AnyView(CalScreen(query: query))
            case .workspace: AnyView(WorkspaceScreen(query: query))
            default: AnyView(OfficeWebPane(section: section, query: query).ignoresSafeArea())
            }
        }
        // 워크스페이스 아래 화면 — 앱 안에서만 쓰는 주소(웹 주소는 /chat?office=workspace&ws_… 그대로)
        FTRoutes.register("/office/sheet/:id", login: true, tab: "chat") { c in WsFileScreen(id: c["id"], query: c.query) }
        FTRoutes.register("/office/album/:id", login: true, tab: "chat") { c in WsAlbumScreen(id: c["id"], query: c.query, seed: c.seed as? J) }
        FTRoutes.register("/office/setup", login: true, tab: "chat") { c in WsSetupScreen(role: c.query["role"]) }
        RoomRoutes.register()
    }
}
