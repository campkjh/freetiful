import SwiftUI
import UIKit

/// 달 화면이 그릴 값 — 이것이 바뀔 때만 다시 맞춘다
struct CalSnap: Equatable {
    var month: CalMonth, selected: CalDay, today: CalDay
    var weekStart: Int, version: Int
    var open: Bool, lunar: Bool, wide: Bool
}

struct CalMonthBoard: UIViewControllerRepresentable {
    let snap: CalSnap
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void
    let add: (CalDay) -> Void

    func makeUIViewController(context: Context) -> CalMonthController { CalMonthController(self) }
    func updateUIViewController(_ c: CalMonthController, context: Context) { c.render(self) }
}

/// 달 판 — 옆으로 넘기기 · 위아래로 끌어 접고 펴기 · 날 시트. 손가락을 매 프레임 따라가야 해서 UIKit 으로 직접 움직인다.
/// 앞 · 지금 · 뒤 세 장을 미리 그려 두고, 넘긴 뒤에는 돌려쓴다(넘어온 달은 다시 그리지 않는다)
final class CalMonthController: UIViewController, UIGestureRecognizerDelegate {
    private static let dowH: CGFloat = 24, gap: CGFloat = 24, lift: CGFloat = 90
    private let store = CalStore.shared
    private var board: CalMonthBoard
    private var snap: CalSnap { board.snap }

    private let dow = UIView(), pager = UIView(), track = UIView()
    private var dowLabels: [UILabel] = []
    private let dowLine = UIView()
    private var pages = (0..<3).map { _ in CalMonthPage() }
    private let sheet = UIView(), grip = UIView(), handle = UIView(), dayTitle = UILabel(), moon = UILabel(), headLine = UIView(), scroll = UIScrollView()
    private let edge = UIView()
    private var list: UIHostingController<CalDayList>!

    /// 접힘(0 = 달 전체 · 1 = 접힌 달 + 날 시트) · 옆으로 밀린 만큼
    private var p: CGFloat = 0, x: CGFloat = 0
    private var target: CGFloat = 0
    private let fold = CalSpring(), slide = CalSpring()
    private var size = CGSize.zero, wideNow = false, restBottom: CGFloat = 0, ready = false
    private enum Axis { case none, x, y }
    private var axis = Axis.none, x0: CGFloat = 0, p0: CGFloat = 0
    /// 막 넘긴 뒤 새로 그려야 할 옆 장
    private var stale = false
    private var shownDay: CalDay?
    private var pan: UIPanGestureRecognizer!, grab: UIPanGestureRecognizer!, pull: UIPanGestureRecognizer!

