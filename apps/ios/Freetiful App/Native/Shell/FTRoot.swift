import Observation
import SwiftUI
import UIKit

/// 앱의 뿌리 — 내비 하나(탭 화면 + 그 위로 미는 상세) + 아이폰 듀오 옆 기둥(탭 막대 · ← · 머리 단추)
final class FTRootController: UIViewController {
    let tabs = FTTabsController()
    private(set) lazy var main = FTNavController(rootViewController: tabs)

    // 듀오 기둥
    private var rail: FTLayout.Rail?
    private let cluster = FTRailCluster()
    private var clusterFits = false
    private var clusterCapacity = 0
    private var keyboardUp = false
    private weak var barOwner: FTScreenController?
    private var shownUser = FTSession.shared.user?.id

    override var childForStatusBarStyle: UIViewController? { main }
    override var childForHomeIndicatorAutoHidden: UIViewController? { main }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        FTNav.shared.root = self
        main.onChange = { [weak self] in self?.screenChanged() }
        addChild(main)
        main.view.frame = view.bounds
        main.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(main.view)
        main.didMove(toParent: self)
        cluster.alpha = 0
        cluster.isHidden = true
        view.addSubview(cluster)

        FTNav.shared.observeLinks()
        FTPush.shared.start()
        FTSession.shared.start()
        FTBadges.shared.start()
        FTGate.shared.start()
        FTTrack.start()
        observe()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        FTNav.shared.openWaiting()
    }

    private func observe() {
        let center = NotificationCenter.default
        center.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.dropLoginScreens()
                self.tabs.rebuild(keepSelected: FTSession.shared.isLoggedIn)
                self.view.setNeedsLayout()
                FTBadges.shared.refresh()
            }
        }
        center.addObserver(forName: .ftBadgesChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tabs.syncBar() }
        }
        // 기둥 알약을 키보드가 덮으면 윗부분만 삐죽 보인다 → 키보드가 떠 있는 동안 탭 알약은 숨긴다(← 는 그대로)
        center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                let frame = self.view.convert(end, from: nil)
                self.keyboardUp = frame.height > 40 && frame.minY < self.view.bounds.height - 40
                self.tabs.bar.setRailPillHidden(self.rail != nil && self.keyboardUp)
            }
        }
    }

    /// 로그인 · 로그아웃하면 로그인이 필요한 화면부터 위를 걷는다 — 누구나 보는 화면(사회자 상세 · 글 등)은 웹처럼 보던 그대로 둔다.
    /// 다른 계정으로 갈아탄 것이면 앞 사람 것이 남지 않게 모두 걷는다
    private func dropLoginScreens() {
        let now = FTSession.shared.user?.id, was = shownUser
        shownUser = now
        let all = main.viewControllers
        guard all.count > 1 else { return }
        let switched = was != nil && now != nil && was != now
        let keep = switched ? [] : Array(all.dropFirst().prefix { ($0 as? FTScreenController)?.route?.login == false })
        if keep.count != all.count - 1 { main.setViewControllers([all[0]] + keep, animated: false) }
    }

    // MARK: 화면 올리기

    func show(_ vc: UIViewController, from: UIViewController?, route: FTRoutes.Route?, replace: Bool, animated: Bool) {
        // 두 칸 배치: 목록 칸에서 연 화면(또는 그 탭에 속한 링크)은 오른쪽 칸에, 오른쪽 칸에서 연 화면은 그 위에
        if main.viewControllers.count == 1, let page = tabs.page, let detail = page.detail, !(route?.full ?? false) {
            if let from, from.navigationController === detail {
                push(vc, on: detail, replace: replace, animated: animated)
                return
            }
            let fromList = from != nil && from?.navigationController === page.list
            if fromList || (from == nil && (route?.tab ?? "") == page.info.id) {
                page.showDetail(vc)
                return
            }
        }
        // 링크가 다른 탭 것이고 두 칸 배치면 그 탭으로 옮겨 오른쪽에
        if from == nil, FTLayout.shared.isWide, let tab = route?.tab, tab != tabs.selected, let hit = tabs.items.first(where: { $0.id == tab && $0.splits }) {
            main.popToRootViewController(animated: false)
            tabs.select(hit.id)
            tabs.page?.showDetail(vc)
            return
        }
        push(vc, on: main, replace: replace, animated: animated)
    }

    private func push(_ vc: UIViewController, on nav: UINavigationController, replace: Bool, animated: Bool) {
        if replace, nav.viewControllers.count > (nav === main ? 1 : 0) {
            var stack = nav.viewControllers
            stack.removeLast()
            nav.setViewControllers(stack + [vc], animated: animated)
        } else {
            nav.pushViewController(vc, animated: animated)
        }
    }

    /// ← (머리줄 · 기둥 공통)
    func goBack(animated: Bool) {
        let nav = activeNav
        guard nav.viewControllers.count > 1 || nav === tabs.page?.detail else { return }
        if let block = (nav.topViewController as? FTScreenController)?.model.onBack, !block() { return }
        if let web = nav.topViewController as? FTWebController, web.goBackInPage() { return }
        if nav.viewControllers.count > 1 { nav.popViewController(animated: animated) } else { tabs.page?.clearDetail() }
    }

    /// 두 칸 배치의 오른쪽 칸이면 비운다(화면이 스스로 닫을 때 — onBack 을 다시 묻지 않는다)
    func closeDetail(_ nav: UINavigationController) -> Bool {
        guard main.viewControllers.count == 1, let page = tabs.page, nav === page.detail else { return false }
        page.clearDetail()
        return true
    }

    private var activeNav: UINavigationController {
        if main.viewControllers.count > 1 { return main }
        if let page = tabs.page, let detail = page.detail, !page.detailScreens.isEmpty { return detail }
        return main
    }

    // MARK: 배치(접고 펼 때 · 돌릴 때)

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        relayout()
    }
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    private func relayout() {
        if FTLayout.shared.update(bounds: view.bounds.size, safe: view.safeAreaInsets) { applySplit() }
        let side = FTLayout.shared.rail
        if side != rail {
            rail = side
            tabs.lendBar(side != nil)
            if side != nil {
                tabs.bar.translatesAutoresizingMaskIntoConstraints = true
                view.insertSubview(tabs.bar, belowSubview: cluster)
                tabs.bar.setRail(true)
            } else {
                tabs.bar.translatesAutoresizingMaskIntoConstraints = false
            }
            tabs.bar.setRailPillHidden(side != nil && keyboardUp)
            screenChanged(force: true)   // 맨 위 화면이 그대로여도 단추 자리(기둥 ↔ 머리줄)는 바뀌었다
        }
        layoutRail()
    }

    /// 펼치면 상세 화면들을 오른쪽 칸으로, 접으면 다시 위로 — 보던 화면을 그대로 이어 본다
    private func applySplit() {
        let wide = FTLayout.shared.isWide
        if wide {
            guard let page = tabs.page, page.info.splits else { _ = tabs.applySplit(true, carry: []); return }
            let above = Array(main.viewControllers.dropFirst())
            let movable = !above.isEmpty && above.allSatisfy { !(($0 as? FTScreenController)?.route?.full ?? false) }
            if movable { main.setViewControllers([tabs], animated: false) }
            _ = tabs.applySplit(true, carry: movable ? above : [])
        } else {
            let open = tabs.applySplit(false, carry: [])
            if !open.isEmpty { main.setViewControllers(main.viewControllers + open, animated: false) }
        }
        screenChanged()
    }

    /// 기둥 자리 — 가운데 · 홈 막대 위 4 · 위 끝은 시계 · 카메라(가림 영역) 아래. 다 안 들어가면 탭 칸을 줄인다(56 → 최소 46)
    private func layoutRail() {
        guard let side = rail else {
            cluster.isHidden = true
            FTLayout.shared.setRailClear(0)
            return
        }
        let bar = tabs.bar
        let b = view.bounds, safe = view.safeAreaInsets, width = FTLayout.shared.railWidth
        let strip = side == .right ? CGRect(x: b.width - width, y: 0, width: width, height: b.height) : CGRect(x: 0, y: 0, width: width, height: b.height)
        var top = max(8, safe.top + 8)
        if #available(iOS 27.1, *) {
            for g in view.reservedRegions(kind: .occlusion) where g.isActive && g.frame.intersects(strip) { top = max(top, g.frame.maxY + 10) }
        }
        FTLayout.shared.setRailClear(max(top, 150))
        let gap = max(safe.bottom, 8) + 4
        let avail = max(0, b.height - gap - top)
        // ← 가 없을 때도 그 몫(66)을 비워 두고 재서, 상세 ↔ 탭을 오갈 때 단추가 들락거리지 않는다
        let backReserve: CGFloat = bar.isRailBackShown ? 0 : 66
        let least = bar.minRailLength
        let need = FTRailCluster.length(2) + 8
        let fits = avail - least - backReserve >= need
        var length = max(min(bar.railLength, avail), min(least, b.height - gap - 8))
        if fits { length = max(least, min(length, avail - backReserve - need)) }
        let centerX = side == .right ? b.width - width / 2 : width / 2
        let frame = CGRect(x: centerX - 32, y: b.height - gap - length, width: 64, height: length)
        if bar.bounds.size != frame.size { bar.bounds.size = frame.size }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        if bar.center != center { bar.center = center }
        let room = avail - length - backReserve - 8
        let capacity = fits ? max(2, Int((room - FTRailCluster.padY * 2) / FTRailCluster.slot)) : 0
        cluster.frame = CGRect(x: centerX - FTRailCluster.width / 2, y: top, width: FTRailCluster.width, height: cluster.length)
        if fits != clusterFits || capacity != clusterCapacity {
            clusterFits = fits
            clusterCapacity = capacity
            DispatchQueue.main.async { [weak self] in self?.screenChanged(force: true) }
        }
    }

    // MARK: 머리 단추 → 기둥

    /// 이 화면의 머리 단추가 기둥으로 가 있는가 — 한 칸이면 맨 위 화면, 두 칸이면 목록 칸 화면
    func takesBarItems(of screen: FTScreenController) -> Bool {
        guard rail != nil, clusterFits, !screen.model.bar.items.contains(where: { if case .text = $0.look { true } else { false } }) else { return false }
        return screen === currentOwner
    }
    /// 기둥 자리보다 단추가 많으면 앞의 것만 세우고 나머지는 ⋯ 메뉴로 접는다(머리줄에 두면 시스템이 기둥에 세워 ← 와 겹친다)
    private func railItems(of screen: FTScreenController) -> [FTBarItem] {
        let model = screen.model, items = model.bar.items
        guard items.count > clusterCapacity, clusterCapacity > 0 else { return items }
        let head = items.filter(\.menu.isEmpty).prefix(clusterCapacity - 1), rest = items.filter { item in !head.contains { $0.id == item.id } }
        let menu = rest.enumerated().flatMap { index, item -> [FTMenuItem] in
            guard item.menu.isEmpty else {
                return item.menu.enumerated().map { i, line in
                    FTMenuItem(line.title, icon: line.icon, symbol: line.symbol, on: line.on, danger: line.danger, separated: line.separated || (i == 0 && index > 0)) { model.runMenu(item.id, line) }
                }
            }
            var icon: String?, symbol: String?
            switch item.look { case .icon(let name): icon = name; case .symbol(let name): symbol = name; case .text: break }
            return [FTMenuItem(item.label, icon: icon, symbol: symbol) { model.run(item.id) }]
        }
        return head + [FTBarItem(FTRailCluster.folded, .symbol("ellipsis"), "더보기", dot: rest.contains(where: \.dot), menu: menu)]
    }

    private var currentOwner: FTScreenController? {
        if main.viewControllers.count > 1 { return main.topViewController as? FTScreenController }
        return tabs.page?.list.topViewController as? FTScreenController
    }

    // MARK: 묶음이 스스로 갖는 탭(비즈) → 기둥

    private var shownDock: FTDock?
    /// 지금 보는 묶음(비즈)의 탭을 가진 화면 — 그 위에 쌓인 같은 묶음의 화면을 보는 동안에도 남는다
    var dockScreen: FTScreenController? {
        guard let top = main.topViewController as? FTScreenController,
              let owner = main.viewControllers.last(where: { ($0 as? FTScreenController)?.model.dock != nil }) as? FTScreenController,
              let dock = owner.model.dock, owner === top || top.path.hasPrefix(dock.scope) else { return nil }
        return owner
    }
    /// 기둥에서 묶음 탭을 눌렀다 — 위에 쌓인 화면을 걷고 그 칸으로
    func runDock(_ id: String) {
        guard let owner = dockScreen else { return }
        if main.topViewController !== owner { main.popToViewController(owner, animated: true) }
        owner.model.dockAction?(id)
    }

    /// 화면이 바뀌었다(열림 · 닫힘 · 탭 바꿈 · 머리 단추 바뀜) → 기둥의 ← 와 단추를 다시 맞춘다
    func screenChanged(force: Bool = false) {
        guard isViewLoaded, !syncing else { return }
        syncing = true
        defer { syncing = false }
        let owner = currentOwner
        if owner !== barOwner || force {
            let old = barOwner
            barOwner = owner
            old?.applyBar()
            owner?.applyBar()
        }
        guard rail != nil else { return }
        let dock = dockScreen?.model.dock
        if dock != shownDock {
            shownDock = dock
            tabs.syncBar()
            view.setNeedsLayout()   // 칸 수가 바뀌면 알약 길이도
        }
        let deep = main.viewControllers.count > 1 || !(tabs.page?.detailScreens.isEmpty ?? true)
        let depth = deep && !((activeNav.topViewController as? FTScreenController)?.model.bar.hidesBack ?? false)   // 결제 확인 중 · 완료 화면은 되돌아가지 않는다
        if tabs.bar.railBackRequested != depth {
            tabs.bar.railBackRequested = depth
            view.setNeedsLayout()
        }
        let items = owner.map { takesBarItems(of: $0) ? railItems(of: $0) : [] } ?? []
        cluster.set(items, model: owner?.model)
        cluster.frame.size.height = cluster.length
        let show = !items.isEmpty
        guard (cluster.alpha > 0.5) != show || cluster.isHidden == show else { return }
        if show { cluster.isHidden = false }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.cluster.alpha = show ? 1 : 0
            self.cluster.transform = show ? .identity : CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            if self.cluster.alpha < 0.01 { self.cluster.isHidden = true }
        }
    }
    private var syncing = false
}

