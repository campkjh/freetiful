import AppKit

extension NSToolbarItem.Identifier {
    static let find = Self("find"), compose = Self("compose"), listLine = Self("listLine"), name = Self("name")
    static let openOut = Self("openOut"), search = Self("search"), drawer = Self("drawer"), pin = Self("pin")
    static let back = Self("back"), forward = Self("forward"), reload = Self("reload"), browser = Self("browser")
}

/// 툴바 한 벌 — 신호등 단추와 한 줄. 단추를 누르면 press 로 이름이 간다.
final class Bar: NSObject, NSToolbarDelegate {
    let toolbar: NSToolbar
    let nameView = NameView()
    private let ids: [NSToolbarItem.Identifier]
    private let press: (NSToolbarItem.Identifier) -> Void
    private weak var split: NSSplitView?
    private weak var searchDelegate: NSSearchFieldDelegate?
    private(set) var searchItem: NSSearchToolbarItem?
    private var items: [NSToolbarItem.Identifier: NSToolbarItem] = [:]

    init(_ id: String, _ ids: [NSToolbarItem.Identifier], split: NSSplitView? = nil, search: NSSearchFieldDelegate? = nil, press: @escaping (NSToolbarItem.Identifier) -> Void) {
        toolbar = NSToolbar(identifier: id)
        self.ids = ids
        self.press = press
        self.split = split
        searchDelegate = search
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        if #available(macOS 15.0, *) { toolbar.allowsDisplayModeCustomization = false }
    }

    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids }
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { ids }

    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        switch id {
        case .find:
            let it = NSSearchToolbarItem(itemIdentifier: id)
            it.searchField.placeholderString = "톡방, 대화 내용 찾기"
            it.searchField.delegate = searchDelegate
            it.searchField.sendsWholeSearchString = false
            it.preferredWidthForSearchField = 220
            it.resignsFirstResponderWithCancel = true
            it.label = "찾기"
            it.toolTip = "톡방 찾기 (⌘K)"
            searchItem = it
            items[id] = it
            return it
        case .listLine:
            guard let split else { return nil }
            return NSTrackingSeparatorToolbarItem(identifier: id, splitView: split, dividerIndex: 1)
        case .name:
            let it = NSToolbarItem(itemIdentifier: id)
            it.view = nameView
            it.label = "이름"
            it.isBordered = false
            it.visibilityPriority = .high
            return it
        case .compose: return button(id, "square.and.pencil", "새 채팅", "새 채팅 (⌘N)")
        case .openOut: return button(id, "macwindow.badge.plus", "새 창", "새 창으로 열기 (⇧⌘N)")
        case .search: return button(id, "magnifyingglass", "대화 검색", "대화 검색 (⌘F)")
        case .drawer: return button(id, "line.3.horizontal", "서랍", "채팅방 서랍")
        case .pin: return button(id, "pin", "늘 위에", "늘 위에 두기")
        case .back: return button(id, "chevron.left", "뒤로", "뒤로")
        case .forward: return button(id, "chevron.right", "앞으로", "앞으로")
        case .reload: return button(id, "arrow.clockwise", "새로 고침", "새로 고침 (⌘R)")
        case .browser: return button(id, "safari", "브라우저", "기본 브라우저로 열기")
        default: return NSToolbarItem(itemIdentifier: id)
        }
    }

    private func button(_ id: NSToolbarItem.Identifier, _ symbol: String, _ label: String, _ tip: String) -> NSToolbarItem {
        let it = NSToolbarItem(itemIdentifier: id)
        it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        it.label = label
        it.toolTip = tip
        it.isBordered = true
        it.target = self
        it.action = #selector(tap(_:))
        it.autovalidates = false
        items[id] = it
        return it
    }

    @objc private func tap(_ s: NSToolbarItem) { press(s.itemIdentifier) }

    func enable(_ id: NSToolbarItem.Identifier, _ on: Bool) { items[id]?.isEnabled = on }
    func image(_ id: NSToolbarItem.Identifier, _ symbol: String, tip: String) {
        items[id]?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        items[id]?.toolTip = tip
    }
}

/// 툴바의 방 이름 · 사람 수
final class NameView: NSView {
    private let title = NSTextField(labelWithString: "")
    private let sub = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        title.font = .systemFont(ofSize: 15, weight: .bold)
        title.textColor = NSColor(srgbRed: 0x19 / 255, green: 0x1F / 255, blue: 0x28 / 255, alpha: 1)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        sub.font = .systemFont(ofSize: 13)
        sub.textColor = NSColor(srgbRed: 0x8B / 255, green: 0x95 / 255, blue: 0xA1 / 255, alpha: 1)
        sub.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        let s = NSStackView(views: [title, sub])
        s.orientation = .horizontal
        s.alignment = .firstBaseline
        s.spacing = 6
        s.translatesAutoresizingMaskIntoConstraints = false
        addSubview(s)
        NSLayoutConstraint.activate([
            s.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6), s.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6),
            s.centerYAnchor.constraint(equalTo: centerYAnchor), heightAnchor.constraint(equalToConstant: 28), widthAnchor.constraint(lessThanOrEqualToConstant: 360),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ t: String, _ s: String) {
        title.stringValue = t
        sub.stringValue = s
        sub.isHidden = s.isEmpty
        toolTip = t
        invalidateIntrinsicContentSize()
    }
    // 이름을 잡고도 창을 옮길 수 있게
    override var mouseDownCanMoveWindow: Bool { true }
}
