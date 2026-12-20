import UIKit

// 네이티브 유리 크롬 조각들 — 계약·자리는 NativeGlassChrome.swift 머리 참고.
// 치수 = 사장 녹화(아이폰 17 Pro Max, 다크, iOS 26) 실측: 머리 알약 44pt·여백 20(좁은 폰 16)·입력창 48pt·안 단추 34pt·보내기 노랑 34pt.

/// 이 표시가 붙은 조각(또는 그 안)만 손가락을 받는다. 나머지 빈 곳은 웹뷰로 흘려보낸다.
protocol GlassHitTarget: UIView {}

enum GlassHaptics {
    static func selection() {
        let g = UISelectionFeedbackGenerator()
        g.selectionChanged()
    }
    static func send() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred()
    }
}

private func glassAnimate(_ animated: Bool, duration: TimeInterval = 0.32, damping: CGFloat = 0.86, _ changes: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {
    if animated && !UIAccessibility.isReduceMotionEnabled {
        UIView.animate(withDuration: duration, delay: 0, usingSpringWithDamping: damping, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: changes, completion: completion)
    } else {
        changes()
        completion?(true)
    }
}

private func isLight(_ color: UIColor) -> Bool {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return false }
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.6
}

/// 한 번도 놓이지 않은 칸(bounds 0 — configure 가 새로 만든 단추)은 애니메이션 없이 제자리에 놓는다.
/// 이미 보이는 알약·입력창 안에서 다시 만들어진 단추가 바깥 스프링 블록을 타고 왼쪽 위(0,0)에서 날아오지 않게. 놓인 칸은 평소대로 미끄러진다.
/// transform 은 bounds 에 영향이 없어 0.5배로 줄어 있는 마지막 칸도 같은 판정이다.
func glassPlace(_ view: UIView, _ frame: CGRect) {
    if view.bounds.size == .zero {
        UIView.performWithoutAnimation {
            view.frame = frame
            view.layoutIfNeeded()
        }
    } else {
        view.frame = frame
    }
}

/// 빈 곳은 통과시키는 묶음 칸(안의 단추만 손가락을 받는다).
final class GlassPassThroughView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

final class GlassGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    var gradient: CAGradientLayer { layer as! CAGradientLayer }
}

// MARK: - 유리 바탕 한 장

/// iOS 26 = UIGlassEffect(.regular, 누름 반응) · 그 전 = 얇은 흐림 + 머리카락 테두리. 어둡게(dim)는 위에 검은 막.
final class GlassSurface: UIView {
    enum Shape: Equatable { case capsule, rounded(CGFloat) }

    let effectView = UIVisualEffectView(effect: nil)
    private let dimView = UIView()
    /// 다크 유리 위 옅은 흰 막 — 사장 녹화(카톡 iOS 26) 알약 바탕 밝기(검정 위 ~37/255)에 맞춤. 맨 유리는 ~21 로 너무 어두웠다.
    private let fillView = UIView()
    private let interactive: Bool
    private(set) var materialized = false
    var contentView: UIView { effectView.contentView }

    var shape: Shape = .capsule { didSet { if shape != oldValue { applyShape() } } }
    /// 맑은 유리(빌드 68 · 261208 사장 "유앤미 헤더에 통 글래스 이거 화이트 오퍼시티좀 없애줘") — 머리 통유리 판 전용.
    /// iOS 26 = UIGlassEffect(.clear) · 흰 막(fillView)·머리카락 테두리·그림자 없음. 다른 단추 유리는 그대로(.regular).
    var clearStyle = false {
        didSet {
            guard clearStyle != oldValue else { return }
            if materialized && !bare { effectView.effect = makeEffect() }
            if #unavailable(iOS 26.0) {
                effectView.layer.borderWidth = clearStyle ? 0 : 1 / UIScreen.main.scale
                layer.shadowOpacity = clearStyle ? 0 : 0.12
            }
            setNeedsLayout()
        }
    }
    var tint: UIColor? {
        didSet {
            guard tint != oldValue else { return }
            if materialized && !bare { effectView.effect = makeEffect() }
            applyFallbackTint()
            setNeedsLayout()
        }
    }

    init(interactive: Bool) {
        self.interactive = interactive
        super.init(frame: .zero)
        backgroundColor = .clear
        isAccessibilityElement = false
        addSubview(effectView)
        fillView.isUserInteractionEnabled = false
        fillView.layer.cornerCurve = .continuous
        if #available(iOS 26.0, *) { effectView.contentView.addSubview(fillView) }
        dimView.backgroundColor = .black
        dimView.alpha = 0
        dimView.isUserInteractionEnabled = false
        dimView.layer.cornerCurve = .continuous
        dimView.clipsToBounds = true
        addSubview(dimView)
        if #unavailable(iOS 26.0) {
            effectView.clipsToBounds = true
            effectView.layer.cornerCurve = .continuous
            effectView.layer.borderWidth = 1 / UIScreen.main.scale
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.12
            layer.shadowRadius = 14
            layer.shadowOffset = CGSize(width: 0, height: 4)
        }
        applyShape()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: GlassSurface, _: UITraitCollection) in view.setNeedsLayout() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func makeEffect() -> UIVisualEffect {
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: clearStyle ? .clear : .regular)
            glass.isInteractive = interactive
            glass.tintColor = tint
            return glass
        }
        return UIBlurEffect(style: clearStyle ? .systemUltraThinMaterial : .systemThinMaterial)
    }

    private func radius(for size: CGSize) -> CGFloat {
        switch shape {
        case .capsule: return min(size.width, size.height) / 2
        case .rounded(let r): return min(r, min(size.width, size.height) / 2)
        }
    }

    private func applyShape() {
        if #available(iOS 26.0, *) {
            switch shape {
            case .capsule: effectView.cornerConfiguration = .capsule()
            case .rounded(let r): effectView.cornerConfiguration = .corners(radius: .fixed(Double(r)))
            }
        }
        setNeedsLayout()
    }

    private func applyFallbackTint() {
        if #unavailable(iOS 26.0) { effectView.contentView.backgroundColor = tint }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        effectView.frame = bounds
        dimView.frame = bounds
        let r = radius(for: bounds.size)
        dimView.layer.cornerRadius = r
        fillView.frame = bounds
        fillView.layer.cornerRadius = r
        fillView.backgroundColor = tint == nil && !clearStyle && traitCollection.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.065) : .clear
        effectView.contentView.sendSubviewToBack(fillView)
        if #unavailable(iOS 26.0) {
            effectView.layer.cornerRadius = r
            effectView.layer.borderColor = (traitCollection.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.12) : UIColor.black.withAlphaComponent(0.08)).cgColor
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: r).cgPath
        }
    }

    /// 유리가 맺히고(effect) 사라지는(effect=nil) 애니메이션 — iOS 26 의 materialize. 안 내용도 함께.
    func setMaterialized(_ on: Bool, animated: Bool) {
        guard on != materialized else { return }
        materialized = on
        let effect: UIVisualEffect? = on && !bare ? makeEffect() : nil
        glassAnimate(animated, duration: 0.36, damping: 0.9, {
            self.effectView.effect = effect
            self.effectView.contentView.alpha = on ? 1 : 0
            if #unavailable(iOS 26.0) { self.layer.shadowOpacity = on && !self.clearStyle ? 0.12 : 0 }
        })
        if on { applyFallbackTint() }
    }

    /// 유리만 걷기 — 안 내용(글칸·단추)은 그대로(원라인 빌드 160 이식 · 보내기 글칸 위로 웹 판이 펼쳐질 때)
    private(set) var bare = false
    func setBare(_ on: Bool, animated: Bool) {
        guard on != bare else { return }
        bare = on
        guard materialized else { return }
        let effect: UIVisualEffect? = on ? nil : makeEffect()
        glassAnimate(animated, duration: 0.3, damping: 1, {
            self.effectView.effect = effect
            self.fillView.alpha = on ? 0 : 1
            if #unavailable(iOS 26.0) {
                self.effectView.layer.borderWidth = on || self.clearStyle ? 0 : 1 / UIScreen.main.scale
                self.layer.shadowOpacity = on || self.clearStyle ? 0 : 0.12
            }
        })
        if !on { applyFallbackTint() } else if #unavailable(iOS 26.0) { effectView.contentView.backgroundColor = .clear }
    }

    func setDimmed(_ dimmed: Bool, animated: Bool) {
        glassAnimate(animated, duration: 0.25, damping: 1, { self.dimView.alpha = dimmed ? 0.45 : 0 })
    }
}

// MARK: - 단추 한 칸

enum GlassSegmentStyle {
    case bar, inner, chip, floatingText, floatingCircle

    var height: CGFloat {
        switch self {
        case .bar: return 44
        case .inner: return 34
        case .chip: return 34
        case .floatingText: return 36
        case .floatingCircle: return 52
        }
    }
    var iconSize: CGFloat { self == .chip ? 18 : 24 }
    func font(textOnly: Bool) -> UIFont {
        switch self {
        case .bar: return .systemFont(ofSize: 17, weight: textOnly ? .semibold : .regular)
        case .inner: return .systemFont(ofSize: 15, weight: .semibold)
        case .chip: return .systemFont(ofSize: 14, weight: .medium)
        case .floatingText: return .systemFont(ofSize: 15, weight: .medium)
        case .floatingCircle: return .systemFont(ofSize: 15, weight: .semibold)
        }
    }
    var iconLead: CGFloat { self == .chip ? 10 : 10 }
    var iconGap: CGFloat { self == .chip ? 4 : 3 }
    var textTrail: CGFloat { self == .chip ? 12 : 14 }
    var textPad: CGFloat {
        switch self {
        case .bar: return 16
        case .chip: return 12
        case .floatingText: return 16
        default: return 8
        }
    }
}

final class GlassSegment: UIControl {
    let spec: GlassButtonSpec
    let style: GlassSegmentStyle
    private let iconView = UIImageView()
    private let textLabel = UILabel()
    private let badgeLabel = UILabel()
    private let backdrop = UIView()
    private let contentFont: UIFont
    var onTap: ((GlassButtonSpec) -> Void)?
    /// 묶음 안 여러 칸이고 tint 가 있으면 칸 바탕을 직접 칠한다(한 칸뿐이면 유리 자체에 tint).
    var fillsTint = false { didSet { updateBackdrop() } }
    /// .inner(입력창 안 동그라미)는 옅은 바탕.
    var faintBackdrop = false { didSet { updateBackdrop() } }

    init(spec: GlassButtonSpec, style: GlassSegmentStyle) {
        self.spec = spec
        self.style = style
        self.contentFont = style.font(textOnly: spec.image == nil)
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = spec.label.isEmpty ? spec.text : spec.label
        accessibilityIdentifier = "oneline-glass-\(spec.id)"
        accessibilityValue = spec.badge.map { "새 알림 \($0)" }
        accessibilityTraits = spec.isSelected ? [.button, .selected] : .button
        isEnabled = spec.isEnabled

        backdrop.isUserInteractionEnabled = false
        backdrop.layer.cornerCurve = .continuous
        addSubview(backdrop)

        iconView.image = spec.image
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false
        iconView.isHidden = spec.image == nil
        addSubview(iconView)

        textLabel.text = spec.text
        textLabel.font = contentFont
        textLabel.isUserInteractionEnabled = false
        textLabel.isHidden = spec.text == nil
        textLabel.lineBreakMode = .byTruncatingTail
        textLabel.textAlignment = spec.image == nil ? .center : .left
        addSubview(textLabel)

        badgeLabel.text = spec.badge
        badgeLabel.textColor = .white
        badgeLabel.backgroundColor = .systemRed
        badgeLabel.font = .systemFont(ofSize: 10, weight: .bold)
        badgeLabel.textAlignment = .center
        badgeLabel.layer.cornerRadius = 8
        badgeLabel.clipsToBounds = true
        badgeLabel.isHidden = spec.badge == nil
        badgeLabel.isUserInteractionEnabled = false
        addSubview(badgeLabel)

        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        updateColors()
        updateBackdrop()
        alpha = spec.isEnabled ? 1 : 0.4
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: GlassSegment, _: UITraitCollection) in
            view.updateColors()
            view.updateBackdrop()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var isCircle: Bool { spec.image != nil && spec.text == nil }

    static func width(for spec: GlassButtonSpec, style: GlassSegmentStyle, groupCount: Int) -> CGFloat {
        let h = style.height
        let hasIcon = spec.image != nil
        if hasIcon && spec.text == nil {
            if style == .bar && groupCount >= 3 { return 42.5 }
            return h
        }
        let font = style.font(textOnly: !hasIcon)
        let tw = ceil(((spec.text ?? "") as NSString).size(withAttributes: [.font: font]).width)
        if hasIcon { return style.iconLead + style.iconSize + style.iconGap + tw + style.textTrail }
        let pad = (style == .bar && groupCount > 1) ? 12 : style.textPad
        return max(h, tw + pad * 2)
    }

    private func foreground() -> UIColor {
        if let f = spec.foregroundColor { return f }
        if let t = spec.tintColor { return isLight(t) ? .black : .white }
        return .label
    }

    private func updateColors() {
        textLabel.textColor = foreground()
        badgeLabel.layer.borderColor = UIColor.clear.cgColor
    }

    private func updateBackdrop() {
        if fillsTint, let t = spec.tintColor {
            backdrop.backgroundColor = t
        } else if spec.isSelected {
            backdrop.backgroundColor = UIColor.label.withAlphaComponent(0.14)
        } else if faintBackdrop {
            // 카톡 입력창 +·# 옅은 동그라미(261201 사장 "이모지 빼고 완전 똑같이" — 0.035 는 거의 안 보였다)
            backdrop.backgroundColor = UIColor.label.withAlphaComponent(0.06)
        } else {
            backdrop.backgroundColor = .clear
        }
    }


