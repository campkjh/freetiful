import Observation
import UIKit

/// 톡방 찾기 글 — 도구 막대의 칸이 쓰고 목록이 읽는다
@MainActor @Observable
final class MacFind {
    static let shared = MacFind()
    var text = ""
    /// Return — 맨 위 방 열기
    var go = 0
}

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
    private static let findId = NSToolbarItem.Identifier("ft.find"), newId = NSToolbarItem.Identifier("ft.new"), nameId = NSToolbarItem.Identifier("ft.name"), againId = NSToolbarItem.Identifier("ft.again")
    private let roomName = MacRoomName()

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
        let root = sidebar && FTSession.shared.isLoggedIn ? FTNav.shared.root : nil, admin = root?.isAdmin ?? false, talk = root?.isTalk ?? false
        root?.publish()
        let top = owner(), head = top?.model.bar, base = title(), room = top.flatMap { MacWindows.roomId($0.path) }
        // 어드민의 제목과 단추는 흰 판의 머리에 있다 — 창에는 "어드민"만
        let name = admin || talk ? "" : head.map(\.title) ?? "", text = name.isEmpty ? base.0 : name
        if scene.title != text { scene.title = text }
        let count = room.flatMap { OtStore.shared.room($0) }.map { !$0.isDm && $0.shownCount > 1 ? $0.shownCount : 0 } ?? 0
        let sub = sidebar ? base.1 ?? "" : count > 0 ? "\(count)명" : base.1 ?? ""
        if scene.subtitle != sub { scene.subtitle = sub }
        let see: UITitlebarTitleVisibility = talk ? .hidden : .visible
        if scene.titlebar?.titleVisibility != see { scene.titlebar?.titleVisibility = see }

        let items = FTSession.shared.isLoggedIn && !admin ? head?.items ?? [] : []
        var next: [NSToolbarItem.Identifier] = []
        if talk {
            next += [.space, Self.findId, .space, Self.newId]   // 앞은 왼쪽 줄과 떨어지게 · 사이는 띄워야 유리가 따로 선다
            if let room { roomName.show(OtStore.shared.room(room)?.title ?? head?.title ?? "", count); next.append(Self.nameId) }
        } else if admin || canBack() { next += sidebar ? [.space, Self.backId] : [Self.backId] }
        next.append(.flexibleSpace)
        if admin { next.append(Self.againId) }
        if sidebar, room != nil, items.count > 1 { next.append(Self.outId) }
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
        made[Self.backId]?.isEnabled = canBack()
        if let pin, let it = made[Self.pinId] {
            let on = MacPrefs.pinned.contains(pin)
            it.image = Self.mono(on ? "unpin" : "pin"); it.label = on ? "늘 위에 두기 끄기" : "늘 위에 두기"; it.toolTip = it.label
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
    static func mono(_ name: String) -> UIImage? { FTGlyph.image("mo-" + name, 18)?.withRenderingMode(.alwaysTemplate) }
    private static func image(_ i: FTBarItem) -> UIImage? {
        if let n = Mo.match(i.look) { return mono(n) }
        switch i.look {
        case .icon(let n): return FTGlyph.image(n, 18)?.withRenderingMode(.alwaysTemplate)
        case .symbol(let n): return UIImage(systemName: n)
        case .text: return nil
        }
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids }
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids + [.flexibleSpace, .space, Self.backId, Self.pinId, Self.findId, Self.newId, Self.nameId, Self.againId] }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let it: NSToolbarItem
        switch id {
        case .flexibleSpace, .space: return NSToolbarItem(itemIdentifier: id)
        case Self.findId, Self.nameId:
            let v = NSUIViewToolbarItem(itemIdentifier: id, uiView: id == Self.findId ? MacFindField.shared : roomName)
            v.isBordered = id == Self.findId
            v.autovalidates = false
            v.label = id == Self.findId ? "찾기" : "톡방"
            if #available(macCatalyst 26.0, *) { v.style = .plain }
            made[id] = v
            return v
        case Self.newId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = UIImage(systemName: "square.and.pencil"); it.label = "새 채팅"; it.toolTip = "새 채팅  ⌘N"
        case Self.againId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = Self.mono("refresh"); it.label = "새로 고침"; it.toolTip = "새로 고침  ⌘R"
        case Self.backId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = Self.mono("arrow-left"); it.label = "뒤로"; it.toolTip = "뒤로  ⌘["; it.isNavigational = true; it.isEnabled = canBack()
        case Self.pinId: it = NSToolbarItem(itemIdentifier: id)
        case Self.outId:
            it = NSToolbarItem(itemIdentifier: id)
            it.image = Self.mono("window-right"); it.label = "새 창으로"; it.toolTip = "이 톡방을 새 창으로  ⇧⌘N"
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
        case Self.newId: NotificationCenter.default.post(name: .macNewChat, object: nil)
        case Self.againId: MacDesk.shared.reload()
        case Self.outId: if let id = owner().flatMap({ MacWindows.roomId($0.path) }) { MacWindows.room(id) }
        default: if let i = shown[s.itemIdentifier] { owner()?.model.run(i.id) }
        }
    }
}

