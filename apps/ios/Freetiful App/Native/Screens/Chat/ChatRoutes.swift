import SwiftUI

/// 채팅 묶음 — 주소 등록
@MainActor
enum ChatRoutes {
    static func register() {
        FTRoutes.register("/chat", login: true, tab: "chat") { c in
            if c.has("office") { ChatOffice.shared.open(c.query) }
            return ChatListScreen()
        }
        FTRoutes.register("/chat/:id", login: true, tab: "chat") { ChatRoomScreen($0) }
        FTRoutes.register("/chat/:id/photos", login: true, tab: "chat") { ChatPhotosScreen($0) }
        // 탭 주소에 붙은 물음표(/chat?office=…)는 화면이 만들어지기 전에 올 수 있어 여기서 받아 둔다
        NotificationCenter.default.addObserver(forName: .ftTabQuery, object: "chat", queue: .main) { note in
            let query = note.userInfo as? [String: String] ?? [:]
            MainActor.assumeIsolated { if query["office"] != nil { ChatOffice.shared.open(query) } }
        }
        ChatStore.shared.boot()
    }
}
