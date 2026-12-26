import SwiftUI
import UIKit

/// PC 의 표 — 칸을 누르면 그 자리에서 고친다. 체크 = 한 번 · 고르기/날짜 = 메뉴/달력 · 글 = 입력(Enter 저장 · Tab 다음 칸 · Esc 취소).
/// 번호와 제목 칸은 왼쪽에, 머리글은 위에 붙어 있다. 머리글을 누르면 그 칸으로 정렬
struct WsTable: UIViewRepresentable {
    let model: WsFileModel
    let sheet: WsSheet
    let rows: [WsRow]
    let sort: WsFileModel.Sort?
    let selected: Int?
    let busy: Set<String>
    /// 줄 자세히
    let open: (Int) -> Void

    func makeCoordinator() -> WsTableHost { WsTableHost() }
    func makeUIView(context: Context) -> UICollectionView { context.coordinator.view }
    func updateUIView(_ v: UICollectionView, context: Context) { context.coordinator.update(self) }
    static func dismantleUIView(_ v: UICollectionView, coordinator: WsTableHost) { coordinator.finish() }
}

@MainActor
final class WsTableHost: NSObject, UICollectionViewDataSource, UICollectionViewDelegate, UITextViewDelegate, UIPopoverPresentationControllerDelegate {
    private let layout = WsTableLayout()
    private(set) lazy var view: UICollectionView = {
        let v = UICollectionView(frame: .zero, collectionViewLayout: layout)
        v.backgroundColor = .white
        v.dataSource = self
        v.delegate = self
        v.isPrefetchingEnabled = false
        v.isDirectionalLockEnabled = true
        v.alwaysBounceVertical = true
        v.contentInset.bottom = 24
        v.register(WsTableCell.self, forCellWithReuseIdentifier: "c")
        #if targetEnvironment(macCatalyst)
        v.addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hover)))
        #endif
        return v
    }()
    private var now: WsTable?
    /// 표에 그리는 칸(제목이 맨 앞) · 왼쪽 번호로 보여 줄 순번 칸
    private var cols: [Int] = []
    private var number: Int?
    private var pointed: Int?

    func update(_ next: WsTable) {
        let old = now, fresh = old?.sheet.name != next.sheet.name || old?.sheet.headers != next.sheet.headers || old == nil
        now = next
        if fresh {
            finish()
            let shown = next.sheet.shown
            number = shown.first { next.sheet.op($0) == .auto }
            // 아무도 안 쓰는 글 칸은 표에서 뺀다(줄 상세에서 적을 수 있다)
            let used = shown.filter { c in c != number && (next.sheet.op(c) != .text || next.sheet.kinds[c] == .title || next.sheet.rows.contains { !$0.trimmed(c).isEmpty }) }
            let title = used.first { next.sheet.kinds[$0] == .title } ?? used.first { next.sheet.op($0) == .text }
            cols = (title.map { [$0] } ?? []) + used.filter { $0 != title }
            layout.widths = [52] + cols.enumerated().map { i, c in max(i == 0 ? 210 : 0, Self.wide(next.sheet, c)) }
            layout.stick = cols.isEmpty ? nil : 1
        }
        if fresh || old?.rows.map(\.r) != next.rows.map(\.r) {
            layout.count = next.rows.count
            layout.invalidateLayout()
            UIView.performWithoutAnimation { view.reloadData() }
            if fresh { view.setContentOffset(.zero, animated: false) }
        } else if old?.rows != next.rows || old?.selected != next.selected || old?.busy != next.busy || old?.sort != next.sort || old?.sheet != next.sheet {
            UIView.performWithoutAnimation { view.reconfigureItems(at: view.indexPathsForVisibleItems) }
        }
        if let r = next.selected, old?.selected != r, let i = next.rows.firstIndex(where: { $0.r == r }) { view.layoutIfNeeded(); layout.reveal(i, in: view) }
    }
    private static func wide(_ s: WsSheet, _ c: Int) -> CGFloat {
        switch s.op(c) {
        case .auto: return 62
        case .check: return 92
        case .day: return s.rows.prefix(40).contains { ($0.d[c]?.count ?? 0) > 10 } ? 178 : 124
        case .choice: return 128
        case .text: return s.uses[c] == .phone ? 140 : s.kinds[c] == .title ? 230 : s.kinds[c] == .notes ? 280 : 168
        }
    }

    // MARK: 그리기

    func numberOfSections(in v: UICollectionView) -> Int { (now?.rows.count ?? 0) + 1 }
    func collectionView(_ v: UICollectionView, numberOfItemsInSection s: Int) -> Int { layout.widths.count }
    func collectionView(_ v: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
        let cell = v.dequeueReusableCell(withReuseIdentifier: "c", for: i) as! WsTableCell
        guard let now else { return cell }
        let c = i.item == 0 ? nil : cols[i.item - 1]
        if i.section == 0 {
            cell.head(c.map(now.sheet.short) ?? "", up: c != nil && now.sort?.c == c ? now.sort?.up : nil)
            return cell
        }
        let row = now.rows[i.section - 1], lit = now.selected == row.r
        guard let c else { cell.number(number.map { row.trimmed($0).ofNil ?? "·" } ?? "\(row.r)", lit: lit, hot: pointed == i.section); return cell }
        cell.body(row, c, now.sheet, title: i.item == 1, lit: lit, hot: pointed == i.section, saving: now.saving(row.r, c)) { [weak self] v in self?.now?.model.put(row, c, v) }
        cell.own = { [weak self] in self?.ask(row, c) }
        return cell
    }
    func collectionView(_ v: UICollectionView, shouldHighlightItemAt i: IndexPath) -> Bool { true }
    func collectionView(_ v: UICollectionView, didSelectItemAt i: IndexPath) {
        v.deselectItem(at: i, animated: false)
        guard let now else { return }
        finish()
        if i.section == 0 {
            guard i.item > 0 else { return }
            FTHaptic.select()
            let c = cols[i.item - 1]
            now.model.sort = now.sort?.c != c ? .init(c: c, up: true) : now.sort?.up == true ? .init(c: c, up: false) : nil
            return
        }
        guard let row = now.rows[safe: i.section - 1] else { return }
        #if targetEnvironment(macCatalyst)
        let opens = i.item == 0
        #else
        let opens = i.item <= 1   // 손가락으로는 제목을 눌러도 줄을 연다
        #endif
        if opens { FTHaptic.tap(); now.open(row.r); return }
        let c = cols[i.item - 1]
        guard !now.sheet.locked(row.r, c) else { return }
        switch now.sheet.op(c) {
        case .day: pickDay(row, c, i)
        case .text: edit(row, c)
        case .check, .choice, .auto: break
        }
    }

    #if targetEnvironment(macCatalyst)
    @objc private func hover(_ g: UIHoverGestureRecognizer) {
        let at = g.state == .ended || g.state == .cancelled ? nil : view.indexPathForItem(at: g.location(in: view)).flatMap { $0.section > 0 ? $0.section : nil }
        guard at != pointed else { return }
        let was = pointed
        pointed = at
        for i in view.indexPathsForVisibleItems where i.section == was || i.section == at { (view.cellForItem(at: i) as? WsTableCell)?.point(i.section == at) }
    }
    #endif

    // MARK: 날짜 · 직접 쓰기

    private func pickDay(_ row: WsRow, _ c: Int, _ i: IndexPath) {
        guard let now, let cell = view.cellForItem(at: i), let top = FTNav.shared.top else { return }
        let sheet = now.sheet, model = now.model
        weak var shown: UIViewController?
        let host = UIHostingController(rootView: WsDayPop(value: sheet.day(row, c), timed: sheet.withTime(row, c), close: { shown?.dismiss(animated: true) }) { v in model.put(row, c, v.isEmpty ? "" : sheet.dayCell(c, v)) }.ftPlain().environment(\.colorScheme, .light))
        shown = host
        host.modalPresentationStyle = .popover
        host.overrideUserInterfaceStyle = .light
        host.preferredContentSize = host.sizeThatFits(in: CGSize(width: 340, height: 900))
        host.popoverPresentationController?.sourceView = cell
        host.popoverPresentationController?.sourceRect = cell.bounds
        host.popoverPresentationController?.delegate = self
        top.present(host, animated: true)
    }
    func adaptivePresentationStyle(for c: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }

    private func ask(_ row: WsRow, _ c: Int) {
        guard let now else { return }
        let model = now.model, alert = UIAlertController(title: now.sheet.title(c), message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "새 값" }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel))
        let ok = UIAlertAction(title: "넣기", style: .default) { [weak alert] _ in
            let v = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { model.put(row, c, v) }
        }
        alert.addAction(ok)
        alert.preferredAction = ok
        FTDialog.show(alert)
    }

    // MARK: 글 고치기

    private var editor: WsCellEditor?
    private func edit(_ row: WsRow, _ c: Int) {
        finish()
        guard let now, let s = now.rows.firstIndex(where: { $0.r == row.r }), let item = cols.firstIndex(of: c) else { return }
        let path = IndexPath(item: item + 1, section: s + 1)
        layout.show(path, in: view)
        view.layoutIfNeeded()
        guard let a = layout.layoutAttributesForItem(at: path) else { return }
        let e = WsCellEditor()
        e.row = row
        e.col = c
        e.text = row.cell(c)
        e.delegate = self
        e.keyboardType = now.sheet.uses[c] == .phone ? .phonePad : now.sheet.kinds[c] == .amount ? .decimalPad : .default
        e.onKey = { [weak self] key in self?.key(key) }
        e.base = a.frame
        e.fit()
        e.layer.zPosition = 50
        view.addSubview(e)
        editor = e
        e.becomeFirstResponder()
        e.selectAll(nil)
    }
    private func key(_ k: WsCellEditor.Key) {
        guard let e = editor, let row = e.row else { return }
        let c = e.col
        switch k {
        case .cancel: finish(save: false)
        case .done: finish()
        case .next(let back):
            finish()
            guard let now, let row = now.rows.first(where: { $0.r == row.r }) else { return }
            let texts = cols.filter { now.sheet.op($0) == .text && !now.sheet.locked(row.r, $0) }
            if let i = texts.firstIndex(of: c), let to = texts[safe: i + (back ? -1 : 1)] { edit(row, to) }
        }
    }
    func finish(save: Bool = true) {
        guard let e = editor else { return }
        editor = nil
        let v = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if save, let row = e.row, let now, v != row.trimmed(e.col) { now.model.put(now.rows.first { $0.r == row.r } ?? row, e.col, v) }
        e.delegate = nil
        e.resignFirstResponder()
        e.removeFromSuperview()
    }
    func textViewDidEndEditing(_ t: UITextView) { finish() }
    func textViewDidChange(_ t: UITextView) { editor?.fit() }
    func textView(_ t: UITextView, shouldChangeTextIn r: NSRange, replacementText s: String) -> Bool {
        if s == "\n", editor?.breaking != true { DispatchQueue.main.async { self.key(.done) }; return false }
        if s == "\t" { DispatchQueue.main.async { self.key(.next(back: false)) }; return false }
        return true
    }
    func scrollViewWillBeginDragging(_ v: UIScrollView) { finish() }
}
private extension WsTable {
    func saving(_ r: Int, _ c: Int) -> Bool { busy.contains("\(model.id)|\(sheet.name)|\(r)|\(c)") }
}

