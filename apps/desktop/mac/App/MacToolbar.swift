import UIKit

/// 창 위 도구 막대 — ← · 제목 · 화면이 알린 단추(.ftBar 의 items)를 맥 도구 막대로. 모양(유리)은 시스템이 정한다
@MainActor
final class MacToolbar: NSObject, NSToolbarDelegate {
    private static let all = NSHashTable<MacToolbar>.weakObjects()
    /// 어느 화면의 머리가 바뀌었다(어느 창인지는 저마다 안다)
    static func syncAll() { for t in all.allObjects { t.later() } }

    private weak var scene: UIWindowScene?
    private let bar: NSToolbar
    private let sidebar: Bool
    private let pin: String?
    private let owner: () -> FTScreenController?
    private let title: () -> (String, String?)
    private let canBack: () -> Bool
    private let back: () -> Void
    private var ids: [NSToolbarItem.Identifier] = []
    private var made: [NSToolbarItem.Identifier: NSToolbarItem] = [:]
    private var shown: [NSToolbarItem.Identifier: FTBarItem] = [:]
    private var waiting = false

    private static let backId = NSToolbarItem.Identifier("ft.back"), pinId = NSToolbarItem.Identifier("ft.pin"), outId = NSToolbarItem.Identifier("ft.out")

    func goBack() { back() }
    init(_ scene: UIWindowScene, sidebar: Bool, pin: String? = nil, owner: @escaping () -> FTScreenController?, title: @escaping () -> (String, String?), canBack: @escaping () -> Bool, back: @escaping () -> Void) {
        self.scene = scene; self.sidebar = sidebar; self.pin = pin; self.owner = owner; self.title = title; self.canBack = canBack; self.back = back
        bar = NSToolbar(identifier: "ft." + UUID().uuidString)
        super.init()
        bar.delegate = self
        bar.displayMode = .iconOnly
        bar.allowsUserCustomization = false
        scene.titlebar?.toolbarStyle = .unified
        scene.titlebar?.separatorStyle = .automatic
        Self.all.add(self)
    }

    var screen: FTScreenController? { owner() }

    private func later() {
        guard !waiting else { return }
        waiting = true
        DispatchQueue.main.async { [weak self] in self?.waiting = false; self?.sync() }
    }

    func sync() {
        guard let scene else { return }
        let top = owner(), head = top?.model.bar, base = title()
        let room = top.flatMap { MacWindows.roomId($0.path) }, name = sidebar && (room != nil || FTNav.shared.root?.paneTitled == true) ? "" : head.map(\.title) ?? "", text = name.isEmpty ? base.0 : name
        if scene.title != text { scene.title = text }
        let sub = (sidebar ? nil : room).flatMap { OtStore.shared.room($0) }.map { !$0.isDm && $0.shownCount > 1 ? "\($0.shownCount)명" : "" } ?? base.1 ?? ""
        if scene.subtitle != sub { scene.subtitle = sub }

        let items = FTSession.shared.isLoggedIn ? head?.items ?? [] : []
        var next: [NSToolbarItem.Identifier] = sidebar && FTNav.shared.root != nil && FTSession.shared.isLoggedIn ? [.toggleSidebar, .primarySidebarTrackingSeparatorItemIdentifier] : []
        if canBack() { next.append(Self.backId) }
        next.append(.flexibleSpace)
        if sidebar, let top, MacWindows.roomId(top.path) != nil, items.count > 1 { next.append(Self.outId) }
        next += items.map(Self.name)
        if pin != nil { next.append(Self.pinId) }
        shown = Dictionary(items.map { (Self.name($0), $0) }) { a, _ in a }
        if next != ids {
            ids = next
            // 처음은 '기본 목록'으로 넘기고 단다 — 달기 전에 넣은 것은 맥이 기본 목록으로 되돌려 개수가 어긋난다(어긋난 채 넣으면 앱이 꺼진다)
            if scene.titlebar?.toolbar == nil { scene.titlebar?.toolbar = bar } else { bar.itemIdentifiers = next }
            made = made.filter { next.contains($0.key) }
        }
        for i in items { if let it = made[Self.name(i)] { dress(it, i) } }
        if let pin, let it = made[Self.pinId] {
            let on = MacPrefs.pinned.contains(pin)
            it.image = UIImage(systemName: on ? "pin.fill" : "pin"); it.label = on ? "늘 위에 두기 끄기" : "늘 위에 두기"; it.toolTip = it.label
        }
    }
    /// 단추 이름 — 모양이 달라지면(메뉴 ↔ 단추 · 글 ↔ 그림) 다른 이름이라 새로 끼워진다
    private static func name(_ i: FTBarItem) -> NSToolbarItem.Identifier {
        var text = false
        if case .text = i.look { text = true }
        return .init("i.\(i.id).\(text ? "t" : "g")\(i.menu.isEmpty ? "b" : "m")")
    }

