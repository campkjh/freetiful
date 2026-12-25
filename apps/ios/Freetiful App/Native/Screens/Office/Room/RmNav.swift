import UIKit

/// 방 위에 화면 쌓기 — 펼친 듀오에서는 오른쪽 칸 맨 위에(주소만 주면 오른쪽 칸을 통째로 갈아 끼운다)
/// 방으로 돌아가기 · 다른 방 열기 · 나간 방 걷기는 OtStore.open / close
@MainActor
enum RmNav {
    private static var host: UIViewController? {
        guard let root = FTNav.shared.root, root.main.viewControllers.count == 1, let page = root.tabs.page, !page.detailScreens.isEmpty else { return nil }
        return page.detail?.topViewController
    }
    static func push(_ path: String, seed: Any? = nil) { FTNav.shared.push(path, from: host, seed: seed) }
}
