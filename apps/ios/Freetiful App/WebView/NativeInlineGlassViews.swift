import UIKit

class InlineGlassControl: UIView {
    var onEvent: (([String: Any]) -> Void)?
    func retire() {
        onEvent = nil
        endEditing(true)
        layer.removeAllAnimations()
        removeFromSuperview()
    }
    func appear() {}
}

final class InlineGlassCell: InlineGlassControl {
    let button = UIButton(type: .system)
    private var spec: GlassButtonSpec?
    private var radius: CGFloat?
    private var iconSize: CGFloat?
    var scrollScale: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(button)
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(panned(_:))))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ next: GlassButtonSpec, radius nextRadius: CGFloat? = nil, iconSize nextIconSize: CGFloat? = nil) {
        guard next != spec || nextRadius != radius || nextIconSize != iconSize else { return }
        spec = next
        radius = nextRadius
        iconSize = nextIconSize
        // Keep the same UIKit button alive across selection changes and bridge frames.
        let prominent = next.isSelected || next.tintColor != nil
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) {
            config = prominent ? .prominentGlass() : .glass()
        } else {
            config = prominent ? .filled() : .gray()
        }
        // 웹이 radius 를 주면 그 둥근 네모(계산기 44×44 r18), 아니면 알약
        if let nextRadius {
            config.cornerStyle = .fixed
            config.background.cornerRadius = nextRadius
        } else {
            config.cornerStyle = .capsule
        }
        config.baseBackgroundColor = next.tintColor
        config.baseForegroundColor = next.foregroundColor ?? .label
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: next.text == nil ? 0 : 10, bottom: 0, trailing: next.text == nil ? 0 : 10)
        config.imagePadding = 4
        config.title = next.text
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 17, weight: .medium)
            return outgoing
        }
        if let image = next.image {
            let size: CGFloat = next.text == nil ? (nextIconSize ?? 23) : 17
            config.image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
                image.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
            }.withRenderingMode(.alwaysOriginal)
        }
        button.configuration = config
        button.isEnabled = next.isEnabled
        button.isSelected = next.isSelected
        button.accessibilityLabel = next.label.isEmpty ? next.text : next.label
        button.accessibilityIdentifier = "oneline-inline-button-\(next.id)"
        button.accessibilityTraits = next.isSelected ? [.button, .selected] : .button
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        button.frame = bounds
    }
    @objc private func tapped() {
        guard let spec, spec.isEnabled else { return }
        GlassHaptics.selection()
        onEvent?(["type": "tap", "id": spec.id])
    }
    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        guard let spec, pan.state == .changed else { return }
        onEvent?(["type": "scroll", "id": spec.id, "dy": -pan.translation(in: self).y / scrollScale])
        pan.setTranslation(.zero, in: self)
    }
    #if DEBUG
    func debugTap() { button.sendActions(for: .touchUpInside) }
    #endif
}

// Some keyboards end marked text without a final editingChanged. Observe unmark as well,
// then inspect on the next main-loop turn, once UIKit has completed its input transaction.
final class InlineSearchTextField: UITextField {
    var onCommit: (() -> Void)?
    override func unmarkText() {
        super.unmarkText()
        onCommit?()
    }
}

