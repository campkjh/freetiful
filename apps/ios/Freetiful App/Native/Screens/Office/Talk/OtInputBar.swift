import UIKit

/// 아래 입력 막대 — 유리 셋이 한 묶음이다: [+] 동그라미 · 글 알약(☺ #) · 파란 보내기 동그라미.
/// 글이 생기면 알약이 물러나며 보내기가 갈라져 나오고, 답장 · 잠금이면 [+] 가 알약에 녹아든다. 쓰는 동안 아래에 도구 줄이 맺힌다
@MainActor
final class OtInputBar: UIView, UITextViewDelegate {
    let field = ChatField(frame: .zero, textContainer: nil)
    let tools = OtToolRow(frame: .zero)
    private let group = OtGlassGroup(spacing: 7)
    private let pill = OtGlass(radius: 24), plusGlass = OtGlass(radius: 24), sendGlass = OtGlass(radius: 24, tint: OtColor.mine, on: false), toolGlass = OtGlass(radius: 20, on: false)
    private var plus: ChatIconButton!, emoji: ChatIconButton!, send: ChatIconButton!
    private let sorter = OtMenuButton()
    private let banner = OtReplyBar(frame: .zero), lock = OtLockRow()
    private(set) var reply: OtReply?
    private(set) var locked = false
    private(set) var toolsOn = false
    private var sendOn = false
    /// 검색 · 캡처 줄이 대신 서 있다 — 유리가 모두 녹는다
    var away = false

