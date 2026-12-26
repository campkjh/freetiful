import UIKit

/// 떠 있는 유리 바탕(iOS 26 유리 · 그 전은 밝은 블러에 흰 기운)
final class ChatGlass: UIVisualEffectView {
    private let veil = UIView()
    var radius: CGFloat { didSet { if radius != oldValue { corner() } } }

    init(radius: CGFloat, interactive: Bool = false) {
        self.radius = radius
        super.init(effect: LiquidGlassEffectFactory.bizSurfaceEffect(interactive: interactive))
        if !LiquidGlassEffectFactory.supportsNativeLiquidGlass {
            veil.backgroundColor = UIColor.white.withAlphaComponent(0.62)
            veil.isUserInteractionEnabled = false
            veil.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(veil)
            layer.borderWidth = 0.5
            layer.borderColor = UIColor.black.withAlphaComponent(0.07).cgColor
            clipsToBounds = true
            layer.cornerCurve = .continuous
        }
        corner()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    private func corner() {
        if #available(iOS 26.0, *), LiquidGlassEffectFactory.supportsNativeLiquidGlass { cornerConfiguration = .corners(radius: .fixed(radius)) } else { layer.cornerRadius = radius }
    }
}

/// 누르면 살짝 작아지는 아이콘 단추
final class ChatIconButton: UIControl {
    let icon = UIImageView()
    private let run: () -> Void
    init(_ image: UIImage?, label: String, action: @escaping () -> Void) {
        run = action
        super.init(frame: .zero)
        icon.image = image
        icon.contentMode = .center
        icon.isUserInteractionEnabled = false
        addSubview(icon)
        isAccessibilityElement = true
        accessibilityLabel = label
        accessibilityTraits = .button
        addAction(UIAction { [weak self] _ in self?.run() }, for: .touchUpInside)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); icon.frame = bounds }
    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            UIView.animate(withDuration: isHighlighted ? 0.1 : 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.icon.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.88, y: 0.88) : .identity
            }
        }
    }
    override func accessibilityActivate() -> Bool { guard isEnabled else { return false }; run(); return true }
}

/// 글 칸 — 안내 글과 그림 붙여 넣기
final class ChatField: UITextView {
    let hint = UILabel()
    var onPasteImages: (([UIImage]) -> Void)?
    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        font = .ft(16)
        textColor = .ftInk
        tintColor = .ftBlue
        backgroundColor = .clear
        textContainerInset = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
        self.textContainer.lineFragmentPadding = 0
        showsVerticalScrollIndicator = false
        hint.text = "메시지 보내기"
        hint.font = .ft(16)
        hint.textColor = .ftHint
        addSubview(hint)
        accessibilityLabel = "메시지 입력"
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        hint.frame = CGRect(x: 0, y: textContainerInset.top, width: bounds.width, height: ceil(hint.font.lineHeight))
    }
    #if targetEnvironment(macCatalyst)
    /// 파인더에서 복사한 파일을 붙여 넣었다
    var onPasteFiles: (([URL]) -> Void)?
    private var files: [URL] { onPasteFiles == nil ? [] : (UIPasteboard.general.urls ?? []).filter(\.isFileURL) }
    #endif
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        #if targetEnvironment(macCatalyst)
        if action == #selector(paste(_:)), !files.isEmpty { return true }
        #endif
        if action == #selector(paste(_:)), UIPasteboard.general.hasImages { return true }
        return super.canPerformAction(action, withSender: sender)
    }
    override func paste(_ sender: Any?) {
        #if targetEnvironment(macCatalyst)
        let files = files
        if !files.isEmpty { onPasteFiles?(files); return }
        #endif
        if !UIPasteboard.general.hasStrings, UIPasteboard.general.hasImages, let images = UIPasteboard.general.images, !images.isEmpty { onPasteImages?(images); return }
        super.paste(sender)
    }
}