final class InlineGlassSearch: InlineGlassControl, UITextFieldDelegate {
    let textField = InlineSearchTextField()
    private let surface = GlassSurface(interactive: true)
    /// 웹이 정한 유리 바탕 칠(빌드 70+ · 유앤미 나이트 = 어두운 막) — 없으면 종전
    var surfaceTint: UIColor? { didSet { if surfaceTint != oldValue { surface.tint = surfaceTint } } }
    private let searchIcon = UIImageView(image: MonoGlyph.search(18))
    private var id = ""
    private var limit = 512
    private(set) var valueRevision = 0
    private var committedValue = ""
    private var configured = false
    private var mutating = false
    private var lastFocusToken: Double?
    private var lastFocused: Bool?
    /// 알약 안 거르기 아이콘(빌드 68+) — 누르면 메뉴(UIMenu) · 고름 = filter{id,key,value}(웹이 숨은 select 를 바꾼다)
    private var filterButtons: [UIButton] = []
    private var filterSpecs: [InlineSearchFilter] = []
    private var filterFrames: [CGRect] = []
    /// 보내기 글칸(빌드 160 compose) — 돋보기 대신 왼쪽 여백 18 · 지우기 없음 · 오른쪽 노란 ↑
    private(set) var composeMode = false
    private var sendable = false
    private let sendButton = GlassSendButton()
    private var leading: UIView?
    /// 칩 판(빌드 161 'composeChips' · 261217 사장 "아가씨 검색 펼쳐졌을 때도 글래스로 펼쳐지게") — 펼치면 유리 한 장이 위로 자라 칩을 품는다
    private let chips = InlineComposeChips()
    private var chipsOpen = false
    /// 판 최대 높이(웹 px)
    private var chipsMax: CGFloat = 120
    private var cellScale: CGFloat = 1
    /// 지금 그려진 판 높이(pt · 글칸 위로 자란 만큼)
    private var panelShown: CGFloat = 0
    private var panelAnimPending = false
    var cellID: String { id }
    var isComposeEditing: Bool { composeMode && textField.isFirstResponder }
    /// 프리티풀: 검색 글칸이든 보내기 글칸이든 커서가 있나(키보드 높이 알림)
    var isFieldEditing: Bool { textField.isFirstResponder }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(surface)
        surface.contentView.addSubview(textField)
        textField.delegate = self
        textField.borderStyle = .none
        textField.backgroundColor = .clear
        textField.font = .systemFont(ofSize: 16)
        textField.tintColor = GlassColor.parse("#3182f6")
        textField.textColor = .label
        textField.returnKeyType = .search
        textField.clearButtonMode = .whileEditing
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.autocapitalizationType = .none
        textField.enablesReturnKeyAutomatically = false
        let leading = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 28))
        searchIcon.frame = CGRect(x: 0, y: 5, width: 18, height: 18)
        searchIcon.contentMode = .scaleAspectFit
        searchIcon.tintColor = .secondaryLabel
        leading.addSubview(searchIcon)
        textField.leftView = leading
        textField.leftViewMode = .always
        self.leading = leading
        textField.addTarget(self, action: #selector(changed), for: .editingChanged)
        textField.onCommit = { [weak self] in self?.scheduleCommittedChange() }
        sendButton.alpha = 0
        sendButton.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        sendButton.isUserInteractionEnabled = false
        sendButton.isHidden = true
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        addSubview(sendButton)
        chips.isHidden = true
        surface.contentView.addSubview(chips)
        chips.onTap = { [weak self] key in
            guard let self else { return }
            GlassHaptics.selection()
            self.onEvent?(["type": "chip", "id": self.id, "key": key])
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ item: InlineGlassItem, scale: CGFloat = 1) {
        id = item.id
        cellScale = scale.isFinite && scale > 0 ? scale : 1
        applyFilters(item, scale: scale)
        applyCompose(item.compose)
        limit = item.searchLimit
        textField.accessibilityLabel = String(item.label.prefix(100))
        textField.accessibilityIdentifier = "oneline-inline-search-\(id)"
        textField.placeholder = String((item.placeholder ?? "").prefix(100))
        textField.isEnabled = item.isEnabled
        alpha = item.isEnabled ? 1 : 0.4
        let incoming = inlineSearchPrefix(item.value ?? "", limit: limit)
        // Without a revision, accept initial/blurred values but never stale scans over live typing.
        let canReplace = item.valueRevision.map { $0 >= valueRevision } ?? (!textField.isFirstResponder || !configured)
        if canReplace && textField.markedTextRange == nil {
            mutating = true
            if textField.text != incoming { textField.text = incoming }
            committedValue = incoming
            valueRevision = max(valueRevision, item.valueRevision ?? 0)
            mutating = false
        }
        configured = true
        if !item.isEnabled { textField.resignFirstResponder() }
    }

    func applyFocus(_ item: InlineGlassItem) {
        var request: Bool?
        if let focus = item.focus, focus.token != lastFocusToken {
            lastFocusToken = focus.token
            request = focus.on
        } else if let focused = item.focused, focused != lastFocused {
            request = focused
        }
        lastFocused = item.focused
        guard let request else { return }
        if request && item.isEnabled && window != nil && !isHidden { textField.becomeFirstResponder() }
        if !request { textField.resignFirstResponder() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if composeMode {
            let target = chipsOpen ? panelTarget() : 0
            if abs(target - panelShown) > 0.5 { schedulePanel() }
            placeCompose()
            return
        }
        surface.frame = bounds
        guard !filterButtons.isEmpty else {
            textField.frame = bounds.insetBy(dx: 14, dy: 0)
            return
        }
        // 아이콘 자리 = 웹 자리(알약 기준 상대 좌표) — 없거나 알약 밖이면 오른쪽부터 차례로(웹 .jj-board-filter 38 · 오른쪽 5 · 사이 8 비율)
        let k = bounds.height / 48
        let fallbackSide = max(28, min(bounds.height - 8, 38 * k))
        for (index, button) in filterButtons.enumerated() {
            var f = index < filterFrames.count ? filterFrames[index] : .zero
            if f.isEmpty || !bounds.insetBy(dx: -2, dy: -2).contains(f) {
                let fromRight = CGFloat(filterButtons.count - 1 - index)
                f = CGRect(x: bounds.width - 5 * k - fallbackSide - fromRight * (fallbackSide + 8 * k), y: 0, width: fallbackSide, height: fallbackSide)
            }
            let side = min(f.width, f.height, bounds.height)
            button.frame = CGRect(x: f.midX - side / 2, y: (bounds.height - side) / 2, width: side, height: side)
            button.layer.cornerRadius = side / 2
        }
        let firstX = filterButtons.map(\.frame.minX).min() ?? bounds.width
        textField.frame = CGRect(x: 14, y: 0, width: max(40, firstX - 4 - 14), height: bounds.height)
    }
    /// 보내기 글칸 자리 — 유리 = 글칸 + 위로 자란 판(panelShown) 한 장 · 글칸·↑ 는 늘 맨 아래 줄(톡 유리 입력창 치수: 높이 48 기준 ↑ 32 · 끝 여백 8 · 글 왼쪽 18)
    private func placeCompose() {
        let h = bounds.height
        let k = h / 48
        let extra = panelShown
        let sf = CGRect(x: 0, y: -extra, width: bounds.width, height: h + extra)
        if surface.frame != sf { surface.frame = sf }
        surface.shape = .rounded(h / 2)
        let cf = CGRect(x: 0, y: 0, width: bounds.width, height: extra)
        if chips.frame != cf { chips.frame = cf }
        let side = min(32 * k, h - 8)
        let inset = (h - side) / 2
        let t = sendButton.transform
        sendButton.transform = .identity
        sendButton.frame = CGRect(x: bounds.width - inset - side, y: inset, width: side, height: side)
        sendButton.transform = t
        let left = 18 * k
        textField.frame = CGRect(x: left, y: extra, width: max(40, sendButton.frame.minX - 6 - left), height: h)
    }
    /// 펼친 판 높이(pt) = 칩이 차지하는 높이 · 최대 chipsMax(넘치면 판 안 스크롤)
    private func panelTarget() -> CGFloat {
        let fit = chips.fitHeight(width: bounds.width)
        return max(0, min(fit, chipsMax * cellScale))
    }
    /// 판 높이 바꾸기는 다음 차례에 스프링으로(웹 자리 맞춤 layout 은 애니 없이 돌아서 그 안에서 하면 끊긴다) — 웹 .ggp-grow 0.36s 박자
    private func schedulePanel() {
        guard !panelAnimPending else { return }
        panelAnimPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.panelAnimPending = false
            let target = self.composeMode && self.chipsOpen ? self.panelTarget() : 0
            guard abs(target - self.panelShown) > 0.5 else { return }
            let opening = self.panelShown < 0.5 && target > 0
            let closing = target < 0.5
            if opening { self.chips.isHidden = false; self.chips.setContentShown(false) }
            let changes = {
                self.panelShown = target
                self.placeCompose()
                self.surface.layoutIfNeeded()
                self.chips.layoutIfNeeded()
                if opening { self.chips.setContentShown(true) }
                if closing { self.chips.setContentShown(false) }
            }
            let done: (Bool) -> Void = { _ in if self.panelShown < 0.5 { self.chips.isHidden = true } }
            if UIAccessibility.isReduceMotionEnabled || self.window == nil { changes(); done(true); return }
            UIView.animate(withDuration: closing ? 0.32 : 0.42, delay: 0, usingSpringWithDamping: closing ? 1 : 0.86, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: changes, completion: done)
        }
    }
    /// 위로 자란 판도 누를 수 있게(칸 자리 = 웹 글칸 줄 · 판은 그 위로 삐져나온다)
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if composeMode && panelShown > 0.5 {
            return CGRect(x: 0, y: -panelShown, width: bounds.width, height: bounds.height + panelShown).contains(point)
        }
        return super.point(inside: point, with: event)
    }

    override func appear() {
        layoutIfNeeded()
        surface.setMaterialized(true, animated: true)
    }

    /// 보내기 글칸 켜고 끄기 — 모양(돋보기·지우기·리턴 글)은 바뀔 때만 · ↑ 는 sendable 따라 스프링
    private func applyCompose(_ spec: InlineComposeSpec?) {
        let on = spec != nil
        if on != composeMode {
            composeMode = on
            textField.leftView = on ? nil : leading
            textField.leftViewMode = on ? .never : .always
            textField.clearButtonMode = on ? .never : .whileEditing
            textField.returnKeyType = on ? .send : .search
            if textField.isFirstResponder { textField.reloadInputViews() }
            sendButton.isHidden = !on
            if !on { surface.shape = .capsule; panelShown = 0; chipsOpen = false; chips.isHidden = true }
            setNeedsLayout()
        }
        // 칩이 실려 오면(빌드 161) 유리를 걷지 않고 앱이 판을 그린다 · 닫히는 동안은 마지막 칩 그대로
        let wantsChips = (spec?.open ?? false) && spec?.chips != nil
        surface.setBare((spec?.open ?? false) && !wantsChips, animated: window != nil)
        if wantsChips, let spec {
            if let m = spec.chipsMax, m.isFinite, m > 0 { chipsMax = min(m, 400) }
            chips.configure(spec.chips ?? [], empty: spec.empty, onTint: GlassColor.parse(spec.chipOn), scale: cellScale)
        }
        if wantsChips != chipsOpen { chipsOpen = wantsChips }
        if composeMode { setNeedsLayout() }
        // 리턴 키 글(프리티풀 · 일반 글칸 = 완료/다음)
        let returnType: UIReturnKeyType = !on ? .search : spec?.returnKey == "done" ? .done : spec?.returnKey == "next" ? .next : .send
        if textField.returnKeyType != returnType {
            textField.returnKeyType = returnType
            if textField.isFirstResponder { textField.reloadInputViews() }
        }
        guard let spec else { setSendable(false); return }
        sendButton.fill = GlassColor.parse(spec.tint) ?? UIColor(red: 0xFE / 255, green: 0xE5 / 255, blue: 0, alpha: 1)
        sendButton.foreground = GlassColor.parse(spec.ink) ?? .black
        setSendable(spec.sendable ?? false)
    }
    private func setSendable(_ next: Bool) {
        guard next != sendable else { return }
        sendable = next
        sendButton.isUserInteractionEnabled = next
        let changes = {
            self.sendButton.alpha = next ? 1 : 0
            self.sendButton.transform = next ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
        }
        if UIAccessibility.isReduceMotionEnabled || window == nil { changes(); return }
        UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: next ? 0.62 : 0.9, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: changes)
    }
    @objc private func sendTapped() {
        guard sendable else { return }
        // 조합 중인 글자까지 확정해 보낸다(웹이 그 글로 고른다)
        textField.unmarkText()
        publishCommittedChange()
        GlassHaptics.send()
        emit("submit")
    }

    private static let filterOn = UIColor(red: 72 / 255, green: 128 / 255, blue: 236 / 255, alpha: 1) // #4880EC — 웹 .jj-board-filter.is-on
    private static let filterOnFill = UIColor { tc in
        UIColor(red: 72 / 255, green: 128 / 255, blue: 236 / 255, alpha: tc.userInterfaceStyle == .dark ? 0.2 : 0.12)
    }

    private func applyFilters(_ item: InlineGlassItem, scale: CGFloat) {
        let specs = Array((item.filters ?? []).filter(\.isValid).prefix(4))
        while filterButtons.count < specs.count {
            let button = UIButton(type: .system)
            button.showsMenuAsPrimaryAction = true
            button.imageView?.contentMode = .scaleAspectFit
            surface.contentView.addSubview(button)
            filterButtons.append(button)
        }
        while filterButtons.count > specs.count { filterButtons.removeLast().removeFromSuperview() }
        let s = scale.isFinite && scale > 0 ? scale : 1
        filterFrames = specs.map { f in
            guard let x = f.x, let y = f.y, let w = f.width, let h = f.height, [x, y, w, h].allSatisfy({ $0.isFinite }), w > 0, h > 0 else { return .zero }
            return CGRect(x: (x - item.x) * s, y: (y - item.y) * s, width: w * s, height: h * s)
        }
        for (index, spec) in specs.enumerated() {
            if index < filterSpecs.count, filterSpecs[index].sameLook(spec) { continue }
            configureFilter(filterButtons[index], spec)
        }
        filterSpecs = specs
        setNeedsLayout()
    }

    private func configureFilter(_ button: UIButton, _ spec: InlineSearchFilter) {
        let on = spec.on ?? false
        let image = InlinePanelImage.image(spec.icon, maxChars: 200_000, maxSide: 400)?.withRenderingMode(.alwaysTemplate)
        button.setImage(image, for: .normal)
        button.tintColor = on ? Self.filterOn : .secondaryLabel
        button.backgroundColor = on ? Self.filterOnFill : .clear
        let title = String((spec.label ?? "").prefix(20))
        let current = spec.options.first { $0.value == spec.value }?.text
        button.accessibilityLabel = title.isEmpty ? "거르기" : "\(title) 거르기"
        button.accessibilityValue = current
        button.accessibilityIdentifier = "oneline-inline-filter-\(spec.key)"
        let key = spec.key
        button.menu = UIMenu(title: title, options: .singleSelection, children: spec.options.prefix(80).map { option in
            UIAction(title: String(option.text.prefix(40)), state: option.value == spec.value ? .on : .off) { [weak self] _ in
                guard let self else { return }
                GlassHaptics.selection()
                self.onEvent?(["type": "filter", "id": self.id, "key": key, "value": option.value])
            }
        })
    }

    private func emit(_ type: String) {
        onEvent?(["type": type, "id": id, "value": committedValue,
                  "valueRevision": valueRevision, "isComposing": false])
    }
    @objc private func changed() {
        publishCommittedChange()
        scheduleCommittedChange()
    }
    private func scheduleCommittedChange() {
        DispatchQueue.main.async { [weak self] in self?.publishCommittedChange() }
    }
    private func publishCommittedChange() {
        guard !mutating, textField.markedTextRange == nil else { return }
        let value = inlineSearchPrefix(textField.text ?? "", limit: limit)
        if textField.text != value {
            mutating = true
            textField.text = value
            mutating = false
        }
        guard value != committedValue else { return }
        committedValue = value
        valueRevision += 1
        emit("input")
    }
    func textFieldDidChangeSelection(_ textField: UITextField) { scheduleCommittedChange() }
    func textFieldDidBeginEditing(_ textField: UITextField) { emit("focus") }
    func textFieldDidEndEditing(_ textField: UITextField) {
        publishCommittedChange()
        emit("blur")
    }
    func textFieldShouldClear(_ textField: UITextField) -> Bool {
        mutating = true
        textField.unmarkText()
        textField.text = ""
        mutating = false
        committedValue = ""
        valueRevision += 1
        emit("clear")
        // input also lets consumers which only understand input/focus/blur/submit clear safely.
        emit("input")
        return false
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard textField.markedTextRange == nil else { return false }
        publishCommittedChange()
        emit("submit")
        return false
    }
}