    var onSend: ((String) -> Void)?
    var onPlus: (() -> Void)?
    var onEmoji: (() -> Void)?
    var onUnlock: (() -> Void)?
    var onCancelReply: (() -> Void)?
    /// 모양이나 높이가 바뀐다 — 방이 한 움직임 안에서 arrange 를 부른다
    var onHeight: (() -> Void)?
    /// 글 · 커서 앞의 '@이름'
    var onChange: ((String, String?) -> Void)?
    var onFocus: ((Bool) -> Void)?
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        plus = ChatIconButton(ChatGlyph.image("of-plus", 22, OtColor.ink), label: "더하기") { [weak self] in FTHaptic.tap(); self?.onPlus?() }
        emoji = ChatIconButton(Self.face("of-emoji", 17), label: "이모티콘") { [weak self] in FTHaptic.tap(); self?.onEmoji?() }
        send = ChatIconButton(ChatGlyph.image("of-arrowUp", 22, .white), label: "보내기") { [weak self] in self?.submit() }
        sorter.setImage(ChatGlyph.image("of-hashtag", 20, OtColor.ink), for: .normal)
        sorter.accessibilityLabel = "카테고리"
        banner.onClose = { [weak self] in self?.onCancelReply?() }
        lock.addAction(UIAction { [weak self] _ in FTHaptic.tap(); self?.onUnlock?() }, for: .touchUpInside)
        addSubview(group)
        [toolGlass, plusGlass, sendGlass, pill].forEach(group.contentView.addSubview)
        [banner, field, emoji, sorter, lock].forEach(pill.contentView.addSubview)
        plusGlass.contentView.addSubview(plus)
        sendGlass.contentView.addSubview(send)
        toolGlass.contentView.addSubview(tools)
        field.hint.text = "메시지 입력"
        field.textColor = OtColor.ink
        // 유리 뒤에 어두운 사진이 지나가도 읽히게 검정의 옅은 값으로
        field.hint.textColor = UIColor.black.withAlphaComponent(0.5)
        let pad = (Self.round - ceil(field.font!.lineHeight)) / 2
        field.textContainerInset = UIEdgeInsets(top: pad, left: 0, bottom: pad, right: 0)
        field.delegate = self
        arrange()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private static func face(_ icon: String, _ size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26)).image { _ in
            UIColor.black.withAlphaComponent(0.1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 26, height: 26)).fill()
            ChatGlyph.image(icon, size, OtColor.ink)?.draw(at: CGPoint(x: (26 - size) / 2, y: (26 - size) / 2))
        }
    }

    // MARK: 자리

    static let top: CGFloat = 6
    private static let round: CGFloat = 48, gap: CGFloat = 8, side: CGFloat = 16, tall: CGFloat = 220
    private var plusOn: Bool { reply == nil && !locked }
    private var sorting: Bool { plusOn && !sendOn }
    private var pillWidth: CGFloat { max(100, bounds.width - safe.left - safe.right - Self.side * 2 - (plusOn ? Self.round + Self.gap : 0) - (sendOn ? Self.round + Self.gap : 0)) }
    private var textWidth: CGFloat { max(60, pillWidth - 18 - (sorting ? 82 : 42)) }
    private var textHeight: CGFloat {
        let h = ceil(field.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height)
        return min(max(Self.round, h), 146)
    }
    private var pillHeight: CGFloat { locked ? Self.round : textHeight + (reply == nil ? 0 : OtReplyBar.height) }
    var fit: CGFloat { bounds.width < 100 ? 54 : Self.top + pillHeight + (toolsOn ? Self.gap + OtToolRow.height : 0) }

    /// 유리와 그 안의 것을 지금 상태로 — 움직임 블록 안에서 부르면 붙고 갈라지는 것이 이어진다
    func arrange() {
        pill.show(!away); plusGlass.show(plusOn && !away); sendGlass.show(sendOn && !away); toolGlass.show(toolsOn && !away)
        func set(_ v: UIView, _ on: Bool) { v.alpha = on ? 1 : 0; v.isUserInteractionEnabled = on }
        set(plus, plusOn && !away); set(send, sendOn && !away); set(tools, toolsOn && !away)
        set(pill.contentView, !away)
        set(field, !locked); set(emoji, !locked); set(sorter, sorting); set(banner, reply != nil && !locked); set(lock, locked)
        send.transform = sendOn ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
        sorter.transform = sorting ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
        setNeedsLayout()
        layoutIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let r = Self.round, h = pillHeight, w = pillWidth, left = safe.left + Self.side, right = bounds.width - safe.right - Self.side, floor = Self.tall
        // 두 줄부터는 묶음을 푼다 — 키가 다른 유리를 한 묶음에 오래 두면 시스템이 [+] · 보내기의 한쪽을 잘라 그린다. 붙고 갈라지는 일은 모두 한 줄일 때 일어난다
        group.melts = locked || textHeight <= r
        // 묶음은 알약의 아랫변에 붙는다 — 알약이 커져도 [+] · 보내기는 묶음 안에서 제자리다
        group.frame = CGRect(x: 0, y: Self.top + h - floor, width: bounds.width, height: floor + Self.gap + OtToolRow.height)
        plusGlass.frame = CGRect(x: left, y: floor - r, width: r, height: r)
        sendGlass.frame = CGRect(x: right - r, y: floor - r, width: r, height: r)
        pill.frame = CGRect(x: left + (plusOn ? r + Self.gap : 0), y: floor - h, width: w, height: h)
        toolGlass.frame = CGRect(x: left, y: floor + Self.gap, width: right - left, height: OtToolRow.height)
        for (v, box) in [(plus!, plusGlass), (send!, sendGlass), (tools, toolGlass)] as [(UIView, OtGlass)] { v.bounds = CGRect(origin: .zero, size: box.bounds.size); v.center = CGPoint(x: box.bounds.midX, y: box.bounds.midY) }
        lock.frame = CGRect(x: 0, y: 0, width: w, height: h)
        banner.frame = CGRect(x: 0, y: 0, width: w, height: OtReplyBar.height)
        let head = reply == nil || locked ? 0 : OtReplyBar.height, base = h - r
        field.frame = CGRect(x: 18, y: head, width: textWidth, height: h - head)
        sorter.bounds = CGRect(x: 0, y: 0, width: 40, height: 40); sorter.center = CGPoint(x: w - 24, y: base + r / 2)
        emoji.frame = CGRect(x: sorting ? w - 80 : w - 41, y: base, width: 34, height: r)
        let scrolls = textHeight >= 146
        if field.isScrollEnabled != scrolls { field.isScrollEnabled = scrolls }
    }
    // 유리 밖 빈 곳은 뒤의 대화가 눌리게
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
        let q = convert(p, to: group)
        return [pill, plusGlass, sendGlass, toolGlass].contains { $0.isOn && $0.frame.insetBy(dx: -2, dy: -4).contains(q) }
    }

    // MARK: 글

    var text: String { get { field.text } set { field.text = newValue; changed() } }
    private var ready: Bool { !field.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func changed() {
        field.hint.isHidden = !field.text.isEmpty
        sendOn = ready && !locked
        reshape()
        onChange?(field.text, mentionQuery)
    }
    private func reshape() { if let onHeight { onHeight() } else { arrange() } }
    func textViewDidChange(_ v: UITextView) {
        if v.markedTextRange == nil, v.text.utf16.count > OtLimit.text { v.text = (v.text as NSString).substring(to: OtLimit.text) }
        changed()
    }
    #if targetEnvironment(macCatalyst)
    /// 언급 목록이 떠 있으면 Return 은 고르기다
    var onReturn: (() -> Bool)?
    var plusView: UIView { plus }
    /// Return = 보내기 · Shift+Return = 줄 바꿈
    func textView(_ v: UITextView, shouldChangeTextIn r: NSRange, replacementText t: String) -> Bool {
        guard t == "\n", MacDesk.shared.kit?.shift != true else { return true }
        if onReturn?() != true { submit() }
        return false
    }
    #endif
    func textViewDidBeginEditing(_ v: UITextView) { onFocus?(true) }
    func textViewDidEndEditing(_ v: UITextView) { onFocus?(false) }

    private func submit() {
        // 한글이 조합 중이면 마지막 글자까지 넣고 보낸다
        if field.markedTextRange != nil { field.unmarkText() }
        guard ready else { return }
        let text = field.text!
        FTHaptic.tap()
        field.text = ""
        // 보낸 쪽(답장 · 분류)이 먼저 비워진 뒤 막대가 줄어든다
        onSend?(text)
        changed()
    }

    // MARK: 모양

    func show(reply next: OtReply?) {
        guard next != reply else { return }
        if let next {
            banner.show(OtReplyHead.title(next), OtReplyHead.words(next))
            if reply == nil { UIView.performWithoutAnimation { banner.layoutIfNeeded() } }
        }
        reply = next
        field.hint.text = next == nil ? "메시지 입력" : "답장 메시지 입력"
        reshape()
    }
    func show(locked next: Bool) {
        guard next != locked else { return }
        locked = next
        if next { field.resignFirstResponder() }
        sendOn = ready && !next
        reshape()
    }
    func show(tools next: Bool) {
        guard next != toolsOn else { return }
        toolsOn = next
        reshape()
    }
    /// GIPHY 판이 떠 있으면 ☺ 자리가 글자판 단추가 된다
    func show(panel on: Bool) {
        emoji.icon.image = on ? Self.face("of-text", 15) : Self.face("of-emoji", 17)
        emoji.accessibilityLabel = on ? "키보드" : "이모티콘"
    }
    func show(category c: OtCategory, ai: Bool, menu: @escaping () -> UIMenu) {
        // 고른 분류는 # 의 색으로 보인다
        sorter.setImage(ChatGlyph.image("of-hashtag", 20, c == .free ? OtColor.ink : c.ink), for: .normal)
        sorter.accessibilityValue = c.label
        sorter.fill(menu)
        tools.show(category: c, ai: ai, menu: menu)
    }

    // MARK: 언급

    /// 커서 바로 앞에 치고 있는 '@이름'
    private var mentionQuery: String? {
        guard field.isFirstResponder, let range = field.selectedTextRange, let before = field.textRange(from: field.beginningOfDocument, to: range.start), let text = field.text(in: before) else { return OtMention.query(field.text) }
        return OtMention.query(text)
    }
    func insert(mention name: String, replacing: Bool) {
        if replacing, let q = mentionQuery, let range = field.selectedTextRange, let from = field.position(from: range.start, offset: -(q.utf16.count + 1)), let old = field.textRange(from: from, to: range.start) {
            if field.markedTextRange != nil { field.unmarkText() }
            field.replace(old, withText: "@\(name) ")
        } else {
            field.text = OtMention.insert(field.text, name: name, replacing: false)
        }
        changed()
    }
}