/// 답장 · 고치기 머리글(입력 알약 안 위쪽)
final class ChatReplyBanner: UIView {
    static let height: CGFloat = 50
    private let bar = UIView(), title = UILabel(), text = UILabel()
    private var close: ChatIconButton!
    var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        bar.backgroundColor = .ftBlue
        bar.layer.cornerRadius = 1.5
        title.font = .ft(12, .bold)
        title.textColor = .ftBlue
        text.font = .ft(13)
        text.textColor = .ftSub
        close = ChatIconButton(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))?.withTintColor(.ftHint, renderingMode: .alwaysOriginal), label: "닫기") { [weak self] in self?.onClose?() }
        [bar, title, text, close].forEach(addSubview)
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ head: String, _ body: String) {
        title.text = head
        text.text = body.replacingOccurrences(of: "\n", with: " ")
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        bar.frame = CGRect(x: 14, y: 12, width: 3, height: 32)
        title.frame = CGRect(x: 26, y: 11, width: bounds.width - 26 - 44, height: 16)
        text.frame = CGRect(x: 26, y: 28, width: bounds.width - 26 - 44, height: 18)
        close.frame = CGRect(x: bounds.width - 44, y: 5, width: 44, height: 44)
    }
}

/// 아래 입력 막대 — 유리 + 동그라미와 유리 알약(글 · 이모티콘 · 보내기). 높이는 글에 따라 저절로
@MainActor
final class ChatInputBar: UIView, UITextViewDelegate {
    enum Mode: Equatable { case normal, reply(ChatMessage.Reply, name: String), edit(id: String, text: String) }

    let field = ChatField(frame: .zero, textContainer: nil)
    private let plusGlass = ChatGlass(radius: 22, interactive: true), pill = ChatGlass(radius: 22)
    private var plus: ChatIconButton!, emoji: ChatIconButton!, send: ChatIconButton!
    private let banner = ChatReplyBanner(frame: .zero)
    private(set) var mode = Mode.normal { didSet { if (mode == .normal) != (oldValue == .normal) { onMode?(mode) } } }
    private var sendImages: (on: UIImage?, off: UIImage?) = (nil, nil)
    /// 고치기 전에 쓰고 있던 글 — 고치기가 끝나면 되돌린다
    private var kept = ""

    var onSend: ((String, Mode) -> Void)?
    var onPlus: (() -> Void)?
    var onEmoji: (() -> Void)?
    var onHeight: (() -> Void)?
    var onMode: ((Mode) -> Void)?
    var onChange: ((String) -> Void)?
    var onFocus: ((Bool) -> Void)?
    /// 옆 기둥 등 비켜 줄 만큼
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        plus = ChatIconButton(ChatGlyph.image("chat-Plus", 26, .ftInk3), label: "사진 · 파일 보내기") { [weak self] in FTHaptic.tap(); self?.onPlus?() }
        emoji = ChatIconButton(ChatGlyph.image("icon-chat-kr-emoji", 24, .ftSub), label: "이모티콘") { [weak self] in FTHaptic.tap(); self?.onEmoji?() }
        send = ChatIconButton(nil, label: "보내기") { [weak self] in self?.submit() }
        sendImages = (ChatGlyph.image("icon-chat-kr-send", 26, .ftBlue), ChatGlyph.image("icon-chat-kr-send", 26, UIColor(ft: 0xC4C9D0)))
        plusGlass.contentView.addSubview(plus)
        [banner, field, emoji, send].forEach(pill.contentView.addSubview)
        [plusGlass, pill].forEach(addSubview)
        banner.alpha = 0
        banner.onClose = { [weak self] in self?.setMode(.normal) }
        field.delegate = self
        sync()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: 높이

    static let top: CGFloat = 6, bottom: CGFloat = 8
    private var column: CGFloat { min(bounds.width - safe.left - safe.right - 24, 680) }
    private var textWidth: CGFloat { max(60, column - 52 - 18 - 84) }
    private var textHeight: CGFloat {
        let h = ceil(field.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height)
        return min(max(44, h), 24 + 120)
    }
    var hasBanner: Bool { mode != .normal }
    /// 지금 글에 맞는 막대 높이
    var fit: CGFloat { bounds.width < 100 ? 58 : Self.top + textHeight + (hasBanner ? ChatReplyBanner.height : 0) + Self.bottom }