// MARK: - 보내기 글칸 위 칩 판(빌드 161)

/// 웹 .ggp-chips 와 같은 치수 — 위·좌우 여백 8 · 칩 높이 32 r16 · 사이 가로 6 세로 8 · 이름 16/500 · 옆 방 글 13 · 넘치면 위·아래 끝 흐림.
/// 유리 위에 얹으므로 칩 바탕은 반투명 흰 막(다크 = 옅은 흰 막) · 고른 칩 = 웹 파랑 · 다른 방에 든 아가씨 = 주황 글 · 못 넣음 = 흐림.
final class InlineComposeChips: UIView, UIScrollViewDelegate {
    var onTap: ((String) -> Void)?
    private let scroll = UIScrollView()
    private let fade = CAGradientLayer()
    private let emptyLabel = UILabel()
    private var buttons: [InlineComposeChipButton] = []
    private var specs: [InlineComposeChip] = []
    private var emptyText: String?
    private var scale: CGFloat = 1
    private var onTint = UIColor(red: 92 / 255, green: 149 / 255, blue: 1, alpha: 1)
    private var laidWidth: CGFloat = -1
    private var contentHeight: CGFloat = 0

    private static let busyInk = UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0xB0 / 255, blue: 0x67 / 255, alpha: 1) : UIColor(red: 0xC2 / 255, green: 0x41 / 255, blue: 0x0C / 255, alpha: 1)
    }
    private static let chipFill = UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.12) : UIColor.white.withAlphaComponent(0.74)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.delaysContentTouches = false
        scroll.alwaysBounceVertical = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.delegate = self
        addSubview(scroll)
        emptyLabel.font = .systemFont(ofSize: 15)
        emptyLabel.textColor = .tertiaryLabel
        emptyLabel.isHidden = true
        scroll.addSubview(emptyLabel)
        fade.startPoint = CGPoint(x: 0.5, y: 0)
        fade.endPoint = CGPoint(x: 0.5, y: 1)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ list: [InlineComposeChip], empty: String?, onTint tint: UIColor?, scale nextScale: CGFloat) {
        let next = Array(list.filter { !$0.key.isEmpty && $0.key.count <= 150 && !$0.text.isEmpty }.prefix(80))
        let s = nextScale.isFinite && nextScale > 0 ? nextScale : 1
        let t = tint ?? onTint
        guard next != specs || s != scale || t != onTint || empty != emptyText else { return }
        specs = next; scale = s; onTint = t; emptyText = empty
        while buttons.count < next.count {
            let b = InlineComposeChipButton(type: .custom)
            b.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            scroll.addSubview(b)
            buttons.append(b)
        }
        while buttons.count > next.count { buttons.removeLast().removeFromSuperview() }
        for (i, c) in next.enumerated() { style(buttons[i], c) }
        emptyLabel.text = String((empty ?? "").prefix(30))
        emptyLabel.font = .systemFont(ofSize: 15 * s)
        emptyLabel.isHidden = !next.isEmpty || (empty ?? "").isEmpty
        laidWidth = -1
        setNeedsLayout()
    }

    private func style(_ b: InlineComposeChipButton, _ c: InlineComposeChip) {
        b.key = c.key
        let on = c.on == true
        let ink: UIColor = on ? .white : (c.busy == true ? Self.busyInk : .label)
        let text = NSMutableAttributedString(string: String(c.text.prefix(30)), attributes: [.font: UIFont.systemFont(ofSize: 16 * scale, weight: .medium), .foregroundColor: ink])
        if let sub = c.sub, !sub.isEmpty {
            text.append(NSAttributedString(string: " " + String(sub.prefix(30)), attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 13 * scale, weight: .medium), .foregroundColor: ink.withAlphaComponent(0.85)]))
        }
        b.setAttributedTitle(text, for: .normal)
        b.backgroundColor = on ? onTint : Self.chipFill
        b.layer.cornerRadius = 16 * scale
        b.layer.cornerCurve = .continuous
        b.alpha = c.dim == true ? 0.35 : 1
        b.accessibilityLabel = [c.text, c.sub ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        b.accessibilityTraits = on ? [.button, .selected] : .button
        b.titleSize = text.size()
    }

    /// 칩이 차지하는 높이(pt · 위 여백 8 포함 · 아래 여백 없음 — 바로 밑이 글칸 줄)
    func fitHeight(width: CGFloat) -> CGFloat {
        layoutChips(width: width)
        return contentHeight
    }

    private func layoutChips(width: CGFloat) {
        guard width > 0, width != laidWidth else { return }
        laidWidth = width
        let pad = 8 * scale, h = 32 * scale, gx = 6 * scale, gy = 8 * scale
        var x = pad, y = pad
        for b in buttons {
            let w = min(width - pad * 2, ceil(b.titleSize.width) + 24 * scale)
            if x > pad && x + w > width - pad { x = pad; y += h + gy }
            let t = b.transform
            b.transform = .identity
            b.frame = CGRect(x: x, y: y, width: w, height: h)
            b.transform = t
            x += w + gx
        }
        if buttons.isEmpty {
            contentHeight = emptyLabel.isHidden ? 0 : pad + 26 * scale
            emptyLabel.frame = CGRect(x: pad + 10 * scale, y: pad, width: width - pad * 2, height: 22 * scale)
        } else {
            contentHeight = y + h
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutChips(width: bounds.width)
        scroll.frame = bounds
        scroll.contentSize = CGSize(width: bounds.width, height: contentHeight)
        updateFade()
    }

    /// 칩이 흐림에서 또렷하게(웹 .ggp-chips 등장) — 애니 블록 안에서 부른다
    func setContentShown(_ on: Bool) {
        scroll.alpha = on ? 1 : 0
        scroll.isUserInteractionEnabled = on
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateFade() }

    /// 넘치면 위(넘김)·아래(더 있음) 끝을 흐리게(웹 data-fade) — 판 자체에 가림막
    private func updateFade() {
        let top = scroll.contentOffset.y > 2
        let bottom = scroll.contentSize.height - scroll.bounds.height - scroll.contentOffset.y > 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard top || bottom, bounds.height > 1 else { layer.mask = nil; return }
        let hgt = bounds.height
        let a = top ? min(0.45, 22 * scale / hgt) : 0
        let b = bottom ? max(0.55, 1 - 30 * scale / hgt) : 1
        fade.frame = bounds
        fade.colors = [top ? UIColor.clear.cgColor : UIColor.black.cgColor, UIColor.black.cgColor, UIColor.black.cgColor, bottom ? UIColor.clear.cgColor : UIColor.black.cgColor]
        fade.locations = [0, NSNumber(value: Double(a)), NSNumber(value: Double(b)), 1]
        if layer.mask !== fade { layer.mask = fade }
    }

    @objc private func tapped(_ sender: InlineComposeChipButton) { onTap?(sender.key) }
}