/// 눌러 메뉴를 여는 아이콘 단추 — 메뉴는 열 때 만든다
final class OtMenuButton: UIButton {
    init() {
        super.init(frame: .zero)
        showsMenuAsPrimaryAction = true
        preferredMenuElementOrder = .fixed
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func fill(_ make: @escaping () -> UIMenu) { menu = UIMenu(children: [UIDeferredMenuElement.uncached { done in done([make()]) }]) }
}

/// 답장 머리글(알약 안 위쪽)
final class OtReplyBar: UIView {
    static let height: CGFloat = 50
    private let title = UILabel(), text = UILabel()
    private var close: ChatIconButton!
    var onClose: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        title.font = .ft(12.5, .bold); title.textColor = OtColor.ink
        text.font = .ft(12); text.textColor = OtColor.ink3
        let mark = UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            UIColor(ft: 0xE3E4E8).setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 22, height: 22)).fill()
            ChatGlyph.image("of-close", 12, OtColor.ink)?.draw(at: CGPoint(x: 5, y: 5))
        }
        close = ChatIconButton(mark, label: "답장 취소") { [weak self] in FTHaptic.tap(); self?.onClose?() }
        [title, text, close].forEach(addSubview)
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ head: String, _ body: String) { title.text = head; text.text = body }
    override func layoutSubviews() {
        super.layoutSubviews()
        title.frame = CGRect(x: 18, y: 12, width: bounds.width - 62, height: 16)
        text.frame = CGRect(x: 18, y: 31, width: bounds.width - 62, height: 15)
        close.frame = CGRect(x: bounds.width - 45, y: 3, width: 44, height: 44)
    }
}