/// 듀오 기둥 위쪽 유리 알약 — 지금 화면의 머리 단추들(시계 · 카메라 바로 아래)
final class FTRailCluster: UIView {
    /// 넘친 단추를 모은 ⋯ 의 이름
    static let folded = "rail-more"
    static let width: CGFloat = 64
    static let slot: CGFloat = 52
    static let padY: CGFloat = 6
    static func length(_ count: Int) -> CGFloat { count == 0 ? 0 : CGFloat(count) * slot + padY * 2 }

    private let native = LiquidGlassEffectFactory.supportsNativeLiquidGlass
    private let surface = UIVisualEffectView(effect: LiquidGlassEffectFactory.bizSurfaceEffect(interactive: true))
    private let veil = UIView()
    private var buttons: [UIButton] = []
    private var items: [FTBarItem] = []
    private weak var model: FTScreenModel?
    var length: CGFloat { Self.length(items.count) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        overrideUserInterfaceStyle = .light
        surface.clipsToBounds = !native
        surface.layer.cornerCurve = .continuous
        surface.layer.borderWidth = 0.5
        surface.layer.borderColor = UIColor(white: 0, alpha: 0.07).cgColor
        addSubview(surface)
        veil.isUserInteractionEnabled = false
        veil.backgroundColor = UIColor.white.withAlphaComponent(native ? 0 : 0.62)
        surface.contentView.addSubview(veil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func set(_ next: [FTBarItem], model: FTScreenModel?) {
        let same = next == items && model === self.model
        self.model = model
        guard !same, !next.isEmpty else { return }   // 비면 사라지는 동안 그림을 남겨 둔다
        items = next
        buttons.forEach { $0.removeFromSuperview() }
        buttons = next.map { item in
            let b = UIButton(type: .system)
            b.setImage(item.image, for: .normal)
            b.accessibilityLabel = item.label
            b.accessibilityValue = item.dot ? "새 소식 있음" : nil
            b.isEnabled = item.enabled
            if item.menu.isEmpty {
                b.addAction(UIAction { [weak self] _ in FTHaptic.tap(); self?.model?.run(item.id) }, for: .touchUpInside)
            } else {
                b.menu = FTMenuItem.menu(item.menu) { [weak self] in item.id == Self.folded ? $0.action() : self?.model?.runMenu(item.id, $0) }
                b.showsMenuAsPrimaryAction = true
            }
            surface.contentView.addSubview(b)
            return b
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface.frame = bounds
        veil.frame = surface.contentView.bounds
        surface.layer.cornerRadius = min(bounds.width, bounds.height) / 2
        if #available(iOS 26.0, *) { surface.cornerConfiguration = .capsule() }
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: 0, y: Self.padY + CGFloat(i) * Self.slot, width: bounds.width, height: Self.slot) }
    }
}

/// 탭 막대 · 종의 새 소식 점. 숫자는 화면들이 바로 고쳐도 된다(읽으면 0)
@MainActor
@Observable
final class FTBadges {
    static let shared = FTBadges()
    var chat = 0 { didSet { if chat != oldValue { changed() } } }
    var requests = 0 { didSet { if requests != oldValue { changed() } } }
    var bell = 0
    @ObservationIgnored private var timer: Timer?