/// 칸 위에 뜨는 입력 — 글이 길면 아래로 자란다
private final class WsCellEditor: UITextView {
    enum Key { case done, cancel, next(back: Bool) }
    var row: WsRow?
    var col = 0
    var base = CGRect.zero
    var onKey: (Key) -> Void = { _ in }
    /// Shift+Enter 로 줄을 바꾸는 중
    private(set) var breaking = false

    init() {
        super.init(frame: .zero, textContainer: nil)
        font = .ft(14.5, .medium)
        textColor = .ftInk
        tintColor = .ftBlue
        backgroundColor = .white
        textContainerInset = UIEdgeInsets(top: 12, left: 7, bottom: 12, right: 7)
        autocapitalizationType = .none
        returnKeyType = .done
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.borderWidth = 2
        layer.borderColor = UIColor(ft: 0x3180F7).cgColor
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func fit() {
        // 한 줄 글은 표의 글자와 같은 높이에 오게
        let pad = max(10, ((base.height - (font?.lineHeight ?? 18)) / 2).rounded())
        textContainerInset = UIEdgeInsets(top: pad, left: 7, bottom: pad, right: 7)
        let w = max(base.width, 220), h = sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
        frame = CGRect(x: base.minX, y: base.minY, width: w, height: min(180, max(base.height, h)))
        isScrollEnabled = h > 180
    }
    override var keyCommands: [UIKeyCommand]? {
        let list = [UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(esc)),
                    UIKeyCommand(input: "\r", modifierFlags: .shift, action: #selector(line)),
                    UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(tab)),
                    UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(back))]
        for k in list { k.wantsPriorityOverSystemBehavior = true }
        return list
    }
    @objc private func esc() { onKey(.cancel) }
    @objc private func tab() { onKey(.next(back: false)) }
    @objc private func back() { onKey(.next(back: true)) }
    @objc private func line() { breaking = true; insertText("\n"); breaking = false }
}

