import SwiftUI

/// 웨딩숲 주소표 — 탭 뿌리 · 글 상세 · 글쓰기
@MainActor
enum CommunityRoutes {
    private static var watching: NSObjectProtocol?

    static func register() {
        FTRoutes.register("/community", tab: "community") { _ in CommunityScreen() }
        FTRoutes.register("/community/write", tab: "community") { c in CommunityWriteScreen(text: c["text"], group: c["group"]) }
        FTRoutes.register("/community/:id", tab: "community") { c in CommunityDetailScreen(id: c["id"], seed: c.seed as? CommunityPost) }

        // 웹의 /community?compose=1&text=…&group=… — 탭을 연 뒤 글쓰기를 올린다
        watching = NotificationCenter.default.addObserver(forName: .ftTabQuery, object: nil, queue: nil) { note in
            guard note.object as? String == "community", let q = note.userInfo as? [String: String], q["compose"] == "1" else { return }
            DispatchQueue.main.async { FTNav.shared.push(FTRoutes.path("/community/write", ["text": q["text"], "group": q["group"]])) }
        }
    }
}