    override func layoutSubviews() {
        super.layoutSubviews()
        let s = style.iconSize
        let inset: CGFloat = style == .bar ? 4 : 0
        let back = bounds.insetBy(dx: inset, dy: inset)
        backdrop.frame = back
        backdrop.layer.cornerRadius = min(back.width, back.height) / 2
        if isCircle {
            iconView.frame = CGRect(x: bounds.midX - s / 2, y: bounds.midY - s / 2, width: s, height: s)
        } else if spec.image != nil {
            iconView.frame = CGRect(x: style.iconLead, y: bounds.midY - s / 2, width: s, height: s)
            let x = iconView.frame.maxX + style.iconGap
            textLabel.frame = CGRect(x: x, y: 0, width: max(0, bounds.width - x - style.textTrail + 2), height: bounds.height)
        } else {
            textLabel.frame = bounds.insetBy(dx: 6, dy: 0)
        }
        let bw = max(16, badgeLabel.intrinsicContentSize.width + 8)
        if spec.image != nil {
            badgeLabel.frame = CGRect(x: iconView.frame.midX + 3, y: max(1, iconView.frame.minY - 7), width: bw, height: 16)
        } else {
            badgeLabel.frame = CGRect(x: bounds.maxX - bw, y: 1, width: bw, height: 16)
        }
    }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            glassAnimate(true, duration: 0.18, damping: 1, {
                let t = self.isHighlighted ? CGAffineTransform(scaleX: 0.88, y: 0.88) : .identity
                self.iconView.transform = t
                self.textLabel.alpha = self.isHighlighted ? 0.55 : 1
                self.iconView.alpha = self.isHighlighted ? 0.6 : 1
            })
        }
    }

    // 작은 칸(34pt)도 44pt 손가락 자리
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let dx = max(0, (44 - bounds.width) / 2), dy = max(0, (44 - bounds.height) / 2)
        return bounds.insetBy(dx: -dx, dy: -dy).contains(point)
    }

    @objc private func tapped() {
        guard spec.isEnabled else { return }
        GlassHaptics.selection()
        onTap?(spec)
    }
}

// MARK: - 유리 알약(묶음)

/// 한 묶음 = 유리 한 장 + 칸 여러 개. 아이콘만 하나면 동그라미, 여럿이면 한 알약 안에 나란히(계약).
final class GlassGroupView: UIView, GlassHitTarget {
    let surface: GlassSurface
    let style: GlassSegmentStyle
    private(set) var buttons: [GlassButtonSpec] = []
    private var segments: [GlassSegment] = []
    private(set) var isShown = false
    var onTap: ((GlassButtonSpec) -> Void)?

    init(style: GlassSegmentStyle, interactive: Bool = true) {
        self.style = style
        self.surface = GlassSurface(interactive: interactive)
        super.init(frame: .zero)
        backgroundColor = .clear
        accessibilityContainerType = .semanticGroup
        addSubview(surface)
        isUserInteractionEnabled = false
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var preferredSize: CGSize {
        guard !buttons.isEmpty else { return .zero }
        let w = buttons.reduce(0) { $0 + GlassSegment.width(for: $1, style: style, groupCount: buttons.count) }
        return CGSize(width: w, height: style.height)
    }

    func configure(_ next: [GlassButtonSpec], animated: Bool) {
        guard next != buttons else { return }
        buttons = next
        let old = segments
        segments = next.map { spec in
            let seg = GlassSegment(spec: spec, style: style)
            seg.fillsTint = next.count > 1
            seg.onTap = { [weak self] spec in self?.onTap?(spec) }
            return seg
        }
        surface.tint = next.count == 1 ? next[0].tintColor : nil
        old.forEach { $0.removeFromSuperview() }
        segments.forEach { surface.contentView.addSubview($0) }
        accessibilityElements = segments
        if animated && !UIAccessibility.isReduceMotionEnabled {
            segments.forEach { $0.alpha = 0 }
            UIView.animate(withDuration: 0.22, delay: 0.04, options: [.allowUserInteraction]) {
                self.segments.forEach { $0.alpha = $0.spec.isEnabled ? 1 : 0.4 }
            }
        }
        setNeedsLayout()
    }

    func setShown(_ shown: Bool, animated: Bool) {
        isUserInteractionEnabled = shown
        accessibilityElementsHidden = !shown
        guard shown != isShown else { return }
        isShown = shown
        if shown { isHidden = false }
        surface.setMaterialized(shown, animated: animated)
        if !shown {
            let delay = animated && !UIAccessibility.isReduceMotionEnabled ? 0.38 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.isShown else { return }
                self.isHidden = true
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        var x: CGFloat = 0
        for seg in segments {
            let w = GlassSegment.width(for: seg.spec, style: style, groupCount: segments.count)
            glassPlace(seg, CGRect(x: x, y: 0, width: w, height: bounds.height))
            x += w
        }
    }
}

// MARK: - 흑백 아이콘(빌드 54)

/// 사장 첨부 흑백 돋보기(Assets searchMono = ~/Documents/흑백아이콘 icon-search-mono · 웹 tossIconData `search` 와 같은 그림, 261204 사장
/// "모든 검색창의 아이콘도 내가 준 흑백 아이콘으로"). pt 크기로 다시 그린 템플릿 — 색은 tintColor. 그림이 없으면 SF 돋보기.
enum MonoGlyph {
    static func search(_ pt: CGFloat) -> UIImage? {
        guard let base = UIImage(named: "searchMono") else { return UIImage(systemName: "magnifyingglass") }
        let size = CGSize(width: pt, height: pt)
        return UIGraphicsImageRenderer(size: size).image { _ in base.draw(in: CGRect(origin: .zero, size: size)) }
            .withRenderingMode(.alwaysTemplate)
    }

    /// 같은 흑백 아이콘 폴더의 다른 그림(Assets 이름) — 투입창·근무현황 거르기(teamMono · filterMono, 빌드 64)
    static func named(_ name: String, _ pt: CGFloat, fallback: String) -> UIImage? {
        guard let base = UIImage(named: name) else { return UIImage(systemName: fallback) }
        let size = CGSize(width: pt, height: pt)
        return UIGraphicsImageRenderer(size: size).image { _ in base.draw(in: CGRect(origin: .zero, size: size)) }
            .withRenderingMode(.alwaysTemplate)
    }
}

// MARK: - 머리줄 검색칸(top.search · 빌드 51+)

/// 제목 자리를 채우는 유리 알약 글칸 — 돋보기 + 글칸(지우기 ⓧ 는 시스템). 글 바뀜 = onText · 키보드 '검색' = onSubmit(키보드 내림).
/// setText·focus 는 token 이 바뀔 때만 적용(채팅 입력창과 같은 규칙).
final class GlassSearchFieldView: UIView, GlassHitTarget, UITextFieldDelegate {
    let surface = GlassSurface(interactive: false)
    private let icon = UIImageView(image: MonoGlyph.search(20))
    let field = UITextField()
    private(set) var isShown = false
    private(set) var searchID: String?
    private var textToken: Double?
    private var focusToken: Double?
    var onText: ((String, String) -> Void)?
    var onSubmit: ((String, String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        surface.shape = .capsule
        addSubview(surface)
        icon.tintColor = .secondaryLabel
        icon.contentMode = .center
        field.font = .systemFont(ofSize: 17, weight: .regular)
        field.textColor = .label
        field.tintColor = .label
        field.returnKeyType = .search
        field.clearButtonMode = .whileEditing
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.autocapitalizationType = .none
        field.enablesReturnKeyAutomatically = false
        field.delegate = self
        field.addTarget(self, action: #selector(changed), for: .editingChanged)
        surface.contentView.addSubview(icon)
        surface.contentView.addSubview(field)
        isUserInteractionEnabled = false
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ spec: GlassSearchSpec) {
        let newField = spec.id != searchID
        searchID = spec.id
        if newField { textToken = nil; focusToken = nil; field.text = "" }
        field.attributedPlaceholder = NSAttributedString(string: spec.placeholder ?? "검색",
                                                         attributes: [.foregroundColor: UIColor.secondaryLabel])
        field.accessibilityLabel = spec.placeholder ?? "검색"
        if let t = spec.setText, t.token != textToken {
            textToken = t.token
            if field.text != t.text { field.text = t.text }
        }
        if let f = spec.focus, f.token != focusToken {
            focusToken = f.token
            let on = f.on
            // 판이 막 나타나는 중이면 다음 바퀴에(창에 붙은 뒤) 커서
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if on { if self.isShown { self.field.becomeFirstResponder() } } else if self.field.isFirstResponder { self.field.resignFirstResponder() }
            }
        }
    }

    func setShown(_ shown: Bool, animated: Bool) {
        isUserInteractionEnabled = shown
        accessibilityElementsHidden = !shown
        if !shown && field.isFirstResponder { field.resignFirstResponder() }
        guard shown != isShown else { return }
        isShown = shown
        if shown { isHidden = false }
        surface.setMaterialized(shown, animated: animated)
        if !shown {
            let delay = animated && !UIAccessibility.isReduceMotionEnabled ? 0.38 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.isShown else { return }
                self.isHidden = true
            }
        }
    }

    /// 판에서 search 가 빠졌을 때(검색 닫힘) — 다음에 열면 빈 글칸부터. 덮개(hidden)로 잠깐 숨는 동안엔 부르지 않는다(글 유지).
    func forget() {
        guard searchID != nil else { return }
        if field.isFirstResponder { field.resignFirstResponder() }
        searchID = nil
        textToken = nil
        focusToken = nil
        field.text = ""
    }

    @objc private func changed() {
        guard let id = searchID else { return }
        onText?(id, field.text ?? "")
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if let id = searchID { onSubmit?(id, textField.text ?? "") }
        textField.resignFirstResponder()
        return false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        icon.frame = CGRect(x: 12, y: 0, width: 22, height: bounds.height)
        field.frame = CGRect(x: 40, y: 0, width: max(0, bounds.width - 40 - 8), height: bounds.height)
    }
}

// MARK: - 머리줄 제목

final class GlassTitleControl: UIControl, GlassHitTarget {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let chevronView = UIImageView()
    /// 제목 자리 그림(top.titleImage) — 있으면 제목 글 대신
    private let logoView = UIImageView()
    private(set) var titleID: String?
    var onTap: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        logoView.contentMode = .scaleAspectFit
        logoView.isHidden = true
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.font = .systemFont(ofSize: 17, weight: .regular)
        subtitleLabel.textColor = .secondaryLabel
        chevronView.image = UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        chevronView.tintColor = .label
        chevronView.contentMode = .center
        [titleLabel, subtitleLabel, chevronView, logoView].forEach {
            $0.isUserInteractionEnabled = false
            addSubview($0)
        }
        isAccessibilityElement = true
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String?, subtitle: String?, chevron: Bool, titleID: String?, image: UIImage? = nil, size: CGFloat? = nil) {
        let pt = size ?? 17
        titleLabel.font = .systemFont(ofSize: pt, weight: pt >= 20 ? .bold : .semibold)
        subtitleLabel.font = .systemFont(ofSize: pt, weight: .regular)
        logoView.image = image
        logoView.isHidden = image == nil
        titleLabel.isHidden = image != nil
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle == nil
        chevronView.isHidden = !chevron
        self.titleID = titleID
        isUserInteractionEnabled = titleID != nil
        accessibilityLabel = [title, subtitle].compactMap { $0 }.joined(separator: " ")
        accessibilityTraits = titleID != nil ? [.header, .button] : .header
        setNeedsLayout()
    }

    private var subtitleWidth: CGFloat { subtitleLabel.isHidden ? 0 : ceil(subtitleLabel.intrinsicContentSize.width) + 8 }
    private var chevronWidth: CGFloat { chevronView.isHidden ? 0 : 20 }

    /// 그림 크기(pt) — 높이 최대 30(머리줄 44 안)
    private var logoSize: CGSize {
        guard let img = logoView.image, img.size.height > 0 else { return .zero }
        let h = min(30, img.size.height)
        return CGSize(width: ceil(img.size.width * h / img.size.height), height: h)
    }
    private var mainWidth: CGFloat { logoView.isHidden ? ceil(titleLabel.intrinsicContentSize.width) : logoSize.width }

    var preferredWidth: CGFloat { mainWidth + subtitleWidth + chevronWidth }

    override func layoutSubviews() {
        super.layoutSubviews()
        let sw = subtitleWidth, cw = chevronWidth
        let tw = max(0, min(mainWidth, bounds.width - sw - cw))
        titleLabel.frame = CGRect(x: 0, y: 0, width: tw, height: bounds.height)
        let ls = logoSize
        logoView.frame = CGRect(x: 0, y: (bounds.height - ls.height) / 2, width: min(tw, ls.width), height: ls.height)
        subtitleLabel.frame = CGRect(x: tw + 8, y: 0, width: max(0, sw - 8), height: bounds.height)
        chevronView.frame = CGRect(x: tw + sw + 2, y: 0, width: 18, height: bounds.height)
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.15) { self.alpha = self.isHighlighted ? 0.5 : 1 } }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -8, dy: 0).contains(point)
    }

    @objc private func tapped() {
        guard let titleID else { return }
        GlassHaptics.selection()
        onTap?(titleID)
    }
}

// MARK: - 머리줄 아래 그늘(top.fade)

