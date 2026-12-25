import SwiftUI
import UIKit

/// 대화 글 목록. 맨 아래에 있을 때만 새 글을 따라 내려가고, 위로 이어 받을 때는 보던 자리가 움직이지 않는다
@MainActor
final class ChatFeed: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    /// 화면 위로 더 그려 두는 만큼 — 내려가는 움직임 중에 위쪽 줄이 먼저 사라지지 않게
    static let spare: CGFloat = 460

    let thread: ChatThread
    let builder = ChatRowBuilder()
    let list: UICollectionView
    private let layout = ChatFeedLayout()
    private(set) var rows: [ChatRow] = []
    private var top: CGFloat = 0, bottom: CGFloat = 0
    private var started = false
    /// 새 말풍선의 등장 — 다음에 그려질 때 커지며 나온다
    private var growing: Set<String> = []
    private var known: Set<String> = []

    /// 맨 아래에서 떨어진 만큼(아래로 단추)
    var onScroll: ((CGFloat) -> Void)?
    /// 위를 보고 있는 동안 상대가 보낸 글 수
    private(set) var missed = 0 { didSet { if missed != oldValue { onMissed?(missed) } } }
    var onMissed: ((Int) -> Void)?
    var card: ((ChatRow) -> AnyView)?

    init(_ thread: ChatThread) {
        self.thread = thread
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
        for id in ["text", "media", "file", "voice", "place"] { list.register(ChatBubbleCell.self, forCellWithReuseIdentifier: id) }
        list.register(ChatCardCell.self, forCellWithReuseIdentifier: "card")
        list.register(ChatDayCell.self, forCellWithReuseIdentifier: "day")
        list.register(ChatTypingCell.self, forCellWithReuseIdentifier: "typing")
        addSubview(list)
        thread.warm = { [weak self] list in if let self { await self.builder.warm(list, self.thread) } }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: 자리

    private var column: CGFloat { min(bounds.width - safe.left - safe.right - 24, 680) }
    /// 옆 기둥 등 화면이 비켜 줄 만큼
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let frame = CGRect(x: safe.left, y: -Self.spare, width: bounds.width - safe.left - safe.right, height: bounds.height + Self.spare)
        guard frame.width > 100, bounds.height > 0 else { return }
        if list.frame != frame {
            let gap = distance, widthChanged = list.frame.width != frame.width
            list.frame = frame
            if widthChanged, started { builder.width = column; rebuild(.reset) }
            applyInsets()
            if started { list.contentOffset.y = clamp(floorOffset - gap) }
        }
    }

    private var minOffset: CGFloat { layout.origin - Self.spare - top }
    /// 맨 아래일 때의 스크롤 값
    private var floorOffset: CGFloat { max(minOffset, layout.end + bottom - list.bounds.height) }
    var distance: CGFloat { max(0, floorOffset - list.contentOffset.y) }
    private func clamp(_ y: CGFloat) -> CGFloat { min(max(y, minOffset), floorOffset) }

    private func applyInsets() {
        let next = UIEdgeInsets(top: -minOffset, left: 0, bottom: bottom, right: 0)
        if list.contentInset != next { list.contentInset = next }
    }

    /// 머리판 · 입력 막대에 가리는 만큼. 키보드가 오르내리면 대화도 같이 움직인다(움직임은 부르는 쪽 블록을 그대로 탄다)
    func setInsets(top nextTop: CGFloat, bottom nextBottom: CGFloat) {
        guard abs(nextTop - top) > 0.1 || abs(nextBottom - bottom) > 0.1 else { return }
        let gap = distance, atTop = list.contentOffset.y <= minOffset + 1
        top = nextTop
        bottom = nextBottom
        let was = list.contentOffset.y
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
        builder.width = column
        rows = builder.rows(thread)
        known = Set(rows.map(\.id))
        layout.set(rows.map(\.height), origin: ChatFeedLayout.home)
        list.reloadData()
        applyInsets()
        list.layoutIfNeeded()
        list.contentOffset.y = floorOffset
        started = true
    }

    func rebuild(_ change: ChatThread.Change) {
        guard started else { return }
        if case .progress(let key) = change {
            if let m = thread.message(key) { bubbleCell(key)?.progress(m) }
            return
        }
        let old = rows, next = builder.rows(thread)
        let gap = distance, follow = !list.isTracking && gap < 90
        let wasEmpty = old.isEmpty

        // 앞뒤로 같은 줄은 그대로 두고 가운데만 넣고 뺀다
        var head = 0
        while head < min(old.count, next.count), old[head].id == next[head].id { head += 1 }
        var tail = 0
        while tail < min(old.count, next.count) - head, old[old.count - 1 - tail].id == next[next.count - 1 - tail].id { tail += 1 }

        // 새로 생긴 말풍선(맨 아래에 붙은 것)만 커지며 등장한다
        var arrived = 0
        if case .added = change {
            for r in next.suffix(6) where !known.contains(r.id) { if r.isBubble || r.isCard { growing.insert(r.id); arrived += 1 } }
        }
        known.formUnion(next.map(\.id))

        // 자리의 기준 — 맨 아래를 보고 있으면 남아 있는 마지막 줄, 아니면 화면에 걸린 첫 줄
        let origin = self.origin(old, next, follow: follow)
        let changed = head + tail < old.count || head + tail < next.count
        // 키만 달라졌으면(공감이 붙거나 사진 크기를 알게 됐을 때) 부드럽게 밀린다
        var soft = false
        if case .updated = change, !changed, !wasEmpty, window != nil, !UIAccessibility.isReduceMotionEnabled { soft = zip(old, next).contains { $0.height != $1.height } }
        let offset = list.contentOffset
        UIView.performWithoutAnimation {
            if changed, window != nil, !wasEmpty {
                list.performBatchUpdates {
                    rows = next
                    layout.set(next.map(\.height), origin: origin)
                    let gone = (head..<max(head, old.count - tail)).map { IndexPath(item: $0, section: 0) }
                    let come = (head..<max(head, next.count - tail)).map { IndexPath(item: $0, section: 0) }
                    if !gone.isEmpty { list.deleteItems(at: gone) }
                    if !come.isEmpty { list.insertItems(at: come) }
                }
            } else {
                rows = next
                layout.set(next.map(\.height), origin: origin)
                if changed || wasEmpty { list.reloadData() } else { layout.invalidateLayout() }
            }
            applyInsets()
            if list.contentOffset != offset { list.contentOffset = offset }
            refreshVisible()
            if !soft { list.layoutIfNeeded() }
        }
        if soft { UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.list.layoutIfNeeded() } }
        if wasEmpty { list.contentOffset.y = floorOffset; recenter(); return }

        var mine = false
        if case .added(let m) = change { mine = m }
        if follow || mine {
            missed = 0
            if distance > 0.5 { toBottom(animated: true) } else if list.contentOffset.y > floorOffset + 0.5, !list.isTracking { toBottom(animated: true) }
        } else if arrived > 0 { missed += arrived }
        recenter()
        scrolled()
    }

    private func origin(_ old: [ChatRow], _ next: [ChatRow], follow: Bool) -> CGFloat {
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
        for i in first..<min(old.count, first + 40) where (layout.tops[i] + layout.tops[i + 1]) / 2 < y + window0.height / 2 {
            if let j = places[old[i].id], next[j].height != old[i].height { first = i + 1 }
        }
        for i in first..<min(old.count, first + 60) {
            // 날짜 줄은 기준이 못 된다 — 같은 날의 옛 글이 붙으면 그 위로 옮겨 간다
            if case .day = old[i].body { continue }
            if let j = places[old[i].id] { return layout.tops[i] - start(j) }
        }
        for i in stride(from: first - 1, through: 0, by: -1) { if let j = places[old[i].id] { return layout.tops[i + 1] - start(j) - next[j].height } }
        return layout.origin
    }

    /// 원점이 위쪽 끝에 가까워지면 조용할 때 한 번 되돌린다(수천 개를 이어 받았을 때만)
    private func recenter() {
        guard layout.origin < 6000, !list.isTracking, !list.isDecelerating else { return }
        let move = ChatFeedLayout.home - layout.origin, offset = list.contentOffset
        UIView.performWithoutAnimation {
            layout.set(rows.map(\.height), origin: ChatFeedLayout.home)
            layout.invalidateLayout()
            applyInsets()
            list.contentOffset = CGPoint(x: 0, y: offset.y + move)
            list.layoutIfNeeded()
        }
    }

    private func refreshVisible() {
        for path in list.indexPathsForVisibleItems where path.item < rows.count {
            if let cell = list.cellForItem(at: path) { refresh(cell, rows[path.item]) }
        }
    }
    /// 달라진 것만 다시 그린다. 접고 펴서 폭만 바뀐 줄은 내용이 같아도 자리를 다시 잡는다
    private func refresh(_ cell: UICollectionViewCell, _ row: ChatRow) {
        let width = list.bounds.width
        switch cell {
        case let cell as ChatBubbleCell:
            if case .bubble(let b) = row.body, cell.rowId != row.id || cell.stamp != row.stamp || cell.span != width { fill(cell, row, b) }
        case let cell as ChatCardCell where cell.rowId != row.id || cell.stamp != row.stamp || cell.span != width: fill(cell, row)
        case let cell as ChatDayCell: if case .day(let text) = row.body { cell.show(text) }
        default: break
        }
    }

    // MARK: 셀

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { rows.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let row = rows[indexPath.item]
        switch row.body {
        case .bubble(let b):
            let cell = list.dequeueReusableCell(withReuseIdentifier: ChatBubbleCell.reuse(b.message.kind), for: indexPath) as! ChatBubbleCell
            fill(cell, row, b)
            return cell
        case .day(let text):
            let cell = list.dequeueReusableCell(withReuseIdentifier: "day", for: indexPath) as! ChatDayCell
            cell.show(text)
            return cell
        case .typing: return list.dequeueReusableCell(withReuseIdentifier: "typing", for: indexPath)
        case .card, .safety, .phone:
            let cell = list.dequeueReusableCell(withReuseIdentifier: "card", for: indexPath) as! ChatCardCell
            fill(cell, row)
            return cell
        }
    }
    private func fill(_ cell: ChatBubbleCell, _ row: ChatRow, _ b: ChatBubble) {
        cell.show(row, b, width: list.bounds.width, column: column, partner: thread.partner, term: builder.term, current: builder.currentHit == b.message.id)
    }
    private func fill(_ cell: ChatCardCell, _ row: ChatRow) {
        cell.show(row, card?(row) ?? AnyView(EmptyView()), width: list.bounds.width, column: column)
    }
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard indexPath.item < rows.count else { return }
        let row = rows[indexPath.item]
        refresh(cell, row)   // 미리 만들어 둔 줄은 보이기 전에 내용이 바뀌었을 수 있다
        guard growing.remove(row.id) != nil else { return }
        (cell as? ChatBubbleCell)?.grow()
        (cell as? ChatCardCell)?.grow()
    }

    func bubbleCell(_ key: String) -> ChatBubbleCell? {
        guard let i = rows.lastIndex(where: { $0.id == key }) else { return nil }
        return list.cellForItem(at: IndexPath(item: i, section: 0)) as? ChatBubbleCell
    }
    /// 누른 자리의 말풍선(이 뷰의 좌표)
    func bubbleCell(at p: CGPoint) -> ChatBubbleCell? {
        list.indexPathForItem(at: list.convert(p, from: self)).flatMap { list.cellForItem(at: $0) as? ChatBubbleCell }
    }
    /// 화면에 보이는 자리(머리판 아래 ~ 입력 막대 위)
    var window0: CGRect { CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top - bottom)) }

    // MARK: 스크롤

    func toBottom(animated: Bool) {
        missed = 0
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
        }
    }

    /// 그 글을 가운데로. 목록에 없으면 false
    @discardableResult
    func center(_ id: String, flash: Bool = true) -> Bool {
        guard let i = rows.firstIndex(where: { $0.message?.id == id || $0.id == id }) else { return false }
        let f = layout.frame(i), room = window0.height
        let y = clamp(f.midY - Self.spare - top - max(room / 2, min(f.height / 2, room / 2)))
        let far = abs(y - list.contentOffset.y) > bounds.height * 1.6
        if far { list.setContentOffset(CGPoint(x: 0, y: y + (y > list.contentOffset.y ? -1 : 1) * bounds.height * 0.8), animated: false); list.layoutIfNeeded() }
        if UIAccessibility.isReduceMotionEnabled { list.contentOffset.y = y } else { glide(y) }
        if flash {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                guard let self, i < self.rows.count else { return }
                let cell = self.list.cellForItem(at: IndexPath(item: i, section: 0))
                (cell as? ChatBubbleCell)?.flashOnce()
                (cell as? ChatCardCell)?.flashOnce()
            }
        }
        return true
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { scrolled() }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { recenter() }
    /// 내려가는 움직임 중에 손을 대면 그 자리에서 이어받는다
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard let live = list.layer.presentation(), list.layer.animationKeys()?.isEmpty == false else { return }
        let y = live.bounds.origin.y
        list.layer.removeAllAnimations()
        list.contentOffset.y = y
    }

    private func scrolled() {
        guard started else { return }
        let gap = distance
        if gap < 40, missed > 0 { missed = 0 }
        onScroll?(gap)
        guard thread.hasMore, !thread.loadingOlder, list.contentOffset.y - minOffset < 1200, !rows.isEmpty else { return }
        Task { await thread.loadOlder(smooth: true) }
    }

    // MARK: 첫 등장

    /// 방에 처음 들어올 때 — 마지막 말풍선 열두 개가 차례로 미끄러져 들어온다
    func enter() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        list.layoutIfNeeded()
        let cells = list.indexPathsForVisibleItems.sorted().suffix(12).compactMap { list.cellForItem(at: $0) }
        for (i, cell) in cells.enumerated() {
            cell.alpha = 0
            cell.transform = CGAffineTransform(translationX: 22, y: 0)
            UIView.animate(withDuration: 0.46, delay: 0.12 + Double(i) * 0.04, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .allowUserInteraction) {
                cell.alpha = 1
                cell.transform = .identity
            }
        }
    }
}

extension ChatRow {
    var isCard: Bool { if case .card = body { true } else { false } }
}
