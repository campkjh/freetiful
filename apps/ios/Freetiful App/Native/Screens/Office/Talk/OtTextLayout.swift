import UIKit

/// 말풍선 글 — 한 번 잰 배치로 그대로 그린다(높이와 그림이 어긋나지 않고, 스크롤 중 다시 재지 않는다)
@MainActor
final class OtTextLayout {
    private static let cache: NSCache<NSString, OtTextLayout> = { let c = NSCache<NSString, OtTextLayout>(); c.countLimit = 900; return c }()
    private static let markKey = NSAttributedString.Key("ot.mark")
    /// 시스템 링크 꾸밈(파랑)이 끼어들지 않게 따로 둔다
    private static let linkKey = NSAttributedString.Key("ot.link")

    let size: CGSize
    private let storage: NSTextStorage
    private let manager = NSLayoutManager()
    private let box: NSTextContainer
    private let lift: CGFloat
    private var marks: [(rect: CGRect, color: UIColor)] = []

    /// 말풍선 본문. names = 태그로 칠할 이름(@전체 · 내 이름 포함), me = 내 이름, term = 방 안 검색어
    static func body(_ text: String, mine: Bool, width: CGFloat, names: [String], me: String, term: String) -> OtTextLayout {
        var h = Hasher()
        h.combine(names); h.combine(me)
        let key = "b\(mine ? 1 : 0)|\(Int(width))|\(term)|\(text.contains("@") ? h.finalize() : 0)|\(text)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let ink: UIColor = mine ? .white : OtColor.ink
        let body = styled(text, size: 15, line: 20, color: ink)
        let ns = text as NSString
        for r in OtText.linkRanges(text) {
            guard let url = URL(string: ns.substring(with: r)) ?? URL(string: ns.substring(with: r).addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") else { continue }
            let tone = mine ? ink : OtColor.blue
            body.addAttributes([linkKey: url, .foregroundColor: tone, .underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: tone], range: r)
        }
        for r in OtMention.ranges(text, names: names) {
            if mine { body.addAttributes([.font: UIFont.ft(15, .bold), .foregroundColor: UIColor.white], range: r) }
            else if !me.isEmpty, ns.substring(with: r) == "@" + me { body.addAttributes([.foregroundColor: OtColor.ink, markKey: UIColor(ft: 0x3182F6, 0.2)], range: r) }
            else { body.addAttribute(.foregroundColor, value: OtColor.blue, range: r) }
        }
        if !term.isEmpty {
            var from = NSRange(location: 0, length: ns.length)
            while from.length > 0 {
                let r = ns.range(of: term, options: [.caseInsensitive], range: from)
                guard r.location != NSNotFound, r.length > 0 else { break }
                body.addAttributes([.foregroundColor: OtColor.ink, markKey: UIColor(ft: 0xBFDBFF)], range: r)
                from = NSRange(location: NSMaxRange(r), length: ns.length - NSMaxRange(r))
            }
        }
        let made = OtTextLayout(body, width: width, line: 20, font: 15)
        cache.setObject(made, forKey: key)
        return made
    }
    /// 꾸밈 없는 글(워크스페이스 경로 · 이미지 분석)
    static func plain(_ text: String, size: CGFloat, line: CGFloat, color: UIColor, width: CGFloat) -> OtTextLayout {
        let key = "p\(size)|\(color.description)|\(Int(width))|\(text)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let made = OtTextLayout(styled(text, size: size, line: line, color: color), width: width, line: line, font: size)
        cache.setObject(made, forKey: key)
        return made
    }
    /// 이모지만 있는 글 — 하나면 72, 둘 셋이면 48
    static func emoji(_ text: String, count: Int) -> OtTextLayout {
        let size: CGFloat = count == 1 ? 72 : 48, line = (size * 1.08).rounded()
        let key = "e\(count)|\(text)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let made = OtTextLayout(styled(text, size: size, line: line, color: OtColor.ink, kern: 2), width: 280, line: line, font: size)
        cache.setObject(made, forKey: key)
        return made
    }

    private static func styled(_ text: String, size: CGFloat, line: CGFloat, color: UIColor, kern: CGFloat = -0.2) -> NSMutableAttributedString {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = line
        p.maximumLineHeight = line
        p.lineBreakMode = .byWordWrapping
        return NSMutableAttributedString(string: text, attributes: [.font: UIFont.ft(size), .foregroundColor: color, .paragraphStyle: p, .kern: kern])
    }

    private init(_ body: NSAttributedString, width: CGFloat, line: CGFloat, font: CGFloat) {
        storage = NSTextStorage(attributedString: body)
        box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        box.lineFragmentPadding = 0
        manager.addTextContainer(box)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: box)
        let used = manager.usedRect(for: box)
        // 줄 높이를 늘리면 글자가 줄 아래쪽에 붙는다 → 늘어난 만큼의 반을 올려 가운데로
        lift = (line - UIFont.ft(font).lineHeight) / 2
        size = CGSize(width: min(width, ceil(used.width)), height: ceil(used.height))
        storage.enumerateAttribute(Self.markKey, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let tone = value as? UIColor else { return }
            let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            manager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: box) { rect, _ in
                self.marks.append((rect.insetBy(dx: -1, dy: 1), tone))
            }
        }
    }

    /// top 부터 height 만큼만 그린다(아주 긴 글은 여러 장으로 나눠 그린다)
    func draw(top: CGFloat, height: CGFloat) {
        let area = CGRect(x: -4, y: top - 2, width: size.width + 8, height: height + 4)
        for m in marks where m.rect.intersects(area) { m.color.setFill(); UIBezierPath(roundedRect: m.rect.offsetBy(dx: 0, dy: -top), cornerRadius: 3).fill() }
        manager.drawGlyphs(forGlyphRange: manager.glyphRange(forBoundingRect: area, in: box), at: CGPoint(x: 0, y: -lift - top))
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
final class OtTextView: UIView {
    private final class Tile: UIView {
        var box: OtTextLayout?
        var top: CGFloat = 0
        override func draw(_ rect: CGRect) { box?.draw(top: top, height: bounds.height) }
    }
    private static let tall: CGFloat = 1500
    private var tiles: [Tile] = []
    var box: OtTextLayout? { didSet { if oldValue !== box { build() } } }

    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let box else { tiles.forEach { $0.removeFromSuperview() }; tiles = []; return }
        // 화면 그림 한 장의 한도보다 긴 글도 비지 않게 나눠 그린다
        let count = max(1, Int(ceil(box.size.height / Self.tall)))
        while tiles.count < count { let t = Tile(); t.isOpaque = false; t.backgroundColor = .clear; tiles.append(t); addSubview(t) }
        while tiles.count > count { tiles.removeLast().removeFromSuperview() }
        for (i, t) in tiles.enumerated() {
            t.top = CGFloat(i) * Self.tall
            // 글자 획이 가장자리에서 잘리지 않게 여유
            t.frame = CGRect(x: 0, y: t.top, width: box.size.width + 3, height: min(Self.tall, box.size.height - t.top) + (i == count - 1 ? 3 : 0))
            t.box = box
            t.setNeedsDisplay()
        }
    }
}