/// 입력창이 잠겨 있을 때의 한 줄
final class OtLockRow: UIControl {
    private let icon = UIImageView(image: ChatGlyph.image("of-lock", 18, OtColor.ink3)), text = UILabel(), open = UILabel()
    init() {
        super.init(frame: .zero)
        text.text = "입력창이 잠겨 있어요"; text.font = .ft(15); text.textColor = OtColor.ink3
        open.text = "풀기"; open.font = .ft(13, .semibold); open.textColor = OtColor.ink2
        [icon, text, open].forEach { $0.isUserInteractionEnabled = false; addSubview($0) }
        isAccessibilityElement = true
        accessibilityLabel = "입력창이 잠겨 있어요, 풀기"
        accessibilityTraits = .button
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = ceil(open.intrinsicContentSize.width)
        icon.frame = CGRect(x: 18, y: (bounds.height - 18) / 2, width: 18, height: 18)
        text.frame = CGRect(x: 46, y: 0, width: bounds.width - 46 - 28 - w, height: bounds.height)
        open.frame = CGRect(x: bounds.width - 18 - w, y: 0, width: w, height: bounds.height)
    }
    override var isHighlighted: Bool { didSet { UIView.animate(withDuration: 0.12) { self.alpha = self.isHighlighted ? 0.55 : 1 } } }
}

/// 자판 위 도구 줄(유리 캡슐 안) — 맞춤법 · 번역 · AI 정리 · AI 분류 · 더 보기
final class OtToolRow: UIView {
    static let height: CGFloat = 40
    enum Tool { case spell, translate, summary, more }
    var onTap: ((Tool) -> Void)?
    private let scroll = UIScrollView()
    private var items: [UIView] = []
    private let sort = OtMenuButton()
    private var more: ChatIconButton!
    private var sorted = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.layer.cornerRadius = 20
        if #available(iOS 26.0, *) { for e in [scroll.leftEdgeEffect, scroll.rightEdgeEffect, scroll.topEdgeEffect, scroll.bottomEdgeEffect] { e.isHidden = true } }
        addSubview(scroll)
        items = [button("of-spell", "맞춤법", .spell), button("of-translate", "번역", .translate), button("of-robot", "AI 정리", .summary), sort]
        items.forEach(scroll.addSubview)
        more = ChatIconButton(ChatGlyph.image("of-dots", 18, OtColor.ink2), label: "더 보기") { [weak self] in FTHaptic.tap(); self?.onTap?(.more) }
        addSubview(more)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func button(_ icon: String, _ title: String, _ tool: Tool) -> UIButton {
        let b = UIButton(configuration: Self.look(icon, 15, title, 13, .medium, OtColor.ink))
        b.addAction(UIAction { [weak self] _ in FTHaptic.tap(); self?.onTap?(tool) }, for: .touchUpInside)
        return b
    }
    private static func look(_ icon: String, _ size: CGFloat, _ title: String, _ font: CGFloat, _ weight: FTWeight, _ ink: UIColor) -> UIButton.Configuration {
        var c = UIButton.Configuration.plain()
        c.image = ChatGlyph.image(icon, size, ink)
        c.imagePadding = 4
        c.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)
        c.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.ft(font, weight), .foregroundColor: ink]))
        c.titleLineBreakMode = .byClipping
        return c
    }
    func show(category c: OtCategory, ai: Bool, menu: @escaping () -> UIMenu) {
        sort.fill(menu)
        guard sorted != "\(c)\(ai)" else { return }
        sorted = "\(c)\(ai)"
        var look = Self.look(ai ? "of-twinkle" : "of-hashtag", ai ? 11 : 12, "AI 분류 · \(c.label)", 12.5, .semibold, c == .free ? OtColor.ink : c.ink)
        look.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        look.background.backgroundColor = UIColor.black.withAlphaComponent(0.06)
        look.background.cornerRadius = 14
        sort.configuration = look
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        more.frame = CGRect(x: bounds.width - 6 - 36, y: 0, width: 36, height: 40)
        scroll.frame = CGRect(x: 0, y: 0, width: bounds.width - 44, height: 40)
        var x: CGFloat = 10
        for v in items {
            let h: CGFloat = v === sort ? 28 : 32, w = ceil(v.intrinsicContentSize.width)
            v.frame = CGRect(x: x, y: (40 - h) / 2, width: w, height: h)
            x += w + 8
        }
        scroll.contentSize = CGSize(width: x, height: 40)
    }
}
