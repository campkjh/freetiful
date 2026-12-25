import UIKit

/// 톡방 화면 쌓고 걷기 — 방 주소 = /chat/office/<방>, 그 위 내 화면 = /chat/office/<방>/…
/// 펼친 듀오에서는 오른쪽 칸 맨 위에 쌓는다(주소만 주면 오른쪽 칸을 통째로 갈아 끼운다)
@MainActor
enum RmNav {
    private typealias Spot = (nav: UINavigationController, at: Int)
    private static var root: FTRootController? { FTNav.shared.root }

    private static var host: UIViewController? {
        guard let root, root.main.viewControllers.count == 1, let page = root.tabs.page, !page.detailScreens.isEmpty else { return nil }
        return page.detail?.topViewController
    }
    static func push(_ path: String, seed: Any? = nil) { FTNav.shared.push(path, from: host, seed: seed) }

    /// 방 위에 쌓인 화면(서랍 · 모아 보기 · 정리 판)을 걷고 방에 시킨다
    static func back(_ roomId: String, _ command: OtCommand? = nil) {
        settle {
            guard let s = spot({ $0 == base + roomId }) else {
                if let command { OtStore.shared.talk(roomId).waiting.append(command) }
                open(roomId)
                return
            }
            if s.at < s.nav.viewControllers.count - 1 { s.nav.popToViewController(s.nav.viewControllers[s.at], animated: true) }
            if let command { after(s.nav) { OtStore.shared.tell(roomId, command) } }
        }
    }
    /// 방 열기 — 다른 방(또는 그 위 화면)을 보던 중이면 그 자리에. 뒤로 가면 목록
    static func open(_ roomId: String) {
        settle {
            guard let s = spot({ $0.hasPrefix(base) }) else { FTNav.shared.push(base + roomId); return }
            // 맨 위 화면만 남겨 두고(보이는 것은 그대로) 그것을 새 방으로 바꾼다
            var stack = s.nav.viewControllers
            if s.at < stack.count - 1 { stack.removeSubrange(s.at..<(stack.count - 1)); s.nav.setViewControllers(stack, animated: false) }
            FTNav.shared.push(base + roomId, from: stack.last, replace: true)
        }
    }
    /// 나간 방 — 방과 그 위 화면을 모두 걷는다(펼친 두 칸이면 오른쪽을 비운다)
    static func leave(_ roomId: String) {
        settle {
            guard let s = spot({ $0 == base + roomId || $0.hasPrefix(base + roomId + "/") }) else { return }
            if s.at > 0 { s.nav.popToViewController(s.nav.viewControllers[s.at - 1], animated: true) } else { root?.tabs.page?.clearDetail() }
        }
    }

    private static let base = "/chat/office/"
    private static func path(_ vc: UIViewController) -> String { (vc as? FTScreenController)?.path.split(separator: "?").first.map(String.init) ?? "" }
    /// 맨 아래쪽부터 찾은 첫 자리
    private static func spot(_ hit: (String) -> Bool) -> Spot? {
        let navs: [UINavigationController?] = [root?.main, root?.tabs.page?.detail]
        for nav in navs.compactMap({ $0 }) { if let at = nav.viewControllers.firstIndex(where: { hit(path($0)) }) { return (nav, at) } }
        return nil
    }
    /// 떠 있는 시트를 내린 다음
    private static func settle(_ then: @escaping () -> Void) {
        guard let root, let shown = root.presentedViewController, !shown.isBeingDismissed else { then(); return }
        root.dismiss(animated: true, completion: then)
    }
    private static func after(_ nav: UINavigationController, _ then: @escaping () -> Void) {
        guard let c = nav.transitionCoordinator else { then(); return }
        c.animate(alongsideTransition: nil) { _ in then() }
    }
}
