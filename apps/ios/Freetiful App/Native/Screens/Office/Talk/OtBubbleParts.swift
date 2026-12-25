import UIKit

/// 말풍선 윤곽 — 둥근 네모(16) + 묶음 첫 말풍선의 카톡 꼬리(위 모서리)
enum OtBubblePath {
    private static let radius: CGFloat = 16
    static func make(_ s: CGSize, mine: Bool, tail: Bool) -> UIBezierPath {
        let r = min(radius, s.height / 2), c: CGFloat = tail ? 0 : r
        let tl = mine ? r : c, tr = mine ? c : r
        let p = UIBezierPath()
        p.move(to: CGPoint(x: tl, y: 0))
        p.addLine(to: CGPoint(x: s.width - tr, y: 0))
        if tr > 0 { p.addArc(withCenter: CGPoint(x: s.width - tr, y: tr), radius: tr, startAngle: -.pi / 2, endAngle: 0, clockwise: true) }
        p.addLine(to: CGPoint(x: s.width, y: s.height - r))
        p.addArc(withCenter: CGPoint(x: s.width - r, y: s.height - r), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: r, y: s.height))
        p.addArc(withCenter: CGPoint(x: r, y: s.height - r), radius: r, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        p.addLine(to: CGPoint(x: 0, y: tl))
        if tl > 0 { p.addArc(withCenter: CGPoint(x: tl, y: tl), radius: tl, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true) }
        p.close()
        if tail { p.append(self.tail(s.width, mine: mine)) }
        return p
    }
    /// 꼬리(6×10) — 말풍선 밖으로 5, 안으로 1 겹친다
    private static func tail(_ width: CGFloat, mine: Bool) -> UIBezierPath {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: mine ? width + 5 - x : x - 5, y: y) }
        let p = UIBezierPath()
        p.move(to: at(6, 0))
        p.addLine(to: at(1.5, 0))
        p.addCurve(to: at(0.65, 1.7), controlPoint1: at(0.45, 0), controlPoint2: at(0, 1))
        p.addCurve(to: at(5, 10), controlPoint1: at(2.6, 3.9), controlPoint2: at(4.2, 6.4))
        p.addLine(to: at(6, 10))
        p.close()
        // 겹치는 곳이 비지 않게 두 도형의 도는 방향을 맞춘다
        return mine ? p : p.reversing()
    }
}

/// 답장 머리 — 'OOO에게 답장' 과 원문 한 줄
final class OtReplyHead: UIView {
    static func title(_ r: OtReply) -> String { "\(r.senderName.isEmpty ? "알 수 없음" : r.senderName)에게 답장" }
    static func words(_ r: OtReply) -> String {
        if r.deleted { return "삭제된 메시지예요" }
        if !r.body.isEmpty { return r.body.replacingOccurrences(of: "\n", with: " ") }
        return r.kind == "image" ? "사진" : r.kind == "gif" ? "GIF" : r.video ? "동영상" : r.kind == "file" ? "파일" : ""
    }
    private let title = UILabel(), text = UILabel(), line = UIView(), film = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        title.font = .ft(12, .bold); text.font = .ft(12)
        film.contentMode = .center
        [title, text, line, film].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ r: OtReply, mine: Bool) {
        let ink: UIColor = mine ? .white : OtColor.ink
        title.text = Self.title(r); title.textColor = ink.withAlphaComponent(0.92)
        text.text = Self.words(r); text.textColor = ink.withAlphaComponent(0.62)
        line.backgroundColor = mine ? UIColor.black.withAlphaComponent(0.12) : OtColor.line
        film.isHidden = !r.video || r.deleted
        if !film.isHidden { film.image = ChatGlyph.image("of-video", 12, ink.withAlphaComponent(0.62)) }
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = max(0, bounds.width - 22), icon: CGFloat = film.isHidden ? 0 : 15
        title.frame = CGRect(x: 11, y: 8, width: w, height: 15)
        film.frame = CGRect(x: 11, y: 26.5, width: 12, height: 12)
        text.frame = CGRect(x: 11 + icon, y: 25, width: w - icon, height: 15)
        line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }
}

/// 파일 표지 — 색 네모(접힌 모서리) + 짧은 글자
final class OtBadgeView: UIView {
    private let fold = UIView(), text = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerCurve = .continuous
        clipsToBounds = true
        fold.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        fold.layer.maskedCorners = [.layerMinXMaxYCorner]
        text.textColor = .white; text.textAlignment = .center
        addSubview(fold); addSubview(text)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ name: String, _ mime: String) {
        let b = OtFileKind.badge(name, mime)
        backgroundColor = UIColor(ft: b.hex)
        text.text = b.text
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let s = bounds.width
        layer.cornerRadius = (s * 0.3).rounded()
        fold.frame = CGRect(x: s * 0.7, y: 0, width: s * 0.3, height: s * 0.3)
        fold.layer.cornerRadius = s * 0.1
        text.font = .ft(max(8, (s * ((text.text?.count ?? 0) > 3 ? 0.22 : 0.26)).rounded()), .bold)
        let h = ceil(text.font.lineHeight)
        text.frame = CGRect(x: 0, y: s - (s * 0.16).rounded() - h + 1, width: s, height: h)
    }
}

