import UIKit

/// 아래 입력 막대 — 유리 알약 하나에 [+] 글 [☺][# ↔ ↑]. 답장이면 위로 커지며 + 와 # 이 빠지고, 쓰는 동안 아래에 도구 줄이 붙는다
@MainActor
final class OtInputBar: UIView, UITextViewDelegate {
    let field = ChatField(frame: .zero, textContainer: nil)
    let tools = OtToolRow(frame: .zero)
    private let pill = ChatGlass(radius: 24)
    private var plus: ChatIconButton!, emoji: ChatIconButton!, send: ChatIconButton!
    private let sorter = OtMenuButton()
    private let banner = OtReplyBar(frame: .zero), lock = OtLockRow()
    private(set) var reply: OtReply?
    private(set) var locked = false
    private(set) var toolsOn = false
    private var sendShown = false

    var onSend: ((String) -> Void)?
    var onPlus: (() -> Void)?
    var onEmoji: (() -> Void)?
    var onUnlock: (() -> Void)?
    var onCancelReply: (() -> Void)?
    var onHeight: (() -> Void)?
    /// 글 · 커서 앞의 '@이름'
    var onChange: ((String, String?) -> Void)?
    var onFocus: ((Bool) -> Void)?
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        plus = ChatIconButton(ChatGlyph.image("of-plus", 21, OtColor.ink), label: "더하기") { [weak self] in FTHaptic.tap(); self?.onPlus?() }
        emoji = ChatIconButton(Self.face("of-emoji", 17), label: "이모티콘") { [weak self] in FTHaptic.tap(); self?.onEmoji?() }
        send = ChatIconButton(Self.arrow, label: "보내기") { [weak self] in self?.submit() }
        send.alpha = 0
        send.transform = CGAffineTransform(scaleX: 0.3, y: 0.3)
        sorter.setImage(ChatGlyph.image("of-hashtag", 20, OtColor.ink), for: .normal)
        sorter.accessibilityLabel = "카테고리"
        banner.alpha = 0
        banner.onClose = { [weak self] in self?.onCancelReply?() }
        lock.isHidden = true
        lock.addAction(UIAction { [weak self] _ in FTHaptic.tap(); self?.onUnlock?() }, for: .touchUpInside)
        [banner, plus, field, emoji, sorter, send, lock].forEach(pill.contentView.addSubview)
        addSubview(pill)
        tools.alpha = 0
        addSubview(tools)
        field.hint.text = "메시지 입력"
        field.textColor = OtColor.ink
        field.hint.textColor = OtColor.ph
        let pad = (48 - ceil(field.font!.lineHeight)) / 2
        field.textContainerInset = UIEdgeInsets(top: pad, left: 0, bottom: pad, right: 0)
        field.delegate = self
        sync(animated: false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private static func face(_ icon: String, _ size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26)).image { _ in
            UIColor(ft: 0xE3E4E8).setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 26, height: 26)).fill()
            ChatGlyph.image(icon, size, OtColor.ink)?.draw(at: CGPoint(x: (26 - size) / 2, y: (26 - size) / 2))
        }
    }
    private static let arrow = UIGraphicsImageRenderer(size: CGSize(width: 36, height: 36)).image { _ in
        OtColor.mine.setFill()
        UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 36, height: 36)).fill()
        ChatGlyph.image("of-arrowUp", 19, .white)?.draw(at: CGPoint(x: 8.5, y: 8.5))
    }

    // MARK: 높이

    static let top: CGFloat = 6
    private var pillWidth: CGFloat { max(100, bounds.width - safe.left - safe.right - 40) }
    private var textLeft: CGFloat { reply == nil ? 50 : 18 }
    private var textWidth: CGFloat { max(60, pillWidth - textLeft - (reply == nil ? 82 : sendShown ? 80 : 42)) }
    private var textHeight: CGFloat {
        let h = ceil(field.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height)
        return min(max(48, h), 146)
    }
    private var pillHeight: CGFloat { locked ? 48 : textHeight + (reply == nil ? 0 : OtReplyBar.height) }
    var fit: CGFloat { bounds.width < 100 ? 54 : Self.top + pillHeight + (toolsOn ? 6 + OtToolRow.height : 0) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = pillHeight, w = pillWidth
        pill.frame = CGRect(x: safe.left + 20, y: Self.top, width: w, height: h)
        tools.frame = CGRect(x: safe.left, y: Self.top + h + 6, width: bounds.width - safe.left - safe.right, height: OtToolRow.height)
        lock.frame = pill.bounds
        banner.frame = CGRect(x: 0, y: 0, width: w, height: OtReplyBar.height)
        let head = reply == nil ? 0 : OtReplyBar.height, base = h - 48
        plus.frame = CGRect(x: 6, y: base, width: 40, height: 48)
        field.frame = CGRect(x: textLeft, y: head, width: textWidth, height: h - head)
        let tail = w - 4 - 40
        sorter.bounds = CGRect(x: 0, y: 0, width: 40, height: 40); sorter.center = CGPoint(x: tail + 20, y: base + 24)
        send.bounds = CGRect(x: 0, y: 0, width: 40, height: 40); send.center = CGPoint(x: tail + 20, y: base + 24)
        emoji.frame = CGRect(x: reply != nil && !sendShown ? w - 6 - 34 : tail - 2 - 34, y: base, width: 34, height: 48)
        let scrolls = textHeight >= 146
        if field.isScrollEnabled != scrolls { field.isScrollEnabled = scrolls }
    }
    // 유리 밖 빈 곳은 뒤의 대화가 눌리게
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool { pill.frame.insetBy(dx: 0, dy: -4).contains(p) || (toolsOn && tools.frame.contains(p)) }

    // MARK: 글

    var text: String { get { field.text } set { field.text = newValue; changed() } }
    private var ready: Bool { !field.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// # ↔ 보내기 — 같은 자리에서 튀어나오며 바뀐다
    private func sync(animated: Bool = true) {
        field.hint.isHidden = !field.text.isEmpty
        let on = ready
        let work = { [self] in
            sorter.alpha = on || reply != nil ? 0 : 1
            sorter.transform = on ? CGAffineTransform(scaleX: 0.4, y: 0.4) : .identity
            send.alpha = on ? 1 : 0
            send.transform = on ? .identity : CGAffineTransform(scaleX: 0.3, y: 0.3)
            if reply != nil { setNeedsLayout(); layoutIfNeeded() }
        }
        sorter.isUserInteractionEnabled = !on && reply == nil
        send.isUserInteractionEnabled = on
        send.isAccessibilityElement = on
        guard on != sendShown || !animated else { work(); return }
        sendShown = on
        if animated, window != nil { UIView.animate(springDuration: 0.32, bounce: 0.28, options: [.allowUserInteraction, .beginFromCurrentState], animations: work) } else { work() }
    }
    private func changed() {
        sync()
        onHeight?()
        onChange?(field.text, mentionQuery)
    }
    func textViewDidChange(_ v: UITextView) {
        if v.markedTextRange == nil, v.text.utf16.count > OtLimit.text { v.text = (v.text as NSString).substring(to: OtLimit.text) }
        changed()
    }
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
        let had = reply != nil
        if let next { banner.show(OtReplyHead.title(next), OtReplyHead.words(next)) }
        reply = next
        field.hint.text = next == nil ? "메시지 입력" : "답장 메시지 입력"
        plus.isUserInteractionEnabled = next == nil
        if !had, next != nil { layoutBanner() }
        sync(animated: false)
        onHeight?()
        UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) { [self] in
            banner.alpha = next == nil ? 0 : 1
            plus.alpha = next == nil ? 1 : 0
            setNeedsLayout()
            layoutIfNeeded()
        }
    }
    private func layoutBanner() { UIView.performWithoutAnimation { banner.frame = CGRect(x: 0, y: 0, width: pillWidth, height: OtReplyBar.height); banner.layoutIfNeeded() } }

    func show(locked next: Bool) {
        guard next != locked else { return }
        locked = next
        if next { field.resignFirstResponder() }
        lock.isHidden = !next
        for v in [plus, field, emoji, sorter, send, banner] as [UIView] { v.isHidden = next }
        onHeight?()
    }
    func show(tools next: Bool) {
        guard next != toolsOn else { return }
        toolsOn = next
        onHeight?()
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.tools.alpha = next ? 1 : 0 }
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

/// 자판 위 도구 줄 — 맞춤법 · 번역 · AI 정리 · AI 분류 · 더 보기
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
        look.background.backgroundColor = OtColor.field
        look.background.cornerRadius = 14
        sort.configuration = look
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        more.frame = CGRect(x: bounds.width - 8 - 36, y: 0, width: 36, height: 40)
        scroll.frame = CGRect(x: 0, y: 0, width: bounds.width - 46, height: 40)
        var x: CGFloat = 12
        for v in items {
            let h: CGFloat = v === sort ? 28 : 32, w = ceil(v.intrinsicContentSize.width)
            v.frame = CGRect(x: x, y: (40 - h) / 2, width: w, height: h)
            x += w + 10
        }
        scroll.contentSize = CGSize(width: x, height: 40)
    }
}