/// 도구 막대에 서는 찾기 칸 — 톡방 목록이 같은 글을 본다(MacFind)
final class MacFindField: UIView, UITextFieldDelegate {
    static let shared = MacFindField()
    private let field = UITextField(), icon = UIImageView(image: MacToolbar.mono("search")), clear = UIButton(type: .custom)
    private init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 222, height: 36))
        // 유리 알약은 도구 막대가 씌운다(맥 26). 그 앞 맥은 옅은 테두리로
        if #unavailable(macCatalyst 26.0) { backgroundColor = UIColor(white: 1, alpha: 0.7); layer.cornerRadius = 9; layer.borderWidth = 0.5; layer.borderColor = UIColor(ft: 0xD9DBE0).cgColor }
        icon.tintColor = UIColor(ft: 0x6B7684)
        icon.frame = CGRect(x: 11, y: 10, width: 16, height: 16)
        icon.contentMode = .scaleAspectFit
        field.frame = CGRect(x: 33, y: 0, width: 222 - 33 - 28, height: 36)
        field.font = .ft(13.5, .medium)
        field.textColor = .ftInk
        field.attributedPlaceholder = NSAttributedString(string: "톡방, 대화 내용 찾기", attributes: [.foregroundColor: UIColor(ft: 0x6B7684), .font: UIFont.ft(13.5, .medium)])
        field.autocorrectionType = .no
        field.returnKeyType = .go
        field.focusEffect = nil
        field.delegate = self
        field.addAction(UIAction { [weak self] _ in self?.typed() }, for: .editingChanged)
        clear.setImage(FTGlyph.image("mo-x-circle", 16)?.withRenderingMode(.alwaysTemplate), for: .normal)
        clear.tintColor = UIColor(ft: 0xB0B8C1)
        clear.frame = CGRect(x: 222 - 30, y: 4, width: 28, height: 28)
        clear.isHidden = true
        clear.accessibilityLabel = "지우기"
        clear.addAction(UIAction { [weak self] _ in self?.field.text = ""; self?.typed() }, for: .primaryActionTriggered)
        for v in [icon, field, clear] as [UIView] { addSubview(v) }
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: 222), heightAnchor.constraint(equalToConstant: 36)])
        NotificationCenter.default.addObserver(forName: .macFindRoom, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { DispatchQueue.main.async { self?.field.becomeFirstResponder() } } }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    private func typed() { MacFind.shared.text = field.text ?? ""; clear.isHidden = (field.text ?? "").isEmpty }
    func wipe() { field.text = ""; typed(); field.resignFirstResponder() }
    func textFieldShouldReturn(_ f: UITextField) -> Bool { MacFind.shared.go += 1; return false }
}

/// 도구 막대의 방 이름 + 인원
final class MacRoomName: UIView {
    private let label = UILabel()
    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([heightAnchor.constraint(equalToConstant: 36), label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), label.trailingAnchor.constraint(equalTo: trailingAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor), widthAnchor.constraint(lessThanOrEqualToConstant: 340)])
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ title: String, _ count: Int) {
        let t = NSMutableAttributedString(string: title, attributes: [.font: UIFont.ft(15, .bold), .foregroundColor: UIColor.ftInk])
        if count > 0 { t.append(NSAttributedString(string: "  \(count)", attributes: [.font: UIFont.ft(14, .regular), .foregroundColor: UIColor(ft: 0x8B95A1)])) }
        guard label.attributedText != t else { return }
        label.attributedText = t
        invalidateIntrinsicContentSize()
    }
    override var intrinsicContentSize: CGSize { CGSize(width: min(340, label.intrinsicContentSize.width + 8), height: 36) }
}
