import AppKit
import Combine
import Network

/// 프로그램 전체 — 창들과 알림·뱃지·메뉴 막대 아이콘을 잇는다
final class Desk: NSObject, NSApplicationDelegate, WebPaneOwner {
    private(set) var main: MainWindow!
    private(set) var rooms: [String: RoomWindow] = [:]
    private var browsers: [BrowserWindow] = []
    private var status: StatusItem!
    private var settings: SettingsWindow?
    private var clock: Timer?
    private var awake: NSObjectProtocol?
    private let net = NWPathMonitor()
    private var netUp = true
    private var bag: Set<AnyCancellable> = []
    private(set) var unread = 0
    private(set) var userName = ""
    private var restored = false
    private var quitting = false
    private var tappedRoom: String?

    var signedIn: Bool { main?.signedIn ?? false }

    // MARK: 켜기

    func applicationWillFinishLaunching(_ n: Notification) {
        Prefs.setUp()
        NSApp.appearance = NSAppearance(named: .aqua) // 사내 화면은 늘 밝다
        NSApp.mainMenu = Menus.build(self)
        NSWindow.allowsAutomaticWindowTabbing = false
        Notifier.shared.onOpen = { [weak self] in self?.openFromNotice($0) }
        Notifier.shared.setUp()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        main = MainWindow(desk: self)
        status = StatusItem(desk: self)
        // 창을 닫아 숨어 있어도 새 글을 읽게 — 5초마다 목록 화면을 깨우고, 맥이 이 프로그램을 재우지 않게 한다
        awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "새 메시지 받기")
        clock = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.main.list.send("tick") }
        clock?.tolerance = 0.5
        net.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async {
                guard let self else { return }
                let up = p.status == .satisfied
                defer { self.netUp = up }
                if up, !self.netUp { self.allPanes.forEach { $0.networkBack() } }
            }
        }
        net.start(queue: .global(qos: .utility))
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(calledAgain), name: SingleInstance.show, object: nil)
        Updater.shared.setUp()
        Updater.shared.$phase.receive(on: DispatchQueue.main).sink { [weak self] p in
            guard let self else { return }
            switch p {
            case .available, .loading, .installing: self.main.rail.update = Updater.shared.release?.version
            case .idle, .latest: self.main.rail.update = nil
            default: break
            }
        }.store(in: &bag)

        // 컴퓨터를 켤 때 저절로 켜졌으면 창 없이(메뉴 막대·독에만) — 사람이 켰으면 창을 연다
        let auto = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        #if DEBUG
        if Debug.start(self) { return }
        #endif
        if !auto { main.show() }
    }

    private var allPanes: [WebPane] { main.panes + rooms.values.map(\.pane) + browsers.map(\.pane) }

    @objc private func woke() { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.main.list.send("tick"); self.allPanes.forEach { $0.networkBack() } } }
    @objc private func calledAgain() { main.show() }

    // MARK: 끄기 · 다시 열기

    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool {
        if !main.window.isVisible || !v { main.show() }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        quitting = true
        Prefs.openRooms = Array(rooms.keys)
        return .terminateNow
    }
    func applicationDidBecomeActive(_ n: Notification) { Notifier.shared.refresh(); refreshActive() }
    func applicationDidResignActive(_ n: Notification) { refreshActive() }
    func applicationSupportsSecureRestorableState(_ a: NSApplication) -> Bool { true }
    func applicationDockMenu(_ s: NSApplication) -> NSMenu? {
        let m = NSMenu()
        for s in main.rail.visible where signedIn {
            let i = NSMenuItem(title: s.title, action: #selector(openSection(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = s.rawValue
            m.addItem(i)
        }
        return m
    }

    /// 어느 창이 앞에 있나 → 읽음 처리·알림 판단(웹과 프로그램이 같은 값을 쓴다)
    func refreshActive() {
        guard main != nil else { return }
        #if DEBUG
        let on = Debug.front ?? NSApp.isActive
        #else
        let on = NSApp.isActive
        #endif
        let mainFront = on && main.window.isVisible && main.window.isKeyWindow
        main.setActive(mainFront)
        for r in rooms.values { r.setActive(on && r.window.isKeyWindow) }
    }

    // MARK: 웹이 한 말

    func pane(_ p: WebPane, got m: DeskMessage) {
        switch m {
        case .ready(_, let on): became(p, on)
        case .perms(let x): if p === main.list { userName = x.name; main.permitted(x); NotificationCenter.default.post(name: .deskChanged, object: nil) }
        case .unread(let n): if p === main.list { setUnread(n) }
        case .message(let x): if p === main.list { fresh(x) }
        case .read(let id): Notifier.shared.clear(id)
        case .openRoom(let id, let name, let window):
            if window { openWindow(id, name: name) } else { main.showRoom(id, fromList: p === main.list) }
        case .title(let id, let t, let s):
            if p === main.room { main.roomTitle(id, t, s) } else if case .room(let rid) = p.role, id == rid { rooms[rid]?.titled(t, s) }
        case .section(let s, let q): main.show(); main.go(s, query: q)
        case .find: main.find()
        case .pin: if case .room(let id) = p.role { rooms[id]?.pin() }
        case .close: if case .room(let id) = p.role { rooms[id]?.window.close() }
        case .external(let u): p.openNew(u)
        }
    }

    private func became(_ p: WebPane, _ on: Bool) {
        if p === main.list {
            main.signed(on)
            if on {
                main.sendActive(to: p)
                Notifier.shared.ask()
                restore()
            } else {
                setUnread(0)
                userName = ""
                Notifier.shared.clearAll()
                closeRooms()
            }
        } else if p.role == .login {
            if on { main.loginDone() }
        } else if p === main.room {
            if on { main.sendActive(to: p); main.roomReady() }
        } else if case .room(let id) = p.role, let r = rooms[id] {
            if on { r.pane.send("pinned", ["value": r.pinned]); r.resendActive() }
        } else { main.sendActive(to: p) }
    }

    func pane(_ p: WebPane, wants url: URL) {
        let parts = url.path.split(separator: "/").map(String.init)
        if parts.count == 3, parts[0] == "desk", parts[1] == "room", let id = Clean.room(parts[2]) { return openWindow(id, name: "") }
        if parts.first == "desk" { return main.show() }
        if parts.first == "admin", signedIn, main.rail.visible.contains(.admin), p.role != .section(.admin) {
            main.show()
            main.go(.admin)
            main.current.load(url)
            return
        }
        let b = BrowserWindow(url, desk: self)
        browsers.append(b)
        b.show()
    }
    func pane(_ p: WebPane, online: Bool) { if p === main?.list { main.listOnline(online) } }

    // MARK: 새 글

    private func setUnread(_ n: Int) {
        unread = n
        NSApp.dockTile.badgeLabel = n > 0 ? (n > 300 ? "300+" : "\(n)") : nil
        main.rail.unread = n
        status.show(n)
    }

    private func fresh(_ m: NewMessage) {
        if main.viewing == m.roomId || rooms[m.roomId]?.viewing == true { return }
        Notifier.shared.show(m)
    }

    private func openFromNotice(_ id: String) {
        guard signedIn else { tappedRoom = id; main?.show(); return }
        if let r = rooms[id] { r.show(); return }
        main.show()
        main.showRoom(id)
    }

    // MARK: 방 창

    func openWindow(_ id: String, name: String) {
        guard signedIn else { return }
        if let r = rooms[id] { r.show(); return }
        let r = RoomWindow(id, name: name, desk: self)
        rooms[id] = r
        r.show()
    }
    func closed(_ r: RoomWindow) {
        rooms[r.id] = nil
        if !quitting { Prefs.openRooms = Array(rooms.keys) }
        DispatchQueue.main.async { self.refreshActive() }
    }
    func closed(_ b: BrowserWindow) { DispatchQueue.main.async { self.browsers.removeAll { $0 === b } } }
    private func closeRooms() { for r in Array(rooms.values) { r.window.close() } }

    /// 다시 켜면 그대로 — 지난번에 띄워 둔 방 창들
    private func restore() {
        guard !restored else { return }
        restored = true
        let ids = Prefs.openRooms
        let front = main.window.isVisible
        for id in ids where rooms[id] == nil {
            let r = RoomWindow(id, name: "", desk: self)
            rooms[id] = r
            if front { r.window.orderFront(nil) }
        }
        if front, main.window.isVisible, NSApp.isActive { main.window.makeKeyAndOrderFront(nil) }
        if let t = tappedRoom { tappedRoom = nil; openFromNotice(t) }
    }

    // MARK: 메뉴가 부르는 것

    @objc func openMain(_ s: Any?) { main.show() }
    @objc func openSection(_ s: NSMenuItem) {
        guard let v = (s.representedObject as? String).flatMap(Section.init(rawValue:)) else { return }
        main.show()
        main.go(v)
    }
    @objc func find(_ s: Any?) { main.find() }
    @objc func newChat(_ s: Any?) { main.newChat() }
    @objc func openOut(_ s: Any?) { main.openOut() }
    @objc func searchRoom(_ s: Any?) { if let r = keyRoom { r.pane.cmd("search") } else { main.searchRoom() } }
    @objc func reload(_ s: Any?) {
        if let r = keyRoom { r.pane.reload() } else if let b = keyBrowser { b.pane.reload() } else if main.section == .talk { main.list.reload(); main.room.reload() } else { main.current.reload() }
    }
    @objc func zoomIn(_ s: Any?) { zoom(Prefs.zoom + 0.1) }
    @objc func zoomOut(_ s: Any?) { zoom(Prefs.zoom - 0.1) }
    @objc func zoomReset(_ s: Any?) { zoom(1) }
    private func zoom(_ v: Double) { Prefs.zoom = (v * 10).rounded() / 10; allPanes.forEach { $0.webView.pageZoom = Prefs.zoom } }
    @objc func pinWindow(_ s: Any?) { keyRoom?.pin() }
    @objc func checkUpdate(_ s: Any?) { showSettings(); Updater.shared.check(quiet: false) }
    @objc func openSettings(_ s: Any?) { showSettings() }
    @objc func openHelp(_ s: Any?) { NSWorkspace.shared.open(Site.url("/download")) }
    @objc func muteAll(_ s: Any?) { Prefs.notify.toggle(); if Prefs.notify { Notifier.shared.ask() }; NotificationCenter.default.post(name: .deskChanged, object: nil) }
    @objc func about(_ s: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: App.name, .applicationVersion: App.version, .version: "", .credits: NSAttributedString(string: "프리티풀 사내 톡방 · 캘린더 · 워크스페이스 · 어드민", attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])])
    }

    private var keyRoom: RoomWindow? { rooms.values.first { $0.window.isKeyWindow } }
    private var keyBrowser: BrowserWindow? { browsers.first { $0.window.isKeyWindow } }

    func showSettings() {
        let s = settings ?? SettingsWindow(desk: self)
        settings = s
        s.show()
    }
    func showUpdate() { showSettings(); if case .available = Updater.shared.phase { Updater.shared.install() } }
    func signOut() { main.list.cmd("logout") }
}