    private func changed() {
        NotificationCenter.default.post(name: .ftBadgesChanged, object: nil)
    }

    func start() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FTBadges.shared.refresh() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { if UIApplication.shared.applicationState == .active { FTBadges.shared.refresh() } }
        }
        refresh()
    }

    func refresh() {
        guard let user = FTSession.shared.user else { chat = 0; requests = 0; bell = 0; return }
        Task {
            if let j = try? await FTAPI.get("/notification/unread-count", fresh: true) { bell = j["count"].i ?? j.data["count"].i ?? j.i ?? bell }
        }
        Task {
            if let j = try? await FTAPI.get("/chat/rooms", ["limit": 50], fresh: true) { chat = j.rows.reduce(0) { $0 + $1.unreadCount.int } }
        }
        guard user.isPro else { requests = 0; return }
        Task {
            guard let j = try? await FTAPI.get("/match/pro/requests", ["limit": 20], fresh: true) else { return }
            // 새요청 화면을 마지막으로 본 뒤에 온 것만 센다
            let seen = FTStore.double("requests.viewedAt.\(user.id)")
            requests = j.rows.filter { row in
                guard ["pending", "viewed"].contains(row.status.str) else { return false }
                return seen == 0 || (row.deliveredAt.date?.timeIntervalSince1970 ?? 0) > seen
            }.count
        }
    }
}

extension Notification.Name { static let ftBadgesChanged = Notification.Name("ftBadgesChanged") }
