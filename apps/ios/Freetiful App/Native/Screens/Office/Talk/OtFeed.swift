import SwiftUI
import UIKit

/// 방의 글 목록 — 맨 아래에 있을 때만 새 글을 따라 내려가고, 옛 글을 이어 받아도 보던 자리가 움직이지 않는다.
/// 자리 셈은 고객 채팅과 같은 ChatFeedLayout(첫 줄을 멀찍이 두고 옛 글은 그 위쪽으로 붙인다)
@MainActor
final class OtFeed: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    /// 화면 위로 더 그려 두는 만큼 — 내려가는 움직임 중에 위쪽 줄이 먼저 사라지지 않게
    static let spare: CGFloat = 460

    let talk: OtTalk
    let builder = OtRowBuilder()
    let issues = OtIssueBox()
    let list: UICollectionView
    private let layout = ChatFeedLayout()
    private(set) var lines: [OtLine] = []
    private var top: CGFloat = 0, bottom: CGFloat = 0
    private(set) var started = false
    private var growing: Set<String> = [], known: Set<String> = []
    private let spin = UIActivityIndicatorView(style: .medium)
    /// 시스템 메뉴가 떠 있는 동안은 새 글이 와도 내리지 않는다(누른 말풍선이 밀리지 않게)
    var held = false { didSet { if oldValue, !held, late { late = false; toBottom(animated: true) } } }
    private var late = false
    /// 캡처할 글 고르기
    var picked: Set<String>? { didSet { if picked != oldValue { refresh(all: true) } } }

    /// 맨 아래에서 떨어진 만큼
    var onScroll: ((CGFloat) -> Void)?
    var onSettled: (() -> Void)?
    /// 화면 읽기로 고른 할 일
    var onAct: ((OtBubbleCell.Part, OtBubbleCell) -> Void)?

    init(_ talk: OtTalk) {
        self.talk = talk
        list = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        clipsToBounds = true
        list.backgroundColor = .clear
        list.contentInsetAdjustmentBehavior = .never
        list.alwaysBounceVertical = true
        list.showsVerticalScrollIndicator = false
        list.keyboardDismissMode = .interactive
        list.selfSizingInvalidation = .disabled
        list.allowsSelection = false
        list.dataSource = self
        list.delegate = self
        if #available(iOS 26.0, *) { list.topEdgeEffect.isHidden = true; list.bottomEdgeEffect.isHidden = true }
        for id in ["text", "media", "file"] { list.register(OtBubbleCell.self, forCellWithReuseIdentifier: id) }
        list.register(OtDayCell.self, forCellWithReuseIdentifier: "day")
        list.register(OtIssueCell.self, forCellWithReuseIdentifier: "issue")
        addSubview(list)
        spin.color = OtColor.ph
        list.addSubview(spin)
        builder.issueHeight = { [issues] issue, w in issues.height(issue, w) }
        talk.warm = { [weak self] list in await self?.builder.warm(list) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: 자리

    /// 옆 기둥 등 화면이 비켜 줄 만큼
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let frame = CGRect(x: safe.left, y: -Self.spare, width: bounds.width - safe.left - safe.right, height: bounds.height + Self.spare)
        guard frame.width > 100, bounds.height > 0, list.frame != frame else { return }
        let gap = distance, wide = list.frame.width != frame.width
        list.frame = frame
        if wide, started { rebuild(arrived: false) }
        applyInsets()
        if started { list.contentOffset.y = clamp(floorOffset - gap) }
    }

    private var minOffset: CGFloat { layout.origin - Self.spare - top }
    private var floorOffset: CGFloat { max(minOffset, layout.end + bottom - list.bounds.height) }
    var distance: CGFloat { max(0, floorOffset - list.contentOffset.y) }
    var nearBottom: Bool { distance < 120 }
    private func clamp(_ y: CGFloat) -> CGFloat { min(max(y, minOffset), floorOffset) }
    private func applyInsets() {
        let next = UIEdgeInsets(top: -minOffset + (talk.hasMore ? 44 : 0), left: 0, bottom: bottom, right: 0)
        if list.contentInset != next { list.contentInset = next }
        spin.center = CGPoint(x: list.bounds.width / 2, y: layout.origin - 20)
        if talk.hasMore, started { spin.startAnimating() } else { spin.stopAnimating() }
    }

    /// 머리 · 입력 막대에 가리는 만큼. 자판이 오르내리면 글도 같이 움직인다(부르는 쪽 움직임을 그대로 탄다)
    func setInsets(top nextTop: CGFloat, bottom nextBottom: CGFloat) {
        guard abs(nextTop - top) > 0.1 || abs(nextBottom - bottom) > 0.1 else { return }
        let gap = distance, atTop = list.contentOffset.y <= minOffset + 1, was = list.contentOffset.y
        top = nextTop
        bottom = nextBottom
        applyInsets()
        guard started else { return }
        // 손가락으로 끌어 내리는 중 · 밀려가는 중에는 스크롤을 건드리지 않는다
        guard !list.isTracking, !list.isDecelerating else { if list.contentOffset.y != was, list.isTracking { list.contentOffset.y = was }; return }
        let next = atTop && gap > 1 ? minOffset : clamp(floorOffset - gap)
        if abs(list.contentOffset.y - next) > 0.1 { list.contentOffset.y = next }
    }

    // MARK: 줄 바꾸기

    /// 처음 한 번(맨 아래에서 시작)
    func start() {
        guard !started, bounds.width > 100 else { return }
        layoutIfNeeded()   // 목록 자리부터 잡혀야 맨 아래가 맞는다
        builder.width = list.bounds.width
        lines = builder.lines(talk)
        known = Set(lines.map(\.id))
        layout.set(lines.map(\.height), origin: ChatFeedLayout.home)
        list.reloadData()
        started = true
        applyInsets()
        list.layoutIfNeeded()
        list.contentOffset.y = floorOffset
    }

    /// 글 · 읽음 · 공감이 바뀌었다. arrived = 맨 아래 새로 붙은 말풍선이 커지며 나온다, mine = 내가 보냈다
    func rebuild(arrived: Bool, mine: Bool = false) {
        guard started, list.bounds.width > 100 else { return }
        builder.width = list.bounds.width
        let old = lines, next = builder.lines(talk)
        let gap = distance, follow = mine || (!list.isTracking && gap < 120), wasEmpty = old.isEmpty

        // 앞뒤로 같은 줄은 그대로 두고 가운데만 넣고 뺀다
        var head = 0
        while head < min(old.count, next.count), old[head].id == next[head].id { head += 1 }
        var tail = 0
        while tail < min(old.count, next.count) - head, old[old.count - 1 - tail].id == next[next.count - 1 - tail].id { tail += 1 }
        if arrived { for l in next.suffix(8) where !known.contains(l.id) && !talk.still.contains(l.id) { growing.insert(l.id) } }
        known.formUnion(next.map(\.id))

        let origin = self.origin(old, next, follow: follow)
        let changed = head + tail < old.count || head + tail < next.count
        // 키만 달라졌으면(공감이 붙거나 카드가 왔을 때) 부드럽게 밀린다
        let soft = !changed && !wasEmpty && window != nil && !UIAccessibility.isReduceMotionEnabled && zip(old, next).contains { $0.height != $1.height }
        let offset = list.contentOffset
        UIView.performWithoutAnimation {
            if changed, window != nil, !wasEmpty {
                list.performBatchUpdates {
                    lines = next
                    layout.set(next.map(\.height), origin: origin)
                    let gone = (head..<max(head, old.count - tail)).map { IndexPath(item: $0, section: 0) }
                    let come = (head..<max(head, next.count - tail)).map { IndexPath(item: $0, section: 0) }
                    if !gone.isEmpty { list.deleteItems(at: gone) }
                    if !come.isEmpty { list.insertItems(at: come) }
                }
            } else {
                lines = next
                layout.set(next.map(\.height), origin: origin)
                if changed || wasEmpty { list.reloadData() } else { layout.invalidateLayout() }
            }
            applyInsets()
            if list.contentOffset != offset { list.contentOffset = offset }
            refresh()
            if !soft { list.layoutIfNeeded() }
        }
        if soft { UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.list.layoutIfNeeded() } }
        if wasEmpty { list.contentOffset.y = floorOffset; recenter(); scrolled(); return }
        if follow {
            if held { late = true } else if distance > 0.5 || (list.contentOffset.y > floorOffset + 0.5 && !list.isTracking) { toBottom(animated: true) }
        }
        recenter()
        scrolled()
    }

    /// 자리의 기준 — 맨 아래를 보고 있으면 남아 있는 마지막 줄, 아니면 화면에 걸린 첫 줄
    private func origin(_ old: [OtLine], _ next: [OtLine], follow: Bool) -> CGFloat {
        guard !old.isEmpty, !next.isEmpty else { return ChatFeedLayout.home }
        var places: [String: Int] = [:]
        places.reserveCapacity(next.count)
        for (i, r) in next.enumerated() { places[r.id] = i }
        func start(_ i: Int) -> CGFloat { next[..<i].reduce(0) { $0 + $1.height } }
        if follow {
            for i in stride(from: old.count - 1, through: max(0, old.count - 40), by: -1) {
                if let j = places[old[i].id] { return layout.tops[i + 1] - start(j) - next[j].height }   // 아랫변을 맞춘다
            }
        }
        let y = list.contentOffset.y + Self.spare + top
        var first = layout.index(at: max(y, layout.origin)) ?? 0
        // 화면 위쪽 반에서 키가 달라진 줄이 있으면 그 아래 줄을 붙잡는다 — 읽고 있던 아래쪽 글이 밀리지 않게
        for i in first..<min(old.count, first + 40) where (layout.tops[i] + layout.tops[i + 1]) / 2 < y + view.height / 2 {
            if let j = places[old[i].id], next[j].height != old[i].height { first = i + 1 }
        }
        // 날짜 알약은 옛 글이 붙으면 위로 옮겨 가므로 글을 붙잡는다
        for i in first..<min(old.count, first + 60) { if case .day = old[i].kind { continue }; if let j = places[old[i].id] { return layout.tops[i] - start(j) } }
        for i in stride(from: min(first, old.count) - 1, through: 0, by: -1) { if let j = places[old[i].id] { return layout.tops[i + 1] - start(j) - next[j].height } }
        return layout.origin
    }

    /// 원점이 위쪽 끝에 가까워지면 조용할 때 한 번 되돌린다(수천 개를 이어 받았을 때만)
    private func recenter() {
        guard layout.origin < 6000, !list.isTracking, !list.isDecelerating else { return }
        let move = ChatFeedLayout.home - layout.origin, offset = list.contentOffset
        UIView.performWithoutAnimation {
            layout.set(lines.map(\.height), origin: ChatFeedLayout.home)
            layout.invalidateLayout()
            applyInsets()
            list.contentOffset = CGPoint(x: 0, y: offset.y + move)
            list.layoutIfNeeded()
        }
    }

    /// 보이는 줄 가운데 달라진 것만 다시 그린다
    private func refresh(all: Bool = false) {
        for path in list.indexPathsForVisibleItems where path.item < lines.count {
            guard let cell = list.cellForItem(at: path) else { continue }
            let line = lines[path.item]
            switch cell {
            case let cell as OtBubbleCell where all || cell.rowId != line.id || cell.stamp != line.stamp: fill(cell, line)
            case let cell as OtIssueCell where cell.stamp != line.stamp: fill(cell, line)
            case let cell as OtDayCell: if case .day(let d) = line.kind { cell.show(d) }
            default: break
            }
        }
    }

    // MARK: 셀

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { lines.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let line = lines[indexPath.item]
        switch line.kind {
        case .day(let d):
            let cell = list.dequeueReusableCell(withReuseIdentifier: "day", for: indexPath) as! OtDayCell
            cell.show(d)
            return cell
        case .message(let b):
            let cell = list.dequeueReusableCell(withReuseIdentifier: b.media != nil ? "media" : b.file != nil ? "file" : "text", for: indexPath) as! OtBubbleCell
            fill(cell, line)
            return cell
        case .issue:
            let cell = list.dequeueReusableCell(withReuseIdentifier: "issue", for: indexPath) as! OtIssueCell
            fill(cell, line)
            return cell
        }
    }
    private func fill(_ cell: OtBubbleCell, _ line: OtLine) {
        guard let b = line.box else { return }
        cell.onSized = { [weak self] in self?.rebuild(arrived: false) }
        cell.onAct = { [weak self, weak cell] part in if let cell { self?.onAct?(part, cell) } }
        cell.show(line, b, width: list.bounds.width, upload: talk.upload(b.message), picking: picked.map { $0.contains(line.id) })
    }
    private func fill(_ cell: OtIssueCell, _ line: OtLine) {
        guard case .issue(let issue, let mine) = line.kind else { return }
        cell.show(line, issues.view(issue), mine: mine, width: list.bounds.width, card: builder.issueWidth(mine))
    }
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard indexPath.item < lines.count, growing.remove(lines[indexPath.item].id) != nil else { return }
        (cell as? OtBubbleCell)?.grow()
        (cell as? OtIssueCell)?.grow()
    }

    func cell(_ key: String) -> OtBubbleCell? {
        guard let i = lines.lastIndex(where: { $0.id == key }) else { return nil }
        return list.cellForItem(at: IndexPath(item: i, section: 0)) as? OtBubbleCell
    }
    /// 누른 자리의 셀(이 뷰의 좌표)
    func cell(at p: CGPoint) -> UICollectionViewCell? { list.indexPathForItem(at: list.convert(p, from: self)).flatMap { list.cellForItem(at: $0) } }
    /// 화면에 보이는 자리(머리 아래 ~ 입력 막대 위)
    var view: CGRect { CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top - bottom)) }
    /// 지금 눈에 보이는 글(반 이상 보이는 것)
    func seen(under cover: CGFloat) -> [String] {
        let a = list.contentOffset.y + Self.spare + top, b = a + view.height - cover
        guard b > a, var i = layout.index(at: max(a, layout.origin)) else { return [] }
        var out: [String] = []
        while i < lines.count, layout.tops[i] < b {
            let shown = min(b, layout.tops[i + 1]) - max(a, layout.tops[i])
            if let m = lines[i].message, shown >= lines[i].height / 2 || shown >= 120 { out.append(m.id) }
            i += 1
        }
        return out
    }

    // MARK: 스크롤

    func toBottom(animated: Bool) {
        guard started else { return }
        let target = floorOffset
        guard animated, !UIAccessibility.isReduceMotionEnabled, window != nil else { list.setContentOffset(CGPoint(x: 0, y: target), animated: false); return }
        // 멀면 가까이로 옮긴 뒤 마지막만 미끄러진다
        if target - list.contentOffset.y > bounds.height * 1.6 { list.setContentOffset(CGPoint(x: 0, y: target - bounds.height * 1.1), animated: false); list.layoutIfNeeded() }
        glide(target)
    }
    private func glide(_ y: CGFloat) {
        UIView.animate(springDuration: 0.42, bounce: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.list.contentOffset.y = y
            self.list.layoutIfNeeded()
        } completion: { _ in self.onSettled?() }
    }
    func has(_ id: String) -> Bool { lines.contains { $0.message?.id == id || $0.id == id } }

    /// 그 글을 가운데로(날짜 알약은 맨 위로). 목록에 없으면 false
    @discardableResult
    func reveal(_ id: String, flash: Bool = true) -> Bool {
        guard let i = lines.firstIndex(where: { $0.message?.id == id || $0.id == id }) else { return false }
        let f = layout.frame(i), room = view.height, isDay = lines[i].box == nil
        let y = clamp(isDay ? f.minY - Self.spare - top : f.midY - Self.spare - top - max(room / 2, min(f.height / 2, room / 2)))
        if abs(y - list.contentOffset.y) > bounds.height * 1.6 {
            list.setContentOffset(CGPoint(x: 0, y: y + (y > list.contentOffset.y ? -1 : 1) * bounds.height * 0.8), animated: false)
            list.layoutIfNeeded()
        }
        if UIAccessibility.isReduceMotionEnabled { list.contentOffset.y = y } else { glide(y) }
        if flash, !isDay {
            let key = lines[i].id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.cell(key)?.flashOnce() }
        }
        return true
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { scrolled() }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { recenter(); onSettled?() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { onSettled?() } }
    /// 내려가는 움직임 중에 손을 대면 그 자리에서 이어받는다
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard let live = list.layer.presentation(), list.layer.animationKeys()?.isEmpty == false else { return }
        let y = live.bounds.origin.y
        list.layer.removeAllAnimations()
        list.contentOffset.y = y
    }
    private func scrolled() {
        guard started else { return }
        onScroll?(distance)
        guard talk.hasMore, list.contentOffset.y - minOffset < 1200, !lines.isEmpty else { return }
        Task { await talk.loadOlder() }
    }

    /// 방에 처음 들어올 때 — 마지막 줄들이 아래에서 차례로 올라온다
    func enter() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        list.layoutIfNeeded()
        let cells = list.indexPathsForVisibleItems.sorted().suffix(12).compactMap { list.cellForItem(at: $0) }
        for (i, cell) in cells.enumerated() {
            cell.alpha = 0
            cell.transform = CGAffineTransform(translationX: 0, y: 14)
            UIView.animate(withDuration: 0.42, delay: 0.03 + Double(i) * 0.018, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .allowUserInteraction) {
                cell.alpha = 1
                cell.transform = .identity
            }
        }
    }
}
