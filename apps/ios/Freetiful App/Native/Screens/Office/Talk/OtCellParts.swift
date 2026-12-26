import SwiftUI
import UIKit

extension UIView {
    /// 톡 튀어나오기
    func ftPop() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
        alpha = 0
        UIView.animate(springDuration: 0.36, bounce: 0.3, options: .allowUserInteraction) { self.transform = .identity; self.alpha = 1 }
    }
}

/// 나를 부른 글 줄 — 왼쪽 파랑 선과 옅은 파랑 바탕
final class OtMentionTint: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private let bar = UIView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        let g = layer as! CAGradientLayer, tone = UIColor(ft: 0x3182F6, 0.075)
        g.colors = [tone.cgColor, tone.cgColor, UIColor(ft: 0x3182F6, 0).cgColor]
        g.locations = [0, 0.45, 0.95]
        g.startPoint = CGPoint(x: 0, y: 0.5); g.endPoint = CGPoint(x: 1, y: 0.5)
        bar.backgroundColor = UIColor(ft: 0x3182F6, 0.6)
        addSubview(bar)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); bar.frame = CGRect(x: 0, y: 0, width: 3, height: bounds.height) }
}

/// 말풍선 위 분류 칩
final class OtCategoryChip: UIView {
    private let text = UILabel(), star = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 10
        text.font = .ft(11, .bold)
        addSubview(text); addSubview(star)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ c: OtCategory, ai: Bool) {
        backgroundColor = c.fill
        text.text = c.label; text.textColor = c.ink
        star.isHidden = !ai
        if ai { star.image = ChatGlyph.image("of-twinkle", 9, c.ink) }
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        star.frame = CGRect(x: 7, y: 5.5, width: 9, height: 9)
        let x: CGFloat = star.isHidden ? 7 : 19
        text.frame = CGRect(x: x, y: 0, width: bounds.width - x - 6, height: 20)
    }
}

/// 동그란 작은 단추 그림(다시 보내기 · 보내지 않기 · 공유)
final class OtRoundIcon: UIView {
    init(_ icon: String, _ size: CGFloat, _ ink: UIColor, _ back: UIColor, _ side: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        backgroundColor = back
        layer.cornerRadius = side / 2
        isUserInteractionEnabled = false
        let v = UIImageView(image: ChatGlyph.image(icon, size, ink))
        v.contentMode = .center
        v.frame = bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(v)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

/// 사진을 AI 가 읽은 글
final class OtSummaryView: UIView {
    private let star = UIImageView(image: ChatGlyph.image("of-twinkle", 11, OtColor.blue)), title = UILabel(), text = OtTextView(frame: .zero)
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        layer.cornerRadius = 14; layer.cornerCurve = .continuous
        layer.borderWidth = 0.5; layer.borderColor = OtColor.line.cgColor
        title.text = "이미지 분석"; title.font = .ft(12, .bold); title.textColor = OtColor.blue
        star.frame = CGRect(x: 12, y: 12, width: 11, height: 11)
        title.frame = CGRect(x: 27, y: 10, width: 100, height: 15)
        [star, title, text].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ t: OtPlaced) { text.frame = t.frame; text.box = t.layout }
}

/// 'AI 가 원라인 기능과 맞춰 보는 중'
final class OtWatchingView: UIView {
    private let star = UIImageView(image: ChatGlyph.image("of-twinkle", 11, OtColor.blue)), text = UILabel()
    private var mine = false
    override init(frame: CGRect) {
        super.init(frame: frame)
        text.text = "푸리링이 프리티풀 기능과 맞춰 보는 중"
        text.font = .ft(12, .semibold); text.textColor = OtColor.blue
        addSubview(star); addSubview(text)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(mine: Bool) { self.mine = mine; setNeedsLayout() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = OtMeasure.width(text.text!, text.font), x = mine ? bounds.width - w - 15 : 0
        star.frame = CGRect(x: x, y: 2.5, width: 11, height: 11)
        text.frame = CGRect(x: x + 15, y: 0, width: w, height: 16)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        star.layer.removeAllAnimations()
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 1; a.toValue = 0.25; a.duration = 0.8; a.autoreverses = true; a.repeatCount = .infinity
        star.layer.add(a, forKey: "live")
    }
}

/// 캡처할 글 고르기의 동그라미
@MainActor
enum OtPickMark {
    private static var made: [Bool: UIImage] = [:]
    static func image(_ on: Bool) -> UIImage {
        if let hit = made[on] { return hit }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            let circle = UIBezierPath(ovalIn: CGRect(x: 0.75, y: 0.75, width: 20.5, height: 20.5))
            if on {
                OtColor.mine.setFill(); UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 22, height: 22)).fill()
                ChatGlyph.image("of-check", 13, .white)?.draw(at: CGPoint(x: 4.5, y: 4.5))
            } else { OtColor.ink4.setStroke(); circle.lineWidth = 1.5; circle.stroke() }
        }
        made[on] = image
        return image
    }
}

/// 날짜 알약 — 누르면 날짜로 이동
final class OtDayCell: UICollectionViewCell {
    let pill = UIView()
    private let text = UILabel(), arrow = UIImageView(image: ChatGlyph.image("of-arrowRight", 11, OtColor.ink2))
    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.backgroundColor = OtColor.bubble
        pill.layer.cornerRadius = 13
        text.font = .ft(12, .medium); text.textColor = OtColor.ink2
        pill.addSubview(text); pill.addSubview(arrow)
        contentView.addSubview(pill)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityHint = "날짜로 이동"
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ day: Int) {
        text.text = OtFormat.dayLabel(OtFormat.dayStart(day))
        accessibilityLabel = text.text
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = OtMeasure.width(text.text ?? "", text.font), all = 13 + w + 2 + 11 + 10
        pill.frame = CGRect(x: (bounds.width - all) / 2, y: 18, width: all, height: 26)
        text.frame = CGRect(x: 13, y: 0, width: w, height: 26)
        arrow.frame = CGRect(x: 15 + w, y: 7.5, width: 11, height: 11)
    }
}
