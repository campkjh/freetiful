import SwiftUI
import UIKit

/// 표로 보기 — 줄 번호와 머리글이 붙어 있고, 제목 칸은 옆으로 밀어도 왼쪽에 남는다. 칸을 누르면 그 줄의 그 칸을 연다
struct WsTable: UIViewRepresentable {
    let sheet: WsSheet
    let rows: [WsRow]
    let flash: Int?
    let open: (WsRow, Int) -> Void

    func makeCoordinator() -> WsTableHost { WsTableHost() }
    func makeUIView(context: Context) -> UICollectionView { context.coordinator.view }
    func updateUIView(_ v: UICollectionView, context: Context) { context.coordinator.update(self) }
}

@MainActor
final class WsTableHost: NSObject, UICollectionViewDataSource, UICollectionViewDelegate {
    private let layout = WsTableLayout()
    private(set) lazy var view: UICollectionView = {
        let v = UICollectionView(frame: .zero, collectionViewLayout: layout)
        v.backgroundColor = .white
        v.dataSource = self
        v.delegate = self
        v.isDirectionalLockEnabled = true
        v.alwaysBounceVertical = true
        v.showsHorizontalScrollIndicator = false
        v.keyboardDismissMode = .onDrag
        v.contentInset.bottom = 24
        v.register(WsTableCell.self, forCellWithReuseIdentifier: "c")
        return v
    }()
    private var now: WsTable?
    private var titleCol: Int?

    func update(_ next: WsTable) {
        let old = now
        now = next
        let fresh = old?.sheet.name != next.sheet.name || old?.sheet.headers != next.sheet.headers
        if fresh || old?.rows != next.rows {
            titleCol = next.sheet.col(.title) ?? next.rows.first.flatMap { WsSummary(next.sheet, $0).titleCol }
            if fresh { layout.widths = widths(next) }
            layout.stick = titleCol.map { $0 + 1 }
            layout.count = next.rows.count
            layout.invalidateLayout()
            view.reloadData()
            if fresh { view.setContentOffset(.zero, animated: false) }
        } else if old?.flash != next.flash { view.reloadData() }
        // 가리킨 줄이 안 보이면 그리로
        if let r = next.flash, old?.flash != r, let i = next.rows.firstIndex(where: { $0.r == r }) { view.layoutIfNeeded(); layout.reveal(i, in: view) }
    }

    /// 칸 너비 — 머리글과 앞 줄들의 글 길이에 맞춘다
    private func widths(_ t: WsTable) -> [CGFloat] {
        let head = UIFont.ft(12.5, .bold), body = UIFont.ft(14)
        func wide(_ s: String, _ f: UIFont) -> CGFloat { (String(s.prefix(40)) as NSString).size(withAttributes: [.font: f]).width }
        let columns = max(t.sheet.headers.count, t.rows.prefix(60).map(\.cells.count).max() ?? 0, 1)
        return [44] + (0..<columns).map { c in
            // 상태는 알약(12.5 굵게 + 안쪽 18 + 바깥 16)으로 그린다
            let pill = t.sheet.kinds[c] == .status
            let most = t.rows.prefix(60).map { wide($0.trimmed(c), pill ? head : body) }.max() ?? 0
            return min(c == titleCol ? 168 : 200, max(64, wide(t.sheet.title(c), head) + 26, most + (pill ? 37 : 26))).rounded(.up)
        }
    }

    func numberOfSections(in v: UICollectionView) -> Int { (now?.rows.count ?? 0) + 1 }
    func collectionView(_ v: UICollectionView, numberOfItemsInSection s: Int) -> Int { layout.widths.count }
    func collectionView(_ v: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
        let cell = v.dequeueReusableCell(withReuseIdentifier: "c", for: i) as! WsTableCell
        guard let now else { return cell }
        let c = i.item - 1
        if i.section == 0 { cell.head(c < 0 ? "" : now.sheet.title(c)); return cell }
        let row = now.rows[i.section - 1]
        if c < 0 { cell.number(row.r) } else { cell.body(row, c, now.sheet, title: c == titleCol, lit: now.flash == row.r) }
        return cell
    }
    func collectionView(_ v: UICollectionView, shouldHighlightItemAt i: IndexPath) -> Bool { i.section > 0 }
    func collectionView(_ v: UICollectionView, didSelectItemAt i: IndexPath) {
        v.deselectItem(at: i, animated: true)
        guard i.section > 0, let now, let row = now.rows[safe: i.section - 1] else { return }
        FTHaptic.tap()
        now.open(row, max(0, i.item - 1))
    }
}

/// 줄 = 섹션, 칸 = 아이템. 첫 섹션(머리글) · 첫 칸(줄 번호) · 제목 칸이 붙는다
private final class WsTableLayout: UICollectionViewLayout {
    static let head: CGFloat = 38, line: CGFloat = 48
    /// 글 길이에 맞춘 너비. 표가 화면보다 좁으면 줄 번호만 빼고 고르게 넓혀 오른쪽이 비지 않게 한다
    var widths: [CGFloat] = [] { didSet { fit() } }
    var count = 0
    var stick: Int?
    private var shown: [CGFloat] = [], xs: [CGFloat] = [0], room: CGFloat = 0

    private func fit() {
        let number = widths.first ?? 0, rest = widths.reduce(0, +) - number
        let k = rest > 0 && number + rest < room ? (room - number) / rest : 1
        shown = widths.enumerated().map { $0 == 0 ? $1 : $1 * k }
        xs = shown.reduce(into: [0]) { $0.append($0.last! + $1) }
    }
    override func prepare() {
        super.prepare()
        let now = collectionView.map { $0.bounds.width - $0.adjustedContentInset.left - $0.adjustedContentInset.right } ?? 0
        if now != room { room = now; fit() }
    }