final class InlineComposeChipButton: UIButton {
    var key = ""
    var titleSize: CGSize = .zero
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            UIView.animate(withDuration: 0.12, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.95, y: 0.95) : .identity
            }
        }
    }
}

// MARK: - 머리 통유리 판(빌드 65+, 261208 사장 "유앤미 같은 경우는 스크롤 내렸을 때 상단이 전체가 탭부터 위에 요소가 통으로 네이티브 글래스여야함" ·
// "탭은 하단 보더 있는 탭으로" · "포커스 되었을 때 아이콘 검정으로")
// 웹 머리 칸 자리에 유리 판 한 장(모서리 없음)을 깔고, 그 위에 웹이 보낸 그림(브랜드 로고)·글(ERP_Office)·밑줄 탭(아이콘 + 글 · 고른 칸 = on 색 + 아래 2pt 막대 ·
// 바닥 1pt 선)을 웹과 같은 자리에 그린다. 탭 누름 = tap{id}(웹이 그 탭 단추를 누른다 — 최종 고름은 웹이 다시 보낸 selected).
final class InlineGlassPanel: InlineGlassControl {
    private let surface = GlassSurface(interactive: false)
    /// 웹이 정한 유리 바탕 칠(빌드 70+ · 261208 사장 "다크모드일때 네이티브 글래스도 다크여야됨") — 맑은 판이 어두운 바탕 위에서 회색으로 떠 보였다
    var surfaceTint: UIColor? { didSet { if surfaceTint != oldValue { surface.tint = surfaceTint } } }
    private var artViews: [UIImageView] = []
    private var labels: [UILabel] = []
    private let tabsView = InlinePanelTabsView()
    private var item: InlineGlassItem?
    private var scale: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        surface.shape = .rounded(0)
        // 흰 막 없는 맑은 유리(빌드 68 · 사장 "유앤미 헤더에 통 글래스 이거 화이트 오퍼시티좀 없애줘")
        surface.clearStyle = true
        addSubview(surface)
        addSubview(tabsView)
        tabsView.onTap = { [weak self] id in
            GlassHaptics.selection()
            self?.onEvent?(["type": "tap", "id": id])
        }
        accessibilityIdentifier = "oneline-inline-panel"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ item: InlineGlassItem, scale: CGFloat) {
        self.item = item
        self.scale = scale
        let arts = Array((item.art ?? []).prefix(4))
        while artViews.count < arts.count {
            let v = UIImageView()
            v.contentMode = .scaleToFill
            v.isAccessibilityElement = false
            insertSubview(v, belowSubview: tabsView)
            artViews.append(v)
        }
        while artViews.count > arts.count { artViews.removeLast().removeFromSuperview() }
        for (v, a) in zip(artViews, arts) { v.image = InlinePanelImage.image(a.src) }
        let texts = Array((item.texts ?? []).prefix(6))
        while labels.count < texts.count {
            let l = UILabel()
            l.lineBreakMode = .byClipping
            insertSubview(l, belowSubview: tabsView)
            labels.append(l)
        }
        while labels.count > texts.count { labels.removeLast().removeFromSuperview() }
        for (l, t) in zip(labels, texts) {
            l.text = String(t.text.prefix(60))
            l.font = .systemFont(ofSize: min(max(t.size ?? 13, 8), 40) * scale, weight: .panelWeight(t.weight))
            l.textColor = GlassColor.parse(t.color) ?? .secondaryLabel
        }
        if let tabs = item.tabs {
            tabsView.isHidden = false
            tabsView.configure(tabs, scale: scale)
        } else {
            tabsView.isHidden = true
        }
        setNeedsLayout()
    }

    private func local(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect? {
        guard let item, [x, y, w, h].allSatisfy({ $0.isFinite }), w >= 0, h >= 0 else { return nil }
        return CGRect(x: (x - item.x) * scale, y: (y - item.y) * scale, width: w * scale, height: h * scale)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        guard let item else { return }
        for (v, a) in zip(artViews, item.art ?? []) { v.frame = local(a.x, a.y, a.width, a.height) ?? .zero }
        for (l, t) in zip(labels, item.texts ?? []) {
            guard let r = local(t.x, t.y, t.width, t.height) else { l.frame = .zero; continue }
            // 앱 글꼴은 웹(Pretendard)보다 살짝 넓다 — 글 칸 왼쪽·세로 가운데에 맞추고 폭은 글 그대로
            let size = l.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: r.height * 2))
            l.frame = CGRect(x: r.minX, y: r.midY - size.height / 2, width: ceil(size.width), height: ceil(size.height))
        }
        if let t = item.tabs { tabsView.frame = local(t.x, t.y, t.width, t.height) ?? .zero }
    }

    override func appear() {
        layoutIfNeeded()
        surface.setMaterialized(true, animated: true)
    }

    override func retire() {
        onEvent = nil
        isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.18, animations: { self.alpha = 0 }, completion: { _ in self.removeFromSuperview() })
    }
}

