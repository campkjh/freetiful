import SwiftUI

/// 사내 톡방의 서랍 · 모아 보기 · 설정 · 정리 판 · 초대 · 파일 — 앱 안에서만 쓰는 주소
@MainActor
enum RoomRoutes {
    static func register() {
        func add<Screen: View>(_ path: String, _ screen: @escaping (FTRoutes.Context) -> Screen) { FTRoutes.register("/chat/office/:id/" + path, login: true, tab: "chat", screen) }
        add("info") { c in RmDrawerScreen(roomId: c["id"], tab: c.query["tab"]) }
        add("media") { c in RmMediaScreen(roomId: c["id"], kind: c.query["kind"]) }
        add("settings") { c in RmSettingsScreen(roomId: c["id"]) }
        add("board") { c in RmBoardScreen(roomId: c["id"], tab: c.query["tab"]) }
        add("invite") { c in RmInviteScreen(roomId: c["id"]) }
        add("file") { c in RmFileScreen(c.seed as? OtMessage) }
    }
}

/// 방 서랍 열기
@MainActor
enum OtDrawer {
    static func open(roomId: String) { RmNav.push("/chat/office/\(roomId)/info") }
}
