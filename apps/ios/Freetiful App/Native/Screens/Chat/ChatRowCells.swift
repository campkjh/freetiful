import SwiftUI
import UIKit

/// 날짜 줄
final class ChatDayCell: UICollectionViewCell {
    private let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .ft(13)
        label.textColor = .ftHint
        label.textAlignment = .center
        contentView.addSubview(label)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ text: String) { label.text = text }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds }
}

/// 상대가 치는 중
final class ChatTypingCell: UICollectionViewCell {
    private let bubble = UIView()
    private let dots = ChatDotsView(dot: 7, gap: 5, color: UIColor(ft: 0xA4ABBA))
    override init(frame: CGRect) {
        super.init(frame: frame)
        bubble.backgroundColor = UIColor(ft: 0xF2F3F5)
        bubble.layer.cornerRadius = 17.5
        bubble.addSubview(dots)
        contentView.addSubview(bubble)
        isAccessibilityElement = true
        accessibilityLabel = "상대가 입력 중"
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let left = max(12, (bounds.width - 680) / 2) + 48
        bubble.bounds = CGRect(x: 0, y: 0, width: 63, height: 35)
        bubble.center = CGPoint(x: left + 31.5, y: 14 + 17.5)
        dots.frame = CGRect(x: 16, y: 14, width: 31, height: 7)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        dots.start()
        bubble.alpha = 0
        bubble.transform = CGAffineTransform(translationX: -8, y: 6).scaledBy(x: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .allowUserInteraction) {
            self.bubble.alpha = 1
            self.bubble.transform = .identity
        }
    }
}

/// 견적 · 예약 · 안내 카드(SwiftUI 로 그린 것)
final class ChatCardCell: UICollectionViewCell {
    private(set) var rowId = ""
    private(set) var stamp = 0
    private(set) var span: CGFloat = 0
    private let flash = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        flash.backgroundColor = UIColor(ft: 0x007AFF, 0.12)
        flash.alpha = 0
        flash.isUserInteractionEnabled = false
        backgroundView = UIView()
        backgroundView?.addSubview(flash)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ row: ChatRow, _ view: AnyView, width: CGFloat, column: CGFloat) {
        rowId = row.id
        stamp = row.stamp
        span = width
        contentConfiguration = UIHostingConfiguration {
            view.frame(width: column, alignment: .top).frame(width: width, height: row.height, alignment: .top).id(row.id)
        }
        .margins(.all, 0)
    }
    override func layoutSubviews() { super.layoutSubviews(); flash.frame = bounds }
    override func prepareForReuse() {
        super.prepareForReuse()
        contentView.layer.removeAllAnimations()
        flash.layer.removeAllAnimations()
        flash.alpha = 0
    }
    func grow() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        contentView.alpha = 0
        contentView.transform = CGAffineTransform(translationX: 0, y: 12).scaledBy(x: 0.94, y: 0.94)
        UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .allowUserInteraction) {
            self.contentView.alpha = 1
            self.contentView.transform = .identity
        }
    }
    func flashOnce() {
        flash.layer.removeAllAnimations()
        flash.alpha = 0
        UIView.animateKeyframes(withDuration: 1.2, delay: 0.12, options: .allowUserInteraction) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.3) { self.flash.alpha = 1 }
            UIView.addKeyframe(withRelativeStartTime: 0.3, relativeDuration: 0.7) { self.flash.alpha = 0 }
        }
    }
}
