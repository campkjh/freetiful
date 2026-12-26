import UIKit

/// 시스템 내비게이션 — 머리줄을 숨긴 화면에서도 밀어서 뒤로 가기가 되고, 쓰던 글이 있으면 먼저 물어본다
final class FTNavController: UINavigationController, UIGestureRecognizerDelegate, UINavigationControllerDelegate {
    var onChange: (() -> Void)?
    /// 다음 밀기를 왼쪽에서 들어오게(홈 → 비즈). 한 번 쓰고 비운다
    var leftSlide: FTLeftSlide?
    /// 지금 화면에 나와 있는가
    private(set) var awake = false

    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); awake = true }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); awake = false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        delegate = self
        navigationBar.tintColor = .ftInk
        navigationBar.prefersLargeTitles = false
        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.shadowColor = .clear
        if !LiquidGlassEffectFactory.supportsNativeLiquidGlass { standard.backgroundColor = UIColor.white.withAlphaComponent(0.86) }
        standard.titleTextAttributes = [.font: UIFont.ft(19, .bold), .foregroundColor: UIColor.ftInk]
        navigationBar.standardAppearance = standard
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        edge.titleTextAttributes = standard.titleTextAttributes
        navigationBar.scrollEdgeAppearance = edge
        navigationBar.compactAppearance = standard
        interactivePopGestureRecognizer?.delegate = self
    }

    override var childForStatusBarStyle: UIViewController? { topViewController }
    override var childForHomeIndicatorAutoHidden: UIViewController? { topViewController }

    private func wantsBar(_ vc: UIViewController?) -> Bool {
        #if targetEnvironment(macCatalyst)
        return false   // 맥은 제목 · ← · 단추가 모두 창의 도구 막대에 있다(apps/desktop/mac/App/MacToolbar.swift)
        #else
        guard let screen = vc as? FTScreenController else { return false }   // 탭 뿌리 · 웹 화면은 자기 머리줄을 쓴다
        return screen.model.bar.style != .hidden
        #endif
    }

    func syncBar(for vc: UIViewController, animated: Bool) {
        guard vc === topViewController || vc === transitionCoordinator?.viewController(forKey: .to) else { return }
        let hide = !wantsBar(vc)
        if isNavigationBarHidden != hide { setNavigationBarHidden(hide, animated: animated) }
    }

    func navigationController(_ nav: UINavigationController, willShow vc: UIViewController, animated: Bool) {
        let hide = !wantsBar(vc)
        if isNavigationBarHidden != hide { setNavigationBarHidden(hide, animated: animated) }
    }
    func navigationController(_ nav: UINavigationController, didShow vc: UIViewController, animated: Bool) { leftSlide = nil; onChange?() }
    func navigationController(_ nav: UINavigationController, animationControllerFor operation: UINavigationController.Operation, from: UIViewController, to: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        operation == .push ? leftSlide : nil
    }
    func navigationController(_ nav: UINavigationController, interactionControllerFor animator: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? {
        animator as? FTLeftSlide
    }

    /// 밀어서 뒤로 — 첫 화면에선 안 되고, 화면이 막으면(쓰던 글) 그 화면이 처리한다
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture === interactivePopGestureRecognizer else { return true }
        guard viewControllers.count > 1, transitionCoordinator == nil else { return false }
        if let block = (topViewController as? FTScreenController)?.model.onBack { return block() }
        return true
    }
}