    init(_ board: CalMonthBoard) {
        self.board = board
        super.init(nibName: nil, bundle: nil)
        if board.snap.open { p = 1; target = 1 }
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { fold.stop(); slide.stop() }

    // MARK: 만들기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        view.clipsToBounds = true
        dowLabels = (0..<7).map { _ in
            let l = UILabel()
            l.font = .ft(11.5, .medium); l.textAlignment = .center; l.isAccessibilityElement = false
            dow.addSubview(l)
            return l
        }
        dowLine.backgroundColor = UIColor(ft: 0xF0F1F3)
        pager.clipsToBounds = true
        pages.forEach(track.addSubview)
        pager.addSubview(track)
        for v in [pager, dow, dowLine] { view.addSubview(v) }

        sheet.backgroundColor = .white
        sheet.layer.shadowColor = UIColor.black.cgColor
        sheet.layer.shadowOffset = CGSize(width: 0, height: -10); sheet.layer.shadowRadius = 15; sheet.layer.shadowOpacity = 0.06
        edge.backgroundColor = UIColor(ft: 0xEEF0F2); headLine.backgroundColor = UIColor(ft: 0xEEF0F2)
        handle.backgroundColor = UIColor(ft: 0xD1D6DB); handle.layer.cornerRadius = 2
        dayTitle.textColor = .ftInk; moon.textColor = .ftHint; moon.font = .ft(13, .medium)
        scroll.alwaysBounceVertical = true; scroll.contentInsetAdjustmentBehavior = .never; scroll.showsVerticalScrollIndicator = false
        for v in [handle, dayTitle, moon, headLine] { grip.addSubview(v) }
        for v in [scroll, grip, edge] { sheet.addSubview(v) }
        view.addSubview(sheet)

        list = UIHostingController(rootView: CalDayList(open: { [weak self] in self?.board.open($0) }, toggle: { [weak self] in self?.board.toggle($0) }, add: { [weak self] in self?.board.add($0) }))
        list.sizingOptions = [.intrinsicContentSize]
        list.safeAreaRegions = []
        list.view.backgroundColor = .clear
        addChild(list)
        scroll.addSubview(list.view)
        list.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            list.view.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), list.view.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            list.view.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), list.view.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            list.view.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
        list.didMove(toParent: self)

        pan = UIPanGestureRecognizer(target: self, action: #selector(onPan)); pan.maximumNumberOfTouches = 1; pan.delegate = self
        pager.addGestureRecognizer(pan)
        pager.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(onTap)))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold)); hold.minimumPressDuration = 0.42
        pager.addGestureRecognizer(hold)
        grab = UIPanGestureRecognizer(target: self, action: #selector(onFold)); grab.delegate = self
        grip.addGestureRecognizer(grab)
        // 목록이 맨 위일 때 아래로 끌면 시트가 내려간다(그 밖에는 목록이 구른다)
        pull = UIPanGestureRecognizer(target: self, action: #selector(onFold)); pull.delegate = self
        sheet.addGestureRecognizer(pull)
        scroll.panGestureRecognizer.require(toFail: pull)
    }

    // MARK: 크기

    private var monthW: CGFloat { wideNow ? size.width - listW : size.width }
    private var listW: CGFloat { wideNow ? Self.side(size.width) : size.width }
    /// 펼침 두 칸에서 날 목록 칸의 폭
    static func side(_ width: CGFloat) -> CGFloat { min(384, max(300, (width * 0.4).rounded())) }
    private var gridH: CGFloat { max(1, size.height - Self.dowH - restBottom) }
    private var compactH: CGFloat { CGFloat(pages[1].rows) * CalMonthPage.compactRow + Self.gap }
    private var travel: CGFloat { max(80, gridH - compactH) }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layout()
    }
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        layout()
    }

    private func layout() {
        guard view.bounds.width > 0 else { return }
        // 날 시트가 올라오면 탭 막대가 내려가 안전영역이 줄지만, 달 칸 높이는 막대가 있을 때 그대로 둔다(줄이 덜컥 늘지 않게)
        let bottom = view.safeAreaInsets.bottom, still = target == 0 && !fold.running && axis == .none
        let rest = !ready || still || snap.wide || bottom > restBottom ? bottom : restBottom
        let changed = view.bounds.size != size || rest != restBottom || wideNow != snap.wide
        size = view.bounds.size; restBottom = rest; wideNow = snap.wide
        if changed {
            if wideNow { fold.stop(); p = 0 } else if !fold.running, axis != .y { p = snap.open ? 1 : 0; target = p }
            dow.frame = CGRect(x: 0, y: 0, width: monthW, height: Self.dowH)
            for (i, l) in dowLabels.enumerated() { l.frame = CGRect(x: CGFloat(i) * monthW / 7, y: 0, width: monthW / 7, height: Self.dowH) }
            dowLine.frame = CGRect(x: 0, y: Self.dowH, width: monthW, height: 1)
            pager.frame = CGRect(x: 0, y: Self.dowH, width: monthW, height: gridH)
            ready = true
            fillAll()
        }
        moveTrack()
        moveSheet()
        let clear = wideNow ? 0 : Self.lift
        scroll.contentInset.bottom = bottom + 96 + clear
    }

    private func moveTrack() {
        track.frame = CGRect(x: x, y: 0, width: monthW, height: gridH)
        for (i, page) in pages.enumerated() { page.frame = CGRect(x: CGFloat(i - 1) * monthW, y: 0, width: monthW, height: gridH) }
    }

    private func moveSheet() {
        handle.isHidden = wideNow
        let head: CGFloat = wideNow ? 51 : 63
        if wideNow {
            sheet.isHidden = false
            sheet.layer.shadowOpacity = 0
            sheet.frame = CGRect(x: monthW, y: 0, width: listW, height: size.height)
            edge.frame = CGRect(x: 0, y: 0, width: 1, height: size.height)
        } else {
            let pc = min(1, max(0, p)), up = p > 1 ? min(Self.lift, (p - 1) * 260) : 0
            let top = Self.dowH + gridH * (1 - pc) + compactH * pc - up
            sheet.isHidden = p <= 0 && !fold.running && axis != .y
            sheet.layer.shadowOpacity = 0.06
            sheet.frame = CGRect(x: 0, y: top, width: size.width, height: size.height - Self.dowH - compactH + Self.lift)
            edge.frame = CGRect(x: 0, y: -1, width: size.width, height: 1)
        }
        grip.frame = CGRect(x: 0, y: 0, width: listW, height: head)
        handle.frame = CGRect(x: (listW - 36) / 2, y: 8, width: 36, height: 4)
        headLine.frame = CGRect(x: 0, y: head - 1, width: listW, height: 1)
        let y = wideNow ? 25 : 38.0
        dayTitle.sizeToFit(); moon.sizeToFit()
        dayTitle.center = CGPoint(x: 20 + dayTitle.bounds.width / 2, y: y)
        moon.center = CGPoint(x: dayTitle.frame.maxX + 8 + moon.bounds.width / 2, y: y + 1.5)
        scroll.frame = CGRect(x: 0, y: head, width: listW, height: sheet.bounds.height - head)
        sheet.layer.shadowPath = UIBezierPath(rect: sheet.bounds).cgPath
    }

    // MARK: 그리기

    func render(_ next: CalMonthBoard) {
        let old = snap
        board = next
        guard ready else { return }
        guard old != snap else { return }
        if old.wide != snap.wide { layout() }
        if let shown = pages[1].month, shown != snap.month { jump(from: shown) } else { fillAll(animated: old.selected != snap.selected && old.version == snap.version) }
        if !snap.wide, snap.open != (target == 1), axis != .y { settle(snap.open ? 1 : 0) }
    }

    private func look(_ i: Int) -> CalMonthPage.Look {
        .init(month: snap.month + (i - 1), weekStart: snap.weekStart, today: snap.today, selected: snap.selected, gridH: gridH, width: monthW)
    }
    private func fillAll(animated: Bool = false) {
        guard ready else { return }
        for (i, d) in (0..<7).map({ ($0 + snap.weekStart) % 7 }).enumerated() {
            dowLabels[i].text = CalDate.dow[d]; dowLabels[i].textColor = d == 0 ? .ftRed : .ftHint
        }
        let items = store.items
        for (i, page) in pages.enumerated() {
            page.accessibilityElementsHidden = i != 1
            if stale, i != 1, page.month != snap.month + (i - 1) { continue }   // 넘기는 중에는 새 옆 달 그리기를 미룬다
            page.show(look(i), items: items, animated: animated && i == 1)
            page.apply(p)
        }
        heading()
    }
    private func heading() {
        let text = snap.selected.title, lunar = store.lunarText(snap.selected).map { "음 \($0)" } ?? ""
        guard dayTitle.text != text || moon.text != lunar else { return }
        let set = {
            self.dayTitle.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.ft(17, .bold), .kern: -0.5, .foregroundColor: UIColor.ftInk])
            self.moon.text = lunar
        }
        if shownDay != nil, shownDay != snap.selected {
            UIView.transition(with: grip, duration: 0.25, options: [.transitionCrossDissolve, .allowUserInteraction], animations: { set(); self.moveSheet() })
            scroll.setContentOffset(.zero, animated: false)
        } else { set(); moveSheet() }
        shownDay = snap.selected
        grip.isAccessibilityElement = false
    }

    // MARK: 옆으로 넘기기

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view), v = g.velocity(in: view)
        switch g.state {
        case .began:
            axis = wideNow || abs(t.x) > abs(t.y) * 1.1 ? .x : .y
            if axis == .x { slide.stop(); freshen(); x0 = x - t.x } else { beginFold(t.y) }
        case .changed:
            if axis == .x { x = x0 + t.x; track.frame.origin.x = x } else if axis == .y { dragFold(t.y) }
        case .ended, .cancelled, .failed:
            let was = axis
            axis = .none
            if was == .x { turn(g.state == .ended ? flick(t.x, v.x / 1000) : 0, v.x) } else if was == .y { endFold(g.state == .ended ? v.y : 0) }
        default: break
        }
    }
    /// 손 뗄 때 넘길 쪽 — 튕긴 속도가 이기고(끈 쪽과 반대면 제자리), 천천히 놓으면 22% 넘게 끌었을 때만
    private func flick(_ dx: CGFloat, _ v: CGFloat) -> Int {
        if abs(v) > 0.45 { return abs(dx) > 4 && (dx > 0) != (v > 0) ? 0 : v < 0 ? 1 : -1 }
        return abs(dx) > monthW * 0.22 ? (dx < 0 ? 1 : -1) : 0
    }
    /// 달은 놓는 순간 바꾸고 남은 거리만 미끄러진다 — 그래서 멈추기 전에 또 밀어도 바로 이어진다
    private func turn(_ dir: Int, _ velocity: CGFloat) {
        if dir != 0 {
            FTHaptic.select()
            let rows = pages[1].rows
            if dir > 0 { pages.append(pages.removeFirst()) } else { pages.insert(pages.removeLast(), at: 0) }
            x += CGFloat(dir) * monthW
            stale = true
            store.swipe(dir)
            moveTrack()
            if p > 0, pages[1].rows != rows { UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.95, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.moveSheet() } }
        }
        // 남은 거리에 견줘 너무 빠르면 지나쳐 튕기며 아직 안 그린 옆 달이 비친다
        let cap = 15.5 * abs(x)
        slide.run(from: x, to: 0, velocity: max(-cap, min(cap, velocity)), stiffness: 240, damping: 30, precision: 0.3, step: { [weak self] in
            self?.x = $0; self?.track.frame.origin.x = $0
        }, done: { [weak self] in self?.freshen() })
    }
    /// 미뤄 둔 새 옆 달을 그려 둔다
    private func freshen() {
        guard stale else { return }
        stale = false
        for i in [0, 2] { pages[i].show(look(i), items: store.items); pages[i].apply(p) }
    }

    /// 바퀴 · 오늘 · 다른 달 날짜로 달이 바뀜 — 26% 옆에서 미끄러져 들어온다
    private func jump(from shown: CalMonth) {
        slide.stop(); stale = false; x = 0
        moveTrack()
        fillAll()
        let page = pages[1], dir: CGFloat = snap.month > shown ? 1 : -1
        page.alpha = 0.15
        page.transform = CGAffineTransform(translationX: dir * monthW * 0.26, y: 0)
        UIView.animate(withDuration: 0.36, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0.4, options: [.allowUserInteraction]) {
            page.alpha = 1; page.transform = .identity
            if self.p > 0 { self.moveSheet() }
        }
    }

    // MARK: 접고 펴기

    @objc private func onFold(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view).y
        switch g.state {
        case .began: axis = .y; beginFold(t)
        case .changed: dragFold(t)
        case .ended, .cancelled, .failed: axis = .none; endFold(g.state == .ended ? g.velocity(in: view).y : 0)
        default: break
        }
    }
    private func beginFold(_ dy: CGFloat) {
        fold.stop()
        if p <= 0, snap.selected.month != snap.month { store.selected = store.firstOrToday(snap.month) }
        p0 = p + dy / travel
        sheet.isHidden = false
    }
    private func dragFold(_ dy: CGFloat) {
        var next = p0 - dy / travel
        if next > 1 { next = 1 + (next - 1) * 0.3 }
        setFold(max(0, next))
    }
    private func endFold(_ vy: CGFloat) {
        let v = -vy / travel
        let to: CGFloat = v > 1.1 ? 1 : v < -1.1 ? 0 : p > 0.7 ? 1 : 0
        settle(to, velocity: max(-6, min(6, v)))
        if store.open != (to == 1) { FTHaptic.tap(); store.open = to == 1 }
    }
    private func setFold(_ next: CGFloat) {
        p = next
        pages[1].apply(p)
        moveSheet()
    }
    private func settle(_ to: CGFloat, velocity: CGFloat = 0) {
        target = to
        sheet.isHidden = false
        fold.run(from: p, to: to, velocity: velocity, step: { [weak self] in self?.setFold($0) }, done: { [weak self] in
            guard let self else { return }
            for i in [0, 2] { pages[i].apply(p) }
            moveSheet()
        })
    }

    // MARK: 누르기

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        guard let d = pages[1].day(at: g.location(in: pages[1])) else { return }
        FTHaptic.select()
        pages[1].bounce(d)
        store.pick(d)
        if !wideNow { store.open = true }
    }
    /// 길게 누르면 그 날 새 일정
    @objc private func onHold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let d = pages[1].day(at: g.location(in: pages[1])) else { return }
        FTHaptic.press()
        pages[1].bounce(d)
        store.selected = d
        board.add(d)
    }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let g = g as? UIPanGestureRecognizer else { return true }
        let v = g.velocity(in: view)
        if g === pull { return !wideNow && scroll.contentOffset.y <= 0.5 && v.y > 0 && v.y > abs(v.x) }
        if g === grab { return !wideNow && abs(v.y) > abs(v.x) }
        return !wideNow || abs(v.x) > abs(v.y)
    }
}

/// 날 시트의 목록 — 그날 것이 바뀌면 스스로 다시 그린다
struct CalDayList: View {
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void
    let add: (CalDay) -> Void

    var body: some View {
        let store = CalStore.shared, day = store.selected, items = store.dayItems
        VStack(spacing: 0) {
            if items.isEmpty { CalDayEmpty { add(day) } }
            ForEach(Array(items.enumerated()), id: \.element.id) { i, it in CalRow(item: it, index: i, open: open, toggle: toggle) }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .top)
        .id(day)
    }
}
