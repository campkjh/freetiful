import Observation
import SwiftUI
import UIKit

/// 창들 — 큰 창 하나, 톡방마다 창 하나, 어드민 화면 창, 설정 창
@MainActor
enum MacWindows {
    nonisolated static let page = "com.freetiful.desk.page"
    nonisolated static let settingsKind = "com.freetiful.desk.settings"

    private static var scenes: [UIWindowScene] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene } }
    static var all: [MacScene] { scenes.compactMap { $0.delegate as? MacScene } }
    static var mainScene: MacMainScene? { all.lazy.compactMap { $0 as? MacMainScene }.first }
    /// 지금 앞에 있는 창
    static var key: MacScene? { all.first { $0.window.map { MacDesk.shared.kit?.isKey($0) ?? false } ?? false } }
    /// 앞 창의 화면에 열려 있는 상세 판(↑ ↓ · Esc 가 다룰 것)
    static var hand: AdKeys.Hand? {
        guard let key, !key.covered else { return nil }
        return AdKeys.shared.hand(on: key is MacMainScene ? FTNav.shared.root?.adminTop?.model : (key as? MacPageScene)?.screen?.model)
    }
    static var keyKind: String { switch key { case is MacMainScene: "main"; case is MacPageScene: "page"; case is MacSettingsScene: "settings"; default: "" } }
    /// 글칸에 쓰는 중인가
    static var isTyping: Bool {
        func look(_ v: UIView) -> Bool { v.isFirstResponder ? v is UITextInput : v.subviews.contains(where: look) }
        return (key ?? mainScene)?.window.map(look) ?? false
    }
    static var keyRoot: UIViewController? { (key ?? mainScene)?.window?.rootViewController }
    static var keyScreen: FTScreenController? { (key ?? mainScene)?.bar?.screen }
    /// 앞 창이 톡방 창이면 그 방
    static var keyRoom: String? { (key as? MacPageScene)?.room }
    /// 큰 창 오른쪽에 열린 톡방
    static var mainRoom: String? { (FTNav.shared.root?.tabs.page?.detailScreens.last as? FTScreenController).flatMap { roomId($0.path) } }

    static func roomId(_ path: String) -> String? {
        // /chat/office/<방> 만 — 그 아래(파일 미리보기 · 설정)는 방이 아니다
        let part = FTRoutes.parse(path).0.split(separator: "/")
        return part.count == 3 && part[0] == "chat" && part[1] == "office" ? String(part[2]) : nil
    }

    /// 큰 창을 앞으로(닫았으면 다시 연다) · then = 화면이 선 다음
    static func main(_ then: (() -> Void)? = nil) {
        if let s = mainScene?.window?.windowScene {
            UIApplication.shared.requestSceneSessionActivation(s.session, userActivity: nil, options: nil)
            then?()
            return
        }
        if let then { MacMainScene.waiting.append(then) }
        UIApplication.shared.requestSceneSessionActivation(nil, userActivity: NSUserActivity(activityType: "main"), options: nil)
    }
    static func room(_ id: String) { open(path: "/chat/office/" + id, title: OtStore.shared.room(id)?.title ?? "톡방") }
    static func open(path: String, title: String) {
        if let s = all.first(where: { ($0 as? MacPageScene)?.path == path })?.window?.windowScene {
            UIApplication.shared.requestSceneSessionActivation(s.session, userActivity: nil, options: nil)
            return
        }
        let a = NSUserActivity(activityType: page)
        a.userInfo = ["path": path, "title": title]
        UIApplication.shared.requestSceneSessionActivation(nil, userActivity: a, options: nil)
    }
    static func settings() {
        let old = all.first { $0 is MacSettingsScene }?.window?.windowScene?.session
        UIApplication.shared.requestSceneSessionActivation(old, userActivity: old == nil ? NSUserActivity(activityType: settingsKind) : nil, options: nil)
    }
    static func closeRooms() { for s in all where !(s is MacMainScene) { if let x = s.window?.windowScene?.session { UIApplication.shared.requestSceneSessionDestruction(x, options: nil) } } }

    static func togglePin() {
        guard let s = key as? MacPageScene, let id = s.room else { return }
        var set = MacPrefs.pinned
        let on = !set.contains(id)
        if on { set.insert(id) } else { set.remove(id) }
        MacPrefs.pinned = set
        if let w = s.window { MacDesk.shared.kit?.float(w, on) }
        s.bar?.sync()
    }

    /// 글자 크기 — 화면을 새 글자로 다시 짠다
    static func zoom(_ v: Double) {
        let next = min(1.3, max(0.9, (v * 10).rounded() / 10))
        guard next != MacPrefs.zoom else { return }
        MacPrefs.zoom = next
        FTTextZoom.scale = next
        for s in all { s.rebuild() }
    }
}

