import UIKit

/// 글 한 줄 — 얼굴 · 이름 · 분류 칩 · 말풍선 · 안 읽은 수와 시각 · 공감 · 링크 카드 · 이미지 분석. 자리는 OtBox 가 다 정해 준다
final class OtBubbleCell: UICollectionViewCell {
    enum Part: Equatable { case face, reply, link(URL), go, media, file, body, retry, discard, card, share, react(String), reactAdd, none }

    /// 밀어서 답장 · 캡처 고르기에서 함께 움직이는 칸
    let slide = UIView()
    /// 말풍선 크기 그대로(메뉴 · 강조의 기준)
    let body = UIView()
    private(set) var box: OtBox?
    private(set) var rowId = ""
    private(set) var stamp = 0
    var onSized: (() -> Void)?
    var onAct: ((Part) -> Void)?

    private let flash = UIView()
    private var tint: OtMentionTint?
    private var check: UIImageView?
    private let shape = CAShapeLayer(), ring = CAShapeLayer()
    private let face = UIImageView(), name = UILabel(), unread = UILabel(), time = UILabel()
    private let text = OtTextView(frame: .zero)
    private var rest: OtTextView?, head: OtReplyHead?, chip: OtCategoryChip?, mark: UIImageView?, spin: UIActivityIndicatorView?
    private(set) var media: OtMediaView?
    private var file: OtFileView?, go: OtGoButton?, card: OtLinkCardView?, share: OtRoundIcon?, retry: OtRoundIcon?, discard: OtRoundIcon?
    private var chips: [OtReactChip] = [], add: OtReactAdd?, summary: OtSummaryView?, watching: OtWatchingView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        flash.backgroundColor = OtColor.hit
        flash.alpha = 0
        flash.isUserInteractionEnabled = false
        contentView.addSubview(flash)
        contentView.addSubview(slide)
        [face, name, body, unread, time].forEach(slide.addSubview)
        body.layer.addSublayer(shape)
        body.addSubview(text)
        ring.fillColor = nil
        ring.strokeColor = OtColor.ink.cgColor
        ring.lineWidth = 2
        ring.isHidden = true
        body.layer.addSublayer(ring)
        name.font = .ft(12); name.textColor = UIColor(ft: 0x6B7079)
        unread.font = .ft(10.5, .bold); unread.textColor = OtColor.mine
        time.font = .ft(10.5); time.textColor = OtColor.ph
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        for l in [body.layer, slide.layer, contentView.layer, flash.layer] { l.removeAllAnimations() }
        slide.transform = .identity
        body.transform = .identity
        contentView.alpha = 1
        contentView.transform = .identity
        flash.alpha = 0
        ring.isHidden = true
        dim(.none)
    }
    /// 화면 읽기의 자리는 줄 전체가 아니라 말풍선
    override var accessibilityFrame: CGRect { get { UIAccessibility.convertToScreenCoordinates(body.bounds, in: body) } set {} }

    // MARK: 그리기

    /// picking = 캡처할 글을 고르는 중(nil = 아님, true = 고른 글)
    func show(_ line: OtLine, _ b: OtBox, width: CGFloat, upload: OtUpload?, picking: Bool?) {
        let m = b.message, isNew = rowId != line.id
        rowId = line.id; stamp = line.stamp; box = b
        slide.bounds = CGRect(x: 0, y: 0, width: width, height: b.height)
        slide.center = CGPoint(x: width / 2, y: b.height / 2)
        flash.frame = CGRect(x: 0, y: 4, width: width, height: b.height - 1)
        tint = swap(tint, b.callsMe, contentView, OtMentionTint.init)
        tint?.frame = CGRect(x: 0, y: 0, width: width, height: b.height)
        if let tint { contentView.sendSubviewToBack(tint) }

        face.isHidden = b.mine || !b.head
        if !face.isHidden { face.frame = CGRect(x: 10, y: 15, width: 36, height: 36); face.image = OtFaceArt.image(m.seed, 36) }
        name.isHidden = b.name == nil
        if let f = b.name { name.frame = f; name.text = m.senderName.isEmpty ? m.senderLogin : m.senderName }
        chip = swap(chip, b.chip != nil, slide, OtCategoryChip.init)
        if let f = b.chip { chip?.frame = f; chip?.show(m.category, ai: m.categorySource == "ai") }

        body.bounds = CGRect(origin: .zero, size: b.bubble.size)
        body.center = CGPoint(x: b.bubble.midX, y: b.bubble.midY)
        body.alpha = m.pending && !m.failed ? 0.6 : 1
        let path = OtBubblePath.make(b.bubble.size, mine: b.mine, tail: b.hasTail).cgPath
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.isHidden = b.bare
        shape.path = path
        shape.fillColor = (b.mine ? OtColor.mine : OtColor.bubble).cgColor
        ring.path = path
        CATransaction.commit()

        inside(b, upload)
        meta(b)
        below(b, animated: !isNew)
        pick(picking, animated: !isNew)
        speak(b)
    }
    /// 필요할 때만 만들고, 안 쓰면 숨긴다
    private func swap<V: UIView>(_ view: V?, _ on: Bool, _ host: UIView, _ make: (CGRect) -> V) -> V? {
        guard on else { view?.isHidden = true; return view }
        if let view { view.isHidden = false; return view }
        let made = make(.zero)
        host.addSubview(made)
        return made
    }

    private func inside(_ b: OtBox, _ upload: OtUpload?) {
        let m = b.message
        head = swap(head, b.reply != nil, body, OtReplyHead.init)
        if let f = b.reply, let r = m.reply { head?.frame = f; head?.show(r, mine: b.mine) }
        media = swap(media, b.media != nil, body, OtMediaView.init)
        if let f = b.media, let media {
            media.frame = f
            // 말풍선 모서리와 닿는 쪽만 둥글게(그림만 있는 묶음 첫 글은 위 모서리 4)
            let top = f.minY == 0, end = f.maxY >= b.bubble.height - 0.5, first: CGFloat = b.head ? (b.bare ? 4 : 0) : 16
            media.corner(top ? (b.mine ? 16 : first) : 0, top ? (b.mine ? first : 16) : 0, end ? 16 : 0)
            media.onSized = { [weak self] in self?.onSized?() }
            media.show(m, upload: upload)
        }
        file = swap(file, b.file != nil, body, OtFileView.init)
        if let f = b.file, let a = m.attachment { file?.frame = f; file?.show(m, a, mine: b.mine, upload: upload) }
        text.isHidden = b.text == nil
        if let t = b.text { text.frame = t.frame; text.box = t.layout }
        rest = swap(rest, b.rest != nil, body, OtTextView.init)
        if let t = b.rest { rest?.frame = t.frame; rest?.box = t.layout }
        go = swap(go, b.go != nil, body, OtGoButton.init)
        if let f = b.go { go?.frame = f; go?.show(mine: b.mine) }
        if !ring.isHidden { body.layer.addSublayer(ring) }
    }

    /// 말풍선 옆 — 보내는 중 · 안 읽은 수 · 책갈피 · 시각, 못 보냈으면 다시 보내기 · 보내지 않기
    private func meta(_ b: OtBox) {
        let m = b.message, failed = m.failed
        retry = swap(retry, failed, slide) { _ in OtRoundIcon("of-refresh", 13, .white, OtColor.red, 24) }
        discard = swap(discard, failed, slide) { _ in OtRoundIcon("of-close", 12, .white, OtColor.red, 24) }
        spin = swap(spin, m.pending && !failed && m.attachment == nil, slide) { _ in
            let s = UIActivityIndicatorView(style: .medium)
            s.color = OtColor.ph
            s.transform = CGAffineTransform(scaleX: 0.62, y: 0.62)
            return s
        }
        // 링크 카드가 있으면 시각은 카드 옆으로
        let floor = (b.card?.frame.maxY ?? b.bubble.maxY) - 1, gap: CGFloat = b.card == nil ? 5 : 8
        let edge = b.card.map { b.mine ? $0.frame.minX : $0.frame.maxX } ?? (b.mine ? b.bubble.minX : b.bubble.maxX)
        func place(_ v: UIView, _ w: CGFloat, _ h: CGFloat, _ y: CGFloat) { v.frame = CGRect(x: b.mine ? edge - gap - w : edge + gap, y: y, width: w, height: h) }
        if failed {
            let x = b.mine ? edge - 5 - 52 : edge + 5
            retry?.frame.origin = CGPoint(x: x, y: floor - 23)
            discard?.frame.origin = CGPoint(x: x + 28, y: floor - 23)
            unread.isHidden = true; time.isHidden = true; mark?.isHidden = true
            return
        }
        if let spin, !spin.isHidden { spin.startAnimating(); spin.center = CGPoint(x: b.mine ? edge - gap - 6 : edge + gap + 6, y: floor - 8) }
        let shows = !m.pending
        time.isHidden = b.time == nil || !shows
        mark = swap(mark, b.bookmarked && shows, slide) { _ in UIImageView(image: ChatGlyph.image("of-bookmark", 10, OtColor.mine)) }
        var top = floor
        if b.bookmarked || !time.isHidden {
            let w = time.isHidden ? 0 : OtMeasure.width(b.time!, time.font), icon: CGFloat = b.bookmarked ? (w > 0 ? 12 : 10) : 0
            top = floor - 13
            time.text = b.time
            let x = b.mine ? edge - gap - w - icon : edge + gap
            if b.bookmarked { mark?.frame = CGRect(x: x, y: top + 1.5, width: 10, height: 10) }
            time.frame = CGRect(x: x + icon, y: top, width: w, height: 13)
            top -= 1
        }
        unread.isHidden = b.unread == 0 || !shows
        if !unread.isHidden { unread.text = "\(b.unread)"; place(unread, OtMeasure.width("\(b.unread)", unread.font), 12, top - 12) }
    }

    private func below(_ b: OtBox, animated: Bool) {
        card = swap(card, b.card != nil, slide, OtLinkCardView.init)
        share = swap(share, b.card != nil, slide) { _ in OtRoundIcon("of-share", 15, OtColor.ink, OtColor.bubble, 30) }
        if let c = b.card { card?.frame = c.frame; card?.show(c); share?.frame = c.share }

        // 공감 — 새로 붙은 것만 톡 튀어나온다
        let before = Set(chips.filter { !$0.isHidden }.map(\.emoji))
        while chips.count < b.reactions.count { let c = OtReactChip(frame: .zero); chips.append(c); slide.addSubview(c) }
        for (i, v) in chips.enumerated() {
            guard i < b.reactions.count else { v.isHidden = true; continue }
            let r = b.reactions[i]
            v.isHidden = false
            v.transform = .identity
            v.frame = r.frame
            v.show(r)
            if animated, !before.contains(r.emoji), window != nil { v.ftPop() }
        }
        add = swap(add, b.addReaction != nil, slide, OtReactAdd.init)
        if let f = b.addReaction { add?.frame = f }
        summary = swap(summary, b.summary != nil, slide, OtSummaryView.init)
        if let s = b.summary { summary?.frame = s.frame; summary?.show(s.text) }
        watching = swap(watching, b.watching != nil, slide, OtWatchingView.init)
        if let f = b.watching { watching?.frame = f; watching?.show(mine: b.mine) }
    }

    /// 캡처 고르기 — 왼쪽에 동그라미, 남의 글은 그만큼 밀린다
    private func pick(_ state: Bool?, animated: Bool) {
        let on = state != nil
        check = swap(check, on, contentView) { _ in UIImageView(frame: CGRect(x: 8, y: 0, width: 22, height: 22)) }
        check?.center.y = (box?.bubble.midY ?? bounds.midY)
        check?.image = OtPickMark.image(state == true)
        let move = CGAffineTransform(translationX: on && box?.mine == false ? 26 : 0, y: 0)
        contentView.backgroundColor = state == true ? OtColor.hit : .clear
        guard slide.transform != move else { return }
        if animated, window != nil { UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.slide.transform = move } } else { slide.transform = move }
    }

    private func speak(_ b: OtBox) {
        let m = b.message
        var words = [b.mine ? "나" : m.senderName]
        if let r = m.reply { words.append(OtReplyHead.title(r)) }
        if let a = m.attachment { words.append(a.kind == .file && !a.isVideo ? "파일 \(a.name)" : a.label) }
        if !m.body.isEmpty { words.append(OtText.workspace(m.body)?.text ?? m.body) }
        words.append(OtFormat.clock(m.at))
        if b.unread > 0 { words.append("안 읽음 \(b.unread)명") }
        for r in b.reactions { words.append("\(OtEmoji.name(r.emoji)) \(r.count)개") }
        if m.failed { words.append("보내지 못함") }
        accessibilityLabel = words.joined(separator: ", ")
    }

    /// 셀 하나가 통째로 읽히므로 안에 있는 단추 · 링크는 할 일로 꺼내 준다
    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            guard let b = box else { return nil }
            var list: [(String, Part)] = []
            if b.message.failed { list += [("다시 보내기", .retry), ("보내지 않기", .discard)] }
            if b.reply != nil { list.append(("답장한 글로 가기", .reply)) }
            if b.media != nil { list.append(("크게 보기", .media)) }
            if b.file != nil { list.append(("파일 열기", .file)) }
            if b.go != nil { list.append(("바로가기", .go)) } else { list += OtText.links(b.message.body).compactMap(URL.init(string:)).map { ("링크 열기, \($0.host ?? "")", .link($0)) } }
            if b.card != nil { list.append(("링크 공유", .share)) }
            list += b.reactions.map { ("공감 \(OtEmoji.name($0.emoji)) \($0.mine ? "취소" : "남기기")", .react($0.emoji)) }
            if b.addReaction != nil { list.append(("다른 공감", .reactAdd)) }
            if !face.isHidden { list.append(("프로필 보기", .face)) }
            return list.map { title, part in UIAccessibilityCustomAction(name: title) { [weak self] _ in self?.onAct?(part); return self != nil } }
        }
        set {}
    }

    // MARK: 누른 곳

    func part(at p: CGPoint) -> Part {
        guard let b = box else { return .none }
        let q = slide.convert(p, from: contentView)
        func near(_ v: UIView?, _ r: CGFloat = 6) -> Bool { v.map { !$0.isHidden && $0.frame.insetBy(dx: -r, dy: -r).contains(q) } ?? false }
        if near(retry, 2) { return .retry }
        if near(discard, 2) { return .discard }
        if let hit = zip(chips, b.reactions).first(where: { near($0.0, 3) }) { return .react(hit.1.emoji) }
        if near(add, 3) { return .reactAdd }
        if near(share) { return .share }
        if near(card, 0) { return .card }
        if !face.isHidden, near(face, 2) { return .face }
        guard b.bubble.insetBy(dx: -4, dy: -4).contains(q) else { return .none }
        let i = CGPoint(x: q.x - b.bubble.minX, y: q.y - b.bubble.minY)
        if b.reply?.contains(i) == true { return .reply }
        if b.media?.contains(i) == true { return .media }
        if b.file?.contains(i) == true { return .file }
        if b.go?.insetBy(dx: 0, dy: -4).contains(i) == true { return .go }
        if let t = b.text, b.big == 0, let url = t.layout.link(at: CGPoint(x: i.x - t.origin.x, y: i.y - t.origin.y)) { return .link(url) }
        return .body
    }
    /// 누르는 동안 살짝 흐리게(말풍선은 줄어들거나 변하지 않는다)
    func dim(_ part: Part) {
        let views: [(UIView?, Bool)] = [(face, part == .face), (card, part == .card), (share, part == .share), (file, part == .file), (go, part == .go), (add, part == .reactAdd),
                                        (retry, part == .retry), (discard, part == .discard), (media?.image, part == .media)]
        for (v, on) in views { if let v, v.alpha != (on ? 0.6 : 1) { v.alpha = on ? 0.6 : 1 } }
        for c in chips { let on = part == .react(c.emoji); if c.alpha != (on ? 0.6 : 1) { c.alpha = on ? 0.6 : 1 } }
    }

    // MARK: 움직임

    /// 새 말풍선 — 제 꼬리 쪽에서 커지며 올라온다
    func grow() {
        guard let b = box, !UIAccessibility.isReduceMotionEnabled else { return }
        let far = (b.mine ? bounds.width - 12 : 52) - bounds.midX, y = bounds.height / 2
        contentView.alpha = 0
        contentView.transform = CGAffineTransform(translationX: 0, y: 12).translatedBy(x: far, y: y).scaledBy(x: 0.6, y: 0.6).translatedBy(x: -far, y: -y)
        UIView.animate(springDuration: 0.42, bounce: 0.06, options: .allowUserInteraction) { self.contentView.transform = .identity }
        UIView.animate(withDuration: 0.19, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.contentView.alpha = 1 }
    }
    /// 찾아온 글 — 까만 테와 옅은 파랑 바탕이 잠깐
    func flashOnce() {
        flash.layer.removeAllAnimations()
        flash.alpha = 0
        UIView.animateKeyframes(withDuration: 1.6, delay: 0, options: .allowUserInteraction) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.3) { self.flash.alpha = 1 }
            UIView.addKeyframe(withRelativeStartTime: 0.3, relativeDuration: 0.7) { self.flash.alpha = 0 }
        }
        ring.isHidden = false
        body.layer.addSublayer(ring)
        let id = rowId
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in if let self, self.rowId == id { self.ring.isHidden = true } }
    }
}
