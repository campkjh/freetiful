import UIKit

// 프리티풀 어드민(Mac) — 아이폰 앱의 네이티브 화면(apps/ios/Freetiful App/Native)을 Mac Catalyst 로 그대로 쓰고,
// 창 · 사이드바 · 도구 막대 · 메뉴 막대 · 알림 · 업데이트는 이 폴더가 맡는다.

@main
final class MacAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        MacPrefs.setUp()
        FTTextZoom.scale = MacPrefs.zoom
        FTAppRoutes.register()
        MacPlace.register()   // 같은 주소(/admin)는 나중 것이 이긴다 — 아이폰의 아래 탭 대신 맥 홈
        MacDesk.shared.start()
        FTSession.shared.start()
        #if DEBUG
        MacDebug.start()
        #endif
        return true
    }

    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        let kind = options.userActivities.first?.activityType ?? session.userInfo?["kind"] as? String ?? ""
        c.delegateClass = switch kind {
        case MacWindows.page: MacPageScene.self
        case MacWindows.settingsKind: MacSettingsScene.self
        default: MacMainScene.self
        }
        return c
    }

    // MARK: 메뉴 막대

    override func buildMenu(with b: any UIMenuBuilder) {
        super.buildMenu(with: b)
        guard b.system == .main else { return }
        for id in [UIMenu.Identifier.format, .openRecent, .document, .newScene, .find, .toolbar, .help] { b.remove(menu: id) }
        func key(_ t: String, _ s: Selector, _ k: String, _ m: UIKeyModifierFlags = .command, _ v: String? = nil) -> UIKeyCommand {
            UIKeyCommand(title: t, action: s, input: k, modifierFlags: m, propertyList: v)
        }
        b.replace(menu: .preferences, with: UIMenu(options: .displayInline, children: [
            UICommand(title: "새 버전 확인…", action: #selector(checkUpdate(_:))),
            key("설정…", #selector(openSettings(_:)), ","),
        ]))
        b.insertChild(UIMenu(options: .displayInline, children: [
            key("새 채팅", #selector(newChat(_:)), "n"),
            key("이 톡방을 새 창으로", #selector(openOut(_:)), "n", [.command, .shift]),
        ]), atStartOfMenu: .file)
        b.insertChild(UIMenu(options: .displayInline, children: [
            key("찾기", #selector(findRoom(_:)), "k"),
            key("대화 검색", #selector(searchRoom(_:)), "f"),
        ]), atEndOfMenu: .edit)
        b.insertChild(UIMenu(options: .displayInline, children: [
            key("톡방", #selector(openPlace(_:)), "1", .command, "chat"),
            key("캘린더", #selector(openPlace(_:)), "2", .command, "calendar"),
            key("워크스페이스", #selector(openPlace(_:)), "3", .command, "workspace"),
            key("어드민", #selector(openPlace(_:)), "4", .command, "/admin"),
        ]), atStartOfMenu: .view)
        b.insertChild(UIMenu(options: .displayInline, children: [
            key("이전 화면으로", #selector(goBack(_:)), "["),
            key("새로 고침", #selector(reload(_:)), "r"),
            key("글자 크게", #selector(zoomIn(_:)), "+"),
            key("글자 작게", #selector(zoomOut(_:)), "-"),
            key("글자 원래대로", #selector(zoomReset(_:)), "0"),
        ]), atEndOfMenu: .view)
        b.insertChild(UIMenu(options: .displayInline, children: [
            key("프리티풀 어드민 창 열기", #selector(openMain(_:)), "0", [.command, .alternate]),
            key("늘 위에 두기", #selector(pinWindow(_:)), "t", [.command, .alternate]),
        ]), atEndOfMenu: .window)
    }

    override func canPerformAction(_ a: Selector, withSender s: Any?) -> Bool {
        let on = FTSession.shared.isLoggedIn
        switch a {
        case #selector(newChat(_:)), #selector(findRoom(_:)): return on && (ChatOffice.shared.canChat || FTNav.shared.root?.isAdmin == true)
        case #selector(openOut(_:)): return on && MacWindows.mainRoom != nil && MacWindows.keyKind == "main"
        case #selector(searchRoom(_:)), #selector(reload(_:)): return on && MacWindows.keyScreen != nil
        case #selector(pinWindow(_:)): return MacWindows.keyRoom != nil
        case #selector(openPlace(_:)): return on
        default: return super.canPerformAction(a, withSender: s)
        }
    }
    override func validate(_ c: UICommand) {
        super.validate(c)
        switch c.action {
        case #selector(openPlace(_:)):
            let id = c.propertyList as? String ?? "", tabs = FTNav.shared.root?.tabs
            c.attributes = tabs?.items.contains { $0.id == id } ?? true ? [] : .disabled
            c.state = MacWindows.keyKind == "main" && tabs.map { id == "/admin" ? $0.selected.hasPrefix("/admin") : $0.selected == id } ?? false ? .on : .off
        case #selector(pinWindow(_:)): c.state = MacWindows.keyRoom.map { MacPrefs.pinned.contains($0) } ?? false ? .on : .off
        default: break
        }
    }

    /// Esc — 상세 판이 열려 있으면 그 판부터 닫는다(↑ ↓ 는 MacDesk.deskRow)
    override var keyCommands: [UIKeyCommand]? { [UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escape(_:)))] }
    @objc func escape(_ s: Any?) {
        guard let scene = MacWindows.key ?? MacWindows.mainScene else { return }
        if MacWindows.keyKind == "main", !scene.covered, MacBrief.shared.open { MacBrief.shared.close(); return }
        if let hand = MacWindows.hand { hand.close(); return }
        // 어드민 메뉴 사이는 ← 로만 되돌아간다(Esc 를 눌러 화면이 바뀌면 놀란다)
        if MacWindows.keyKind == "main", !scene.covered, FTNav.shared.root?.isAdmin == true, FTNav.shared.root?.isDeep == false { return }
        scene.back()
    }
    @objc func goBack(_ s: Any?) { (MacWindows.key ?? MacWindows.mainScene)?.back() }
    @objc func openSettings(_ s: Any?) { MacWindows.settings() }
    @objc func checkUpdate(_ s: Any?) { MacWindows.settings(); MacUpdater.shared.check(quiet: false) }
    @objc func openMain(_ s: Any?) { MacWindows.main() }
    @objc func openPlace(_ s: UICommand) {
        guard let id = s.propertyList as? String else { return }
        MacWindows.main { FTNav.shared.root?.place(id) }
    }
    @objc func newChat(_ s: Any?) { MacWindows.main { FTNav.shared.root?.pick("chat"); NotificationCenter.default.post(name: .macNewChat, object: nil) } }
    /// 어드민을 보고 있으면 전체 찾기, 아니면 톡방 찾기
    @objc func findRoom(_ s: Any?) {
        if MacWindows.keyKind != "page", FTNav.shared.root?.isAdmin == true { MacWindows.main { MacPalette.open() }; return }
        MacWindows.main { FTNav.shared.root?.pick("chat"); NotificationCenter.default.post(name: .macFindRoom, object: nil) }
    }
    @objc func openOut(_ s: Any?) { if let id = MacWindows.mainRoom { MacWindows.room(id) } }
    /// 지금 화면의 검색 단추(대화 검색 · 어드민 목록 검색)
    @objc func searchRoom(_ s: Any?) { MacWindows.keyScreen?.model.run("search") }
    @objc func reload(_ s: Any?) { MacDesk.shared.reload() }
    @objc func zoomIn(_ s: Any?) { MacWindows.zoom(MacPrefs.zoom + 0.1) }
    @objc func zoomOut(_ s: Any?) { MacWindows.zoom(MacPrefs.zoom - 0.1) }
    @objc func zoomReset(_ s: Any?) { MacWindows.zoom(1) }
    @objc func pinWindow(_ s: Any?) { MacWindows.togglePin() }
}

extension Notification.Name {
    /// ⌘N · ⌘K — 톡방 목록이 받는다
    static let macNewChat = Notification.Name("macNewChat")
    static let macFindRoom = Notification.Name("macFindRoom")
    /// ⌘R · 인터넷이 돌아왔다
    static let macReload = Notification.Name("macReload")
}

// MARK: - 공용 코드가 찾는 이름(아이폰 앱 폴더에 있는 것)

final class OneSignalManager {
    static let shared = OneSignalManager()
    func consumePendingDeepLink() -> String? { nil }
    func setPendingDeepLink(_ s: String) {}
    func deliverCurrentPushId() {}
}
extension Notification.Name {
    static let didReceivePushId = Notification.Name("didReceivePushId")
    static let pushDeepLinkRequested = Notification.Name("pushDeepLinkRequested")
    static let goHomeRequested = Notification.Name("goHomeRequested")
    static let loginCompleted = Notification.Name("loginCompleted")
    static let openWebPathRequested = Notification.Name("openWebPathRequested")
}