/// 창 하나. 모양(도구 막대 · 크기 기억)은 여기서, 속은 make() 에서
class MacScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var bar: MacToolbar?
    var frameKey: String? { nil }
    var firstSize: CGSize { CGSize(width: 1240, height: 820) }
    var minSize: CGSize { CGSize(width: 940, height: 600) }
    var maxSize: CGSize? { nil }

    private static let free = CGSize(width: 10000, height: 10000)

    /// 무엇을 보일 창인지 — 크기를 정하기 전에 알아야 한다
    func prepare(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) {}
    func make(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) -> UIViewController { UIViewController() }
    func rebuild() {}

    final func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        prepare(scene, options)
        // 처음 여는 창은 크기를 잠깐 묶어 그 크기로 뜨게 하고 곧 푼다
        let saved = frameKey.flatMap(MacPrefs.frame)
        scene.sizeRestrictions?.minimumSize = saved == nil ? firstSize : minSize
        scene.sizeRestrictions?.maximumSize = saved == nil ? firstSize : maxSize ?? Self.free
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak scene] in
            guard let self, let scene else { return }
            scene.sizeRestrictions?.minimumSize = self.minSize
            scene.sizeRestrictions?.maximumSize = self.maxSize ?? Self.free
            if let w = self.window { MacDesk.shared.kit?.rescue(w) }
        }
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.tintColor = .ftBlue
        // 다른 프로그램을 쓰는 동안에도 유리 칸 · 단추가 회색으로 가라앉지 않게(옆에 띄워 두고 보는 창이다)
        window.traitOverrides.activeAppearance = .active
        self.window = window
        window.rootViewController = make(scene, options)
        if let saved { scene.requestGeometryUpdate(.Mac(systemFrame: saved)) }
        window.makeKeyAndVisible()
        #if DEBUG
        MacDebug.quiet(window)
        #endif
        bar?.sync()
    }
    /// Esc · ⌘[ — 떠 있는 시트를 먼저 닫고, 없으면 이전 화면으로
    /// 창 · 시트가 위에 떠 있나
    var covered: Bool { window?.rootViewController?.presentedViewController.map { !$0.isBeingDismissed } ?? false }
    func back() {
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        if let top, let from = top.presentingViewController {
            guard !(top is UIAlertController), !top.isModalInPresentation else { return }
            if let p = top.presentationController, p.delegate?.presentationControllerShouldDismiss?(p) == false { return }
            from.dismiss(animated: true)
            return
        }
        bar?.goBack()
    }
    func windowScene(_ scene: UIWindowScene, didUpdateEffectiveGeometry old: UIWindowScene.Geometry) {
        guard let key = frameKey, window != nil, !scene.isFullScreen else { return }
        MacPrefs.setFrame(key, scene.effectiveGeometry.systemFrame)
    }
    func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? { nil }   // 다시 열 창은 우리가 안다(MacPrefs.openRooms)
}

final class MacMainScene: MacScene {
    static var waiting: [() -> Void] = []
    override var frameKey: String? { "main" }
    override func prepare(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) {
        // 큰 창은 하나만
        if MacWindows.all.contains(where: { $0 !== self && $0 is MacMainScene && $0.window != nil }) { UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil) }
    }
    override func make(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) -> UIViewController {
        let main = MacMain()
        bar = MacToolbar(scene, sidebar: true) { [weak main] in main?.root?.owner } title: { [weak main] in
            main?.root.map { ($0.tabs.isAdmin ? "어드민" : $0.tabs.page?.info.title ?? "프리티풀 어드민", nil) } ?? ("프리티풀 어드민", nil)
        } canBack: { [weak main] in main?.root?.backInBar ?? false } back: { [weak main] in if main?.root?.canGoBack == true { main?.root?.goBack(animated: true) } }
        main.bar = bar
        DispatchQueue.main.async { let list = Self.waiting; Self.waiting = []; list.forEach { $0() } }
        return main
    }
    override func rebuild() {
        guard let main = window?.rootViewController as? MacMain else { return }
        let open = (main.root?.tabs.page?.detailScreens.first as? FTScreenController)?.path
        main.build()
        // 보던 톡방은 새 글자로 다시 연다
        if let open { DispatchQueue.main.async { main.root?.tabs.page?.showDetail(FTNav.shared.controller(open)) } }
    }
    func sceneDidDisconnect(_ scene: UIScene) {
        #if DEBUG
        MacDebug.log("큰 창 끊김 \(MacWindows.all.count)")
        #endif
        window = nil
    }
}