/// iOS 26 막대 아래 '부드러운 가장자리'를 흉내: 위로 갈수록 진한 바탕색 + 흐림(그라데이션 가림막).
final class GlassFadeView: UIView {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let blurMask = GlassGradientView()
    private let tintLayer = GlassGradientView()
    var solidUntil: CGFloat = 60
    /// 그늘 바탕색(top.fadeTint) — 없으면 검정(다크)/흰색(라이트)
    var tint: UIColor? { didSet { if tint != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        addSubview(blur)
        addSubview(tintLayer)
        blur.mask = blurMask
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: GlassFadeView, _: UITraitCollection) in view.setNeedsLayout() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
        blurMask.frame = bounds
        tintLayer.frame = bounds
        let h = max(1, bounds.height)
        let mid = min(0.95, max(0.05, solidUntil / h))
        let dark = traitCollection.userInterfaceStyle == .dark
        let base: UIColor = (tint?.withAlphaComponent(1)) ?? (dark ? .black : .white)
        blurMask.gradient.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor]
        blurMask.gradient.locations = [0, NSNumber(value: Double(mid)), 1]
        tintLayer.gradient.colors = [base.withAlphaComponent(dark ? 0.9 : 0.86).cgColor,
                                     base.withAlphaComponent(dark ? 0.72 : 0.66).cgColor,
                                     base.withAlphaComponent(0).cgColor]
        tintLayer.gradient.locations = [0, NSNumber(value: Double(mid)), 1]
    }

}

// MARK: - 머리줄 아래 탭 줄(top.tabs)

/// 누름 표시는 isHighlighted 로(대상-동작으로 받으면 손 뗀 순간 값이 아직 true 라 흐린 채 남는다).
private final class GlassTabButton: UIControl {
    var onHighlight: ((Bool) -> Void)?
    override var isHighlighted: Bool { didSet { if oldValue != isHighlighted { onHighlight?(isHighlighted) } } }
}

/// 탭 한 칸 = 유리 캡슐 한 장(누름 반응 — 뒤 웹 내용이 굴절돼 비친다). 안: [점 7][6][글 15][6][숫자 12], 좌우 안 여백 14.
/// 고른 칸은 유리 tintColor(파랑)에 흰 글(semibold). 단추는 유리 contentView 안이라 누름이 유리 반응까지 간다.
final class GlassTabCell: UIView {
    static let height: CGFloat = 36
    private static let pad: CGFloat = 14
    private static let dotSize: CGFloat = 7
    private static let gap: CGFloat = 6
    private static let font = UIFont.systemFont(ofSize: 15, weight: .medium)
    private static let selectedFont = UIFont.systemFont(ofSize: 15, weight: .semibold)
    private static let countFont = UIFont.systemFont(ofSize: 12, weight: .semibold)

    let surface = GlassSurface(interactive: true)
    private let button = GlassTabButton()
    private let dotView = UIView()
    private let textLabel = UILabel()
    private let countLabel = UILabel()
    private(set) var spec: GlassTabSpec
    private(set) var isSelected = false
    var onTap: ((GlassTabSpec) -> Void)?

    init(spec: GlassTabSpec) {
        self.spec = spec
        super.init(frame: .zero)
        backgroundColor = .clear
        addSubview(surface)
        surface.contentView.addSubview(button)
        dotView.layer.cornerRadius = Self.dotSize / 2
        textLabel.lineBreakMode = .byClipping
        countLabel.lineBreakMode = .byClipping
        [dotView, textLabel, countLabel].forEach {
            $0.isUserInteractionEnabled = false
            button.addSubview($0)
        }
        button.isAccessibilityElement = true
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        button.onHighlight = { [weak self] down in self?.pressChanged(down) }
        update(spec)
        applySelection()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var accessibilityButton: UIView { button }

    /// 폭은 굵은 글(고른 칸) 기준 — 고름이 바뀌어도 칸 폭이 흔들리지 않게.
    static func width(for spec: GlassTabSpec) -> CGFloat {
        let tw = ceil((spec.text as NSString).size(withAttributes: [.font: selectedFont]).width)
        var w = pad * 2 + tw
        if spec.dotColor != nil { w += dotSize + gap }
        if let c = spec.count { w += gap + ceil((c as NSString).size(withAttributes: [.font: countFont]).width) }
        return w
    }

    var preferredWidth: CGFloat { Self.width(for: spec) }

    func update(_ next: GlassTabSpec) {
        spec = next
        textLabel.text = next.text
        countLabel.text = next.count
        countLabel.isHidden = next.count == nil
        dotView.backgroundColor = next.dotColor
        dotView.isHidden = next.dotColor == nil
        button.accessibilityLabel = next.text
        button.accessibilityValue = next.count
        button.accessibilityIdentifier = "oneline-glass-\(next.id)"
        setNeedsLayout()
    }

    func setSelected(_ on: Bool, tint: UIColor, animated: Bool) {
        let tintChanged = on && surface.tint != tint
        guard on != isSelected || tintChanged else { return }
        isSelected = on
        // 유리 tint 는 effect 를 갈아 끼우는 것 — 애니메이션 블록 안이면 부드럽게 물든다.
        glassAnimate(animated, duration: 0.3, damping: 1, { self.surface.tint = on ? tint : nil })
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: button, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState], animations: applySelection)
        } else {
            applySelection()
        }
        setNeedsLayout()
    }

    private func applySelection() {
        textLabel.font = isSelected ? Self.selectedFont : Self.font
        textLabel.textColor = isSelected ? .white : .label
        countLabel.font = Self.countFont
        countLabel.textColor = isSelected ? UIColor.white.withAlphaComponent(0.82) : .secondaryLabel
        // 고른 칸(파랑 유리) 위 파란 점이 묻히지 않게 흰 테두리
        dotView.layer.borderWidth = isSelected ? 1.5 : 0
        dotView.layer.borderColor = UIColor.white.cgColor
        button.accessibilityTraits = isSelected ? [.button, .selected] : .button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        button.frame = bounds
        let tw = ceil(textLabel.intrinsicContentSize.width)
        let cw = countLabel.isHidden ? 0 : ceil(countLabel.intrinsicContentSize.width)
        let dw = dotView.isHidden ? 0 : Self.dotSize + Self.gap
        let content = dw + tw + (countLabel.isHidden ? 0 : Self.gap + cw)
        var x = max(Self.pad, (bounds.width - content) / 2)
        let h = bounds.height
        if !dotView.isHidden {
            dotView.frame = CGRect(x: x, y: (h - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            x += dw
        }
        let maxText = max(0, bounds.width - Self.pad - x - (countLabel.isHidden ? 0 : Self.gap + cw))
        textLabel.frame = CGRect(x: x, y: 0, width: min(tw, maxText), height: h)
        x = textLabel.frame.maxX + Self.gap
        if !countLabel.isHidden { countLabel.frame = CGRect(x: x, y: 0.5, width: cw, height: h) }
    }

    // 36pt 칸도 위아래 44pt 손가락 자리 — 어디를 눌러도 단추가 받는다(유리 반응은 조상 제스처라 그대로).
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01,
              bounds.insetBy(dx: 0, dy: -4).contains(point) else { return nil }
        return button
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: -4).contains(point)
    }

    private func pressChanged(_ down: Bool) {
        UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.textLabel.alpha = down ? 0.6 : 1
            self.countLabel.alpha = down ? 0.6 : 1
        }
    }

    @objc private func tapped() { onTap?(spec) }

    #if DEBUG
    func debugTap() { button.sendActions(for: .touchUpInside) }
    #endif
}

/// 손가락이 칸 위에 머문 채 밀어도 가로로 밀리게(기본은 UIControl 위면 안 밀림).
private final class GlassTabScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

/// 머리 알약 줄 아래 가로로 밀리는 유리 탭 줄. 칸마다 유리 한 장, iOS 26 은 UIGlassContainerEffect 안(칸끼리 녹아 붙지 않게 spacing 0).
/// 틀(=이 뷰, 손가락 자리)은 탭 알약보다 위아래로 bleed 만큼 크고 화면 폭 전체 — 스크롤은 자르지 않아 유리 그림자·빛은 화면 좌우 끝에서만 잘린다.
final class GlassTabStripView: UIView, GlassHitTarget {
    static let gapAbove: CGFloat = 10    // 머리 알약 아래 틈
    static let spacing: CGFloat = 8      // 칸 사이
    static let bleed: CGFloat = 8        // 위아래 여유
    static var rowHeight: CGFloat { GlassTabCell.height }
    static var frameHeight: CGFloat { GlassTabCell.height + bleed * 2 }

    private let scroll = GlassTabScrollView()
    private let container = UIVisualEffectView(effect: nil)
    private(set) var cells: [GlassTabCell] = []
    private(set) var spec: GlassTabsSpec?
    private(set) var selectedID: String?
    private(set) var isShown = false
    private var dimmed = false
    /// 다음 layout 에 고른 칸을 보이게 — false = 그 자리로 바로(처음 나타남), true = 굴러옴.
    private var pendingReveal: Bool?
    /// 마지막으로 자리 잡은 칸 id 들 — 다시 나타날 때 같으면 밀어 둔 자리 유지, 다르면 처음부터.
    private var positionedIDs: [String]?
    var insets: (left: CGFloat, right: CGFloat) = (16, 16) { didSet { if insets != oldValue { setNeedsLayout() } } }
    var onTap: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.alwaysBounceVertical = false
        scroll.scrollsToTop = false   // 상태바 누름은 웹 본문 몫
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.delaysContentTouches = true
        // 자르지 않는다 — 틀이 화면 폭 전체라 좌우는 화면 끝에서만 잘리고, 위아래 유리 그림자(iOS 18 대체 그림자는 bleed 보다 큼)도 안 잘린다.
        scroll.clipsToBounds = false
        addSubview(scroll)
        if #available(iOS 26.0, *) {
            let effect = UIGlassContainerEffect()
            effect.spacing = 0
            container.effect = effect
        }
        container.clipsToBounds = false
        scroll.addSubview(container)
        isAccessibilityElement = false
        accessibilityTraits = .tabBar
        accessibilityContainerType = .semanticGroup
        isUserInteractionEnabled = false
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var selectedTint: UIColor { spec?.tintColor ?? GlassColor.parse(GlassTabsSpec.defaultTint)! }

    func configure(_ next: GlassTabsSpec, animated: Bool) {
        let old = spec
        spec = next
        if old?.items != next.items {
            // 같은 id 칸은 다시 쓴다(유리가 새로 맺히며 깜빡이지 않게). 새 칸은 제자리에서 맺힌다.
            let oldCells = cells
            var pool: [String: GlassTabCell] = [:]
            for cell in oldCells where pool[cell.spec.id] == nil { pool[cell.spec.id] = cell }
            cells = next.items.map { item in
                if let cell = pool.removeValue(forKey: item.id) {
                    cell.update(item)
                    return cell
                }
                let cell = GlassTabCell(spec: item)
                cell.onTap = { [weak self] spec in self?.tapped(spec.id) }
                cell.surface.setMaterialized(isShown, animated: animated && isShown)
                cell.surface.setDimmed(dimmed, animated: false)
                container.contentView.addSubview(cell)
                return cell
            }
            for cell in oldCells where !cells.contains(where: { $0 === cell }) { cell.removeFromSuperview() }
            accessibilityElements = cells.map(\.accessibilityButton)
        }
        // spec 의 selected 가 최종 진실(누름으로 먼저 바꾼 표시도 여기서 맞춘다).
        let changed = next.selected != selectedID
        selectedID = next.selected
        applySelection(animated: animated && isShown)
        if changed && isShown && pendingReveal == nil { pendingReveal = animated }
        setNeedsLayout()
    }

    private func applySelection(animated: Bool) {
        let tint = selectedTint
        for cell in cells { cell.setSelected(cell.spec.id == selectedID, tint: tint, animated: animated) }
    }

    /// 누름 = 햅틱 + 바로 고른 칸으로(낙관적) + tap{id}. 뒤따르는 spec 이 최종.
    private func tapped(_ id: String) {
        GlassHaptics.selection()
        if id != selectedID {
            selectedID = id
            applySelection(animated: true)
            pendingReveal = true
            setNeedsLayout()
        }
        onTap?(id)
    }

    func setShown(_ shown: Bool, animated: Bool) {
        isUserInteractionEnabled = shown
        accessibilityElementsHidden = !shown
        guard shown != isShown else { return }
        isShown = shown
        if shown {
            isHidden = false
            pendingReveal = false
        }
        cells.forEach { $0.surface.setMaterialized(shown, animated: animated) }
        if !shown {
            let delay = animated && !UIAccessibility.isReduceMotionEnabled ? 0.38 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.isShown else { return }
                self.isHidden = true
            }
        }
        setNeedsLayout()
    }

    func setDimmed(_ on: Bool, animated: Bool) {
        dimmed = on
        cells.forEach { $0.surface.setDimmed(on, animated: animated) }
    }

    private var minOffset: CGFloat { -insets.left }
    private var maxOffset: CGFloat { max(minOffset, scroll.contentSize.width + insets.right - scroll.bounds.width) }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        let b = Self.bleed
        var x: CGFloat = 0
        for cell in cells {
            let w = cell.preferredWidth
            glassPlace(cell, CGRect(x: b + x, y: b, width: w, height: Self.rowHeight))
            x += w + Self.spacing
        }
        let contentW = max(0, x - Self.spacing)
        // 그릇은 칸보다 bleed 만큼 크게(좌우 포함) — 첫·끝 칸 그림자가 그릇 끝에서 잘리지 않게.
        glassPlace(container, CGRect(x: -b, y: 0, width: contentW + b * 2, height: bounds.height))
        let inset = UIEdgeInsets(top: 0, left: insets.left, bottom: 0, right: insets.right)
        if scroll.contentInset != inset { scroll.contentInset = inset }
        scroll.contentSize = CGSize(width: contentW, height: bounds.height)
        guard bounds.width > 0, !cells.isEmpty else { return }

        if let animate = pendingReveal {
            pendingReveal = nil
            let ids = cells.map(\.spec.id)
            var offset = scroll.contentOffset.x
            if !animate && positionedIDs != ids { offset = minOffset }   // 처음(또는 다른 칸들로) 나타남 = 맨 앞부터
            positionedIDs = ids
            offset = min(maxOffset, max(minOffset, offset))
            if let id = selectedID, let cell = cells.first(where: { $0.spec.id == id }) {
                let f = container.convert(cell.frame, to: scroll)
                // 화면(틀) 밖에 조금이라도 걸치면 가운데로
                if f.minX < offset || f.maxX > offset + scroll.bounds.width {
                    offset = min(maxOffset, max(minOffset, f.midX - scroll.bounds.width / 2))
                }
            }
            let target = CGPoint(x: offset, y: 0)
            if animate && !UIAccessibility.isReduceMotionEnabled {
                if abs(target.x - scroll.contentOffset.x) > 0.5 { scroll.setContentOffset(target, animated: true) }
            } else {
                UIView.performWithoutAnimation { scroll.contentOffset = target }
            }
        } else if !scroll.isDragging && !scroll.isDecelerating {
            // 칸이 줄었거나 여백이 바뀌어 범위를 벗어났으면 안으로
            let x = scroll.contentOffset.x
            if x < minOffset - 0.5 || x > maxOffset + 0.5 {
                UIView.performWithoutAnimation { scroll.contentOffset = CGPoint(x: min(maxOffset, max(minOffset, x)), y: 0) }
            }
        }
    }

    #if DEBUG
    func debugTap(_ id: String) -> Bool {
        guard let cell = cells.first(where: { $0.spec.id == id }) else { return false }
        cell.debugTap()
        return true
    }
    func debugScroll(to x: CGFloat, animated: Bool) {
        scroll.setContentOffset(CGPoint(x: min(maxOffset, max(minOffset, x)), y: 0), animated: animated)
    }
    var debugOffset: CGFloat { scroll.contentOffset.x }
    var debugScroll: UIScrollView { scroll }
    /// 고른 칸이 화면(틀) 안에 다 보이는지
    var debugSelectedVisible: Bool {
        guard let id = selectedID, let cell = cells.first(where: { $0.spec.id == id }) else { return false }
        let f = container.convert(cell.frame, to: self)
        return f.minX >= -0.5 && f.maxX <= bounds.width + 0.5
    }
    /// 칸 사이 틈 한 곳(이 뷰 좌표) — 틈을 눌러도 탭 줄이 받는지 보는 시험
    var debugGapPoint: CGPoint? {
        guard cells.count >= 2 else { return nil }
        let a = container.convert(cells[0].frame, to: self)
        return CGPoint(x: a.maxX + Self.spacing / 2, y: bounds.midY)
    }
    #endif
}

