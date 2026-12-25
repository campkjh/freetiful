import UIKit

/// 말풍선 윤곽 — 둥근 네모와 말꼬리(사장이 준 도형). 꼬리가 붙는 모서리만 덜 둥글다
enum ChatBubblePath {
    static func make(_ s: CGSize, mine: Bool, tail: Bool, radius: CGFloat = 20) -> UIBezierPath {
        let r = min(radius, s.height / 2), c: CGFloat = tail ? 8 : r
        let bl = mine ? r : c, br = mine ? c : r
        let p = UIBezierPath()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: s.width - r, y: 0))
        p.addArc(withCenter: CGPoint(x: s.width - r, y: r), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: s.width, y: s.height - br))
        p.addArc(withCenter: CGPoint(x: s.width - br, y: s.height - br), radius: br, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: bl, y: s.height))
        p.addArc(withCenter: CGPoint(x: bl, y: s.height - bl), radius: bl, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addArc(withCenter: CGPoint(x: r, y: r), radius: r, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        p.close()
        if tail { p.append(self.tail(s, mine: mine)) }
        return p
    }

    private static func tail(_ s: CGSize, mine: Bool) -> UIBezierPath {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: mine ? s.width + 6 - x : x - 6, y: s.height - 14 + y) }
        let p = UIBezierPath()
        p.move(to: at(1.18357, 17.3377))
        p.addCurve(to: at(0.736136, 15.3694), controlPoint1: at(-0.111638, 17.3377), controlPoint2: at(-0.464878, 15.7977))
        p.addCurve(to: at(6, 8.60767), controlPoint1: at(3.85642, 14.2679), controlPoint2: at(5.97645, 11.5755))
        p.addLine(to: at(6, 0))
        p.addLine(to: at(8.41321, 0))
        p.addLine(to: at(8.41321, 0.90768))
        p.addCurve(to: at(14.8539, 12.4424), controlPoint1: at(8.41321, 5.50727), controlPoint2: at(10.827, 9.74992))
        p.addCurve(to: at(15.3014, 13.3092), controlPoint1: at(15.1601, 12.6463), controlPoint2: at(15.3367, 12.9727))
        p.addCurve(to: at(14.7244, 14.1251), controlPoint1: at(15.2778, 13.6458), controlPoint2: at(15.0659, 13.9518))
        p.addCurve(to: at(1.18357, 17.3377), controlPoint1: at(10.7093, 16.1751), controlPoint2: at(5.97586, 17.3173))
        p.close()
        // 겹치는 곳이 비지 않게 두 도형의 도는 방향을 맞춘다(내 것은 좌우가 뒤집혀 반대로 돈다)
        return mine ? p.reversing() : p
    }
}

/// 상대 사진(대화방 줄)
final class ChatFaceView: UIImageView {
    private var src: String?
    private var task: Task<Void, Never>?
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .scaleAspectFill
        clipsToBounds = true
        backgroundColor = UIColor(ft: 0xEEF0F3)
        image = ChatFace.blank
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); layer.cornerRadius = bounds.width / 2 }

    func show(_ raw: String?) {
        let next = ChatFace.src(raw)
        guard next != src || image == nil else { return }
        src = next
        task?.cancel()
        guard let next, let url = FTAPI.asset(next) else { image = ChatFace.blank; return }
        if let hit = FTImageLoader.shared.cached(url, px: 192) { image = hit; return }
        image = ChatFace.blank
        task = Task { [weak self] in
            guard let got = await FTImageLoader.shared.load(url, px: 192), let self, self.src == next else { return }
            UIView.transition(with: self, duration: 0.18, options: .transitionCrossDissolve) { self.image = got }
        }
    }
}

/// 말풍선 한 줄 — 상대 사진 · 말풍선 · 시각(읽음) · 공감 · 실패 표시
final class ChatBubbleCell: UICollectionViewCell {
    enum Part { case face, reply, link(URL), body, retry, none }

    /// 밀어서 답장할 때 함께 움직이는 칸
    let slide = UIView()
    /// 말풍선 크기 그대로(메뉴 · 움직임의 기준)
    let body = UIView()
    private(set) var bubble: ChatBubble?
    private(set) var rowId = ""
    private(set) var stamp = 0
    /// 자리를 잡을 때의 목록 폭
    private(set) var span: CGFloat = 0