// MARK: - 알약 세그먼트(빌드 70+, 261208 사장 "정산/마감 부분에 탭부분 디자인 너무 각져있음 … 슬라이드 되었을 때 글래스로" · "이거 네이티브 글래스 아님")
// 유리 알약 한 장(누름 반응) 위에 웹 칸 자리 그대로 글 단추를 놓는다. 고른 칸 = 안쪽 옅은 알약(라벨색 12%) + 굵은 글 · 나머지 = 흐린 글.
// 누름 = tap{id}(웹이 그 칸 단추를 누른다 — 최종 고름은 웹이 다시 보낸 selected). 고른 표시는 누르자마자 옮겨 둔다(스프링).
final class InlineGlassSegments: InlineGlassControl {
    private let surface = GlassSurface(interactive: true)
    private let indicator = UIView()
    private var buttons: [InlineSegmentButton] = []
    private var item: InlineGlassItem?
    private var scale: CGFloat = 1
    private var segs: [InlineSegment] = []
    private var selectedIndex: Int?
    var surfaceTint: UIColor? { didSet { if surfaceTint != oldValue { surface.tint = surfaceTint } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        surface.shape = .capsule
        addSubview(surface)
        indicator.isUserInteractionEnabled = false
        indicator.layer.cornerCurve = .continuous
        surface.contentView.addSubview(indicator)
        accessibilityIdentifier = "oneline-inline-segments"
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: InlineGlassSegments, _: UITraitCollection) in view.paintIndicator() }
        paintIndicator()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func paintIndicator() {
        indicator.backgroundColor = UIColor.label.withAlphaComponent(traitCollection.userInterfaceStyle == .dark ? 0.16 : 0.1)
    }