    override func layoutSubviews() {
        super.layoutSubviews()
        let left = safe.left + ((bounds.width - safe.left - safe.right - column) / 2).rounded()
        let h = bounds.height - Self.top - Self.bottom
        plusGlass.frame = CGRect(x: left, y: bounds.height - Self.bottom - 44, width: 44, height: 44)
        plus.frame = plusGlass.bounds
        pill.frame = CGRect(x: left + 52, y: Self.top, width: column - 52, height: h)
        let head: CGFloat = hasBanner ? ChatReplyBanner.height : 0
        banner.frame = CGRect(x: 0, y: 0, width: pill.bounds.width, height: ChatReplyBanner.height)
        field.frame = CGRect(x: 18, y: head, width: textWidth, height: h - head)
        send.frame = CGRect(x: pill.bounds.width - 46, y: h - 44, width: 44, height: 44)
        emoji.frame = CGRect(x: pill.bounds.width - 86, y: h - 44, width: 42, height: 44)
        let scrolls = textHeight >= 24 + 120
        if field.isScrollEnabled != scrolls { field.isScrollEnabled = scrolls }
    }
    // 유리 밖 빈 곳은 뒤의 대화가 눌리게
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { plusGlass.frame.insetBy(dx: -8, dy: -6).contains(point) || pill.frame.insetBy(dx: 0, dy: -4).contains(point) }

    // MARK: 글

    var text: String { get { field.text } set { field.text = newValue; changed() } }
    private var ready: Bool { !field.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func sync() {
        field.hint.isHidden = !field.text.isEmpty
        send.icon.image = ready ? sendImages.on : sendImages.off
        send.isEnabled = ready
    }
    private func changed() {
        sync()
        onHeight?()
        onChange?(field.text)
    }
    func textViewDidChange(_ textView: UITextView) { changed() }
    #if targetEnvironment(macCatalyst)
    /// Return = 보내기 · Shift+Return = 줄 바꿈
    func textView(_ v: UITextView, shouldChangeTextIn r: NSRange, replacementText t: String) -> Bool {
        guard t == "\n", MacDesk.shared.kit?.shift != true else { return true }
        submit()
        return false
    }
    #endif
    func textViewDidBeginEditing(_ textView: UITextView) { onFocus?(true) }
    func textViewDidEndEditing(_ textView: UITextView) { onFocus?(false) }

    private func submit() {
        // 한글이 조합 중이면 마지막 글자까지 넣고 보낸다
        if field.markedTextRange != nil { field.unmarkText() }
        guard ready else { return }
        let text = field.text.trimmingCharacters(in: .whitespacesAndNewlines), was = mode
        FTHaptic.tap()
        mode = .normal
        if case .edit = was { field.text = kept } else { field.text = "" }
        banner.alpha = 0
        changed()
        onSend?(text, was)
    }

    func setMode(_ next: Mode, focus: Bool = true) {
        let was = mode
        mode = next
        switch next {
        case .normal: if case .edit = was { field.text = kept }
        case .reply(let r, let name): banner.show("\(name)에게 답장", r.content)
        case .edit(_, let text):
            if case .edit = was {} else { kept = field.text }
            banner.show("메시지 수정", text)
            field.text = text
        }
        if focus, next != .normal { field.becomeFirstResponder() }
        sync()
        onHeight?()
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.banner.alpha = next == .normal ? 0 : 1 }
        onChange?(field.text)
    }

    // MARK: 멘션

    /// 커서 바로 앞의 '@말'
    var mentionQuery: String? {
        guard let range = field.selectedTextRange, let before = field.textRange(from: field.beginningOfDocument, to: range.start), let text = field.text(in: before),
              let hit = text.range(of: #"@[\w가-힣]*$"#, options: .regularExpression) else { return nil }
        return String(text[hit].dropFirst())
    }
    func insertMention(_ name: String) {
        guard let q = mentionQuery, let range = field.selectedTextRange, let from = field.position(from: range.start, offset: -(q.utf16.count + 1)), let old = field.textRange(from: from, to: range.start) else { return }
        field.replace(old, withText: "@\(name) ")
        changed()
    }
}
