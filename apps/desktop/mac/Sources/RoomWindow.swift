import AppKit

/// 화면이 뜨기 전에는 웹이 Esc 를 못 받는다 — 그동안은 창이 직접 닫는다(뜬 뒤에는 웹이 메뉴 → 시트 → 방 순서로 닫음)
final class RoomPanel: DeskWindow {
    var early: () -> Bool = { false }
    override func sendEvent(_ e: NSEvent) {
        if e.type == .keyDown, e.keyCode == 53, early() { close() } else { super.sendEvent(e) }
    }
}

/// 방 하나를 띄운 창 — 여러 개를 따로 · 늘 위에 두기 · 자리 기억
final class RoomWindow: NSObject, NSWindowDelegate {
    let id: String
    let window: NSWindow
    let pane: WebPane
    private unowned let desk: Desk
    private var bar: Bar!
    private var active = false
    private(set) var pinned = false

    init(_ id: String, name: String, desk: Desk) {
        self.id = id
        self.desk = desk
        pane = WebPane(.room(id))
        let panel = RoomPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window = panel
        super.init()
        panel.early = { [weak pane] in pane?.ready == false }
        pane.owner = desk
        bar = Bar("bar-room", [.flexibleSpace, .pin, .search, .drawer]) { [weak self] in
            switch $0 {
            case .pin: self?.pin()
            case .search: self?.pane.cmd("search")
            case .drawer: self?.pane.cmd("drawer")
            default: break
            }
        }
        window.contentViewController = pane
        window.title = name.isEmpty ? "톡방" : name
        window.toolbar = bar.toolbar
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.fullScreenAuxiliary]
        window.backgroundColor = .white
        window.minSize = NSSize(width: 340, height: 420)
        window.delegate = self
        window.setContentSize(NSSize(width: 440, height: 720))
        if !window.setFrameUsingName("room-\(id)") {
            // 처음 여는 방 = 큰 창 옆으로 조금씩 비껴서
            let n = CGFloat(desk.rooms.count % 8) * 26
            if let f = NSApp.mainWindow?.frame ?? NSScreen.main?.visibleFrame { window.setFrameTopLeftPoint(NSPoint(x: f.minX + 60 + n, y: f.maxY - 40 - n)) }
        }
        window.setFrameAutosaveName("room-\(id)")
        if Prefs.pinnedRooms.contains(id) { pin() }
        pane.start()
    }

    func show() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        pane.focus()
    }
    func titled(_ t: String, _ s: String) {
        if !t.isEmpty { window.title = t }
        window.subtitle = s
    }
    func pin() {
        pinned.toggle()
        window.level = pinned ? .floating : .normal
        bar.image(.pin, pinned ? "pin.fill" : "pin", tip: pinned ? "늘 위에 두기 끄기" : "늘 위에 두기")
        var p = Prefs.pinnedRooms
        if pinned { p.insert(id) } else { p.remove(id) }
        Prefs.pinnedRooms = p
        pane.send("pinned", ["value": pinned])
    }
    func setActive(_ on: Bool, force: Bool = false) {
        guard on != active || force else { return }
        active = on
        pane.send("active", ["value": on])
    }
    func resendActive() { pane.send("active", ["value": active]) }
    var viewing: Bool { active }

    func windowDidBecomeKey(_ n: Notification) { desk.refreshActive() }
    func windowDidResignKey(_ n: Notification) { desk.refreshActive() }
    func windowWillClose(_ n: Notification) {
        pane.owner = nil
        pane.webView.stopLoading()
        desk.closed(self)
    }
}

/// freetiful.com 안 링크를 여는 창(사내 화면이 아닌 것) — 뒤로 · 앞으로 · 새로 고침 · 브라우저로
final class BrowserWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    let pane: WebPane
    private unowned let desk: Desk
    private var bar: Bar!
    private var watch: NSKeyValueObservation?

    init(_ url: URL, desk: Desk) {
        self.desk = desk
        pane = WebPane(.browser(url))
        window = DeskWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        pane.owner = desk
        bar = Bar("bar-browser", [.back, .forward, .flexibleSpace, .browser, .reload]) { [weak self] in
            guard let w = self?.pane.webView else { return }
            switch $0 {
            case .back: w.goBack()
            case .forward: w.goForward()
            case .reload: self?.pane.reload()
            case .browser: if let u = w.url { NSWorkspace.shared.open(u) }
            default: break
            }
        }
        window.contentViewController = pane
        window.title = "프리티풀"
        window.toolbar = bar.toolbar
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.backgroundColor = .white
        window.minSize = NSSize(width: 420, height: 420)
        window.delegate = self
        window.setContentSize(NSSize(width: 1060, height: 760))
        window.center()
        window.setFrameAutosaveName("browser")
        watch = pane.webView.observe(\.title) { [weak self] w, _ in DispatchQueue.main.async { if let t = w.title, !t.isEmpty { self?.window.title = Clean.text(t, 80) } } }
        pane.start()
    }
    func show() { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil); pane.focus() }
    func windowWillClose(_ n: Notification) { pane.owner = nil; pane.webView.stopLoading(); desk.closed(self) }
}