// MARK: - 입력창

final class GlassSendButton: UIControl {
    private let arrow = UIImageView()
    /// 투입 명령이면(composer.textGlow) 단색 대신 오로라(빛 덩어리가 도는 그라데이션 · 빌드 39 — 38 의 일직선 띠 대신)
    private let aura = GlassAuraView()
    var fill: UIColor = UIColor(red: 0xFE / 255, green: 0xE5 / 255, blue: 0, alpha: 1) { didSet { backgroundColor = fill } }
    func setFlowing(_ on: Bool) { aura.setGlowing(on) }
    var foreground: UIColor = .black { didSet { arrow.tintColor = foreground } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = fill
        addSubview(aura)
        arrow.image = UIImage(systemName: "arrow.up", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold))
        arrow.tintColor = foreground
        arrow.contentMode = .center
        arrow.isUserInteractionEnabled = false
        addSubview(arrow)
        isAccessibilityElement = true
        accessibilityLabel = "보내기"
        accessibilityTraits = .button
        accessibilityIdentifier = "oneline-glass-send"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        aura.frame = bounds
        arrow.frame = bounds
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.15) { self.arrow.alpha = self.isHighlighted ? 0.5 : 1 } }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -5, dy: -5).contains(point)
    }
}

private final class GlassReplyView: UIView {
    let titleLabel = UILabel()
    let bodyLabel = UILabel()
    let closeButton = UIControl()
    private let closeIcon = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 13, weight: .bold)
        titleLabel.textColor = .label
        titleLabel.lineBreakMode = .byTruncatingTail
        bodyLabel.font = .systemFont(ofSize: 12, weight: .regular)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.lineBreakMode = .byTruncatingTail
        closeButton.backgroundColor = UIColor.label.withAlphaComponent(0.1)
        closeButton.isAccessibilityElement = true
        closeButton.accessibilityLabel = "답장 취소"
        closeButton.accessibilityTraits = .button
        closeButton.accessibilityIdentifier = "oneline-glass-composer.reply.cancel"
        closeIcon.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold))
        closeIcon.tintColor = .label
        closeIcon.contentMode = .center
        closeIcon.isUserInteractionEnabled = false
        closeButton.addSubview(closeIcon)
        [titleLabel, bodyLabel, closeButton].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        closeButton.frame = CGRect(x: w - 11 - 28, y: 16, width: 28, height: 28)
        closeButton.layer.cornerRadius = 14
        closeIcon.frame = closeButton.bounds
        let textW = max(0, closeButton.frame.minX - 8 - 16)
        titleLabel.frame = CGRect(x: 16, y: 13, width: textW, height: 17)
        bodyLabel.frame = CGRect(x: 16, y: 31, width: textW, height: 15)
    }

}

/// 키보드 위 도구줄(inputAccessoryView) — 유리 칩 가로 줄. 누르면 지금 글과 함께 tap.
final class GlassAccessoryBar: UIView {
    private let scroll = UIScrollView()
    private var chips: [GlassGroupView] = []
    private(set) var buttons: [GlassButtonSpec] = []
    var onTap: ((GlassButtonSpec) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: frame.width, height: 50))
        autoresizingMask = .flexibleWidth
        backgroundColor = .clear
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.clipsToBounds = false
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 50) }

    func configure(_ next: [GlassButtonSpec]) {
        guard next != buttons else { return }
        buttons = next
        chips.forEach { $0.removeFromSuperview() }
        chips = next.map { spec in
            let chip = GlassGroupView(style: .chip)
            chip.configure([spec], animated: false)
            chip.setShown(true, animated: false)
            chip.onTap = { [weak self] spec in self?.onTap?(spec) }
            scroll.addSubview(chip)
            return chip
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds.inset(by: UIEdgeInsets(top: 0, left: safeAreaInsets.left, bottom: 0, right: safeAreaInsets.right))
        var x: CGFloat = 12
        for chip in chips {
            let s = chip.preferredSize
            chip.frame = CGRect(x: x, y: (bounds.height - s.height) / 2 - 2, width: s.width, height: s.height)
            x += s.width + 8
        }
        scroll.contentSize = CGSize(width: x + 4, height: bounds.height)
    }
}

/// 입력창 글칸. Enter = 보내기 판(composer.returnKey 'send')에서만 하드웨어 키보드 Shift+Return 을 가로채 줄바꿈으로 —
/// 웹 composerKeys(enterSendsNow: shiftKey 면 안 보냄)와 같게. 그냥 Return 은 위임자(shouldChangeTextIn "\n")가 보내기로 바꾼다.
final class GlassComposerTextView: UITextView {
    var onShiftReturn: (() -> Void)?
    private lazy var shiftReturn: UIKeyCommand = {
        let command = UIKeyCommand(input: "\r", modifierFlags: .shift, action: #selector(shiftReturnPressed))
        command.wantsPriorityOverSystemBehavior = true
        return command
    }()

    override var keyCommands: [UIKeyCommand]? {
        guard onShiftReturn != nil else { return super.keyCommands }
        return (super.keyCommands ?? []) + [shiftReturn]
    }

    @objc private func shiftReturnPressed() { onShiftReturn?() }
}

/// 입력 글자 그라데이션(composer.textGlow — 빌드 38+). 웹 Composer '.k-cmd-glow' 와 같은 띠·속도.
/// 진짜 글칸(UITextView)은 건드리지 않는다(한글 조합 중 글 속성을 바꾸면 조합이 깨질 수 있다) — 같은 글·같은 배치의
/// 거울 글칸을 마스크로 쓴 그라데이션 판을 글칸 위에 겹친다. 커서·조합 밑줄·선택은 아래 진짜 글칸이 그대로 그린다.
/// 흐르는 그라데이션 판(명령 글 · 보내기 단추 · 입력창 테두리 공통) — 같은 띠(파랑→보라→분홍)를 period 마다 되풀이해 깔고
/// 한 바퀴에 띠 한 장만큼 오른쪽으로 옮긴다(이음매 없음). 모양은 이 뷰의 mask·모서리로 자른다(안의 띠만 움직인다).
final class GlassFlowView: UIView {
    static let stops: [(UInt32, CGFloat)] = [(0x3B82F6, 0), (0x629EF8, 0.18), (0xA78BFA, 0.38), (0xEC4899, 0.5), (0xA78BFA, 0.62), (0x629EF8, 0.82), (0x3B82F6, 1)]
    private static let animationKey = "oneline.flow"
    let period: CGFloat
    let duration: CFTimeInterval
    private let gradient = CAGradientLayer()
    private var tiles = 0

    init(period: CGFloat, duration: CFTimeInterval = 1.8) {
        self.period = period
        self.duration = duration
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer.addSublayer(gradient)
        isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setFlowing(_ on: Bool) {
        guard isHidden == on else { return }
        isHidden = !on
        restart()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let need = Int(ceil((bounds.width + period) / period)) + 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = CGRect(x: -period, y: 0, width: CGFloat(need) * period, height: bounds.height)
        if need != tiles {
            tiles = need
            var colors: [CGColor] = []
            var locations: [NSNumber] = []
            for k in 0..<need {
                for (hex, at) in Self.stops {
                    colors.append(UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1).cgColor)
                    locations.append(NSNumber(value: Double((CGFloat(k) + at) / CGFloat(need))))
                }
            }
            gradient.colors = colors
            gradient.locations = locations
        }
        CATransaction.commit()
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    @objc func restart() {
        guard window != nil, !isHidden else { gradient.removeAnimation(forKey: Self.animationKey); return }
        guard gradient.animation(forKey: Self.animationKey) == nil else { return }
        let move = CABasicAnimation(keyPath: "transform.translation.x")
        move.fromValue = 0
        move.toValue = period
        move.duration = duration
        move.repeatCount = .infinity
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        move.isRemovedOnCompletion = false
        gradient.add(move, forKey: Self.animationKey)
    }
}

final class GlassTextGlowView: UIView {
    /// 띠 한 장 폭(웹 200px) · 한 바퀴 1.8초(웹 kCmdGlow)
    static let period: CGFloat = 200
    static let duration: CFTimeInterval = 1.8
    private static let stops: [(UInt32, CGFloat)] = [(0x3B82F6, 0), (0x629EF8, 0.18), (0xA78BFA, 0.38), (0xEC4899, 0.5), (0xA78BFA, 0.62), (0x629EF8, 0.82), (0x3B82F6, 1)]
    private static let animationKey = "oneline.textGlow"

    let mirror = UITextView()
    private let gradient = CAGradientLayer()
    private var tiles = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer.addSublayer(gradient)
        mirror.backgroundColor = .clear
        mirror.isEditable = false
        mirror.isSelectable = false
        mirror.isUserInteractionEnabled = false
        mirror.showsVerticalScrollIndicator = false
        mirror.showsHorizontalScrollIndicator = false
        mask = mirror
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 진짜 글칸과 같은 글·배치·스크롤로 거울을 맞춘다.
    func sync(with source: UITextView) {
        mirror.font = source.font
        mirror.textContainerInset = source.textContainerInset
        mirror.textContainer.lineFragmentPadding = source.textContainer.lineFragmentPadding
        mirror.isScrollEnabled = source.isScrollEnabled
        let text = NSMutableAttributedString(attributedString: source.attributedText ?? NSAttributedString())
        let all = NSRange(location: 0, length: text.length)
        text.addAttribute(.foregroundColor, value: UIColor.black, range: all)
        text.removeAttribute(.backgroundColor, range: all)
        mirror.attributedText = text
        mirror.frame = bounds
        mirror.contentOffset = source.contentOffset
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        mirror.frame = bounds
        let need = Int(ceil((bounds.width + Self.period) / Self.period)) + 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = CGRect(x: -Self.period, y: 0, width: CGFloat(need) * Self.period, height: bounds.height)
        if need != tiles {
            tiles = need
            var colors: [CGColor] = []
            var locations: [NSNumber] = []
            for k in 0..<need {
                for (hex, at) in Self.stops {
                    colors.append(UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1).cgColor)
                    locations.append(NSNumber(value: Double((CGFloat(k) + at) / CGFloat(need))))
                }
            }
            gradient.colors = colors
            gradient.locations = locations
        }
        CATransaction.commit()
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    /// 띠 한 장만큼 오른쪽으로 옮기기를 끝없이(이음매 없음). 앱이 뒤로 갔다 오면 Core Animation 이 지운 걸 다시 건다.
    /// 움직임 줄이기 설정과 상관없이 흐른다(261128 사장 "명령어는 그라데이션이 글자에 움직이게" — 글자 안 색만 옮겨 가는 작은 움직임).
    @objc func restart() {
        guard window != nil, !isHidden else { gradient.removeAnimation(forKey: Self.animationKey); return }
        guard gradient.animation(forKey: Self.animationKey) == nil else { return }
        let move = CABasicAnimation(keyPath: "transform.translation.x")
        move.fromValue = 0
        move.toValue = Self.period
        move.duration = Self.duration
        move.repeatCount = .infinity
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        move.isRemovedOnCompletion = false
        gradient.add(move, forKey: Self.animationKey)
    }

