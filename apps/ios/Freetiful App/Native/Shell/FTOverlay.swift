import SwiftUI
import UIKit

/// 화면 전체(안전영역 · 탭 막대 · 듀오 기둥까지)를 덮는 창 — 시트가 아닌 팝업 · 출석 창에 쓴다.
/// 들고 나는 움직임은 내용이 스스로 그린다(시스템 전환 없음).
@MainActor
enum FTOverlay {
    private final class Host: UIHostingController<AnyView> {
        override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }
    }

    /// 다른 창 · 시트가 떠 있으면 띄우지 않고 false
    @discardableResult
    static func present<Content: View>(@ViewBuilder _ content: (_ close: @escaping ((() -> Void)?) -> Void) -> Content) -> Bool {
        guard let root = FTNav.shared.root, root.presentedViewController == nil, root.viewIfLoaded?.window != nil else { return false }
        weak var shown: UIViewController?
        let close: ((() -> Void)?) -> Void = { then in
            guard let shown, !shown.isBeingDismissed else { return }
            shown.dismiss(animated: false) { then?() }
        }
        let host = Host(rootView: AnyView(content(close).ftPlain().tint(.ftBlue).environment(\.colorScheme, .light)))
        host.modalPresentationStyle = .overFullScreen
        host.view.backgroundColor = .clear
        shown = host
        root.present(host, animated: false)
        return true
    }
}