    func configure(_ item: InlineGlassItem, scale: CGFloat) {
        self.item = item
        self.scale = scale
        let next = Array((item.segments ?? []).filter(\.isValid).prefix(6))
        while buttons.count < next.count {
            let b = InlineSegmentButton()
            b.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            surface.contentView.addSubview(b)
            buttons.append(b)
        }
        while buttons.count > next.count { buttons.removeLast().removeFromSuperview() }
        segs = next
        let size = 14 * min(max(scale, 0.8), 1.4)
        for (b, s) in zip(buttons, next) {
            b.configure(text: String(s.text.prefix(24)), chevron: s.chevron == true, size: size)
            b.accessibilityIdentifier = "oneline-inline-segment-\(s.id)"
        }
        let chosen = next.firstIndex { $0.selected == true }
        select(chosen, animated: selectedIndex != nil && chosen != selectedIndex && window != nil)
    }

    private func select(_ index: Int?, animated: Bool) {
        selectedIndex = index
        for (i, b) in buttons.enumerated() { b.setChosen(i == index) }
        setNeedsLayout()
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.layoutIfNeeded() }
        }
    }

    @objc private func tapped(_ sender: InlineSegmentButton) {
        guard let i = buttons.firstIndex(where: { $0 === sender }), i < segs.count else { return }
        GlassHaptics.selection()
        if i != selectedIndex { select(i, animated: true) }
        onEvent?(["type": "tap", "id": segs[i].id])
    }

    private func local(_ s: InlineSegment) -> CGRect {
        guard let item else { return .zero }
        return CGRect(x: (s.x - item.x) * scale, y: (s.y - item.y) * scale, width: s.width * scale, height: s.height * scale)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        for (b, s) in zip(buttons, segs) { b.frame = local(s) }
        if let i = selectedIndex, i < segs.count {
            // 칸 안쪽 3pt — 웹(3px 투명 테두리 안 padding-box)과 같은 띄움
            let r = local(segs[i]).insetBy(dx: 3, dy: 3)
            indicator.frame = r
            indicator.layer.cornerRadius = min(r.width, r.height) / 2
            indicator.alpha = 1
        } else {
            indicator.alpha = 0
        }
        surface.contentView.sendSubviewToBack(indicator)
    }

    override func appear() {
        layoutIfNeeded()
        surface.setMaterialized(true, animated: true)
    }

    override func retire() {
        onEvent = nil
        isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.18, animations: { self.alpha = 0 }, completion: { _ in self.removeFromSuperview() })
    }
}