    private let shape = CAShapeLayer(), ring = CAShapeLayer()
    private let flash = UIView()
    private let face = ChatFaceView(frame: .zero)
    private let text = ChatTextView()
    private let time = UILabel(), read = UILabel()
    private var content: (any ChatContent)?
    /// 사진 · 영상 칸(크게 보기가 여기서 커진다)
    var media: UIView? { content as? ChatMediaView }
    private var head: ChatReplyHead?
    private var badge: ChatReactionBadge?
    private var warn: UIImageView?
    private var spin: UIActivityIndicatorView?

    static func reuse(_ kind: ChatMessage.Kind) -> String {
        switch kind { case .image, .video, .sticker: "media"; case .file: "file"; case .voice: "voice"; case .location: "place"; default: "text" }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        flash.backgroundColor = UIColor(ft: 0x007AFF, 0.12)
        flash.alpha = 0
        flash.isUserInteractionEnabled = false
        contentView.addSubview(flash)
        contentView.addSubview(slide)
        [face, body, time, read].forEach(slide.addSubview)
        body.layer.addSublayer(shape)
        ring.fillColor = nil
        ring.strokeColor = UIColor(ft: 0x3180F7, 0.4).cgColor
        ring.lineWidth = 2
        ring.isHidden = true
        for l in [time, read] { l.font = .ft(12); l.textColor = .ftHint }
        read.text = "읽음"
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        body.layer.removeAllAnimations()
        slide.layer.removeAllAnimations()
        slide.transform = .identity
        contentView.layer.removeAllAnimations()
        flash.layer.removeAllAnimations()
        flash.alpha = 0
        marked = false
    }

    /// 화면 읽기의 자리는 줄 전체가 아니라 말풍선(누르면 말풍선이 눌리게)
    override var accessibilityFrame: CGRect { get { UIAccessibility.convertToScreenCoordinates(body.bounds, in: body) } set {} }

    /// 메뉴가 열린 말풍선
    var marked = false { didSet { ring.isHidden = !marked } }

    func show(_ row: ChatRow, _ b: ChatBubble, width: CGFloat, column: CGFloat, partner: ChatThread.Partner, term: String, current: Bool) {
        let m = b.message, isNew = rowId != row.id
        rowId = row.id
        stamp = row.stamp
        span = width
        bubble = b
        let left = ((width - column) / 2).rounded(), size = b.size
        slide.bounds = CGRect(x: 0, y: 0, width: width, height: row.height)
        slide.center = CGPoint(x: width / 2, y: row.height / 2)
        flash.frame = CGRect(x: 0, y: max(0, b.top - 4), width: width, height: row.height - max(0, b.top - 4) + 4)
        let x = b.mine ? left + column - size.width : left + 48
        let box = CGRect(x: x, y: b.top, width: size.width, height: size.height)
        body.bounds = CGRect(origin: .zero, size: size)
        body.center = CGPoint(x: box.midX, y: box.midY)

        face.isHidden = !b.avatar
        if b.avatar { face.frame = CGRect(x: left, y: b.top, width: 40, height: 40); face.show(partner.image) }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bare = m.kind == .image || m.kind == .video || m.kind == .sticker
        let path = ChatBubblePath.make(size, mine: b.mine, tail: b.tail, radius: bare ? 16 : 20).cgPath
        shape.isHidden = bare
        shape.path = path
        shape.fillColor = (b.mine ? UIColor(ft: 0x3180F7) : UIColor(ft: 0xF2F3F5)).cgColor
        shape.opacity = m.isExpired ? 0.6 : 1
        ring.path = path
        CATransaction.commit()

        fill(b, term: term, current: current)
        foot(b, box)
        react(m, mine: b.mine, animated: !isNew)
        speak(b, partner.name)
    }

    private func fill(_ b: ChatBubble, term: String, current: Bool) {
        let m = b.message
        if m.kind == .text || m.kind == .system {
            if text.superview == nil { body.addSubview(text) }
            let layout = ChatTextLayout.make(m.content, mine: b.mine, width: (b.limit ?? b.size.width) - 32, term: term, current: current)
            text.frame = CGRect(x: 16, y: b.replyHeight + 10, width: layout.size.width, height: layout.size.height)
            text.box = layout
            if let name = b.replyName {
                let view = head ?? ChatReplyHead(frame: .zero)
                if head == nil { head = view; body.addSubview(view) }
                view.isHidden = false
                view.frame = CGRect(x: 0, y: 0, width: b.size.width, height: b.replyHeight)
                view.show(name, m.reply?.content ?? "", mine: b.mine)
            } else { head?.isHidden = true }
        } else {
            if content == nil {
                let made: any ChatContent = switch m.kind { case .file: ChatFileView(frame: .zero); case .voice: ChatVoiceView(frame: .zero); case .location: ChatPlaceCard(frame: .zero); default: ChatMediaView(frame: .zero) }
                content = made
                body.addSubview(made)
            }
            content?.frame = body.bounds
            content?.show(b)
        }
        if ring.superlayer == nil { body.layer.addSublayer(ring) }
    }