extension Desk: NSMenuItemValidation {
    func validateMenuItem(_ i: NSMenuItem) -> Bool {
        switch i.action {
        case #selector(openSection(_:)):
            let s = (i.representedObject as? String).flatMap(Section.init(rawValue:))
            i.state = signedIn && s == main?.section && (main?.window.isKeyWindow ?? false) ? .on : .off
            return signedIn && s.map { main.rail.visible.contains($0) } ?? false
        case #selector(find(_:)), #selector(newChat(_:)): return signedIn
        case #selector(openOut(_:)): return signedIn && main.section == .talk && main.roomId != nil && main.window.isKeyWindow
        case #selector(searchRoom(_:)): return signedIn && (keyRoom != nil || (main.section == .talk && main.roomId != nil))
        case #selector(pinWindow(_:)): i.state = keyRoom?.pinned == true ? .on : .off; return keyRoom != nil
        case #selector(muteAll(_:)): i.state = Prefs.notify ? .on : .off; return true
        case #selector(zoomIn(_:)): return Prefs.zoom < 1.6
        case #selector(zoomOut(_:)): return Prefs.zoom > 0.7
        default: return true
        }
    }
}

/// 하나만 실행 — 이미 켜져 있으면 그 창을 앞으로 부르고 나는 끝낸다
enum SingleInstance {
    static let show = Notification.Name("\(Bundle.main.bundleIdentifier ?? "com.freetiful.desk").show")
    static func handOver() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0.processIdentifier != me && !$0.isTerminated }) else { return false }
        DistributedNotificationCenter.default().postNotificationName(show, object: nil, userInfo: nil, deliverImmediately: true)
        other.activate()
        return true
    }
}