final class InlineSegmentButton: UIControl {
    private let label = UILabel()
    private let chevronView = UIImageView()
    private var size: CGFloat = 14
    private var chosen = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.isUserInteractionEnabled = false
        label.lineBreakMode = .byTruncatingTail
        label.textAlignment = .center
        chevronView.isUserInteractionEnabled = false
        chevronView.contentMode = .scaleAspectFit
        addSubview(label)
        addSubview(chevronView)
        isAccessibilityElement = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(text: String, chevron: Bool, size: CGFloat) {
        label.text = text
        accessibilityLabel = text
        self.size = size
        chevronView.image = chevron ? UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: size * 0.72, weight: .semibold)) : nil
        chevronView.isHidden = !chevron
        setChosen(chosen)
        setNeedsLayout()
    }

    func setChosen(_ on: Bool) {
        chosen = on
        label.font = .systemFont(ofSize: size, weight: on ? .bold : .semibold)
        label.textColor = on ? .label : .secondaryLabel
        chevronView.tintColor = on ? UIColor.label.withAlphaComponent(0.7) : UIColor.secondaryLabel.withAlphaComponent(0.8)
        accessibilityTraits = on ? [.button, .selected] : .button
        setNeedsLayout()
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap: CGFloat = chevronView.isHidden ? 0 : 4
        let chevW: CGFloat = chevronView.isHidden ? 0 : ceil(size * 0.8)
        let maxLabel = max(0, bounds.width - chevW - gap - 12)
        let fit = label.sizeThatFits(CGSize(width: maxLabel, height: bounds.height))
        let labelW = min(ceil(fit.width), maxLabel)
        let x0 = (bounds.width - labelW - gap - chevW) / 2
        label.frame = CGRect(x: x0, y: (bounds.height - ceil(fit.height)) / 2, width: labelW, height: ceil(fit.height))
        chevronView.frame = CGRect(x: x0 + labelW + gap, y: (bounds.height - chevW) / 2, width: chevW, height: chevW)
    }
}

