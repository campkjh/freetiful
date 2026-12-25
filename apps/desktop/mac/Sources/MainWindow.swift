import AppKit
import SwiftUI

/// 큰 창 — 얇은 메뉴 | 톡방 목록 | 방(또는 캘린더 · 워크스페이스 · 어드민). 목록 웹뷰는 창을 닫아도 살아 있어 새 글을 계속 받는다.
final class MainWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    let rail = RailModel()
    let list = WebPane(.list)
    let room = WebPane(.roomPane)
    private(set) var section: Section = .talk
    /// 오른쪽 칸에 떠 있는 방
    private(set) var roomId: String?
    private(set) var signedIn = false

    private unowned let desk: Desk
    private let root = NSViewController()
    private let split = NSSplitViewController()
    private let listItem: NSSplitViewItem
    private let stack = StackController()
    private var login: WebPane?
    private var cover: NSView?
    private var others: [Section: WebPane] = [:]
    private var waiting: (id: String, message: String?)?
    private var bars: [String: Bar] = [:]
    private var bar: Bar?
    private var names: [Section: (String, String)] = [:]
    private var active = false
    /// 막 로그인됨 — 지난번 메뉴로 가는 것은 권한(perms)을 안 다음에
    private var first = false

    init(desk: Desk) {
        self.desk = desk
        window = DeskWindow(contentRect: NSRect(x: 0, y: 0, width: 1140, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        listItem = NSSplitViewItem(contentListWithViewController: list)
        super.init()

        let railView = RailView(m: rail, pick: { [weak self] in self?.go($0) }, update: { desk.showUpdate() }, settings: { desk.showSettings() })
        let railHost = NSHostingController(rootView: railView)
        railHost.sizingOptions = []
        let railItem = NSSplitViewItem(sidebarWithViewController: railHost)
        railItem.canCollapse = false
        railItem.minimumThickness = 96
        railItem.maximumThickness = 96
        railItem.holdingPriority = .init(270)
        listItem.canCollapse = true
        listItem.minimumThickness = 280
        listItem.maximumThickness = 420
        listItem.holdingPriority = .init(265)
        let main = NSSplitViewItem(viewController: stack)
        main.minimumThickness = 380
        split.splitView.isVertical = true
        split.splitView.dividerStyle = .thin
        split.splitViewItems = [railItem, listItem, main]
        split.minimumThicknessForInlineSidebars = 0

        root.view = NSView()
        root.addChild(split)
        fill(split.view, in: root.view)
        root.addChild(room)
        stack.show(room)

        window.contentViewController = root
        window.title = App.name
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.fullScreenPrimary]
        window.minSize = NSSize(width: 820, height: 500)
        window.delegate = self
        window.backgroundColor = .white
        window.setContentSize(NSSize(width: 1140, height: 760))
        window.center()
        window.setFrameAutosaveName("main")
        split.splitView.autosaveName = "main-split"

        for p in [list, room] { p.owner = desk }
        showCover(NSHostingView(rootView: SplashView()))
        applyBar()
        list.start()
    }

    // MARK: 창

    func show() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    /// 닫기 = 숨기기(새 글 알림은 계속) — 끝내기는 ⌘Q
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        window.orderOut(nil)
        desk.refreshActive()
        return false
    }
    func windowDidBecomeKey(_ n: Notification) { desk.refreshActive() }
    func windowDidResignKey(_ n: Notification) { desk.refreshActive() }
    func windowDidMiniaturize(_ n: Notification) { desk.refreshActive() }

    // MARK: 로그인 · 덮개

    private func fill(_ v: NSView, in host: NSView) {
        v.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: host.topAnchor), v.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: host.leadingAnchor), v.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
    }
    private func showCover(_ v: NSView) {
        let old = cover
        cover = v
        fill(v, in: root.view)
        old?.removeFromSuperview()
    }
    private func dropCover() {
        guard let v = cover else { return }
        cover = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.24; v.animator().alphaValue = 0 }, completionHandler: { v.removeFromSuperview() })
    }

    /// 목록 화면이 알려 준 로그인 상태
    func signed(_ on: Bool) {
        if on {
            if !signedIn { first = true; room.start() }
            signedIn = true
            rail.signedIn = true
            if let l = login { l.owner = nil; l.removeFromParent(); login = nil }
            if !first { dropCover() }
        } else {
            signedIn = false
            rail.signedIn = false
            roomId = nil
            waiting = nil
            names = [:]
            for p in others.values { p.view.removeFromSuperview(); p.removeFromParent() }
            others = [:]
            section = .talk
            rail.section = .talk
            stack.show(room)
            if login == nil {
                let l = WebPane(.login)
                l.owner = desk
                login = l
                root.addChild(l)
                showCover(l.view)
                l.start()
                if window.isKeyWindow { l.focus() }
            }
            applyBar()
        }
    }

    /// 로그인 칸에서 로그인을 마쳤다 — 목록·방을 새 계정으로 다시 연다
    func loginDone() { list.load(list.home); if room.webView.url != nil { room.load(room.home) } }

    /// 첫 화면을 못 읽으면 창 전체에 안내(목록 칸만 바뀌어 좁아 보이지 않게)
    func listOnline(_ on: Bool) {
        if !on, !signedIn, login == nil, let c = cover, !(c is NSHostingView<OfflineView>) {
            showCover(NSHostingView(rootView: OfflineView(title: "인터넷 연결을 확인해 주세요", desc: "연결되면 바로 다시 열어요.") { [weak self] in self?.list.reload() }))
        }
    }

    // MARK: 메뉴

    func go(_ s: Section, query: String = "", force: Bool = false) {
        guard signedIn, rail.visible.contains(s) else { return }
        if s == .talk, !query.isEmpty, let q = URLComponents(string: "?\(query)")?.queryItems {
            if let id = Clean.room(q.first { $0.name == "room" }?.value) { return showRoom(id, message: Clean.room(q.first { $0.name == "m" }?.value)) }
        }
        let changed = section != s || force
        section = s
        rail.section = s
        Prefs.section = s
        if listItem.isCollapsed != (s != .talk) { listItem.isCollapsed = s != .talk }
        if s == .talk { stack.show(room) } else {
            let p = others[s] ?? WebPane(.section(s))
            let fresh = others[s] == nil
            if fresh { others[s] = p; p.owner = desk; root.addChild(p) }
            stack.show(p)
            if !query.isEmpty { p.open(path: s.path, query: query) } else { p.start() }
        }
        if changed { applyBar(); desk.refreshActive() }
        current.focus()
    }

    /// 지금 보이는 칸
    var current: WebPane { section == .talk ? room : (others[section] ?? room) }
    var panes: [WebPane] { [list, room] + Array(others.values) + (login.map { [$0] } ?? []) }

    func permitted(_ p: Perms) {
        var v: [Section] = []
        if p.talk { v.append(.talk) }
        if p.calendar { v.append(.calendar) }
        if p.workspace { v.append(.workspace) }
        if p.admin { v.append(.admin) }
        if v.isEmpty { v = [.talk] }
        rail.visible = v
        guard signedIn else { return }
        if first {
            first = false
            go(v.contains(Prefs.section) ? Prefs.section : v[0], force: true)
            dropCover()
        } else if !v.contains(section) { go(v[0]) }
    }

    // MARK: 방

    /// 오른쪽 칸에 방 — 목록에서 골랐거나(select 불필요) 알림·다른 메뉴에서 왔거나
    func showRoom(_ id: String, message: String? = nil, fromList: Bool = false) {
        if section != .talk { go(.talk) }
        roomId = id
        if !fromList { list.send("room", ["id": id]) }
        if room.ready { tellRoom(id, message) } else { waiting = (id, message); room.start() }
        desk.refreshActive()
    }
    private func tellRoom(_ id: String, _ message: String?) {
        var d: [String: Any] = ["id": id]
        if let message { d["message"] = message }
        room.send("room", d)
        if window.isKeyWindow { room.focus() }
    }
    func roomReady() {
        if let w = waiting ?? roomId.map({ ($0, nil) }) { waiting = nil; tellRoom(w.0, w.1) }
    }
    func roomTitle(_ id: String?, _ title: String, _ sub: String) {
        if id == nil, waiting == nil {
            roomId = nil
            list.send("room", ["id": ""])
        } else if let id { roomId = id }
        names[.talk] = (title, sub)
        applyNames()
        desk.refreshActive()
    }

    // MARK: 앞에 있나

    func setActive(_ on: Bool, force: Bool = false) {
        guard on != active || force else { return }
        active = on
        list.send("active", ["value": on && section == .talk])
        room.send("active", ["value": on && section == .talk])
        for (s, p) in others { p.send("active", ["value": on && section == s]) }
    }
    func sendActive(to p: WebPane) {
        let on = p === list || p === room ? section == .talk : current === p
        p.send("active", ["value": active && on])
    }
    /// 지금 눈앞에 보이는 방(이 방 글은 알림을 안 띄운다)
    var viewing: String? { active && section == .talk ? roomId : nil }

    // MARK: 툴바

    private func applyBar() {
        let key = signedIn ? section.rawValue : "login"
        let b = bars[key] ?? makeBar(key)
        bars[key] = b
        bar = b
        if window.toolbar !== b.toolbar { window.toolbar = b.toolbar }
        applyNames()
    }
    private func makeBar(_ key: String) -> Bar {
        let sv = split.splitView
        switch key {
        case "login": return Bar("bar-login", []) { _ in }
        case Section.talk.rawValue:
            return Bar("bar-talk", [.sidebarTrackingSeparator, .find, .compose, .listLine, .name, .flexibleSpace, .openOut, .search, .drawer], split: sv, search: self) { [weak self] in self?.press($0) }
        case Section.admin.rawValue:
            return Bar("bar-admin", [.sidebarTrackingSeparator, .back, .forward, .name, .flexibleSpace, .browser, .reload]) { [weak self] in self?.press($0) }
        default:
            return Bar("bar-\(key)", [.sidebarTrackingSeparator, .name, .flexibleSpace, .reload]) { [weak self] in self?.press($0) }
        }
    }
    private func applyNames() {
        guard let bar else { return }
        if section == .talk {
            let (t, s) = names[.talk] ?? ("", "")
            bar.nameView.set(t, s.replacingOccurrences(of: "명", with: ""))
            for id in [NSToolbarItem.Identifier.openOut, .search, .drawer] { bar.enable(id, roomId != nil) }
            window.title = t.isEmpty ? App.name : t
        } else {
            bar.nameView.set(section.title, "")
            window.title = section.title
        }
    }
    private func press(_ id: NSToolbarItem.Identifier) {
        switch id {
        case .compose: newChat()
        case .openOut: openOut()
        case .search: room.cmd("search")
        case .drawer: room.cmd("drawer")
        case .back: current.webView.goBack()
        case .forward: current.webView.goForward()
        case .reload: current.reload()
        case .browser: if let u = current.webView.url, Site.isOurs(u) { NSWorkspace.shared.open(u) }
        default: break
        }
    }

    // MARK: 단축키

    func find() {
        show()
        if section != .talk { go(.talk) }
        // 막 바꾼 툴바가 자리를 잡은 뒤에
        DispatchQueue.main.async { self.bar?.searchItem?.beginSearchInteraction() }
    }
    func newChat() {
        show()
        if section != .talk { go(.talk) }
        list.focus()
        list.cmd("new")
    }
    func openOut() { if section == .talk, let id = roomId { desk.openWindow(id, name: names[.talk]?.0 ?? "") } }
    func searchRoom() { if section == .talk, roomId != nil { room.focus(); room.cmd("search") } }
}

