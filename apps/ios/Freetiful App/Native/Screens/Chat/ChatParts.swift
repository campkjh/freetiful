import SwiftUI
import UIKit

/// 상대 사진 — 없으면 회색 사람(웹 default-profile.svg 와 같은 그림)
enum ChatFace {
    static let blank: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 178, height: 178)).image { _ in
        UIColor(ft: 0xEEF0F3).setFill()
        UIBezierPath(rect: CGRect(x: 0, y: 0, width: 178, height: 178)).fill()
        UIColor(ft: 0xB9BEC8).setFill()
        UIBezierPath(arcCenter: CGPoint(x: 89, y: 68), radius: 34, startAngle: 0, endAngle: .pi * 2, clockwise: true).fill()
        let body = UIBezierPath()
        body.move(to: CGPoint(x: 28, y: 178))
        body.addCurve(to: CGPoint(x: 89, y: 113), controlPoint1: CGPoint(x: 31.4, y: 136.2), controlPoint2: CGPoint(x: 57.2, y: 113))
        body.addCurve(to: CGPoint(x: 150, y: 178), controlPoint1: CGPoint(x: 120.8, y: 113), controlPoint2: CGPoint(x: 146.6, y: 136.2))
        body.close()
        body.fill()
    }
    static func src(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty, !s.contains("/images/default-profile.") else { return nil }
        return s
    }
}

struct ChatAvatar: View {
    let src: String?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let s = ChatFace.src(src) { FTImage(s, side: size, anchor: UnitPoint(x: 0.5, y: 0.25), placeholder: Color(ft: 0xEEF0F3)) }
            else { Image(uiImage: ChatFace.blank).resizable().scaledToFill() }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// 원본 색으로 담긴 그림도 한 색으로 칠한다(웹 TintIcon 과 같은 일)
@MainActor
enum ChatGlyph {
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String, _ size: CGFloat, _ tint: UIColor) -> UIImage? {
        let key = "\(name)|\(size)|\(tint.description)"
        if let hit = cache[key] { return hit }
        guard let source = UIImage(named: name) else { return nil }
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            let k = min(size / max(source.size.width, 1), size / max(source.size.height, 1)), w = source.size.width * k, h = source.size.height * k
            source.withTintColor(tint, renderingMode: .alwaysOriginal).draw(in: CGRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h))
        }.withRenderingMode(.alwaysOriginal)
        cache[key] = image
        return image
    }
}

/// 메뉴 · 밀기 단추의 줄 — 에셋 그림은 원래 크기로 커지므로 크기를 정해 넣는다. 색을 안 주면 그림 본래 색
struct ChatLabel: View {
    let title: String, icon: String, tint: UIColor?, size: CGFloat
    init(_ title: String, _ icon: String, _ tint: UIColor? = nil, _ size: CGFloat = 24) { self.title = title; self.icon = icon; self.tint = tint; self.size = size }
    var body: some View {
        Label { Text(title) } icon: {
            if let image = tint.map({ ChatGlyph.image(icon, size, $0) }) ?? FTGlyph.image(icon, size) { Image(uiImage: image) }
        }
    }
}

/// 입력 중 점 세 개 — 차례로 떠오른다(그림은 시스템이 돌려 화면이 바빠도 끊기지 않는다)
final class ChatDotsView: UIView {
    private let dots: [CALayer]
    private let dot: CGFloat, gap: CGFloat

    init(dot: CGFloat, gap: CGFloat, color: UIColor) {
        self.dot = dot; self.gap = gap
        dots = (0..<3).map { _ in
            let l = CALayer()
            l.backgroundColor = color.cgColor
            l.cornerRadius = dot / 2
            return l
        }
        super.init(frame: CGRect(x: 0, y: 0, width: dot * 3 + gap * 2, height: dot))
        dots.forEach(layer.addSublayer)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: dot * 3 + gap * 2, height: dot) }
    override func layoutSubviews() {
        super.layoutSubviews()
        for (i, l) in dots.enumerated() { l.frame = CGRect(x: CGFloat(i) * (dot + gap), y: (bounds.height - dot) / 2, width: dot, height: dot) }
    }
    override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { start() } }

    func start() {
        guard !UIAccessibility.isReduceMotionEnabled else { dots.forEach { $0.opacity = 0.6 }; return }
        for (i, l) in dots.enumerated() {
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.35, 1, 0.35, 0.35]
            let rise = CAKeyframeAnimation(keyPath: "transform.translation.y")
            rise.values = [0, -3, 0, 0]
            for a in [fade, rise] { a.keyTimes = [0, 0.3, 0.6, 1]; a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3) }
            let group = CAAnimationGroup()
            group.animations = [fade, rise]
            group.duration = 1.1
            group.repeatCount = .infinity
            group.beginTime = CACurrentMediaTime() + Double(i) * 0.16
            group.fillMode = .backwards
            group.isRemovedOnCompletion = false
            l.add(group, forKey: "dot")
        }
    }
}

struct ChatDots: UIViewRepresentable {
    var dot: CGFloat = 5
    var gap: CGFloat = 3
    var color: UIColor = .ftHint
    func makeUIView(context: Context) -> ChatDotsView { ChatDotsView(dot: dot, gap: gap, color: color) }
    func updateUIView(_ v: ChatDotsView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChatDotsView, context: Context) -> CGSize? { uiView.intrinsicContentSize }
}

/// 글 속 검색어 표시(목록 = 파란 굵은 글자)
enum ChatMark {
    static func text(_ source: String, _ term: String, size: CGFloat, base: FTWeight) -> AttributedString {
        var out = AttributedString(source)
        out.font = .ft(size, base)
        let words = term.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return out }
        var from = source.startIndex
        while let hit = source.range(of: words, options: [.caseInsensitive, .diacriticInsensitive], range: from..<source.endIndex) {
            if let a = AttributedString.Index(hit.lowerBound, within: out), let b = AttributedString.Index(hit.upperBound, within: out) {
                out[a..<b].foregroundColor = .ftBlue
                out[a..<b].font = .ft(size, .bold)
            }
            from = hit.upperBound
        }
        return out
    }
}

extension View {
    /// 머리줄에 닿는 가로 스크롤에 시스템이 그어 주는 선 · 흐림을 끈다
    @ViewBuilder
    func chatPlainEdges() -> some View { if #available(iOS 26.0, *) { scrollEdgeEffectHidden(true, for: .all) } else { self } }
}