/// 밑줄 탭 줄 — 칸 = 폭 똑같이 나눔(웹 flex-1) · 칸 안 아이콘 + 글 가운데 · 고른 칸 아래 2pt 막대(칸 폭) · 바닥 1pt 선
final class InlinePanelTabsView: UIView {
    var onTap: ((String) -> Void)?
    private var cells: [InlinePanelTabCell] = []
    private let bar = UIView()
    private let line = UIView()
    private var ids: [String] = []
    private var selectedIndex: Int?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(line)
        addSubview(bar)
        line.isUserInteractionEnabled = false
        bar.isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ t: InlinePanelTabs, scale: CGFloat) {
        let items = Array(t.items.filter { !$0.id.isEmpty && $0.id.count <= 150 && !$0.text.isEmpty }.prefix(8))
        while cells.count < items.count {
            let cell = InlinePanelTabCell()
            cell.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            insertSubview(cell, belowSubview: bar)
            cells.append(cell)
        }
        while cells.count > items.count { cells.removeLast().removeFromSuperview() }
        ids = items.map(\.id)
        let on = GlassColor.parse(t.on) ?? .label
        let off = GlassColor.parse(t.off) ?? .secondaryLabel
        bar.backgroundColor = GlassColor.parse(t.bar) ?? on
        line.backgroundColor = GlassColor.parse(t.line) ?? .separator
        let font = UIFont.systemFont(ofSize: min(max(t.size ?? 13, 9), 24) * scale, weight: .bold)
        let iconSide = min(max(t.iconSize ?? 16, 10), 32) * scale
        for (cell, item) in zip(cells, items) {
            cell.configure(text: String(item.text.prefix(20)), off: InlinePanelImage.image(item.icon, maxChars: 80_000, maxSide: 256),
                           on: InlinePanelImage.image(item.iconOn, maxChars: 80_000, maxSide: 256), onColor: on, offColor: off, font: font, iconSide: iconSide)
            cell.accessibilityIdentifier = "oneline-inline-panel-tab-\(item.id)"
        }
        let next = items.firstIndex { $0.id == t.selected }
        select(next, animated: selectedIndex != nil && next != selectedIndex && window != nil)
    }

    private func select(_ index: Int?, animated: Bool) {
        selectedIndex = index
        for (i, cell) in cells.enumerated() { cell.setChosen(i == index) }
        setNeedsLayout()
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) { self.layoutIfNeeded() }
        }
    }

    @objc private func tapped(_ sender: InlinePanelTabCell) {
        guard let i = cells.firstIndex(where: { $0 === sender }), i < ids.count else { return }
        if i != selectedIndex { select(i, animated: true) }
        onTap?(ids[i])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let n = max(1, cells.count)
        let w = bounds.width / CGFloat(n)
        for (i, cell) in cells.enumerated() { cell.frame = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height) }
        line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        bar.frame = CGRect(x: CGFloat(selectedIndex ?? 0) * w, y: bounds.height - 2, width: w, height: 2)
        bar.alpha = selectedIndex == nil ? 0 : 1
    }
}

final class InlinePanelTabCell: UIControl {
    private let icon = UIImageView()
    private let label = UILabel()
    private var offImage: UIImage?
    private var onImage: UIImage?
    private var onColor: UIColor = .label
    private var offColor: UIColor = .secondaryLabel
    private var iconSide: CGFloat = 16
    private var chosen = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.contentMode = .scaleAspectFit
        icon.isUserInteractionEnabled = false
        label.isUserInteractionEnabled = false
        label.lineBreakMode = .byTruncatingTail
        addSubview(icon)
        addSubview(label)
        isAccessibilityElement = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(text: String, off: UIImage?, on: UIImage?, onColor: UIColor, offColor: UIColor, font: UIFont, iconSide: CGFloat) {
        label.text = text
        label.font = font
        offImage = off
        onImage = on
        self.onColor = onColor
        self.offColor = offColor
        self.iconSide = iconSide
        accessibilityLabel = text
        setChosen(chosen)
        setNeedsLayout()
    }

    func setChosen(_ on: Bool) {
        chosen = on
        label.textColor = on ? onColor : offColor
        icon.image = on ? (onImage ?? offImage) : offImage
        icon.isHidden = icon.image == nil
        accessibilityTraits = on ? [.button, .selected] : .button
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap: CGFloat = icon.isHidden ? 0 : 4
        let iconW = icon.isHidden ? 0 : iconSide
        let maxLabel = max(0, bounds.width - iconW - gap - 4)
        let size = label.sizeThatFits(CGSize(width: maxLabel, height: bounds.height))
        let labelW = min(ceil(size.width), maxLabel)
        let total = iconW + gap + labelW
        let x0 = (bounds.width - total) / 2
        icon.frame = CGRect(x: x0, y: (bounds.height - iconSide) / 2, width: iconW, height: iconSide)
        label.frame = CGRect(x: x0 + iconW + gap, y: (bounds.height - ceil(size.height)) / 2, width: labelW, height: ceil(size.height))
    }
}