    func stop() { gradient.removeAnimation(forKey: Self.animationKey) }
}

/// 입력창 = 유리 한 장(48pt 알약, 답장 중이면 위칸이 자라는 둥근 네모) 안에 + · 글칸(1~5줄) · ☺ # → 글이 있으면 마지막 칸이 노란 보내기로.
/// composer.returnKey 'send'(빌드 32+) = 키보드 단추 '보내기' · Return = 보내기 단추와 같은 send(줄바꿈 안 넣음) · 여러 줄 붙여넣기·Shift+Return 은 줄바꿈 그대로.
// MARK: - '#' 떠 있는 유리 알약(composer.board · 빌드 43)

/// 누르는 동안 알약 전체가 살짝 작아진다(글·유리 같이)
private final class GlassPressControl: UIControl {
    var onHighlight: ((Bool) -> Void)?
    override var isHighlighted: Bool {
        didSet { if oldValue != isHighlighted { onHighlight?(isHighlighted) } }
    }
}

/// 알약 하나 = 유리 한 장(r20 — 한 줄이면 알약, 길면 여러 줄 둥근 네모) · 글 16 medium **전체**(줄바꿈) + 올린 사람 14(옅게 · 내 것 파랑).
/// 크롬 hitTest 는 GlassHitTarget 만 받는다 → 알약 바깥 빈 곳은 웹(딤 — 누르면 # 닫기)으로 흘러간다.
private final class GlassHashPillView: UIView, GlassHitTarget {
    static let minHeight: CGFloat = 40
    static let padX: CGFloat = 16
    static let padY: CGFloat = 9
    static let textFont = UIFont.systemFont(ofSize: 16, weight: .medium)
    static let subFont = UIFont.systemFont(ofSize: 14, weight: .regular)
    static let emptyFont = UIFont.systemFont(ofSize: 15, weight: .regular)

    let surface = GlassSurface(interactive: true)
    private let control = GlassPressControl()
    private let label = UILabel()
    private(set) var chip: GlassBoardChip?
    /// 사라지는 중(판에서 빠짐) — 늦게 도는 나타남 애니메이션이 되살리지 않게
    var isLeaving = false
    var onTap: ((String) -> Void)?

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        surface.shape = .rounded(20)
        addSubview(surface)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.lineBreakStrategy = .hangulWordPriority
        label.isUserInteractionEnabled = false
        control.addSubview(label)
        control.isAccessibilityElement = true
        control.accessibilityTraits = .button
        control.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        control.onHighlight = { [weak self] on in
            guard let self, !self.isLeaving else { return }
            glassAnimate(true, duration: 0.18, damping: 0.8, { self.transform = on ? CGAffineTransform(scaleX: 0.95, y: 0.95) : .identity })
        }
        surface.contentView.addSubview(control)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func apply(chip next: GlassBoardChip) {
        chip = next
        let text = NSMutableAttributedString(string: next.text, attributes: [.font: Self.textFont, .foregroundColor: UIColor.label])
        if let sub = next.sub {
            // 이름은 줄 끝에서 쪼개지지 않게(웹 white-space:nowrap)
            text.append(NSAttributedString(string: "  " + sub.replacingOccurrences(of: " ", with: "\u{00A0}"),
                                           attributes: [.font: Self.subFont, .foregroundColor: next.isMine ? UIColor.systemBlue : UIColor.secondaryLabel]))
        }
        label.attributedText = text
        control.isEnabled = true
        control.accessibilityLabel = [next.text, next.sub].compactMap { $0 }.joined(separator: ", ")
        control.accessibilityIdentifier = "oneline-glass-\(GlassBoardSpec.tapPrefix)\(next.id)"
        setNeedsLayout()
    }

    /// 요청이 없을 때 한 줄(누를 수 없음 — 그래도 유리 위라 손가락은 삼킨다)
    func apply(empty text: String) {
        chip = nil
        label.attributedText = NSAttributedString(string: text, attributes: [.font: Self.emptyFont, .foregroundColor: UIColor.secondaryLabel])
        control.isEnabled = false
        control.accessibilityLabel = text
        control.accessibilityIdentifier = nil
        setNeedsLayout()
    }

    /// 판 폭(maxWidth) 안에서 글 전체가 들어가는 크기 — 넘치면 줄을 늘린다(자르지 않음)
    func fit(maxWidth: CGFloat) -> CGSize {
        let inner = max(20, maxWidth - Self.padX * 2)
        let t = label.sizeThatFits(CGSize(width: inner, height: .greatestFiniteMagnitude))
        return CGSize(width: min(maxWidth, ceil(min(t.width, inner)) + Self.padX * 2),
                      height: max(Self.minHeight, ceil(t.height) + Self.padY * 2))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        control.frame = bounds
        label.frame = CGRect(x: Self.padX, y: 0, width: max(0, bounds.width - Self.padX * 2), height: bounds.height)
    }

    @objc private func tapped() {
        guard let chip, !isLeaving else { return }
        GlassHaptics.selection()
        onTap?(chip.id)
    }
}

/// '#' 초이스 요청 알약 줄(빌드 43, 261201 사장 "샵 누르면 채팅방 전체에 딤 · 위에 초이스 글들이 촤라락 · iOS 는 글래스 알약 · 1줄 말고 전체 글").
/// 입력창 바로 위부터 위로 쌓인다(위에서 아래 = 쓴 순서, 맨 아래 = 최근) · 넘치면 스크롤(맨 아래 붙음) · 열 때 입력창 가까운 아래부터 0.04초씩 차례로 맺힌다.
/// 딤(그라데이션)은 웹이 그린다. 웹 GoltaChoiceChips 와 같은 크기(최소 40 · 좌우 16 · 사이 8 · r20 · 폭 최대 88%·460).
final class GlassHashPillsView: UIView {
    private static let gap: CGFloat = 8
    private static let maxPillWidth: CGFloat = 460
    /// 칸은 입력창보다 좌우 16·아래 10 넓다 — 유리 그림자가 스크롤 칸 가장자리에 잘려 세로 줄로 보이지 않게(알약 자리는 inset 안)
    static let bleed = UIEdgeInsets(top: 0, left: 16, bottom: 10, right: 16)
    private static let inset = UIEdgeInsets(top: 8, left: bleed.left, bottom: bleed.bottom, right: bleed.right)

    private let scroll = UIScrollView()
    private var pills: [GlassHashPillView] = []
    private var emptyPill: GlassHashPillView?
    private(set) var spec: GlassBoardSpec?
    private var generation = 0
    private var dimmed = false
    private var layoutWidth: CGFloat = -1
    var onTap: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        scroll.backgroundColor = .clear
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceVertical = false
        scroll.delaysContentTouches = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.clipsToBounds = true
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var shown: [GlassHashPillView] { pills.isEmpty ? (emptyPill.map { [$0] } ?? []) : pills }

    /// nil = 닫힘(알약이 흐려지며 빠진다). 열려 있는 동안 바뀐 것만: 같은 id 는 그대로 · 새 알약은 바로 맺힘 · 빠진 알약은 흐려짐
    func configure(_ next: GlassBoardSpec?, animated: Bool) {
        guard next != spec else { return }
        guard let next else { close(animated: animated); return }
        let opening = spec == nil
        if opening {
            // 닫히던 알약이 남아 있으면 바로 치우고 처음부터
            generation += 1
            scroll.subviews.compactMap { $0 as? GlassHashPillView }.forEach { $0.removeFromSuperview() }
            pills = []
            emptyPill = nil
        }
        spec = next
        let old = Dictionary(pills.compactMap { p in p.chip.map { ($0.id, p) } }, uniquingKeysWith: { a, _ in a })
        let keep = Set(next.items.map(\.id))
        pills.filter { !keep.contains($0.chip?.id ?? "") }.forEach { dismiss($0, animated: animated) }
        var fresh: [GlassHashPillView] = []
        pills = next.items.map { item in
            if let p = old[item.id] {
                if p.chip != item { p.apply(chip: item) }
                return p
            }
            let p = makePill()
            p.apply(chip: item)
            fresh.append(p)
            return p
        }
        if next.items.isEmpty, let e = next.empty {
            if emptyPill == nil { let p = makePill(); emptyPill = p; fresh.append(p) }
            emptyPill?.apply(empty: e)
        } else if let e = emptyPill {
            dismiss(e, animated: animated)
            emptyPill = nil
        }
        // 있던 알약은 (밖 애니메이션 안이면) 새 자리로 미끄러지고, 새 알약은 제자리에 바로 놓인다
        if animated && !opening && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) { self.layoutPills(pin: false) }
        } else {
            layoutPills(pin: opening)
        }
        let order = shown
        for p in fresh {
            let fromBottom = order.count - 1 - (order.firstIndex(of: p) ?? 0)
            appear(p, delay: opening ? 0.04 + Double(min(fromBottom, 14)) * 0.04 : 0, animated: animated)
        }
    }

    func setDimmed(_ on: Bool, animated: Bool) {
        guard on != dimmed else { return }
        dimmed = on
        shown.forEach { $0.surface.setDimmed(on, animated: animated) }
    }

    private func makePill() -> GlassHashPillView {
        let p = GlassHashPillView()
        p.onTap = { [weak self] id in self?.onTap?(id) }
        p.surface.setDimmed(dimmed, animated: false)
        scroll.addSubview(p)
        return p
    }

    private func close(animated: Bool) {
        generation += 1
        spec = nil
        (pills + (emptyPill.map { [$0] } ?? [])).forEach { dismiss($0, animated: animated) }
        pills = []
        emptyPill = nil
    }

    /// 맺힘 — 아래 왼쪽 모서리를 축으로 작게(0.82)·16 아래에서 튀어 오르며 유리가 맺힌다(웹 gccIn 과 같은 모양)
    private func appear(_ p: GlassHashPillView, delay: TimeInterval, animated: Bool) {
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            p.surface.setMaterialized(true, animated: false)
            return
        }
        let s = p.bounds.size, k: CGFloat = 0.82
        UIView.performWithoutAnimation {
            p.transform = CGAffineTransform(translationX: -(1 - k) * s.width / 2, y: 16 + (1 - k) * s.height / 2).scaledBy(x: k, y: k)
        }
        let gen = generation
        let run = { [weak self, weak p] in
            guard let self, let p, self.generation == gen, !p.isLeaving, p.superview != nil else { return }
            p.surface.setMaterialized(true, animated: true)
            UIView.animate(withDuration: 0.46, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) { p.transform = .identity }
        }
        if delay > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: run) } else { run() }
    }

    private func dismiss(_ p: GlassHashPillView, animated: Bool) {
        p.isLeaving = true
        p.isUserInteractionEnabled = false
        let motion = animated && !UIAccessibility.isReduceMotionEnabled
        p.surface.setMaterialized(false, animated: motion)
        if motion {
            UIView.animate(withDuration: 0.24, delay: 0, options: [.beginFromCurrentState]) {
                p.transform = CGAffineTransform(translationX: 0, y: 6).scaledBy(x: 0.92, y: 0.92)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak p] in p?.removeFromSuperview() }
        } else {
            p.removeFromSuperview()
        }
    }

    /// 자리 — 아래(입력창 쪽)부터 위로 쌓는다. 내용이 칸보다 짧으면 아래에 붙고, 길면 스크롤(pin = 맨 아래로)
    private func layoutPills(pin: Bool) {
        let W = bounds.width, H = bounds.height
        layoutWidth = W
        guard W > 0, H > 0 else { return }
        let wasAtBottom = scroll.contentOffset.y >= scroll.contentSize.height - scroll.bounds.height - 4
        scroll.frame = bounds
        let views = shown
        let pad = Self.inset
        let room = max(40, W - pad.left - pad.right)
        let maxW = min(Self.maxPillWidth, floor(room * 0.88))
        let sizes = views.map { $0.fit(maxWidth: maxW) }
        let total = sizes.reduce(0) { $0 + $1.height } + Self.gap * CGFloat(max(0, sizes.count - 1)) + pad.top + pad.bottom
        let contentH = max(H, ceil(total))
        var y = contentH - pad.bottom
        for (view, size) in zip(views, sizes).reversed() {
            y -= size.height
            let mid = CGPoint(x: pad.left + size.width / 2, y: y + size.height / 2)
            if view.bounds.size == .zero {
                UIView.performWithoutAnimation {
                    view.bounds = CGRect(origin: .zero, size: size)
                    view.center = mid
                    view.layoutIfNeeded()
                }
            } else {
                // 변형(맺힘·누름) 중이어도 자리는 bounds·center 로
                view.bounds = CGRect(origin: .zero, size: size)
                view.center = mid
            }
            y -= Self.gap
        }
        scroll.contentSize = CGSize(width: W, height: contentH)
        if pin || wasAtBottom { scroll.contentOffset = CGPoint(x: 0, y: contentH - H) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if scroll.frame != bounds || layoutWidth != bounds.width { layoutPills(pin: false) }
    }
}

final class GlassComposerView: UIView, GlassHitTarget, UITextViewDelegate, UIGestureRecognizerDelegate {
    static let rowHeight: CGFloat = 48
    static let replyHeight: CGFloat = 52
    static let font = UIFont.systemFont(ofSize: 16)
    // 안쪽 동그라미 = 카톡 실측 32pt(3배 화면 96px) · 48 줄 가운데
    private static let inner: CGFloat = 32
    private static let innerInset: CGFloat = 8
    private static let innerGap: CGFloat = 6
    private static let maxLength = 20_000