    override var collectionViewContentSize: CGSize { CGSize(width: xs.last ?? 0, height: Self.head + CGFloat(count) * Self.line) }
    override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool { true }
    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard !widths.isEmpty else { return nil }
        let first = max(0, Int((rect.minY - Self.head) / Self.line)), last = min(count - 1, Int((rect.maxY - Self.head) / Self.line))
        let columns = widths.indices.filter { $0 == 0 || $0 == stick || (xs[$0] < rect.maxX && xs[$0 + 1] > rect.minX) }
        let sections = [0] + (first <= last ? Array((first + 1)...(last + 1)) : [])
        return sections.flatMap { s in columns.compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: s)) } }
    }
    override func layoutAttributesForItem(at i: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard let v = collectionView, widths.indices.contains(i.item) else { return nil }
        let a = UICollectionViewLayoutAttributes(forCellWith: i), at = v.contentOffset, left = max(0, at.x)
        let x = i.item == 0 ? left : i.item == stick ? max(xs[i.item], left + shown[0]) : xs[i.item]
        let y = i.section == 0 ? max(0, at.y) : Self.head + CGFloat(i.section - 1) * Self.line
        a.frame = CGRect(x: x, y: y, width: shown[i.item], height: i.section == 0 ? Self.head : Self.line)
        a.zIndex = (i.section == 0 ? 4 : 0) + (i.item == 0 ? 3 : i.item == stick ? 2 : 0)
        return a
    }
    func reveal(_ row: Int, in v: UICollectionView) {
        let y = Self.head + CGFloat(row) * Self.line, top = v.contentOffset.y + Self.head, bottom = v.contentOffset.y + v.bounds.height - v.contentInset.bottom - Self.line
        guard y < top || y > bottom else { return }
        let most = max(0, collectionViewContentSize.height + v.contentInset.bottom - v.bounds.height)
        v.setContentOffset(CGPoint(x: v.contentOffset.x, y: min(most, max(0, y - v.bounds.height / 2))), animated: false)
    }
}

private final class WsTableCell: UICollectionViewCell {
    private let label = UILabel(), pill = UIView(), right = UIView(), under = UIView()
    private var fill = UIColor.white
    private var centered = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.numberOfLines = 2
        label.lineBreakMode = .byTruncatingTail
        pill.layer.cornerRadius = 8
        pill.layer.cornerCurve = .continuous
        for line in [right, under] { line.backgroundColor = UIColor(ft: 0xEEF0F3) }
        for v in [pill, label, right, under] { contentView.addSubview(v) }
        isAccessibilityElement = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var isHighlighted: Bool { didSet { UIView.animate(withDuration: 0.15) { self.contentView.backgroundColor = self.isHighlighted ? .ftFill : self.fill } } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = contentView.bounds, hair = 1 / max(1, traitCollection.displayScale)
        right.frame = CGRect(x: b.width - hair, y: 0, width: hair, height: b.height)
        under.frame = CGRect(x: 0, y: b.height - hair, width: b.width, height: hair)
        if pill.isHidden { label.frame = centered ? b : b.insetBy(dx: 12, dy: 4) } else {
            let w = min(b.width - 16, label.sizeThatFits(CGSize(width: 1000, height: 24)).width + 18)
            pill.frame = CGRect(x: 8, y: (b.height - 24) / 2, width: w, height: 24)
            label.frame = pill.frame.insetBy(dx: 9, dy: 0)
        }
    }
    private func paint(_ text: String, _ size: CGFloat, _ weight: FTWeight, _ color: UIColor, _ back: UIColor, center: Bool = false) {
        label.attributedText = nil
        label.text = text
        label.font = .ft(size, weight)
        label.textColor = color
        label.numberOfLines = 2
        label.alpha = 1
        centered = center
        label.textAlignment = center ? .center : .natural
        pill.isHidden = true
        fill = back
        contentView.backgroundColor = back
        accessibilityLabel = text
        accessibilityTraits = .staticText
        setNeedsLayout()
    }
    func head(_ text: String) { paint(text, 12.5, .bold, .ftSub, UIColor(ft: 0xF7F8FA)); label.numberOfLines = 1; accessibilityTraits = .header }
    func number(_ r: Int) { paint("\(r)", 11.5, .semibold, UIColor(ft: 0xB0B8C1), UIColor(ft: 0xF7F8FA), center: true); accessibilityLabel = "\(r)행" }
    func body(_ row: WsRow, _ c: Int, _ sheet: WsSheet, title: Bool, lit: Bool) {
        let kind = sheet.kinds[c] ?? .text, text = row.trimmed(c), done = sheet.col(.status).map { WsText.isDone(row.cell($0)) } ?? false
        var color = title ? UIColor.ftInk : UIColor(ft: 0x333D4B)
        if kind == .date, !done, let day = CalDay(row.d[c]) { if day < .today { color = .ftRed } else if day == .today { color = .ftBlue } }
        paint(text, 14, title ? .bold : .regular, color, lit ? UIColor(ft: 0xEDF4FF) : .white)
        if kind == .status, !text.isEmpty {
            let tone = WsText.tone(text)
            label.font = .ft(12.5, .bold)
            label.textColor = UIColor(tone.fg)
            label.numberOfLines = 1
            pill.backgroundColor = UIColor(tone.bg)
            pill.isHidden = false
        } else if done {
            label.alpha = 0.62
            if title { label.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.ft(14, .bold), .foregroundColor: color, .strikethroughStyle: NSUnderlineStyle.single.rawValue, .strikethroughColor: UIColor(ft: 0xB0B8C1)]) }
        }
        accessibilityLabel = "\(sheet.title(c)) \(text.isEmpty ? "비어 있음" : text)"
        accessibilityTraits = .button
    }
}