/// 줄 = 섹션, 칸 = 아이템. 첫 섹션(머리글) · 첫 칸(번호) · 제목 칸이 붙는다
private final class WsTableLayout: UICollectionViewLayout {
    static let head: CGFloat = 40, line: CGFloat = 48
    /// 표가 화면보다 좁으면 번호만 빼고 고르게 넓혀 오른쪽이 비지 않게 한다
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
    /// 고칠 칸이 붙박이 칸에 가리거나 화면 밖이면 옆으로 민다
    func show(_ i: IndexPath, in v: UICollectionView) {
        guard i.item > 0, i.item != stick, shown.indices.contains(i.item) else { return }
        let pinned = shown[0] + (stick.map { shown[$0] } ?? 0), x = v.contentOffset.x, w = max(shown[i.item], 220)
        var to = x
        if xs[i.item] < x + pinned { to = xs[i.item] - pinned } else if xs[i.item] + w > x + v.bounds.width { to = xs[i.item] + w - v.bounds.width + 12 }
        let most = max(0, collectionViewContentSize.width - v.bounds.width)
        if to != x { v.setContentOffset(CGPoint(x: min(most, max(0, to)), y: v.contentOffset.y), animated: false) }
    }
}

private final class WsTableCell: UICollectionViewCell {
    private let label = UILabel(), pill = UIView(), under = UIView(), icon = UIImageView()
    private lazy var toggle: UISwitch = {
        let s = UISwitch()
        s.preferredStyle = .sliding
        s.onTintColor = .ftBlue
        s.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        s.addTarget(self, action: #selector(flip), for: .valueChanged)
        contentView.addSubview(s)
        return s
    }()
    private lazy var menu: UIButton = {
        let b = UIButton(type: .custom)
        b.preferredBehavioralStyle = .pad
        b.showsMenuAsPrimaryAction = true
        contentView.addSubview(b)
        return b
    }()
    private lazy var spin: UIActivityIndicatorView = {
        let v = UIActivityIndicatorView(style: .medium)
        v.color = .ftBlue
        v.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
        contentView.addSubview(v)
        return v
    }()
    private enum Kind { case head, number, body }
    private var kind = Kind.body, lit = false, hot = false, centered = false, hasSwitch = false, hasMenu = false, busy = false
    private var put: (String) -> Void = { _ in }
    private var pair = (on: "", off: "")
    var own: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.lineBreakMode = .byTruncatingTail
        pill.layer.cornerRadius = 8
        pill.layer.cornerCurve = .continuous
        under.backgroundColor = UIColor(ft: 0xEEF0F3)
        icon.contentMode = .scaleAspectFit
        for v in [pill, label, icon, under] { contentView.addSubview(v) }
        isAccessibilityElement = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var isHighlighted: Bool { didSet { ground() } }
    @objc private func flip() { FTHaptic.select(); put(toggle.isOn ? pair.on : pair.off) }
    func point(_ on: Bool) { hot = on; ground() }

    private func ground() {
        let press = isHighlighted && !hasSwitch
        contentView.backgroundColor = lit ? UIColor(ft: 0xEDF4FF) : press ? .ftFill : hot ? UIColor(ft: 0xFAFBFC) : .white
        if kind == .number { label.isHidden = hot; icon.isHidden = !hot }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let b = contentView.bounds, hair = 1 / max(1, traitCollection.displayScale)
        under.frame = CGRect(x: 0, y: b.height - hair, width: b.width, height: hair)
        contentView.bringSubviewToFront(under)
        switch kind {
        case .number: icon.frame = CGRect(x: (b.width - 17) / 2, y: (b.height - 17) / 2, width: 17, height: 17)
        case .head:
            let w = icon.isHidden ? 0 : 15.0
            let t = min(b.width - 24 - w, label.sizeThatFits(CGSize(width: 1000, height: 20)).width)
            label.frame = CGRect(x: 12, y: 0, width: t, height: b.height)
            icon.frame = CGRect(x: 12 + t + 2, y: (b.height - 13) / 2, width: 13, height: 13)
        case .body: break
        }
        if kind != .head {
            if pill.isHidden { label.frame = centered ? b : b.insetBy(dx: 12, dy: 4) } else {
                let w = min(b.width - 16, label.sizeThatFits(CGSize(width: 1000, height: 26)).width + 18)
                pill.frame = CGRect(x: 8, y: (b.height - 26) / 2, width: w, height: 26)
                label.frame = pill.frame.insetBy(dx: 9, dy: 0)
            }
        }
        if hasSwitch { toggle.center = CGPoint(x: 12 + toggle.frame.width / 2, y: b.midY) }
        if hasMenu { menu.frame = b }
        if busy { spin.center = CGPoint(x: b.width - 11, y: 11) }
    }
    private func paint(_ k: Kind, _ text: String, _ size: CGFloat, _ weight: FTWeight, _ color: UIColor, lines: Int = 2, center: Bool = false, lit: Bool = false, hot: Bool = false) {
        kind = k; self.lit = lit; self.hot = hot; centered = center
        label.attributedText = nil
        label.text = text
        label.font = .ft(size, weight)
        label.textColor = color
        label.numberOfLines = lines
        label.textAlignment = center ? .center : .natural
        label.isHidden = false
        pill.isHidden = true
        icon.isHidden = true
        hasSwitch = false; hasMenu = false
        accessibilityLabel = text
        accessibilityTraits = .staticText
        saving(false)
        ground()
        setNeedsLayout()
    }
    private func saving(_ on: Bool) {
        guard on != busy else { return }
        busy = on
        if on { spin.startAnimating() } else { spin.stopAnimating() }
        setNeedsLayout()
    }
    private func hideParts() {
        if !hasSwitch, contentView.subviews.contains(where: { $0 is UISwitch }) { toggle.isHidden = true }
        if !hasMenu, contentView.subviews.contains(where: { $0 is UIButton }) { menu.isHidden = true }
    }

    func head(_ text: String, up: Bool?) {
        paint(.head, text, 13, .semibold, up == nil ? .ftHint : .ftInk, lines: 1)
        if let up { icon.image = UIImage(named: up ? "of-arrowUp" : "of-arrowDown")?.withRenderingMode(.alwaysTemplate); icon.tintColor = .ftInk; icon.isHidden = false }
        accessibilityTraits = [.header, .button]
        accessibilityValue = up.map { $0 ? "오름차순" : "내림차순" }
        hideParts()
    }
    func number(_ text: String, lit: Bool, hot: Bool) {
        icon.image = UIImage(named: "of-listLines")?.withRenderingMode(.alwaysTemplate)
        icon.tintColor = .ftHint
        paint(.number, text, 12, .medium, UIColor(ft: 0xB0B8C1), lines: 1, center: true, lit: lit, hot: hot)
        accessibilityLabel = "\(text)번 자세히"
        accessibilityTraits = .button
        hideParts()
    }
    func body(_ row: WsRow, _ c: Int, _ sheet: WsSheet, title: Bool, lit: Bool, hot: Bool, saving: Bool, put: @escaping (String) -> Void) {
        let op = sheet.op(c), raw = row.trimmed(c), lock = sheet.locked(row.r, c), text = op == .check ? "" : sheet.text(row, c, short: true)
        paint(.body, text, 14.5, title ? .semibold : .medium, lock ? .ftHint : .ftInk, lit: lit, hot: hot)
        self.put = put
        self.saving(saving)
        accessibilityTraits = .button
        accessibilityLabel = "\(sheet.short(c)) \(text.isEmpty ? "비어 있음" : text)"
        if op == .check {
            hasSwitch = true
            pair = sheet.pair(c)
            let on = sheet.isOn(c, row.cell(c))
            toggle.isHidden = false
            toggle.isEnabled = !lock
            if toggle.isOn != on { toggle.setOn(on, animated: window != nil) }
            accessibilityLabel = "\(sheet.short(c)) \(on ? "켬" : "끔")"
        } else if op == .choice {
            if !text.isEmpty {
                let tone = WsText.tone(text)
                label.font = .ft(13, .semibold)
                label.textColor = UIColor(tone.fg)
                label.numberOfLines = 1
                pill.backgroundColor = UIColor(tone.bg)
                pill.isHidden = false
            }
            if !lock {
                hasMenu = true
                menu.isHidden = false
                let options = sheet.options(c), all = raw.isEmpty || options.contains(raw) ? options : [raw] + options
                menu.menu = UIMenu(title: sheet.short(c), children: [UIDeferredMenuElement.uncached { [weak self] done in
                    var tail = [UIAction(title: "직접 쓰기") { _ in self?.own() }]
                    if !raw.isEmpty { tail.append(UIAction(title: "비우기") { _ in put("") }) }
                    done([UIMenu(options: .displayInline, children: all.map { o in UIAction(title: o, state: o == raw ? .on : .off) { _ in FTHaptic.select(); put(o) } }), UIMenu(options: .displayInline, children: tail)])
                }])
            }
        }
        hideParts()
    }
}