    let surface = GlassSurface(interactive: false)
    let textView = GlassComposerTextView()
    let accessoryBar = GlassAccessoryBar(frame: .zero)
    private let placeholderLabel = UILabel()
    /// 투입 명령 글자 그라데이션(composer.textGlow) — 글칸 위에 겹친다. 꺼져 있으면 숨김.
    private let glowView = GlassTextGlowView()
    /// 투입 명령이면 유리 안쪽 가장자리에서 빛이 은은하게 번지며 숨 쉰다(빌드 39 — 38 의 테두리 선 대신) · 글·단추 밑
    private let breathView = GlassBreathView()
    /// 자주 쓰는 말 판(composer.phrases) — 처음 열 때 만든다
    private var phrasePanelStorage: GlassPhrasePanelView?
    private(set) var phrasesOpen = false
    /// 판이 마지막으로 넣은 글 — 지금 글이 그대로면 다음 줄은 바꿔 넣는다(웹 placePhrase 와 같게)
    private var panelText: String?
    /// 마지막으로 본 글자판 높이(입력 도구줄 빼고) — 판을 같은 높이로
    private var keyboardHeight: CGFloat = 0
    static let phraseButtonID = "composer.emoji"
    private let replyView = GlassReplyView()
    private let sendButton = GlassSendButton()
    /// 아래 단추 줄(+ · ☺ # · 보내기) — 입력창 아래 끝에 붙은 높이 48 칸. 답장 시작·끝처럼 입력창 높이가 같이 바뀌어도
    /// 새로 만든 단추는 이 칸 안에 제자리로 놓이고 칸이 입력창과 함께 움직이므로 화면에서 미끄러지지 않는다.
    private let buttonRow = GlassPassThroughView()
    private var leadingSegment: GlassSegment?
    private var trailingSegments: [GlassSegment] = []
    private(set) var spec: GlassComposerSpec?
    private(set) var isShown = false
    private var showsSend = false
    private var textDebounce: DispatchWorkItem?
    private var insertingNewline = false   // Shift+Return 줄바꿈을 넣는 중(위임자가 보내기로 바꾸지 않게)
    private var lastSendAt: CFTimeInterval = -1   // 보내기 0.25초 안 겹침 막기(Return 바로 뒤 보내기 단추 등)
    static let sendDebounce: CFTimeInterval = 0.25

    var onTap: ((String, Bool) -> Void)?     // id, 지금 글을 같이 보낼지
    var onSend: ((String) -> Void)?
    var onText: ((String) -> Void)?
    var onFocus: ((Bool) -> Void)?
    var onNeedsLayout: ((Bool) -> Void)?     // animated
    var onPhraseAdd: ((String) -> Void)?
    var onPhraseRemove: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        surface.shape = .rounded(24)
        addSubview(surface)
        surface.contentView.addSubview(breathView)

        replyView.isHidden = true
        replyView.closeButton.addTarget(self, action: #selector(replyCancel), for: .touchUpInside)
        surface.contentView.addSubview(replyView)

        textView.font = Self.font
        textView.textColor = .label
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 14.5, left: 0, bottom: 14.5, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.isScrollEnabled = false
        textView.showsVerticalScrollIndicator = false
        textView.delegate = self
        textView.accessibilityIdentifier = "oneline-glass-composer.text"
        textView.returnKeyType = .default
        surface.contentView.addSubview(textView)
        let textTap = UITapGestureRecognizer(target: self, action: #selector(textTapped))
        textTap.cancelsTouchesInView = false
        textTap.delegate = self
        textView.addGestureRecognizer(textTap)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardFrame(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        glowView.isHidden = true
        surface.contentView.addSubview(glowView)

        placeholderLabel.font = Self.font
        placeholderLabel.textColor = .placeholderText
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.isAccessibilityElement = false
        surface.contentView.addSubview(placeholderLabel)

        buttonRow.backgroundColor = .clear
        surface.contentView.addSubview(buttonRow)
        sendButton.alpha = 0
        sendButton.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        sendButton.isUserInteractionEnabled = false
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        buttonRow.addSubview(sendButton)

        accessoryBar.onTap = { [weak self] spec in
            self?.commitMarkedText()
            self?.onTap?(spec.id, true)
        }
        isHidden = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var text: String { textView.text ?? "" }

    /// 한글 조합 중인 글자를 확정 — 안 하면 보낸 뒤 비운 칸에 마지막 글자가 되살아난다(IME 조합 상태).
    func commitMarkedText() {
        if textView.markedTextRange != nil { textView.unmarkText() }
    }

    private func scrollToCaret() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.textView.isScrollEnabled else { return }
            let end = NSRange(location: (self.textView.text as NSString? ?? "").length, length: 0)
            self.textView.selectedRange = end
            self.textView.scrollRangeToVisible(end)
        }
    }

    var isTyping: Bool { textView.isFirstResponder }
    private var isLocked: Bool { spec?.isLocked ?? false }
    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: 설정

    func configure(_ next: GlassComposerSpec, dark: Bool, animated: Bool) {
        let previous = spec
        spec = next
        textView.keyboardAppearance = dark ? .dark : .light
        accessoryBar.overrideUserInterfaceStyle = dark ? .dark : .light
        // 웹 '#' 모드(골타 초이스 요청판 · 261201 카톡 '#' 녹화): 자리 글이 '메시지 입력' ↔ '# 초이스 입력' 으로 겹쳐 바뀐다
        let morph = animated && previous != nil && !UIAccessibility.isReduceMotionEnabled
        if morph, placeholderLabel.text != next.placeholder, !placeholderLabel.isHidden {
            UIView.transition(with: placeholderLabel, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: { self.placeholderLabel.text = next.placeholder })
        } else {
            placeholderLabel.text = next.placeholder
        }
        textView.accessibilityLabel = next.placeholder

        if previous?.leading != next.leading {
            let old = leadingSegment
            leadingSegment = next.leading.map { makeInner($0) }
            // 다른 단추로 바뀌면(+ ↔ ✕ composer.hash.close) 같은 자리에서 45° 돌며 바뀐다 — 옛 것은 돌며 사라지고 새 것은 -45° 에서 돌아 들어온다.
            // 같은 단추(id)의 모양만 바뀌면 예전처럼 바로
            if morph, let old, let new = leadingSegment, old.spec.id != new.spec.id, old.bounds.size != .zero {
                UIView.performWithoutAnimation {
                    new.bounds = old.bounds
                    new.center = old.center
                    new.layoutIfNeeded()
                }
                let spin = CGAffineTransform(rotationAngle: .pi / 4)
                new.alpha = 0
                new.transform = spin.inverted()
                glassAnimate(true, duration: 0.36, damping: 0.8, {
                    old.alpha = 0
                    old.transform = spin
                    new.alpha = 1
                    new.transform = .identity
                }, completion: { _ in old.removeFromSuperview() })
            } else {
                old?.removeFromSuperview()
            }
        }
        if previous?.trailing != next.trailing {
            let oldSegs = trailingSegments
            let oldIDs = Set(oldSegs.map { $0.spec.id })
            trailingSegments = (next.trailing ?? []).map { makeInner($0) }
            let newIDs = Set(trailingSegments.map { $0.spec.id })
            // 보내기가 이미 떠 있으면 새 마지막 칸은 숨긴 채로 시작
            if showsSend, let last = trailingSegments.last {
                last.alpha = 0
                last.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                last.isUserInteractionEnabled = false
            }
            // 빠지는 단추(# 모드에서 오른쪽 # 등)는 작아지며 사라지고, 새로 생긴 단추는 작게에서 커진다. 같은 id 는 예전처럼 바로 바뀜
            let gone = morph ? oldSegs.filter { !newIDs.contains($0.spec.id) && $0.alpha > 0 } : []
            oldSegs.filter { !gone.contains($0) }.forEach { $0.removeFromSuperview() }
            let fresh = morph ? trailingSegments.filter { !oldIDs.contains($0.spec.id) && $0.alpha > 0 } : []
            fresh.forEach { $0.alpha = 0; $0.transform = CGAffineTransform(scaleX: 0.5, y: 0.5) }
            if !gone.isEmpty || !fresh.isEmpty {
                glassAnimate(true, duration: 0.3, damping: 0.78, {
                    gone.forEach { $0.alpha = 0; $0.transform = CGAffineTransform(scaleX: 0.5, y: 0.5) }
                    fresh.forEach { $0.alpha = $0.spec.isEnabled == false ? 0.4 : 1; $0.transform = .identity }
                }, completion: { _ in gone.forEach { $0.removeFromSuperview() } })
            }
            buttonRow.bringSubviewToFront(sendButton)
        }
        sendButton.fill = GlassColor.parse(next.sendTint) ?? UIColor(red: 0xFE / 255, green: 0xE5 / 255, blue: 0, alpha: 1)
        sendButton.foreground = GlassColor.parse(next.sendForeground) ?? (isLight(sendButton.fill) ? .black : .white)

        if let reply = next.reply {
            replyView.titleLabel.text = reply.title
            replyView.bodyLabel.text = reply.body.replacingOccurrences(of: "\n", with: " ")
        }
        let replyChanged = (previous?.reply == nil) != (next.reply == nil)
        replyView.isHidden = next.reply == nil

        // '#' 알약(composer.board)은 입력창이 아니라 크롬이 입력창 위에 떠 있는 유리 알약 줄로 그린다(빌드 43 · GlassHashPillsView) — 입력창은 안 커진다

        let accessory = next.accessory ?? []
        accessoryBar.configure(accessory)
        let wantAccessory: UIView? = accessory.isEmpty ? nil : accessoryBar
        var reloadKeyboard = false
        if textView.inputAccessoryView !== wantAccessory {
            textView.inputAccessoryView = wantAccessory
            reloadKeyboard = true
        }
        // Enter = 보내기 판: 키보드 단추 '보내기'(빈 칸이면 흐림) + Shift+Return 줄바꿈. 아니면 평소 줄바꿈 단추.
        let wantReturn: UIReturnKeyType = next.returnSends ? .send : .default
        if textView.returnKeyType != wantReturn {
            textView.returnKeyType = wantReturn
            textView.enablesReturnKeyAutomatically = next.returnSends
            reloadKeyboard = true
        }
        textView.onShiftReturn = next.returnSends ? { [weak self] in self?.insertNewline() } : nil
        if reloadKeyboard && textView.isFirstResponder { textView.reloadInputViews() }

        textView.isEditable = !next.isLocked
        textView.isHidden = next.isLocked
        if next.isLocked && textView.isFirstResponder { textView.resignFirstResponder() }
        leadingSegment?.isHidden = next.isLocked
        trailingSegments.forEach { $0.isHidden = next.isLocked }

        updateState(animated: animated && !replyChanged)
        updateGlow()
        if let panel = phrasePanelStorage {
            panel.overrideUserInterfaceStyle = dark ? .dark : .light
            if previous?.phrases != next.phrases { panel.update(next.phrases?.groups ?? []) }
        }
        if phrasesOpen && (next.phrases == nil || next.isLocked) { setPhrasesOpen(false) }
        refreshPhraseButton()
        setNeedsLayout()
        onNeedsLayout?(animated)
    }

    private func makeInner(_ spec: GlassButtonSpec) -> GlassSegment {
        let seg = GlassSegment(spec: spec, style: .inner)
        seg.faintBackdrop = true
        seg.onTap = { [weak self] spec in
            guard let self else { return }
            // 자주 쓰는 말 판(빌드 39+) = 앱이 직접 연다(웹에 tap 안 보냄)
            if spec.id == Self.phraseButtonID, self.spec?.phrases != nil { self.setPhrasesOpen(!self.phrasesOpen); return }
            self.onTap?(spec.id, false)
        }
        buttonRow.addSubview(seg)
        buttonRow.bringSubviewToFront(sendButton)
        return seg
    }

    func setShown(_ shown: Bool, animated: Bool) {
        isUserInteractionEnabled = shown
        accessibilityElementsHidden = !shown
        if !shown && textView.isFirstResponder { textView.resignFirstResponder() }
        guard shown != isShown else { return }
        isShown = shown
        if shown { isHidden = false }
        surface.setMaterialized(shown, animated: animated)
        if !shown {
            let delay = animated && !UIAccessibility.isReduceMotionEnabled ? 0.38 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.isShown else { return }
                self.isHidden = true
            }
        }
    }

    // MARK: 글

    func setText(_ value: String, append: Bool) {
        textDebounce?.cancel()
        let next = append ? text + value : value
        commitMarkedText()
        textView.text = String(next.prefix(Self.maxLength))
        updateState(animated: true)
        onNeedsLayout?(true)
        scrollToCaret()
    }

    func reset() {
        textDebounce?.cancel()
        textView.text = ""
        updateState(animated: false)
    }

    func focus(_ on: Bool) {
        if on {
            guard isShown, !isLocked else { return }
            textView.becomeFirstResponder()
        } else if textView.isFirstResponder {
            textView.resignFirstResponder()
        }
    }

    /// 웹이 '투입 명령'이라고 알린 동안(composer.textGlow) 글자에 그라데이션 — 거울 글칸을 지금 글에 맞춘다.
    private func updateGlow() {
        let on = (spec?.glows ?? false) && !isLocked && !text.isEmpty
        // 보내기 단추 오로라·입력창 숨결은 뺐다(빌드 40, 261128 사장 "버튼 그라데이션이랑 인풋 그라데이션 없애줘") — 글자 그라데이션만
        breathView.setGlowing(false)
        sendButton.setFlowing(false)
        if glowView.isHidden == on {
            glowView.isHidden = !on
            if on { glowView.restart() } else { glowView.stop() }
        }
        guard on else { return }
        glowView.frame = textView.frame
        glowView.sync(with: textView)
    }