    private func foot(_ b: ChatBubble, _ box: CGRect) {
        let m = b.message
        let failed = m.phase == .failed && m.kind != .image && m.kind != .video
        var sending = false
        if m.phase == .sending { sending = true }
        time.isHidden = !b.showsTime || m.isPending
        read.isHidden = !b.read
        if !time.isHidden {
            time.text = ChatText.hour(m.at)
            let s = time.intrinsicContentSize
            time.frame = CGRect(x: b.mine ? box.minX - 6 - s.width : box.maxX + 6, y: box.maxY - 3 - s.height, width: s.width, height: s.height)
        }
        if !read.isHidden {
            let s = read.intrinsicContentSize, base = time.isHidden ? box.maxY - 3 : time.frame.minY
            read.frame = CGRect(x: box.minX - 6 - s.width, y: base - s.height, width: s.width, height: s.height)
        }
        if failed {
            let view = warn ?? UIImageView(image: UIImage(systemName: "exclamationmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)))
            if warn == nil { warn = view; view.tintColor = .ftRed; view.contentMode = .center; slide.addSubview(view) }
            view.isHidden = false
            view.frame = CGRect(x: box.minX - 32, y: box.midY - 14, width: 28, height: 28)
        } else { warn?.isHidden = true }
        // 금방 끝나는 것은 표시가 번쩍이지 않게, 0.8초 넘게 걸릴 때만
        if sending {
            let view = spin ?? UIActivityIndicatorView(style: .medium)
            if spin == nil { spin = view; view.color = .ftHint; view.hidesWhenStopped = true; view.transform = CGAffineTransform(scaleX: 0.68, y: 0.68); slide.addSubview(view) }
            view.center = CGPoint(x: box.minX - 15, y: box.maxY - 11)
            let key = m.key
            if !view.isAnimating {
                DispatchQueue.main.asyncAfter(deadline: .now() + max(0, 0.8 - Date().timeIntervalSince(m.at))) { [weak self] in
                    guard let self, let now = self.bubble?.message, now.key == key, now.phase == .sending else { return }
                    self.spin?.startAnimating()
                }
            }
        } else { spin?.stopAnimating() }
    }

    private func react(_ m: ChatMessage, mine: Bool, animated: Bool) {
        guard !m.reactions.isEmpty else { badge?.isHidden = true; badge?.value = ""; return }
        let view = badge ?? ChatReactionBadge(frame: .zero)
        if badge == nil { badge = view; body.addSubview(view) }
        var seen: [String] = []
        for r in m.reactions where !seen.contains(r.emoji) { seen.append(r.emoji) }
        let next = seen.joined() + (m.reactions.count > seen.count ? " \(m.reactions.count)" : "")
        let changed = view.value != next || view.isHidden
        view.isHidden = false
        view.value = next
        let s = view.fit
        view.bounds = CGRect(origin: .zero, size: s)
        view.center = CGPoint(x: mine ? body.bounds.width - 8 - s.width / 2 : 8 + s.width / 2, y: body.bounds.height + 12 - s.height / 2)
        body.bringSubviewToFront(view)
        if changed, animated, !UIAccessibility.isReduceMotionEnabled {
            view.transform = CGAffineTransform(scaleX: 0.3, y: 0.3)
            UIView.animate(springDuration: 0.38, bounce: 0.28, options: .allowUserInteraction) { view.transform = .identity }
        }
    }

    private func speak(_ b: ChatBubble, _ partner: String) {
        let m = b.message
        let what: String = switch m.kind {
        case .text, .system: m.content
        case .sticker: "이모티콘"
        case .file: "파일 \(m.fileName)"
        case .location: "위치 \(ChatPlaceCard.texts(m).title)"
        case .image: "사진"; case .video: "동영상"; case .voice: "음성 메시지 \(ChatText.clock(m.duration))"
        }
        let state: String = switch m.phase { case .sent: b.read ? ", 읽음" : ""; case .failed: ", 전송 실패"; default: ", 보내는 중" }
        accessibilityLabel = "\(b.mine ? "나" : partner), \(what), \(ChatText.hour(m.at))\(state)"
    }

    /// 올리는 중 — 게이지만
    func progress(_ m: ChatMessage) {
        guard bubble?.message.key == m.key else { return }
        bubble?.message = m
        content?.phase(m)
    }

    /// 누른 자리(셀 좌표)
    func part(at p: CGPoint) -> Part {
        guard let b = bubble else { return .none }
        if b.avatar, face.frame.insetBy(dx: -4, dy: -4).contains(p) { return .face }
        if let warn, !warn.isHidden, warn.frame.insetBy(dx: -8, dy: -8).contains(p) { return .retry }
        let q = body.convert(p, from: contentView)
        guard body.bounds.contains(q) else { return .none }
        if b.replyName != nil, q.y < b.replyHeight { return .reply }
        if text.superview != nil, let link = text.box?.link(at: text.convert(q, from: body)) { return .link(link) }
        return .body
    }

    // MARK: 움직임

    /// 새 말풍선 — 꼬리 쪽 아래 모서리에서 작게 시작해 살짝 올라오며 커진다
    func grow() {
        guard !UIAccessibility.isReduceMotionEnabled, let b = bubble else { return }
        let s: CGFloat = 0.62, dx = (b.mine ? 0.5 : -0.5) * body.bounds.width * (1 - s), dy = 0.5 * body.bounds.height * (1 - s) + 10
        let move = CABasicAnimation(keyPath: "transform")
        move.fromValue = CATransform3DScale(CATransform3DMakeTranslation(dx, dy, 0), s, s, 1)
        move.toValue = CATransform3DIdentity
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1]
        fade.keyTimes = [0, 0.45, 1]
        let g = CAAnimationGroup()
        g.animations = [move, fade]
        g.duration = 0.42
        g.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        body.layer.add(g, forKey: "grow")
        for l in [time, read] where !l.isHidden { l.alpha = 0; UIView.animate(withDuration: 0.25, delay: 0.2, options: .allowUserInteraction) { l.alpha = 1 } }
    }
    /// 답장 · 검색으로 찾아온 말 — 줄 바탕이 푸르게 한 번 번진다
    func flashOnce() {
        flash.layer.removeAllAnimations()
        flash.alpha = 0
        UIView.animateKeyframes(withDuration: 1.2, delay: 0.12, options: .allowUserInteraction) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.3) { self.flash.alpha = 1 }
            UIView.addKeyframe(withRelativeStartTime: 0.3, relativeDuration: 0.7) { self.flash.alpha = 0 }
        }
    }
}

