import SwiftUI
import UIKit

/// 되돌리기가 달린 알림 띠 — 6초 떠 있고, 띠 밖의 누름은 모두 아래 화면으로 지나간다(FTToast 는 누를 수 없어 따로 둔다)
@MainActor
enum MbUndo {
    private static var window: PassWindow?
    private static var pill: UIView?
    private static var later: Task<Void, Never>?
    #if targetEnvironment(macCatalyst)
    private static var keep: UIViewController?
    #endif

    static func show(_ text: String, undo: @escaping () async -> Void) {
        hide()
        #if targetEnvironment(macCatalyst)
        guard let host = FTToast.bandStage() else { return }
        #else
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .unattached }) else { return }
        let win = window ?? PassWindow(windowScene: scene)
        window = win
        win.windowLevel = .alert
        win.backgroundColor = .clear
        win.overrideUserInterfaceStyle = .light
        if win.rootViewController == nil { win.rootViewController = UIViewController() }
        win.isHidden = false
        guard let root = win.rootViewController, let host = root.view else { return }
        #endif

        let band = UIHostingController(rootView: MbUndoBand(text: text) { hide(); Task { await undo() } })
        band.sizingOptions = .intrinsicContentSize
        band.safeAreaRegions = []
        band.view.backgroundColor = .clear
        band.view.translatesAutoresizingMaskIntoConstraints = false
        #if targetEnvironment(macCatalyst)
        keep = band
        #else
        root.addChild(band)
        #endif
        host.addSubview(band.view)
        NSLayoutConstraint.activate([
            band.view.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 10),
            band.view.centerXAnchor.constraint(equalTo: host.safeAreaLayoutGuide.centerXAnchor),
            band.view.widthAnchor.constraint(lessThanOrEqualTo: host.safeAreaLayoutGuide.widthAnchor, constant: -32),
        ])
        #if !targetEnvironment(macCatalyst)
        band.didMove(toParent: root)
        #endif
        pill = band.view
        UIAccessibility.post(notification: .announcement, argument: text)
        band.view.alpha = 0
        band.view.transform = CGAffineTransform(translationX: 0, y: -28).scaledBy(x: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.4) { band.view.alpha = 1; band.view.transform = .identity }
        later = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { hide() }
        }
    }

    static func hide() {
        later?.cancel()
        guard let gone = pill else { return }
        pill = nil
        UIView.animate(withDuration: 0.26, delay: 0, options: .curveEaseIn) {
            gone.alpha = 0
            gone.transform = CGAffineTransform(translationX: 0, y: -20).scaledBy(x: 0.96, y: 0.96)
        } completion: { _ in
            #if targetEnvironment(macCatalyst)
            gone.superview?.removeFromSuperview()
            if pill == nil { keep = nil }
            #else
            (gone.next as? UIViewController)?.removeFromParent()
            gone.removeFromSuperview()
            if pill == nil { window?.isHidden = true }
            #endif
        }
    }

    private final class PassWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self || hit === rootViewController?.view ? nil : hit
        }
    }
}

private struct MbUndoBand: View {
    let text: String
    let undo: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Text(text).ft(14, .bold, .ftInk2, lh: 1.4).fixedSize(horizontal: false, vertical: true)
            Button(action: undo) {
                Text("되돌리기").ft(14, .bold, .ftBlueDeep).fixedSize().padding(.horizontal, 12).frame(height: 32)
                    .background(Color.ftBlueSoft, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(FTPress())
        }
        .padding(.leading, 18).padding(.trailing, 9).padding(.vertical, 8)
        .frame(maxWidth: 440)
        .fixedSize(horizontal: false, vertical: true)
        .ftToastGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
