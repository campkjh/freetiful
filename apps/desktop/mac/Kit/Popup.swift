import AppKit

/// 직접 그리는 알림 판(화면 오른쪽 위) — 시스템 알림을 아직 못 쓸 때만 쓴다(허용할지 아직 안 정함 · 시스템이 이 자리의 프로그램을 안 받아 줌).
/// 사람이 시스템 설정에서 알림을 껐으면 이것도 안 띄운다. 창을 빼앗지 않고, 누르면 그 방 · 6초 뒤 사라짐 · 마우스를 올리면 기다린다.
/// (Mac Catalyst 프로그램 안에서는 SwiftUI 의 NSHostingView 를 못 쓴다 → 순수 AppKit)
final class Popups {
    static let shared = Popups()
    var onOpen: ((String) -> Void)?
    private var cards: [PopupCard] = []
    private var panel: NSPanel?
    private static let width: CGFloat = 372, height: CGFloat = 340, gap: CGFloat = 8

    func show(room: String, title: String, sub: String, body: String, sound: Bool) {
        let p = panel ?? make()
        panel = p
        if let f = NSScreen.main?.visibleFrame { p.setFrame(NSRect(x: f.maxX - Self.width - 4, y: f.maxY - Self.height, width: Self.width, height: Self.height), display: true) }
        let c = PopupCard(room: room, title: title, sub: sub, body: body, width: Self.width - 24)
        c.onOpen = { [weak self] in self?.open($0) }
        c.onClose = { [weak self] in self?.drop($0) }
        c.onHold = { [weak self] on in self?.cards.forEach { on ? $0.hold() : $0.wait(3) } }
        cards.insert(c, at: 0)
        p.contentView?.addSubview(c)
        c.setFrameOrigin(NSPoint(x: Self.width, y: Self.height - 10 - c.frame.height))
        c.alphaValue = 0
        for old in cards.dropFirst(3) { drop(old) }
        p.orderFrontRegardless()
        place()
        c.wait(6)
        if sound { NSSound(named: "Pop")?.play() }
    }
    func clear(_ room: String) { cards.filter { $0.room == room }.forEach(drop) }
    func clearAll() { cards.forEach(drop) }
    /// 시험용 — 맨 위 알림을 누른 것처럼
    func tapFirst() -> String { guard let c = cards.first else { return "알림 없음" }; open(c); return c.room }

    private func open(_ c: PopupCard) { clear(c.room); onOpen?(c.room) }
    private func drop(_ c: PopupCard) {
        c.hold()
        cards.removeAll { $0 === c }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; c.animator().alphaValue = 0 }) { [weak self] in
            c.removeFromSuperview()
            if self?.cards.isEmpty == true { self?.panel?.orderOut(nil) }
        }
        place()
    }
    private func place() {
        var y = Self.height - 10
        NSAnimationContext.runAnimationGroup { g in
            g.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.34
            g.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            for c in cards { y -= c.frame.height; c.animator().setFrameOrigin(NSPoint(x: 12, y: y)); c.animator().alphaValue = 1; y -= Self.gap }
        }
    }
    private func make() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.title = "알림"
        let v = NSView(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.height))
        v.wantsLayer = true
        p.contentView = v
        return p
    }
}

private final class PopupCard: NSView {
    let room: String
    var onOpen: ((PopupCard) -> Void)?
    var onClose: ((PopupCard) -> Void)?
    var onHold: ((Bool) -> Void)?
    private var timer: Timer?
    private let close = NSButton()

    init(room: String, title: String, sub: String, body: String, width: CGFloat) {
        self.room = room
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 70))
        appearance = NSAppearance(named: .aqua)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.18
        layer?.shadowRadius = 12
        layer?.shadowOffset = CGSize(width: 0, height: -4)
        let ink = NSColor(srgbRed: 0.098, green: 0.122, blue: 0.157, alpha: 1), soft = NSColor(srgbRed: 0.306, green: 0.349, blue: 0.408, alpha: 1), hint = NSColor(srgbRed: 0.545, green: 0.584, blue: 0.631, alpha: 1)
        let head = NSMutableAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13.5, weight: .semibold), .foregroundColor: ink])
        if !sub.isEmpty { head.append(NSAttributedString(string: "  \(sub)", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: hint])) }
        let top = NSTextField(labelWithAttributedString: head)
        top.lineBreakMode = .byTruncatingTail
        top.maximumNumberOfLines = 1
        let text = NSTextField(wrappingLabelWithString: body)
        text.font = .systemFont(ofSize: 13)
        text.textColor = soft
        text.maximumNumberOfLines = 2
        text.cell?.truncatesLastVisibleLine = true
        text.isSelectable = false
        let inner = width - 13 * 2 - 38 - 11
        let tall = min(34, ceil(text.sizeThatFits(NSSize(width: inner, height: 200)).height))
        let h = max(64, 13 + 18 + 2 + tall + 13)
        setFrameSize(NSSize(width: width, height: h))
        // 유리(26 이상) · 그 전은 흰 판
        let plate: NSView
        if #available(macOS 26.0, *) { let g = NSGlassEffectView(); g.cornerRadius = 18; g.tintColor = NSColor.white.withAlphaComponent(0.72); plate = g }
        else { let v = NSView(); v.wantsLayer = true; v.layer?.backgroundColor = NSColor.white.cgColor; v.layer?.cornerRadius = 18; v.layer?.cornerCurve = .continuous; v.layer?.borderWidth = 0.5; v.layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor; plate = v }
        plate.frame = bounds
        addSubview(plate)
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.frame = NSRect(x: 13, y: h - 13 - 38, width: 38, height: 38)
        top.frame = NSRect(x: 62, y: h - 13 - 18, width: inner, height: 18)
        text.frame = NSRect(x: 62, y: h - 13 - 18 - 2 - tall, width: inner, height: tall)
        [icon, top, text].forEach(addSubview)
        close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "알림 닫기")?.withSymbolConfiguration(.init(pointSize: 9, weight: .bold))
        close.isBordered = false
        close.contentTintColor = soft
        close.frame = NSRect(x: width - 28, y: h - 28, width: 22, height: 22)
        close.target = self
        close.action = #selector(shut)
        close.isHidden = true
        addSubview(close)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(title) \(sub) \(body)")
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    func hold() { timer?.invalidate(); timer = nil }
    func wait(_ s: Double) { hold(); timer = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in guard let self else { return }; self.onClose?(self) } }
    @objc private func shut() { onClose?(self) }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseEntered(with e: NSEvent) { close.isHidden = false; onHold?(true) }
    override func mouseExited(with e: NSEvent) { close.isHidden = true; onHold?(false) }
    override func mouseUp(with e: NSEvent) { if bounds.contains(convert(e.locationInWindow, from: nil)) { onOpen?(self) } }
    override func accessibilityPerformPress() -> Bool { onOpen?(self); return true }
}