/// 큰 창의 속 — 로그인 전이면 로그인 화면, 아니면 사이드바와 화면
final class MacMain: UIViewController {
    private(set) var root: FTRootController?
    weak var bar: MacToolbar?
    private var shown: UIViewController?
    private var user: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        build()
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.sessionChanged() } }
    }
    private func sessionChanged() {
        let now = FTSession.shared.user?.id
        if (now == nil) != (user == nil) { build() }
        user = now
    }
    func build() {
        user = FTSession.shared.user?.id
        let next: UIViewController
        if user == nil { root = nil; next = UIHostingController(rootView: MacLogin()) }
        else { let r = FTRootController(); root = r; r.toolbar = bar; next = r }
        shown?.willMove(toParent: nil); shown?.view.removeFromSuperview(); shown?.removeFromParent()
        addChild(next)
        next.view.frame = view.bounds
        next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(next.view)
        next.didMove(toParent: self)
        shown = next
        bar?.sync()
    }
}

/// 톡방 하나 · 어드민 화면 하나를 따로 띄운 창
final class MacPageScene: MacScene {
    private(set) var path = ""
    private var name = ""
    private var nav: FTNavController?
    /// 이 창에 보이는 화면
    var screen: FTScreenController? { nav?.topViewController as? FTScreenController }
    var room: String? { MacWindows.roomId(path) }
    override var frameKey: String? { room.map { "room." + $0 } ?? "page" }
    override var firstSize: CGSize { room != nil ? CGSize(width: 460, height: 720) : CGSize(width: 1080, height: 760) }
    override var minSize: CGSize { room != nil ? CGSize(width: 380, height: 420) : CGSize(width: 640, height: 480) }

    override func prepare(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) {
        var info: [AnyHashable: Any] = scene.session.userInfo ?? [String: Any]()
        if let asked = options.userActivities.first?.userInfo { info = asked }
        path = info["path"] as? String ?? "/chat"
        name = info["title"] as? String ?? ""
        scene.session.userInfo = ["kind": MacWindows.page, "path": path, "title": name]
        // 같은 방 창은 하나만
        if twin(scene) { UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil) }
    }
    private func twin(_ scene: UIScene) -> Bool { MacWindows.all.contains { $0 !== self && $0.window != nil && ($0 as? MacPageScene)?.path == path } }
    override func make(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) -> UIViewController {
        let nav = FTNavController(rootViewController: FTNav.shared.controller(path))
        nav.onChange = { [weak self] in self?.bar?.sync() }
        self.nav = nav
        bar = MacToolbar(scene, sidebar: false, pin: room) { [weak nav] in nav?.topViewController as? FTScreenController } title: { [weak self] in (self?.name ?? "", nil) }
            canBack: { [weak nav] in (nav?.viewControllers.count ?? 0) > 1 } back: { [weak nav] in
                if let s = nav?.topViewController as? FTScreenController, let ask = s.model.onBack, !ask() { return }
                nav?.popViewController(animated: true)
            }
        if let room {
            MacPrefs.openRooms = MacPrefs.openRooms.filter { $0 != room } + [room]
            if MacPrefs.pinned.contains(room) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in if let w = self?.window { MacDesk.shared.kit?.float(w, true) } } }
        }
        return nav
    }
    override func rebuild() { nav?.setViewControllers([FTNav.shared.controller(path)], animated: false); bar?.sync() }
    func sceneDidDisconnect(_ scene: UIScene) {
        if let room, !MacDesk.shared.quitting, !twin(scene) { MacPrefs.openRooms = MacPrefs.openRooms.filter { $0 != room } }
        UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil)
        window = nil
    }
}

final class MacSettingsScene: MacScene {
    override var firstSize: CGSize { CGSize(width: 480, height: 640) }
    override var minSize: CGSize { firstSize }
    override var maxSize: CGSize? { firstSize }
    override func make(_ scene: UIWindowScene, _ options: UIScene.ConnectionOptions) -> UIViewController {
        scene.title = "설정"
        scene.session.userInfo = ["kind": MacWindows.settingsKind]
        scene.titlebar?.toolbarStyle = .unifiedCompact
        return UIHostingController(rootView: MacSettings())
    }
    func sceneDidDisconnect(_ scene: UIScene) { UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil); window = nil }
}

/// 어느 창이 앞에 있나 — 읽음 표시와 알림이 같은 값을 본다
@MainActor
@Observable
final class MacFocus {
    static let shared = MacFocus()
    private(set) var front: ObjectIdentifier?
    func update() {
        let kit = MacDesk.shared.kit
        var next = kit?.isActive == true ? MacWindows.key?.window.map(ObjectIdentifier.init) : nil
        #if DEBUG
        if MacDebug.on { next = MacDebug.front.map(ObjectIdentifier.init) }
        #endif
        if next != front { front = next }
    }
    func isFront(_ host: UIViewController?) -> Bool {
        guard let front, let w = host?.viewIfLoaded?.window else { return false }
        return ObjectIdentifier(w) == front
    }
}