/// 답장이 달린 말 위의 원래 말
final class ChatReplyHead: UIView {
    private let name = UILabel(), text = UILabel(), line = UIView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        name.font = .ft(11, .bold)
        text.font = .ft(12)
        [name, text, line].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ who: String, _ what: String, mine: Bool) {
        name.text = who
        text.text = what.replacingOccurrences(of: "\n", with: " ")
        name.textColor = mine ? .white : .ftInk
        text.textColor = mine ? UIColor.white.withAlphaComponent(0.85) : UIColor(ft: 0x4B5563)
        line.backgroundColor = mine ? UIColor.white.withAlphaComponent(0.25) : UIColor(ft: 0xE5E7EB)
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        name.frame = CGRect(x: 16, y: 10, width: bounds.width - 32, height: 16)
        text.frame = CGRect(x: 16, y: 26, width: bounds.width - 32, height: 18)
        line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }
}

/// 말풍선 아래 모서리의 공감
final class ChatReactionBadge: UIView {
    private let label = UILabel()
    var value = "" { didSet { if value != oldValue { label.text = value; setNeedsLayout() } } }
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        label.font = .ft(14)
        label.textColor = .ftSub
        label.textAlignment = .center
        addSubview(label)
        layer.borderWidth = 1
        layer.borderColor = UIColor(ft: 0xF3F4F6).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.1
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: 2)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    var fit: CGSize { CGSize(width: ceil(label.intrinsicContentSize.width) + 14, height: 25) }
    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
        layer.cornerRadius = bounds.height / 2
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height / 2).cgPath
    }
}
