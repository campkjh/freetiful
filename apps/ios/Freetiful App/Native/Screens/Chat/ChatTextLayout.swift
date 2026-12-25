import UIKit

/// 말풍선 글 — 한 번 잰 배치로 그대로 그린다(높이 계산과 그림이 어긋나지 않고, 스크롤 중 다시 재지 않는다)
@MainActor
final class ChatTextLayout {
    static let lineHeight: CGFloat = 22.4
    private static let cache: NSCache<NSString, ChatTextLayout> = { let c = NSCache<NSString, ChatTextLayout>(); c.countLimit = 600; return c }()
    private static let url = try! NSRegularExpression(pattern: #"https?://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+|(?<![A-Za-z0-9@._-])www\.[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+"#, options: .caseInsensitive)
    private static let mention = try! NSRegularExpression(pattern: #"@[\w가-힣]+"#)
    private static let markKey = NSAttributedString.Key("ft.mark")
    /// 시스템 링크 꾸밈(파랑)이 끼어들지 않게 따로 둔다
    private static let linkKey = NSAttributedString.Key("ft.link")

    let size: CGSize
    private let storage: NSTextStorage
    private let manager = NSLayoutManager()
    private let box: NSTextContainer
    private let lift: CGFloat
    private var marks: [(rect: CGRect, color: UIColor)] = []

    static func make(_ text: String, mine: Bool, width: CGFloat, term: String = "", current: Bool = false) -> ChatTextLayout {
        let key = "\(mine ? 1 : 0)|\(Int(width))|\(term)|\(current ? 1 : 0)|\(text)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let made = ChatTextLayout(text, mine: mine, width: width, term: term, current: current)
        cache.setObject(made, forKey: key)
        return made
    }

    private init(_ text: String, mine: Bool, width: CGFloat, term: String, current: Bool) {
        let font = UIFont.ft(16), color: UIColor = mine ? .white : .ftInk
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = Self.lineHeight
        style.maximumLineHeight = Self.lineHeight
        style.lineBreakMode = .byWordWrapping
        // 낱말 가운데서 줄이 바뀌지 않게(웹 keep-all)
        style.lineBreakStrategy = .hangulWordPriority
        let body = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .kern: -0.16])
        let ns = text as NSString, whole = NSRange(location: 0, length: ns.length)
        var links: [NSRange] = []
        for hit in Self.url.matches(in: text, range: whole) {
            // 끝에 붙은 문장부호는 주소에서 뺀다
            var r = hit.range
            while r.length > 1, ".,!?;:)]}>\"'`·…".contains(ns.substring(with: NSRange(location: r.location + r.length - 1, length: 1))) { r.length -= 1 }
            let raw = ns.substring(with: r)
            guard let link = URL(string: raw.lowercased().hasPrefix("www.") ? "https://" + raw : raw) else { continue }
            links.append(r)
            body.addAttributes([Self.linkKey: link, .underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: color], range: r)
        }
        for hit in Self.mention.matches(in: text, range: whole) where !links.contains(where: { NSIntersectionRange($0, hit.range).length > 0 }) {
            let tone: UIColor = mine ? .white : UIColor(ft: 0x0A84FF)
            body.addAttributes([.font: UIFont.ft(16, .bold), .foregroundColor: tone, Self.markKey: tone.withAlphaComponent(0.15)], range: hit.range)
        }
        if !term.isEmpty {
            var from = whole
            while from.length > 0 {
                let r = ns.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: from)
                guard r.location != NSNotFound, r.length > 0 else { break }
                body.addAttributes([.foregroundColor: UIColor.ftInk, Self.markKey: UIColor(ft: current ? 0xFFC933 : 0xFFEBA0)], range: r)
                from = NSRange(location: r.location + r.length, length: ns.length - r.location - r.length)
            }
        }
        storage = NSTextStorage(attributedString: body)
        box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        box.lineFragmentPadding = 0
        manager.addTextContainer(box)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: box)
        let used = manager.usedRect(for: box)
        // 줄 높이를 늘리면 글자가 줄 아래쪽에 붙는다 → 늘어난 만큼의 반을 올려 가운데로
        lift = (Self.lineHeight - font.lineHeight) / 2
        size = CGSize(width: min(width, ceil(used.width)), height: ceil(used.height))
        storage.enumerateAttribute(Self.markKey, in: whole) { value, range, _ in
            guard let tone = value as? UIColor else { return }
            let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            manager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: box) { rect, _ in
                self.marks.append((rect.insetBy(dx: -1.5, dy: 1), tone))
            }
        }
    }

    /// top 부터 height 만큼만 그린다(아주 긴 글은 여러 장으로 나눠 그린다)
    func draw(top: CGFloat, height: CGFloat) {
        let area = CGRect(x: -4, y: top - 2, width: size.width + 8, height: height + 4)
        for m in marks where m.rect.intersects(area) { m.color.setFill(); UIBezierPath(roundedRect: m.rect.offsetBy(dx: 0, dy: -top), cornerRadius: 4).fill() }
        let glyphs = manager.glyphRange(forBoundingRect: area, in: box)
        manager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: 0, y: -lift - top))
    }

    /// 누른 자리의 주소
    func link(at p: CGPoint) -> URL? {
        guard storage.length > 0 else { return nil }
        let glyph = manager.glyphIndex(for: p, in: box)
        let line = manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).insetBy(dx: -4, dy: -4)
        guard line.contains(p) else { return nil }
        return storage.attribute(Self.linkKey, at: manager.characterIndexForGlyph(at: glyph), effectiveRange: nil) as? URL
    }
}

/// 잰 배치를 그대로 그리는 칸
final class ChatTextView: UIView {
    private final class Tile: UIView {
        var box: ChatTextLayout?
        var top: CGFloat = 0
        override func draw(_ rect: CGRect) { box?.draw(top: top, height: bounds.height) }
    }
    private static let tall: CGFloat = 1500
    private var tiles: [Tile] = []
    var box: ChatTextLayout? { didSet { if oldValue !== box { build() } } }

    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let box else { return }
        // 화면 그림 한 장의 한도보다 긴 글도 비지 않게 나눠 그린다
        let count = max(1, Int(ceil(box.size.height / Self.tall)))
        while tiles.count < count { let t = Tile(); t.isOpaque = false; t.backgroundColor = .clear; tiles.append(t); addSubview(t) }
        while tiles.count > count { tiles.removeLast().removeFromSuperview() }
        for (i, t) in tiles.enumerated() {
            t.top = CGFloat(i) * Self.tall
            // 글자 획이 가장자리에서 잘리지 않게 양옆에 여유
            t.frame = CGRect(x: 0, y: t.top, width: box.size.width + 3, height: min(Self.tall, box.size.height - t.top) + (i == count - 1 ? 3 : 0))
            t.box = box
            t.setNeedsDisplay()
        }
    }
}
