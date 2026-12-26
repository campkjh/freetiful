import SwiftUI
import UIKit

/// 위에서 톡 내려오는 알림 띠 — 웹 토스트와 같은 자리 · 글자(14/700). 어떤 창이 떠 있어도 그 위에 뜬다.
/// 261226 사장 "모든 시스템 메시지 · 토스트 · 알럿은 네이티브 리퀴드 글래스" — 바탕은 덧칠 없는 시스템 유리(나타날 때 유리가 맺히는 것도 시스템 그대로).
/// 띠에 단추가 있는 것(되돌리기)은 .ftToastGlass 를 쓴다
@MainActor
enum FTToast {
    private static var window: UIWindow?
    private static var pill: UIView?
    private static var hide: DispatchWorkItem?

    static func show(_ text: String, error: Bool = false) {
        #if targetEnvironment(macCatalyst)
        // 창이 여럿이고 시트도 따로 된 창이다 — 지금 보고 있는 창에 바로 얹는다
        guard let host = macStage() else { return }
        hide?.cancel()
        pill?.removeFromSuperview()
        #else
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .unattached }) else { return }
        hide?.cancel()
        pill?.removeFromSuperview()
        let win = window ?? {
            let w = PassWindow(windowScene: scene)
            w.windowLevel = .alert + 1
            w.backgroundColor = .clear
            let root = UIViewController()
            root.view = PassView()
            w.rootViewController = root
            w.overrideUserInterfaceStyle = .light
            return w
        }()
        window = win
        win.isHidden = false
        guard let host = win.rootViewController?.view else { return }
        #endif

        let look = surface(), native = LiquidGlassEffectFactory.supportsNativeLiquidGlass
        let glass = UIVisualEffectView(effect: native ? nil : look)
        glass.translatesAutoresizingMaskIntoConstraints = false
        if #available(iOS 26.0, *) { glass.cornerConfiguration = .capsule(maximumRadius: 22) } else {
            glass.layer.cornerRadius = 20
            glass.layer.cornerCurve = .continuous
            glass.clipsToBounds = true
            glass.contentView.backgroundColor = UIColor.white.withAlphaComponent(0.72)
        }
        let label = UILabel()
        label.text = text
        label.font = .ft(14, .bold)
        label.textColor = error ? UIColor(ft: 0xC8242B) : UIColor(ft: 0x2B313D)
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        glass.contentView.addSubview(label)

        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        if !native {   // 시스템 유리는 제 그림자가 있다
            box.layer.shadowColor = UIColor(ft: 0x0F172A).cgColor
            box.layer.shadowOpacity = 0.14
            box.layer.shadowRadius = 21
            box.layer.shadowOffset = CGSize(width: 0, height: 14)
        }
        box.addSubview(glass)
        host.addSubview(box)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: glass.contentView.topAnchor, constant: 13), label.bottomAnchor.constraint(equalTo: glass.contentView.bottomAnchor, constant: -13),
            label.leadingAnchor.constraint(equalTo: glass.contentView.leadingAnchor, constant: 18), label.trailingAnchor.constraint(equalTo: glass.contentView.trailingAnchor, constant: -18),
            glass.topAnchor.constraint(equalTo: box.topAnchor), glass.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: box.leadingAnchor), glass.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            box.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 10),
            box.centerXAnchor.constraint(equalTo: host.safeAreaLayoutGuide.centerXAnchor),
            box.widthAnchor.constraint(lessThanOrEqualTo: host.safeAreaLayoutGuide.widthAnchor, constant: -32),
            box.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
        ])
        pill = box
        UIAccessibility.post(notification: .announcement, argument: text)
        if error { FTHaptic.error() }

        // 시스템 유리는 투명도로 띄우면 그동안 유리가 꺼진다 — effect 를 넣고 빼서 맺히고 풀리게 한다
        let show: (Bool) -> Void = { on in
            if native { glass.effect = on ? look : nil; label.alpha = on ? 1 : 0 } else { box.alpha = on ? 1 : 0 }
        }
        show(false)
        box.transform = CGAffineTransform(translationX: 0, y: -28).scaledBy(x: 0.9, y: 0.9)
        host.layoutIfNeeded()
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.66, initialSpringVelocity: 0.4) {
            show(true)
            box.transform = .identity
        }
        let work = DispatchWorkItem {
            UIView.animate(withDuration: 0.28, delay: 0, options: .curveEaseIn) {
                show(false)
                box.transform = CGAffineTransform(translationX: 0, y: -20).scaledBy(x: 0.96, y: 0.96)
            } completion: { _ in
                box.removeFromSuperview()
                guard pill === box else { return }
                pill = nil; window?.isHidden = true
                #if targetEnvironment(macCatalyst)
                stage?.removeFromSuperview(); stage = nil
                #endif
            }
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(2.2, Double(text.count) * 0.07), execute: work)
    }

    #if targetEnvironment(macCatalyst)
    private static var stage: PassView?
    private static func macStage() -> UIView? {
        guard let main = (MacWindows.key ?? MacWindows.mainScene)?.window else { return nil }
        let top = FTNav.shared.top, sheet = top?.isBeingDismissed == false && top?.presentingViewController != nil ? top?.viewIfLoaded?.window : nil
        stage?.removeFromSuperview()
        let layer = PassView(frame: (sheet ?? main).bounds)
        layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layer.overrideUserInterfaceStyle = .light
        (sheet ?? main).addSubview(layer)
        stage = layer
        // '저장했어요' 하고 시트가 닫히면 큰 창으로 옮겨 마저 보여 준다
        if sheet != nil, sheet !== main {
            Task { @MainActor [weak main, weak top] in
                while stage === layer {
                    if top?.isBeingDismissed != false || top?.viewIfLoaded?.window == nil, let main {
                        layer.frame = main.bounds
                        main.addSubview(layer)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(60))
                }
            }
        }
        return layer
    }
    #endif

    #if targetEnvironment(macCatalyst)
    /// 되돌리기 띠를 얹을 층 — 맥에서 따로 띄운 창의 유리는 뒤 화면을 비추지 못해 까맣게 보인다. 그래서 큰 창에 바로 얹는다
    static func bandStage() -> UIView? {
        guard let main = (MacWindows.key ?? MacWindows.mainScene)?.window else { return nil }
        let layer = BandView(frame: main.bounds)
        layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layer.overrideUserInterfaceStyle = .light
        main.addSubview(layer)
        return layer
    }
    /// 띠만 누름을 받고 나머지는 아래 화면으로
    private final class BandView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { let hit = super.hitTest(point, with: event); return hit === self ? nil : hit }
    }
    #endif

    private static func surface() -> UIVisualEffect {
        if #available(iOS 26.0, *) { return UIGlassEffect(style: .regular) }
        return UIBlurEffect(style: .systemThinMaterialLight)
    }

    /// 누름은 모두 아래 화면으로 지나간다
    private final class PassWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
    private final class PassView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
}

extension View {
    /// 단추가 달린 알림 띠(되돌리기)의 바탕 — 토스트와 같은 시스템 유리
    @ViewBuilder func ftToastGlass<S: InsettableShape>(_ shape: S) -> some View {
        if #available(iOS 26.0, *) { glassEffect(.regular, in: shape) } else { ftGlass(shape, tint: .white.opacity(0.72)) }
    }
}
