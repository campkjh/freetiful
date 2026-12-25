import SwiftUI
import UIKit

/// 위에서 톡 내려오는 알림 띠 — 웹 토스트와 같은 자리 · 글자(14/700). 어떤 창이 떠 있어도 그 위에 뜬다
@MainActor
enum FTToast {
    private static var window: UIWindow?
    private static var pill: UIView?
    private static var hide: DispatchWorkItem?

    static func show(_ text: String, error: Bool = false) {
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

        let glass = UIVisualEffectView(effect: LiquidGlassEffectFactory.bizSurfaceEffect(interactive: false))
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.layer.cornerRadius = 20
        glass.layer.cornerCurve = .continuous
        glass.clipsToBounds = true
        let tint = UIView()
        tint.backgroundColor = UIColor.white.withAlphaComponent(0.72)
        tint.translatesAutoresizingMaskIntoConstraints = false
        glass.contentView.addSubview(tint)
        let label = UILabel()
        label.text = text
        label.font = .ft(14, .bold)
        label.textColor = error ? UIColor(ft: 0xE5484D) : UIColor(ft: 0x2B313D)
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        glass.contentView.addSubview(label)

        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.layer.shadowColor = UIColor(ft: 0x0F172A).cgColor
        box.layer.shadowOpacity = 0.14
        box.layer.shadowRadius = 21
        box.layer.shadowOffset = CGSize(width: 0, height: 14)
        box.addSubview(glass)
        host.addSubview(box)
        NSLayoutConstraint.activate([
            tint.topAnchor.constraint(equalTo: glass.contentView.topAnchor), tint.bottomAnchor.constraint(equalTo: glass.contentView.bottomAnchor),
            tint.leadingAnchor.constraint(equalTo: glass.contentView.leadingAnchor), tint.trailingAnchor.constraint(equalTo: glass.contentView.trailingAnchor),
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

        box.alpha = 0
        box.transform = CGAffineTransform(translationX: 0, y: -28).scaledBy(x: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.66, initialSpringVelocity: 0.4) {
            box.alpha = 1
            box.transform = .identity
        }
        let work = DispatchWorkItem {
            UIView.animate(withDuration: 0.28, delay: 0, options: .curveEaseIn) {
                box.alpha = 0
                box.transform = CGAffineTransform(translationX: 0, y: -20).scaledBy(x: 0.96, y: 0.96)
            } completion: { _ in
                box.removeFromSuperview()
                if pill === box { pill = nil; window?.isHidden = true }
            }
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(2.2, Double(text.count) * 0.07), execute: work)
    }

    /// 누름은 모두 아래 화면으로 지나간다
    private final class PassWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
    private final class PassView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
}