extension MainWindow: NSSearchFieldDelegate {
    func controlTextDidChange(_ n: Notification) {
        guard let f = n.object as? NSSearchField else { return }
        list.send("filter", ["q": f.currentEditor()?.string ?? f.stringValue])
    }
    func control(_ c: NSControl, textView t: NSTextView, doCommandBy s: Selector) -> Bool {
        switch s {
        case #selector(NSResponder.moveDown(_:)): list.cmd("down"); return true
        case #selector(NSResponder.moveUp(_:)): list.cmd("up"); return true
        case #selector(NSResponder.insertNewline(_:)):
            list.cmd("compose") // 고른 방(없으면 맨 위)을 연다
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if let f = c as? NSSearchField, !f.stringValue.isEmpty { f.stringValue = ""; list.send("filter", ["q": ""]) } else { room.focus() }
            return true
        default: return false
        }
    }
}

/// 화면 여러 장을 겹쳐 두고 하나만 보인다 — 숨긴 화면도 살아 있어 돌아오면 그대로
final class StackController: NSViewController {
    override func loadView() {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.white.cgColor
        view = v
    }
    func show(_ p: WebPane) {
        if p.view.superview !== view {
            p.view.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(p.view)
            NSLayoutConstraint.activate([
                p.view.topAnchor.constraint(equalTo: view.topAnchor), p.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                p.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), p.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        }
        for v in view.subviews { v.isHidden = v !== p.view }
    }
}