/// 파일 말풍선 한 줄
final class OtFileView: UIView {
    private let ring = UIView(), badge = OtBadgeView(frame: .zero), name = UILabel(), sub = UILabel(), arrow = UIImageView()
    private var watch = 0
    override init(frame: CGRect) {
        super.init(frame: frame)
        ring.layer.cornerRadius = 13.5; ring.layer.cornerCurve = .continuous
        name.font = .ft(14, .semibold); sub.font = .ft(12)
        name.lineBreakMode = .byTruncatingTail
        arrow.contentMode = .center
        [ring, badge, name, sub, arrow].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ m: OtMessage, _ a: OtAttachment, mine: Bool, upload: OtUpload?) {
        let ink: UIColor = mine ? .white : OtColor.ink
        ring.backgroundColor = mine ? UIColor.white.withAlphaComponent(0.55) : .clear
        badge.show(a.name, a.mime)
        name.text = a.name; name.textColor = ink
        sub.textColor = ink.withAlphaComponent(0.6)
        arrow.image = ChatGlyph.image("of-arrowRight", 16, ink.withAlphaComponent(0.55))
        watch += 1
        if let upload, m.pending { follow(upload, watch) } else { sub.text = "\(a.sizeLabel) · \(OtFileKind(name: a.name, mime: a.mime) == .card ? "받기" : "미리보기")" }
    }
    /// 올리는 중 — 크기 옆에 진행률
    private func follow(_ upload: OtUpload, _ mine: Int) {
        let p = withObservationTracking { upload.progress } onChange: { [weak self, weak upload] in
            Task { @MainActor in if let self, let upload, self.watch == mine { self.follow(upload, mine) } }
        }
        sub.text = "\(OtFormat.fileSize(upload.size)) · 올리는 중 \(Int((p * 100).rounded()))%"
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        ring.frame = CGRect(x: 10.5, y: 9.5, width: 43, height: 43)
        badge.frame = CGRect(x: 12, y: 11, width: 40, height: 40)
        let w = bounds.width - 63 - 12 - 16 - 11
        name.frame = CGRect(x: 63, y: 13, width: w, height: 18)
        sub.frame = CGRect(x: 63, y: 33, width: w, height: 16)
        arrow.frame = CGRect(x: bounds.width - 28, y: 23, width: 16, height: 16)
    }
}

/// 워크스페이스 글의 [바로가기]
final class OtGoButton: UIView {
    private let text = UILabel(), arrow = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 14; layer.cornerCurve = .continuous
        text.text = "바로가기"; text.font = .ft(15, .semibold)
        arrow.contentMode = .center
        addSubview(text); addSubview(arrow)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(mine: Bool) {
        let ink: UIColor = mine ? .white : UIColor(ft: 0x1B64DA)
        backgroundColor = mine ? UIColor.white.withAlphaComponent(0.22) : UIColor(ft: 0xE8F3FF)
        text.textColor = ink
        arrow.image = ChatGlyph.image("of-arrowRight", 15, ink)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = ceil(text.intrinsicContentSize.width), x = (bounds.width - w - 19) / 2
        text.frame = CGRect(x: x, y: 0, width: w, height: bounds.height)
        arrow.frame = CGRect(x: x + w + 4, y: (bounds.height - 15) / 2, width: 15, height: 15)
    }
}

/// 공감 알약 하나 — 그림 + 수(내가 넣은 것은 파랑 테)
final class OtReactChip: UIView {
    private let face = UIImageView(), letter = UILabel(), count = UILabel()
    private(set) var emoji = ""
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 12
        backgroundColor = OtColor.bubble
        face.contentMode = .scaleAspectFit
        letter.font = .systemFont(ofSize: 14)
        count.font = .ft(12, .semibold)
        [face, letter, count].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ c: OtBox.Chip) {
        emoji = c.emoji
        let image = OtEmoji.image(c.emoji)
        face.image = image
        letter.text = image == nil ? c.emoji : nil
        count.text = "\(c.count)"
        count.textColor = c.mine ? OtColor.blue : OtColor.ink2
        layer.borderWidth = c.mine ? 1 : 0
        layer.borderColor = OtColor.blue.cgColor
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        face.frame = CGRect(x: 6, y: 4, width: 16, height: 16)
        letter.frame = CGRect(x: 6, y: 3, width: 18, height: 18)
        count.frame = CGRect(x: 25, y: 0, width: bounds.width - 25, height: 24)
    }
}

/// 공감 더하기 ☺+
final class OtReactAdd: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 12
        backgroundColor = OtColor.bubble
        let face = UIImageView(image: ChatGlyph.image("of-emoji", 15, OtColor.ink2)), back = UIView(), plus = UIImageView(image: ChatGlyph.image("of-plus", 8, OtColor.ink2))
        face.frame = CGRect(x: 6.5, y: 4.5, width: 15, height: 15)
        back.frame = CGRect(x: 16, y: 2, width: 9, height: 9)
        back.layer.cornerRadius = 4.5
        back.backgroundColor = OtColor.bubble
        plus.frame = CGRect(x: 0.5, y: 0.5, width: 8, height: 8)
        back.addSubview(plus)
        addSubview(face); addSubview(back)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}