    private func dress(_ it: NSToolbarItem, _ i: FTBarItem) {
        it.label = i.label
        it.toolTip = i.label
        it.isEnabled = i.enabled
        if case .text(let t) = i.look { it.title = t } else { it.image = Self.image(i) }
        if #available(macCatalyst 26.0, *) { it.style = i.strong ? .prominent : .plain }
        if let m = it as? NSMenuToolbarItem { m.itemMenu = FTMenuItem.menu(i.menu) { [weak self] in self?.owner()?.model.runMenu(i.id, $0) } }
        it.itemMenuFormRepresentation = UIAction(title: i.label) { [weak self] _ in self?.owner()?.model.run(i.id) }
    }
    private static func image(_ i: FTBarItem) -> UIImage? {
        switch i.look {
        case .icon("ic-HeaderSearch"), .icon("of-search"): UIImage(systemName: "magnifyingglass")
        case .icon("ic-HeaderBell"): UIImage(systemName: i.dot ? "bell.badge" : "bell")
        case .icon("lu-Share2"): UIImage(systemName: "square.and.arrow.up")
        case .icon(let n): FTGlyph.image(n, 18)?.withRenderingMode(.alwaysTemplate)
        case .symbol(let n): UIImage(systemName: n)
        case .text: nil
        }
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids }
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids + [.toggleSidebar, .primarySidebarTrackingSeparatorItemIdentifier, .flexibleSpace, Self.backId, Self.pinId] }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let it: NSToolbarItem
        switch id {
        case .toggleSidebar, .primarySidebarTrackingSeparatorItemIdentifier, .flexibleSpace: return NSToolbarItem(itemIdentifier: id)
        case Self.backId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = UIImage(systemName: "chevron.backward"); it.label = "뒤로"; it.toolTip = "뒤로"; it.isNavigational = true
        case Self.pinId: it = NSToolbarItem(itemIdentifier: id)
        case Self.outId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = UIImage(systemName: "macwindow.on.rectangle"); it.label = "새 창으로"; it.toolTip = "이 톡방을 새 창으로  ⇧⌘N"
        default:
            guard let i = shown[id] else { return nil }
            it = i.menu.isEmpty ? NSToolbarItem(itemIdentifier: id) : { let m = NSMenuToolbarItem(itemIdentifier: id); m.showsIndicator = false; return m }()
            dress(it, i)
        }
        it.isBordered = true
        it.autovalidates = false
        if !(it is NSMenuToolbarItem) { it.target = self; it.action = #selector(tap(_:)) }
        made[id] = it
        return it
    }
    @objc private func tap(_ s: NSToolbarItem) {
        switch s.itemIdentifier {
        case Self.backId: back()
        case Self.pinId: MacWindows.togglePin()
        case Self.outId: if let id = owner().flatMap({ MacWindows.roomId($0.path) }) { MacWindows.room(id) }
        default: if let i = shown[s.itemIdentifier] { owner()?.model.run(i.id) }
        }
    }
}
