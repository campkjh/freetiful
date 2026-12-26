import SafariServices
import SwiftUI
import UIKit

/// 화면 이동의 한 길. 어디서든 `FTNav.shared.push("/pros/123")`, SwiftUI 화면 안에서는 `@Environment(\.ftNav) var nav`.
@MainActor
final class FTNav {
    static let shared = FTNav()
    weak var root: FTRootController?

    private var last: (path: String, at: Date)?
    private var afterLogin: (() -> Void)?
    /// 떠 있는 로그인 창을 닫는 손잡이
    private var closeLogin: (((() -> Void)?) -> Void)?
    private var goingEmail = false
    /// 뿌리 화면이 서기 전에 온 링크(푸시로 앱을 켠 경우)
    private var waiting: String?

    // MARK: 열기

    /// 주소로 화면 열기. 탭 뿌리 주소면 그 탭으로 가고, 네이티브로 옮긴 화면이면 네이티브로, 아니면 웹 화면으로.
    ///  · zoom = `.ftZoomSource(id)` 로 표시한 카드에서 커지며 열기
    ///  · seed = 이미 아는 값(첫 그림을 바로)
    func push(_ raw: String, from: UIViewController? = nil, zoom: String? = nil, seed: Any? = nil, replace: Bool = false, animated: Bool = true) {
        guard let path = FTLink.internalPath(raw) else { openExternal(raw); return }
        guard let root else { waiting = path; return }
        // 두 번 빠르게 누른 것
        if let last, last.path == path, Date().timeIntervalSince(last.at) < 0.5 { return }
        last = (path, Date())

        // 떠 있는 시트 · 창은 내리고 연다
        #if targetEnvironment(macCatalyst)
        let base: UIViewController = from?.viewIfLoaded?.window?.rootViewController ?? root   // 창이 여럿 — 누른 창의 시트만
        #else
        let base = root
        #endif
        if let shown = base.presentedViewController, !shown.isBeingDismissed {
            base.dismiss(animated: animated) { [weak self] in
                self?.last = nil
                self?.push(path, from: from, zoom: nil, seed: seed, replace: replace, animated: animated)
            }
            return
        }
        if let tab = root.tabs.tab(for: path) { selectTab(tab.id, path: path); return }
        let hit = FTRoutes.match(path, seed: seed)
        if hit?.route.login ?? FTLink.needsLogin(path), !FTSession.shared.isLoggedIn {
            requireLogin { [weak self] in self?.push(path, from: from, seed: seed, replace: replace) }
            return
        }
        let screen = controller(path, hit)
        if let screen = screen as? FTScreenController { screen.prepare(in: root.view.bounds) }
        if let zoom, let source = FTZoom.view(zoom), !UIAccessibility.isReduceMotionEnabled {
            screen.preferredTransition = .zoom { _ in FTZoom.view(zoom) ?? source }
        }
        root.show(screen, from: from, route: hit?.route, replace: replace, animated: animated)
    }

    func controller(_ path: String, _ hit: (route: FTRoutes.Route, context: FTRoutes.Context)? = nil) -> UIViewController {
        if let hit = hit ?? FTRoutes.match(path) { return FTScreenController(path: path, route: hit.route, content: hit.route.make(hit.context)) }
        return FTWebController(path: path)
    }

    /// 푸시 · 링크로 들어온 주소
    func open(link raw: String) {
        if raw.hasPrefix("freetiful://pay-return") { return }   // 카드사 앱에서 결제창으로 돌아온 것 — 보던 화면 그대로
        guard root != nil else { waiting = raw; return }
        push(raw, animated: root?.viewIfLoaded?.window != nil)
    }
    func openWaiting() {
        guard let path = waiting else { return }
        waiting = nil
        open(link: path)
    }