    private func updateState(animated: Bool) {
        updateGlow()
        placeholderLabel.isHidden = !text.isEmpty && !isLocked
        let send = hasText && !isLocked
        guard send != showsSend else { return }
        showsSend = send
        sendButton.isUserInteractionEnabled = send
        let last = trailingSegments.last
        last?.isUserInteractionEnabled = !send
        glassAnimate(animated, duration: 0.34, damping: 0.72, {
            self.sendButton.alpha = send ? 1 : 0
            self.sendButton.transform = send ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
            last?.alpha = send ? 0 : (last?.spec.isEnabled == false ? 0.4 : 1)
            last?.transform = send ? CGAffineTransform(scaleX: 0.5, y: 0.5) : .identity
        })
        if trailingSegments.isEmpty { setNeedsLayout(); onNeedsLayout?(animated) }
    }

    // MARK: 자리

    private var replyHeight: CGFloat { spec?.reply == nil ? 0 : Self.replyHeight }
    private var textX: CGFloat { (leadingSegment != nil && !isLocked) ? Self.innerInset + Self.inner + Self.innerGap : 16 }
    private var trailingSlots: Int { isLocked ? 0 : max(trailingSegments.count, showsSend ? 1 : 0) }
    private var trailingWidth: CGFloat {
        let n = CGFloat(trailingSlots)
        return n > 0 ? Self.innerInset + n * Self.inner + (n - 1) * Self.innerGap + 6 : 14
    }

    private var maxTextHeight: CGFloat { ceil(Self.font.lineHeight * 5 + 29) }

    private func textHeight(width: CGFloat) -> CGFloat {
        let w = max(20, width - textX - trailingWidth)
        let fit = textView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
        return min(maxTextHeight, max(Self.rowHeight, (fit - 0.5).rounded(.up)))
    }

    func preferredHeight(width: CGFloat) -> CGFloat {
        replyHeight + (isLocked ? Self.rowHeight : textHeight(width: width))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        breathView.frame = surface.contentView.bounds
        let w = bounds.width, h = bounds.height
        // 답장 칸 → 글칸 → 단추 줄(아래 끝)
        let top = replyHeight
        replyView.frame = CGRect(x: 0, y: 0, width: w, height: replyHeight)
        let tx = textX
        let textH = h - top
        textView.frame = CGRect(x: tx, y: top, width: max(20, w - tx - trailingWidth), height: textH)
        let fit = textView.sizeThatFits(CGSize(width: textView.bounds.width, height: .greatestFiniteMagnitude)).height
        let scroll = ceil(fit) > maxTextHeight + 0.5
        if textView.isScrollEnabled != scroll { textView.isScrollEnabled = scroll }
        updateGlow()
        placeholderLabel.frame = CGRect(x: isLocked ? 16 : tx, y: top, width: max(0, w - tx - trailingWidth), height: Self.rowHeight)

        glassPlace(buttonRow, CGRect(x: 0, y: h - Self.rowHeight, width: w, height: Self.rowHeight))
        let rowY = Self.rowHeight - Self.innerInset - Self.inner   // buttonRow 안 좌표
        if let leadingSegment {
            // + ↔ ✕ 도는 중이어도 자리는 돌기 전 모양으로 잡는다(frame 은 변형 없을 때만 믿을 수 있다)
            let t = leadingSegment.transform
            leadingSegment.transform = .identity
            glassPlace(leadingSegment, CGRect(x: Self.innerInset, y: rowY, width: Self.inner, height: Self.inner))
            leadingSegment.transform = t
        }
        var x = w - Self.innerInset - Self.inner
        for seg in trailingSegments.reversed() {
            let t = seg.transform
            seg.transform = .identity
            glassPlace(seg, CGRect(x: x, y: rowY, width: Self.inner, height: Self.inner))
            seg.transform = t
            x -= Self.inner + Self.innerGap
        }
        let st = sendButton.transform
        sendButton.transform = .identity
        glassPlace(sendButton, CGRect(x: w - Self.innerInset - Self.inner, y: rowY, width: Self.inner, height: Self.inner))
        sendButton.transform = st
        sendButton.isHidden = isLocked
    }

    // MARK: 동작

    @objc private func sendTapped() { sendNow(haptic: true) }

    /// 보내기 단추와 키보드 Return(Enter = 보내기 판)이 같이 쓰는 길 — send{text} → 칸 비움 → text{''}.
    /// Return 은 키보드가 이미 딸깍 소리·진동을 내므로 우리 햅틱은 단추에만.
    /// 앞 보내기에서 0.25초 안이면(Return 바로 뒤 단추 누름 · 반대 순서도) 안 보낸다 — 글은 칸에 그대로 남아 다시 누르면 간다.
    private func sendNow(haptic: Bool) {
        guard showsSend, hasText else { return }
        let now = CACurrentMediaTime()
        guard lastSendAt < 0 || now - lastSendAt >= Self.sendDebounce else { return }
        lastSendAt = now
        commitMarkedText()
        let value = text
        if haptic { GlassHaptics.send() }
        onSend?(value)
        reset()
        onText?("")
        onNeedsLayout?(true)
    }

    #if DEBUG
    var debugRowControls: [UIView] { [leadingSegment].compactMap { $0 } + trailingSegments + [sendButton] }
    #endif

    @objc private func replyCancel() {
        GlassHaptics.selection()
        onTap?("composer.reply.cancel", false)
    }

    #if DEBUG
    func debugSend() { sendTapped() }
    func debugReplyCancel() { replyCancel() }
    #endif

    func textViewDidChange(_ textView: UITextView) {
        updateState(animated: true)
        let height = preferredHeight(width: bounds.width)
        if abs(height - bounds.height) > 0.5 { onNeedsLayout?(true) }
        textDebounce?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.onText?(self.text)
        }
        textDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// Shift+Return(Enter = 보내기 판, 하드웨어 키보드) — 보내지 않고 줄바꿈 하나.
    private func insertNewline() {
        guard !isLocked, textView.isEditable, (textView.text as NSString? ?? "").length < Self.maxLength else { return }
        commitMarkedText()
        insertingNewline = true
        textView.insertText("\n")
        insertingNewline = false
    }

    #if DEBUG
    func debugShiftReturn() { insertNewline() }
    /// 시험대 'type' — 키보드처럼 위임자에게 먼저 묻고 넣는다(insertText 만 부르면 shouldChangeTextIn 을 안 거쳐 Return 판정을 못 본다).
    func debugKeyboardType(_ value: String) {
        if textView(textView, shouldChangeTextIn: textView.selectedRange, replacementText: value) { textView.insertText(value) }
    }
    var debugReturnKey: String { textView.returnKeyType == .send ? "send" : "default" }
    var debugShiftReturnArmed: Bool { textView.onShiftReturn != nil && (textView.keyCommands ?? []).contains { $0.input == "\r" && $0.modifierFlags == .shift } }
    #endif

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        // Enter = 보내기 판: 키보드 Return 한 번("\n" 한 글자)은 줄바꿈 대신 보내기 단추와 같은 send. 빈 칸이면 아무것도 안 함.
        // 여러 줄 붙여넣기(글 + 줄바꿈)·Shift+Return 은 그대로 들어간다.
        // 조합 중인 글자(한글 등 marked text)가 없으면 바로 — Return 누른 그때의 글을 보낸다(바로 뒤 글쇠가 섞이지 않게).
        // 조합 중이면 한 박자 뒤 — 키보드가 Return 처리(조합 글자 확정)를 끝낸 글을 보내고 칸을 비운다.
        if text == "\n", spec?.returnSends == true, !insertingNewline {
            if textView.markedTextRange == nil {
                sendNow(haptic: false)
            } else {
                DispatchQueue.main.async { [weak self] in self?.sendNow(haptic: false) }
            }
            return false
        }
        let current = textView.text as NSString? ?? ""
        return current.length - range.length + (text as NSString).length <= Self.maxLength || text.isEmpty
    }

    func textViewDidBeginEditing(_ textView: UITextView) { onFocus?(true) }
    func textViewDidEndEditing(_ textView: UITextView) {
        // 키보드가 내려가면 판도 닫는다(다음엔 글자판으로)
        if phrasesOpen {
            phrasesOpen = false
            textView.inputView = nil
            refreshPhraseButton()
        }
        onFocus?(false)
    }
    /// 여러 줄로 글칸이 스크롤되면 거울도 같이(그라데이션 글자가 진짜 글자 위에 그대로)
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === textView, !glowView.isHidden else { return }
        glowView.mirror.contentOffset = textView.contentOffset
    }

    // MARK: 자주 쓰는 말 판(composer.phrases · 빌드 39+)

    private var phrasePanel: GlassPhrasePanelView {
        if let p = phrasePanelStorage { return p }
        let p = GlassPhrasePanelView(height: panelHeight)
        p.overrideUserInterfaceStyle = textView.keyboardAppearance == .dark ? .dark : .light
        p.update(spec?.phrases?.groups ?? [])
        p.onPick = { [weak self] text in self?.insertPhrase(text) }
        p.onKeyboard = { [weak self] in self?.setPhrasesOpen(false) }
        p.onAdd = { [weak self] in self?.presentAddPhrase() }
        p.onRemove = { [weak self] text in
            GlassHaptics.selection()
            self?.onPhraseRemove?(text)
        }
        phrasePanelStorage = p
        return p
    }

    /// 판 높이 = 마지막 글자판 높이(없으면 기본) — 260~400
    private var panelHeight: CGFloat { min(400, max(260, keyboardHeight > 0 ? keyboardHeight : 336)) }

    @objc private func keyboardFrame(_ note: Notification) {
        guard textView.isFirstResponder, textView.inputView == nil,
              let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
              end.height > 120 else { return }
        keyboardHeight = end.height - (textView.inputAccessoryView?.bounds.height ?? 0)
    }

    /// 판 열기·닫기 — 글칸의 inputView 를 바꿔 키보드 자리에서 갈아 끼운다(이모지 판처럼)
    func setPhrasesOpen(_ open: Bool) {
        guard open != phrasesOpen else { return }
        if open { guard spec?.phrases != nil, isShown, !isLocked else { return } }
        phrasesOpen = open
        if open {
            let panel = phrasePanel
            panel.frame.size.height = panelHeight
            panel.update(spec?.phrases?.groups ?? [])
            textView.inputView = panel
        } else {
            textView.inputView = nil
        }
        if textView.isFirstResponder { textView.reloadInputViews() } else if open { textView.becomeFirstResponder() }
        refreshPhraseButton()
        GlassHaptics.selection()
    }

    /// 판이 열린 동안 핀 단추에 옅은 바탕(selected)
    private func refreshPhraseButton() {
        guard let i = trailingSegments.firstIndex(where: { $0.spec.id == Self.phraseButtonID }) else { return }
        let old = trailingSegments[i]
        guard old.spec.isSelected != phrasesOpen else { return }
        var next = old.spec
        next.selected = phrasesOpen
        let seg = makeInner(next)
        seg.frame = old.frame
        seg.alpha = old.alpha
        seg.transform = old.transform
        seg.isHidden = old.isHidden
        seg.isUserInteractionEnabled = old.isUserInteractionEnabled
        old.removeFromSuperview()
        trailingSegments[i] = seg
    }

    /// 판이 열린 채 글을 누르면 글자판으로(카톡 이모티콘 판처럼)
    @objc private func textTapped() { if phrasesOpen { setPhrasesOpen(false) } }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// 줄 누름 — 빈 칸이거나 판이 넣은 글 그대로면 바꿔 넣고, 직접 쓴 글이 있으면 다음 줄에(웹 placePhrase 와 같게)
    private func insertPhrase(_ phrase: String) {
        guard !isLocked else { return }
        commitMarkedText()
        let current = text
        let fromPanel = panelText != nil && current == panelText
        let blank = current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let trimmed = current.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        let next = String((blank || fromPanel ? phrase : trimmed + "\n" + phrase).prefix(Self.maxLength))
        textDebounce?.cancel()
        textView.text = next
        panelText = next
        updateState(animated: true)
        onNeedsLayout?(true)
        scrollToCaret()
        onText?(next)
        GlassHaptics.selection()
    }

    /// 머리 + — 네이티브 입력 알림창(지금 글을 미리 채움) → phraseAdd. 닫히면 판을 다시 연다.
    private func presentAddPhrase() {
        var host = window?.rootViewController
        while let next = host?.presentedViewController { host = next }
        guard let host else { return }
        let seed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        let alert = UIAlertController(title: "자주 쓰는 말 추가", message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = seed
            field.placeholder = "추가할 말"
            field.font = .systemFont(ofSize: 16)
            field.clearButtonMode = .whileEditing
            field.returnKeyType = .done
        }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { [weak self] _ in DispatchQueue.main.async { self?.setPhrasesOpen(true) } })
        alert.addAction(UIAlertAction(title: "추가", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let value = String((alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
            if !value.isEmpty {
                self.phrasePanel.insertCustom(value)
                self.onPhraseAdd?(value)
                GlassHaptics.send()
            }
            DispatchQueue.main.async { self.setPhrasesOpen(true) }
        })
        host.present(alert, animated: true)
    }
    #if DEBUG
    var debugRingShown: Bool { !breathView.isHidden }
    var debugPhrasesOpen: Bool { phrasesOpen }
    var debugPhraseGroups: Int { phrasePanelStorage?.groups.count ?? 0 }
    func debugPickPhrase(_ text: String) { insertPhrase(text) }
    var debugGlowShown: Bool { !glowView.isHidden }
    var debugGlowMirrorText: String { glowView.mirror.text ?? "" }
    #endif
}

// MARK: - 투입 명령 오로라 · 입력창 숨결 · 자주 쓰는 말 판(빌드 39)