    func pop(from: UIViewController? = nil, animated: Bool = true) {
        if let from {
            guard let nav = from.navigationController else { return }   // 기다리는 사이 이미 닫힌 화면 — 맨 위의 다른 화면을 대신 닫지 않는다
            if nav.topViewController !== from, nav.viewControllers.count > 1, nav.viewControllers.contains(from) {
                nav.setViewControllers(nav.viewControllers.filter { $0 !== from }, animated: false)   // 그 위에 다른 화면이 열렸으면 밑에서 이 화면만 뺀다
                return
            }
            if nav.viewControllers.count > 1 { nav.popViewController(animated: animated); return }
            if let root, root.closeDetail(nav) { return }   // 오른쪽 칸의 첫 화면 — 나가도 되는지는 화면이 이미 물었다
        }
        root?.goBack(animated: animated)
    }
    func popToRoot(animated: Bool = true) { root?.main.popToRootViewController(animated: animated) }

    /// 탭으로 — id: home · community · match · chat · my
    func selectTab(_ id: String, path: String? = nil) {
        guard let root, let tab = root.tabs.items.first(where: { $0.id == id }) else { return }
        if tab.login, !FTSession.shared.isLoggedIn {
            requireLogin { [weak self] in self?.selectTab(id, path: path) }
            return
        }
        root.main.popToRootViewController(animated: root.main.viewControllers.count > 1)
        root.tabs.select(id)
    }

    // MARK: 바깥 링크 · 공유

    /// 전화 · 문자 · 지도 앱은 그 앱으로, 다른 사이트는 앱 안 사파리로
    func openExternal(_ raw: String) {
        guard let url = URL(string: raw) ?? raw.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:)) else { return }
        let scheme = url.scheme?.lowercased() ?? ""
        let host = url.host?.lowercased() ?? ""
        #if targetEnvironment(macCatalyst)
        UIApplication.shared.open(url)   // 맥은 쓰던 브라우저로
        return
        #endif
        if ["http", "https"].contains(scheme), !host.hasSuffix("apps.apple.com"), !host.hasSuffix("itunes.apple.com") {
            let safari = SFSafariViewController(url: url)
            safari.dismissButtonStyle = .close
            top?.present(safari, animated: true)
        } else {
            UIApplication.shared.open(url)
        }
    }

    func share(_ items: [Any]) {
        #if targetEnvironment(macCatalyst)
        if MacFiles.take(items) { return }
        #endif
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let top {
            sheet.popoverPresentationController?.sourceView = top.view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: 60, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
    func share(text: String? = nil, path: String) {
        guard let url = URL(string: FTAPI.webBase + path) else { return }
        share(text.map { [$0, url] } ?? [url])
    }

    /// 지금 맨 위에 떠 있는 화면
    var top: UIViewController? {
        #if targetEnvironment(macCatalyst)
        var vc: UIViewController? = MacWindows.keyRoot ?? root
        #else
        var vc: UIViewController? = root
        #endif
        while let next = vc?.presentedViewController, !next.isBeingDismissed { vc = next }
        return vc
    }

    // MARK: 로그인

    /// 로그인했으면 바로, 아니면 로그인 창을 띄우고 로그인한 뒤 이어서
    func requireLogin(_ then: @escaping () -> Void) {
        if FTSession.shared.isLoggedIn { then(); return }
        presentLogin(then: then)
    }

    func presentLogin(then: (() -> Void)? = nil) {
        #if targetEnvironment(macCatalyst)
        return   // 맥은 로그인이 풀리면 창 전체가 로그인 화면이 된다(MacMain)
        #endif
        afterLogin = then
        guard closeLogin == nil else { return }
        FTDialog.present(onDismiss: { [weak self] in
            self?.closeLogin = nil
            if self?.goingEmail == false { self?.afterLogin = nil }
        }) { close in
            let _ = (closeLogin = close)
            LoginSheet(close: close)
        }
    }

    /// 로그인 창의 '이메일로 로그인' — 창을 내리고 이메일 화면으로(하려던 일은 들고 간다)
    func openEmailLogin() {
        goingEmail = true
        dismissLogin { [weak self] in
            self?.goingEmail = false
            self?.push("/email/login")
        }
    }

    /// 알림을 눌러 들어온 주소 — FTRootController 가 앱 시작 때 한 번 부른다
    func observeLinks() {
        let center = NotificationCenter.default
        center.addObserver(forName: .pushDeepLinkRequested, object: nil, queue: .main) { [weak self] note in
            guard let path = note.object as? String else { return }
            MainActor.assumeIsolated {
                _ = OneSignalManager.shared.consumePendingDeepLink()
                self?.open(link: path)
            }
        }
    }

    /// 로그인 성공(소셜 · 이메일 · 비회원 공통) — 창을 내리고 하려던 일을 이어 한다
    func finishLogin(user: FTUser, tokens: FTTokens) async {
        await FTSession.shared.signIn(user: user, tokens: tokens)
        resumeAfterLogin()
    }

    /// 로그인은 이미 됐다(저장된 계정으로 계속 · 이메일 가입 완료 화면을 닫은 뒤) — 창을 내리고 하려던 일을 이어 한다
    func resumeAfterLogin() {
        let next = afterLogin
        afterLogin = nil
        FTHaptic.success()
        dismissLogin {
            next?()
            Task { await FTSession.shared.refreshProfile() }
        }
    }

    private func dismissLogin(_ then: @escaping () -> Void = {}) {
        guard let closeLogin else { then(); return }
        closeLogin(then)
    }
}

/// SwiftUI 화면이 쥐는 이동 손잡이 — 어느 화면에서 눌렀는지를 알고 있어 두 칸 배치(듀오 펼침)에서 옳은 칸에 연다
@MainActor
struct FTNavProxy {
    private(set) weak var host: UIViewController?
    /// 화면에 묶인 손잡이인가 — 그 화면이 사라진 뒤에는 뒤로 가기를 하지 않는다
    private let bound: Bool
    nonisolated init(_ host: UIViewController? = nil) { self.host = host; bound = host != nil }

    func push(_ path: String, zoom: String? = nil, seed: Any? = nil) { FTNav.shared.push(path, from: host, zoom: zoom, seed: seed) }
    /// 지금 화면 대신 열기(뒤로 가면 이 화면은 건너뛴다)
    func replace(_ path: String, seed: Any? = nil) { FTNav.shared.push(path, from: host, seed: seed, replace: true) }
    func pop() { if !bound || host != nil { FTNav.shared.pop(from: host) } }
    func popToRoot() { FTNav.shared.popToRoot() }
    func tab(_ id: String) { FTNav.shared.selectTab(id) }
    func open(_ url: String) { FTNav.shared.openExternal(url) }
    func share(text: String? = nil, path: String) { FTNav.shared.share(text: text, path: path) }
    func login(then: (() -> Void)? = nil) { FTNav.shared.presentLogin(then: then) }
    func requireLogin(_ then: @escaping () -> Void) { FTNav.shared.requireLogin(then) }
    func toast(_ text: String, error: Bool = false) { FTToast.show(text, error: error) }
    /// 확인 창 — `if await nav.confirm("삭제할까요?", "되돌릴 수 없어요", ok: "삭제") { … }`
    func confirm(_ title: String, _ message: String? = nil, ok: String = "확인", cancel: String? = "취소") async -> Bool {
        await FTDialog.ask(title, message, ok: ok, cancel: cancel)
    }
}

// MARK: - 카드에서 커지며 열리는 전환

/// 카드에 `.ftZoomSource("pro-123")` 을 달고 `nav.push("/pros/123", zoom: "pro-123")` 으로 연다. 뒤로 밀면 그 카드로 다시 들어간다
@MainActor
enum FTZoom {
    private final class Weak { weak var view: UIView?; init(_ v: UIView) { view = v } }
    private static var map: [String: Weak] = [:]
    static func view(_ id: String) -> UIView? {
        guard let v = map[id]?.view, v.window != nil, v.bounds.width > 1 else { return nil }
        return v
    }
    fileprivate static func set(_ id: String, _ view: UIView) { map[id] = Weak(view) }
}

private struct FTZoomAnchor: UIViewRepresentable {
    let id: String
    let radius: CGFloat
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        v.layer.cornerCurve = .continuous
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {
        v.layer.cornerRadius = radius
        FTZoom.set(id, v)
    }
}

extension View {
    func ftZoomSource(_ id: String, radius: CGFloat = 16) -> some View { background(FTZoomAnchor(id: id, radius: radius)) }
}