private func auraColor(_ hex: UInt32, _ alpha: CGFloat = 1) -> UIColor {
    UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// 둥근 빛 한 덩어리(가운데 진하고 가장자리로 사라짐)
private func auraBlob(_ hex: UInt32, _ alpha: CGFloat) -> CAGradientLayer {
    let g = CAGradientLayer()
    g.type = .radial
    g.colors = [auraColor(hex, alpha).cgColor, auraColor(hex, alpha * 0.45).cgColor, auraColor(hex, 0).cgColor]
    g.locations = [0, 0.45, 1]
    g.startPoint = CGPoint(x: 0.5, y: 0.5)
    g.endPoint = CGPoint(x: 1, y: 1)
    return g
}

/// 보내기 단추 오로라(261128 사장 "그라데이션이 버튼에 일직선으로 들어가는데 어색 · 고급스럽게") — 파랑→보라 바탕 위에
/// 분홍·하늘·보라 빛 덩어리 셋이 천천히 돌고(큰 네모 판을 돌림) 위 왼쪽에 흰 윤기. 웹 Composer '.k-cmd-send' 와 같은 색.
final class GlassAuraView: UIView {
    private static let key = "oneline.aura"
    private let base = CAGradientLayer()
    private let spinner = CALayer()
    private let blobs = [auraBlob(0xEC4899, 0.95), auraBlob(0x7DD3FC, 0.95), auraBlob(0xA78BFA, 1)]
    private let sheen = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        layer.masksToBounds = true
        base.colors = [auraColor(0x3B82F6).cgColor, auraColor(0x7C6CF6).cgColor]
        base.startPoint = CGPoint(x: 0, y: 0)
        base.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(base)
        blobs.forEach { spinner.addSublayer($0) }
        layer.addSublayer(spinner)
        sheen.type = .radial
        sheen.colors = [UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0).cgColor]
        sheen.startPoint = CGPoint(x: 0.3, y: 0.18)
        sheen.endPoint = CGPoint(x: 0.95, y: 0.85)
        layer.addSublayer(sheen)
        isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setGlowing(_ on: Bool) {
        guard isHidden == on else { return }
        isHidden = !on
        restart()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = bounds.height / 2
        base.frame = bounds
        sheen.frame = bounds
        let side = max(bounds.width, bounds.height) * 1.9
        spinner.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        spinner.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let blob = side * 0.6
        let spots: [CGPoint] = [CGPoint(x: 0.3, y: 0.3), CGPoint(x: 0.72, y: 0.36), CGPoint(x: 0.48, y: 0.74)]
        for (layer, at) in zip(blobs, spots) {
            layer.frame = CGRect(x: at.x * side - blob / 2, y: at.y * side - blob / 2, width: blob, height: blob)
        }
        CATransaction.commit()
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    @objc func restart() {
        guard window != nil, !isHidden else { spinner.removeAnimation(forKey: Self.key); return }
        guard spinner.animation(forKey: Self.key) == nil else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = Double.pi * 2
        spin.duration = 4.6
        spin.repeatCount = .infinity
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        spin.isRemovedOnCompletion = false
        spinner.add(spin, forKey: Self.key)
    }
}

/// 입력창 숨결(261128 사장 "인풋도 리퀴드 글래스 형태에서 … 네이티브 형태로 · 지금은 보더로 되어있잖아") — 테두리 선 대신
/// 유리 안쪽 가장자리에서 은은하게 번지는 빛(분홍·보라·하늘 덩어리가 좌우로 천천히 오가고) + 빛 세기가 숨 쉬듯 오르내린다.
/// 유리 판 contentView 맨 아래(글·단추 밑)에 깐다. 웹 Composer '.k-cmd-ring' 과 같은 색·속도.
final class GlassBreathView: UIView {
    private static let moveKey = "oneline.breath.move"
    private static let breathKey = "oneline.breath"
    private let glow = UIView()
    private let base = CAGradientLayer()
    private let blobs = [auraBlob(0xEC4899, 0.9), auraBlob(0xA78BFA, 0.95), auraBlob(0x629EF8, 1)]
    private let edgeMask = CALayer()
    private var maskKey: CGSize = .zero
    private var movedFor: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        base.colors = [auraColor(0x629EF8, 0.55).cgColor, auraColor(0xA78BFA, 0.5).cgColor, auraColor(0x629EF8, 0.55).cgColor]
        base.startPoint = CGPoint(x: 0, y: 0.5)
        base.endPoint = CGPoint(x: 1, y: 0.5)
        glow.layer.addSublayer(base)
        blobs.forEach { glow.layer.addSublayer($0) }
        glow.layer.mask = edgeMask
        addSubview(glow)
        isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setGlowing(_ on: Bool) {
        guard isHidden == on else { return }
        isHidden = !on
        restart()
    }

    /// 안쪽 가장자리만 진하고 안으로 갈수록 사라지는 마스크(둥근 네모 밖을 그림자로 칠해 안쪽에 번지게)
    private static func edgeImage(size: CGSize, radius: CGFloat) -> CGImage? {
        guard size.width > 1, size.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        let rect = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
            path.addClip()
            let ring = UIBezierPath(rect: rect.insetBy(dx: -40, dy: -40))
            ring.append(path)
            ring.usesEvenOddFillRule = true
            ctx.cgContext.setShadow(offset: .zero, blur: 9, color: UIColor.black.cgColor)
            UIColor.black.setFill()
            ring.fill()
            ring.fill()
        }.cgImage
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = bounds
        base.frame = bounds
        edgeMask.frame = bounds
        let key = CGSize(width: size.width.rounded(), height: size.height.rounded())
        if key != maskKey {
            maskKey = key
            edgeMask.contents = Self.edgeImage(size: size, radius: min(24, size.height / 2))
        }
        let w = max(60, size.width * 0.55), h = max(60, size.height * 2.6)
        for (i, b) in blobs.enumerated() {
            b.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            b.position = CGPoint(x: size.width * [0.2, 0.5, 0.8][i], y: size.height / 2)
        }
        CATransaction.commit()
        if key != movedFor { movedFor = key; blobs.forEach { $0.removeAnimation(forKey: Self.moveKey) } }
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    @objc func restart() {
        guard window != nil, !isHidden, bounds.width > 1 else {
            blobs.forEach { $0.removeAnimation(forKey: Self.moveKey) }
            glow.layer.removeAnimation(forKey: Self.breathKey)
            return
        }
        let w = bounds.width
        let paths: [(CGFloat, CGFloat, CFTimeInterval)] = [(0.12, 0.78, 4.2), (0.85, 0.2, 5.4), (0.62, 0.1, 6.6)]
        for (b, path) in zip(blobs, paths) where b.animation(forKey: Self.moveKey) == nil {
            let move = CABasicAnimation(keyPath: "position.x")
            move.fromValue = w * path.0
            move.toValue = w * path.1
            move.duration = path.2
            move.autoreverses = true
            move.repeatCount = .infinity
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            move.isRemovedOnCompletion = false
            b.add(move, forKey: Self.moveKey)
        }
        if glow.layer.animation(forKey: Self.breathKey) == nil {
            let breath = CABasicAnimation(keyPath: "opacity")
            breath.fromValue = 0.45
            breath.toValue = 1
            breath.duration = 2.8
            breath.autoreverses = true
            breath.repeatCount = .infinity
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breath.isRemovedOnCompletion = false
            glow.layer.add(breath, forKey: Self.breathKey)
        }
    }
}

/// 자주 쓰는 말 네이티브 판(composer.phrases · 빌드 39+, 261128 사장 "ios는 네이티브로 하단에") — 글칸의 inputView(키보드 자리).
/// 머리 = '자주 쓰는 말' · + (추가 알림창) · 키보드(글자판으로). 줄 누름 = 글칸에 넣기(판은 그대로) · 내가 추가한 말은 밀어서 지우기.
/// 파란 칸(숫자·종목)은 웹 판과 같은 위치(marks). 설명 줄 없음(사장 "설명문구 필요없음").
final class GlassPhrasePanelView: UIInputView, UITableViewDataSource, UITableViewDelegate {
    static let headerHeight: CGFloat = 50
    var onPick: ((String) -> Void)?
    var onAdd: (() -> Void)?
    var onRemove: ((String) -> Void)?
    var onKeyboard: (() -> Void)?
    private let titleLabel = UILabel()
    private let addButton = UIButton(type: .system)
    private let keyboardButton = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private(set) var groups: [GlassPhraseGroup] = []

    init(height: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: height), inputViewStyle: .keyboard)
        allowsSelfSizing = false
        autoresizingMask = [.flexibleWidth]
        titleLabel.text = "자주 쓰는 말"
        titleLabel.font = .systemFont(ofSize: 16, weight: .bold)
        titleLabel.textColor = .label
        addSubview(titleLabel)
        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        addButton.setImage(UIImage(systemName: "plus", withConfiguration: symbol), for: .normal)
        addButton.accessibilityLabel = "자주 쓰는 말 추가"
        addButton.accessibilityIdentifier = "oneline-glass-phrase-add"
        addButton.addTarget(self, action: #selector(addTapped), for: .touchUpInside)
        addSubview(addButton)
        keyboardButton.setImage(UIImage(systemName: "keyboard", withConfiguration: symbol), for: .normal)
        keyboardButton.tintColor = .secondaryLabel
        keyboardButton.accessibilityLabel = "키보드"
        keyboardButton.addTarget(self, action: #selector(keyboardTapped), for: .touchUpInside)
        addSubview(keyboardButton)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 48
        table.sectionHeaderTopPadding = 0
        table.showsVerticalScrollIndicator = false
        table.register(UITableViewCell.self, forCellReuseIdentifier: "phrase")
        table.accessibilityIdentifier = "oneline-glass-phrases"
        addSubview(table)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(_ next: [GlassPhraseGroup]) {
        guard next != groups else { return }
        groups = next
        table.reloadData()
    }

    /// 방금 추가한 말을 웹 답을 기다리지 않고 맨 앞에(같은 글은 앞으로 옮김)
    func insertCustom(_ text: String) {
        var next = groups
        if let i = next.firstIndex(where: { $0.isCustom }) {
            next[i].items.removeAll { $0.text == text }
            next[i].items.insert(GlassPhraseItem(text: text, marks: nil), at: 0)
            if i != 0 { next.insert(next.remove(at: i), at: 0) }
        } else {
            next.insert(GlassPhraseGroup(title: GlassPhrasesSpec.customTitle, custom: true, items: [GlassPhraseItem(text: text, marks: nil)]), at: 0)
        }
        update(next)
        table.setContentOffset(.zero, animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, inset = safeAreaInsets
        let h = Self.headerHeight
        titleLabel.frame = CGRect(x: 20 + inset.left, y: 0, width: max(0, w - 140), height: h)
        keyboardButton.frame = CGRect(x: w - inset.right - 52, y: 3, width: 44, height: 44)
        addButton.frame = CGRect(x: keyboardButton.frame.minX - 44, y: 3, width: 44, height: 44)
        table.frame = CGRect(x: inset.left, y: h, width: w - inset.left - inset.right, height: max(0, bounds.height - h))
        table.contentInset.bottom = inset.bottom + 8
        table.verticalScrollIndicatorInsets.bottom = inset.bottom
    }

    @objc private func addTapped() { GlassHaptics.selection(); onAdd?() }
    @objc private func keyboardTapped() { onKeyboard?() }

    func numberOfSections(in tableView: UITableView) -> Int { groups.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { groups[section].items.count }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let label = UILabel(frame: CGRect(x: 20, y: 8, width: max(0, tableView.bounds.width - 40), height: 22))
        label.text = groups[section].title
        label.font = .systemFont(ofSize: 13, weight: .bold)
        label.textColor = .secondaryLabel
        label.autoresizingMask = [.flexibleWidth]
        let v = UIView()
        v.addSubview(label)
        return v
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat { 32 }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "phrase", for: indexPath)
        let item = groups[indexPath.section].items[indexPath.row]
        var content = UIListContentConfiguration.cell()
        let text = NSMutableAttributedString(string: item.text, attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.label])
        let length = text.length
        for m in item.marks ?? [] where m.count == 2 && m[0] >= 0 && m[1] <= length && m[0] < m[1] {
            text.addAttributes([.foregroundColor: auraColor(0x3182F6), .font: UIFont.systemFont(ofSize: 16, weight: .bold)], range: NSRange(location: m[0], length: m[1] - m[0]))
        }
        content.attributedText = text
        content.textProperties.numberOfLines = 0
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 13, leading: 20, bottom: 13, trailing: 20)
        cell.contentConfiguration = content
        var bg = UIBackgroundConfiguration.clear()
        bg.backgroundColor = .clear
        cell.backgroundConfiguration = bg
        cell.accessibilityIdentifier = "oneline-glass-phrase"
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section < groups.count, indexPath.row < groups[indexPath.section].items.count else { return }
        onPick?(groups[indexPath.section].items[indexPath.row].text)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section < groups.count, groups[indexPath.section].isCustom else { return nil }
        let text = groups[indexPath.section].items[indexPath.row].text
        let delete = UIContextualAction(style: .destructive, title: "삭제") { [weak self] _, _, done in
            guard let self else { done(false); return }
            var next = self.groups
            if let g = next.firstIndex(where: { $0.isCustom }) {
                next[g].items.removeAll { $0.text == text }
                if next[g].items.isEmpty { next.remove(at: g) }
            }
            self.groups = next
            self.table.reloadData()
            self.onRemove?(text)
            done(true)
        }
        let config = UISwipeActionsConfiguration(actions: [delete])
        config.performsFirstActionWithFullSwipe = true
        return config
    }
}
