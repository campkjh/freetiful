import SwiftUI
import UIKit

struct FTTab: Equatable {
    let id: String
    let title: String
    let path: String
    let icon: String
    var login = false
    /// 듀오를 펼치면 목록 | 상세 두 칸으로 나누는 탭
    var splits = false

    var item: LiquidNavItem { LiquidNavItem(id: id, title: title, path: path, iconAssetName: icon) }

    /// 웹 USER · PRO · PLANNER_NAV_ITEMS 와 같은 다섯 칸
    static func items(for role: String) -> [FTTab] {
        let middle: FTTab
        switch role {
        case "pro": middle = FTTab(id: "match", title: "새요청", path: "/pro-dashboard/inquiries", icon: "nav-requests", login: true, splits: true)
        case "planner": middle = FTTab(id: "match", title: "플래너", path: "/planner", icon: "nav-requests", login: true, splits: true)
        default: middle = FTTab(id: "match", title: "매칭", path: "/inquiries", icon: "nav-match", login: true, splits: true)
        }
        return [
            FTTab(id: "home", title: "홈", path: "/main", icon: "nav-home"),
            FTTab(id: "community", title: "웨딩숲", path: "/community", icon: "nav-community"),
            middle,
            FTTab(id: "chat", title: "채팅", path: "/chat", icon: "nav-chat", login: true, splits: true),
            FTTab(id: "my", title: "마이", path: "/my", icon: "nav-my", login: true, splits: true),
        ]
    }
}

/// 탭 한 칸 — 보통은 목록 화면 하나, 듀오를 펼치면 [목록 | 상세]
final class FTTabPage: UIViewController {
    let info: FTTab
    let list: FTNavController
    private(set) var detail: FTNavController?
    private let line = UIView()

    init(tab: FTTab) {
        self.info = tab
        let hit = FTRoutes.match(tab.path)
        let root = hit.map { FTScreenController(path: tab.path, route: $0.route, content: $0.route.make($0.context)) as UIViewController } ?? FTWebController(path: tab.path, isTabRoot: true)
        list = FTNavController(rootViewController: root)
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    var listScreen: FTScreenController? { list.viewControllers.first as? FTScreenController }
    var isSplit: Bool { detail != nil }
    /// 오른쪽 칸에 무언가 열려 있는가(빈 안내 말고)
    var detailScreens: [UIViewController] { detail?.viewControllers.filter { !($0 is FTSplitEmptyController) } ?? [] }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        addChild(list)
        view.addSubview(list.view)
        list.didMove(toParent: self)
        line.backgroundColor = .ftLine
        line.isHidden = true
        view.addSubview(line)
    }

    override var childForStatusBarStyle: UIViewController? { list }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let detail else { list.view.frame = view.bounds; return }
        let safe = view.safeAreaInsets
        let usable = view.bounds.width - safe.left - safe.right
        let listWidth = min(400, max(330, (usable * 0.42).rounded()))
        // 기둥이 왼쪽이면 목록 칸이 기둥 옆까지, 오른쪽이면 상세 칸이 기둥 옆까지 안전영역을 갖는다
        list.view.frame = CGRect(x: 0, y: 0, width: safe.left + listWidth, height: view.bounds.height)
        line.frame = CGRect(x: safe.left + listWidth, y: 0, width: 0.5, height: view.bounds.height)
        detail.view.frame = CGRect(x: safe.left + listWidth + 0.5, y: 0, width: view.bounds.width - safe.left - listWidth - 0.5, height: view.bounds.height)
    }

    /// 앱이 켜지는 도중(첫 배치)에 넣은 오른쪽 칸은 시스템이 '나타남'을 알려 주지 않는다 — 안전영역이 0 이고(기둥 밑으로 들어간다) 화면도 잠든 채.
    /// 다 나타난 뒤 한 번 다시 넣어 깨운다
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 이 자리에서 바로 하면 아직 '나타나는 중'이라 또 건너뛴다
        DispatchQueue.main.async { [weak self] in self?.wakeDetail() }
    }
    /// 잠들어 있으면(기둥 쪽 안전영역을 못 받았으면) 다시 넣어 깨운다
    private func wakeDetail() {
        guard let detail, view.window != nil, !detail.awake || detail.view.safeAreaInsets.right < view.safeAreaInsets.right - 1 else { return }
        detail.view.removeFromSuperview()
        view.insertSubview(detail.view, belowSubview: line)
        view.setNeedsLayout()
    }

    /// 두 칸으로 나누기 · 합치기. 합칠 때는 오른쪽에 열려 있던 화면들을 돌려준다(위로 올려 이어 보게)
    @discardableResult
    func setSplit(_ on: Bool, carry: [UIViewController] = []) -> [UIViewController] {
        loadViewIfNeeded()
        if on, detail == nil {
            let nav = FTNavController(rootViewController: FTSplitEmptyController(tab: info))
            nav.onChange = { FTNav.shared.root?.screenChanged() }
            addChild(nav)
            view.insertSubview(nav.view, belowSubview: line)
            nav.didMove(toParent: self)
            detail = nav
            line.isHidden = false
            if !carry.isEmpty { nav.setViewControllers(carry, animated: false) }
            view.setNeedsLayout()
            return []
        }
        if !on, let nav = detail {
            let open = detailScreens
            nav.setViewControllers([], animated: false)
            nav.willMove(toParent: nil)
            nav.view.removeFromSuperview()
            nav.removeFromParent()
            detail = nil
            line.isHidden = true
            // 곧바로 위에 상세가 덮이면 배치가 돌지 않고, 폭이 줄 때 시스템이 목록 폭을 0 으로 눌러 둔다 → 여기서 바로 잡는다
            list.view.frame = view.bounds
            view.setNeedsLayout()
            return open
        }
        return []
    }

    /// 목록에서 고른 것을 오른쪽 칸에(앞에 열려 있던 것과 바꾼다)
    func showDetail(_ vc: UIViewController) {
        guard let detail else { return }
        wakeDetail()   // 켜질 때 깨우기를 놓쳤어도(드물다) 첫 화면을 여는 이때 바로잡는다
        UIView.transition(with: detail.view, duration: 0.18, options: [.transitionCrossDissolve, .allowUserInteraction]) {
            detail.setViewControllers([vc], animated: false)
        }
        FTNav.shared.root?.screenChanged()
    }
    func clearDetail() {
        detail?.setViewControllers([FTSplitEmptyController(tab: info)], animated: false)
        FTNav.shared.root?.screenChanged()
    }
}

/// 두 칸 배치에서 아직 아무것도 안 골랐을 때 오른쪽
final class FTSplitEmptyController: UIHostingController<FTSplitEmpty> {
    init(tab: FTTab) { super.init(rootView: FTSplitEmpty(tab: tab)) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

struct FTSplitEmpty: View {
    let tab: FTTab
    private var text: String {
        switch tab.id {
        case "chat": "왼쪽에서 대화를 골라 주세요"
        case "my": "왼쪽에서 메뉴를 골라 주세요"
        default: "왼쪽에서 요청을 골라 주세요"
        }
    }
    var body: some View {
        VStack(spacing: 14) {
            Image(tab.icon).resizable().renderingMode(.template).scaledToFit().frame(width: 44, height: 44).foregroundStyle(Color.ftDash)
            Text(text).ft(15, .medium, .ftHint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ftFillSoft.ignoresSafeArea())
    }
}

/// 탭 다섯 칸 + 아래 유리 탭 막대. 상세 화면은 이 화면 위로 밀려 들어온다(막대도 함께 밀려 나간다 — 웹과 같은 움직임)
final class FTTabsController: UIViewController, LiquidGlassNavigationBarDelegate {
    private(set) var items: [FTTab] = []
    private var pages: [String: FTTabPage] = [:]
    private(set) var selected = "home"
    let bar = LiquidGlassNavigationBar()
    private var bottom: [NSLayoutConstraint] = []
    private var barInRail = false
    /// 잠깐 숨기기(캘린더에서 일정을 볼 때 등)
    private var barHidden = false
    private var lastMyTap = Date.distantPast

    var page: FTTabPage? { pages[selected] }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        bar.delegate = self
        bar.translatesAutoresizingMaskIntoConstraints = false
        placeBarAtBottom()
        rebuild()
    }

    override var childForStatusBarStyle: UIViewController? { page?.list }

    /// 회원 종류가 바뀌면(로그인 · 계정 전환) 가운데 탭이 달라진다. 화면은 모두 새로 만든다 — 앞 사람 것이 남지 않게
    func rebuild(keepSelected: Bool = false) {
        items = FTTab.items(for: FTSession.shared.role)
        for (_, page) in pages {
            page.willMove(toParent: nil)
            page.viewIfLoaded?.removeFromSuperview()
            page.removeFromParent()
        }
        pages = [:]
        let keep = keepSelected && items.contains { $0.id == selected && (!$0.login || FTSession.shared.isLoggedIn) }
        select(keep ? selected : "home", force: true)
        syncBar()
    }

    private var waiting: [String: [String: String]] = [:]
    /// 탭이 만들어지기 전에 온 물음표 값(/planner?tab=…) — 한 번 가져가면 지워진다
    func takeQuery(_ id: String) -> [String: String]? { waiting.removeValue(forKey: id) }

    /// 이 주소가 탭 뿌리면 그 탭
    func tab(for path: String) -> FTTab? {
        let (clean, query) = FTRoutes.parse(path)
        if clean == "/" || clean == "/main" { return items.first }
        // 물음표가 붙은 탭 주소(/chat?tab=office 등)는 뿌리 화면이 읽도록 넘긴다
        guard let hit = items.first(where: { $0.path == clean }) else {
            // 다른 회원 종류의 가운데 탭 주소로 온 링크(예: 고객이 /planner)
            return ["/inquiries", "/pro-dashboard/inquiries", "/planner"].contains(clean) && FTSession.shared.isLoggedIn ? items.first { $0.id == "match" } : nil
        }
        if !query.isEmpty {
            if pages[hit.id] == nil { waiting[hit.id] = query }   // 아직 만들지 않은 탭 — 그 화면이 처음 뜰 때 takeQuery 로 가져간다
            NotificationCenter.default.post(name: .ftTabQuery, object: hit.id, userInfo: query)
        }
        return hit
    }

    func select(_ id: String, force: Bool = false) {
        guard force || id != selected || pages[id] == nil, let tab = items.first(where: { $0.id == id }) else { return }
        let old = pages[selected]
        let next = pages[id] ?? {
            let p = FTTabPage(tab: tab)
            p.list.onChange = { FTNav.shared.root?.screenChanged() }
            pages[id] = p
            return p
        }()
        selected = id
        if next.parent == nil {
            addChild(next)
            next.view.frame = view.bounds
            next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            if barInRail { view.addSubview(next.view) } else { view.insertSubview(next.view, belowSubview: bar) }
            next.didMove(toParent: self)
        }
        for (key, page) in pages where page.parent != nil { page.view.isHidden = key != id }
        if old !== next, isShown {
            if old?.parent != nil { old?.beginAppearanceTransition(false, animated: false); old?.endAppearanceTransition() }
            next.beginAppearanceTransition(true, animated: false); next.endAppearanceTransition()
        }
        next.setSplit(FTLayout.shared.isWide && tab.splits)
        layoutInsets()
        syncBar()
        setNeedsStatusBarAppearanceUpdate()
        FTNav.shared.root?.screenChanged()
    }

    /// 보이는 탭만 '보임'을 받게 직접 넘긴다(숨은 탭의 실시간 · 영상이 돌지 않게)
    private var isShown = false
    override var shouldAutomaticallyForwardAppearanceMethods: Bool { false }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); page?.beginAppearanceTransition(true, animated: animated); isShown = true }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); page?.endAppearanceTransition(); FTNav.shared.root?.screenChanged() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); page?.beginAppearanceTransition(false, animated: animated); isShown = false }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); page?.endAppearanceTransition() }

    // MARK: 막대

    func syncBar() {
        guard isViewLoaded else { return }
        // 듀오 기둥: 비즈처럼 제 탭을 가진 묶음을 보는 동안은 그 탭으로
        if barInRail, let dock = FTNav.shared.root?.dockScreen?.model.dock {
            bar.configure(items: dock.items, selectedPath: "", selectedItemId: dock.selected, showsModeToggle: false, isProMode: false, isBizStyle: true)
            bar.setBadges([:])
            bar.setVisible(true, animated: bar.window != nil)
            return
        }
        let path = items.first { $0.id == selected }?.path ?? "/main"
        bar.configure(items: items.map(\.item), selectedPath: path, selectedItemId: selected, showsModeToggle: false, isProMode: false)
        let b = FTBadges.shared
        bar.setBadges(["match": b.requests, "chat": b.chat])
        bar.setVisible(!barHidden || barInRail, animated: bar.window != nil)
    }

    func setBarHidden(_ hidden: Bool) {
        guard hidden != barHidden else { return }
        barHidden = hidden
        bar.setVisible(!hidden || barInRail, animated: true)
        UIView.animate(withDuration: 0.3) { self.layoutInsets(); self.view.layoutIfNeeded() }
    }

    private func placeBarAtBottom() {
        view.addSubview(bar)
        let compact = bar.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -12)
        compact.priority = .defaultHigh
        bottom = [
            bar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            bar.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 6),
            bar.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -6),
            compact,
            bar.widthAnchor.constraint(lessThanOrEqualToConstant: 600),
            bar.heightAnchor.constraint(equalToConstant: 80),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        NSLayoutConstraint.activate(bottom)
    }

    /// 듀오 기둥으로 막대를 내주거나(바깥 FTRootController 가 세운다) 돌려받는다
    func lendBar(_ toRail: Bool) {
        loadViewIfNeeded()   // 막대가 아래에 한 번 놓인 뒤에 옮겨야 아래쪽 제약이 남지 않는다
        guard toRail != barInRail else { return }
        barInRail = toRail
        NSLayoutConstraint.deactivate(bottom)
        if !toRail {
            bar.removeFromSuperview()
            bar.setRail(false)
            placeBarAtBottom()
        }
        layoutInsets()
        syncBar()
    }

    private func layoutInsets() {
        let extra = barInRail || barHidden ? 0 : max(0, 80 - view.safeAreaInsets.bottom)
        for page in pages.values where page.additionalSafeAreaInsets.bottom != extra { page.additionalSafeAreaInsets.bottom = extra }
    }
    override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); layoutInsets() }

    // MARK: 누름

    func liquidGlassNavigationBar(_ navBar: LiquidGlassNavigationBar, didSelect item: LiquidNavItem) {
        guard let root = FTNav.shared.root else { return }
        if barInRail, root.dockScreen != nil { root.runDock(item.id); return }
        let onRoot = root.main.viewControllers.count == 1
        if item.id == selected, onRoot {
            // 다시 누르면 맨 위로 · 마이는 두 번 누르면 계정 전환
            if item.id == "my", Date().timeIntervalSince(lastMyTap) < 0.45 {
                lastMyTap = .distantPast
                NotificationCenter.default.post(name: .ftAccountSwitcher, object: nil)
                return
            }
            lastMyTap = Date()
            scrollToTop()
            return
        }
        if item.id == "my" { lastMyTap = Date() }
        FTNav.shared.selectTab(item.id)
        syncBar()   // 로그인 창이 떠서 탭이 안 바뀌었으면 고른 표시를 되돌린다
    }
    func liquidGlassNavigationBarDidTapModeToggle(_ navBar: LiquidGlassNavigationBar) {}
    func liquidGlassNavigationBarDidTapBack(_ navBar: LiquidGlassNavigationBar) { FTNav.shared.root?.goBack(animated: true) }

    private func scrollToTop() {
        page?.listScreen?.model.scrollToTop += 1
        guard let view = page?.list.topViewController?.view else { return }
        func find(_ v: UIView) -> UIScrollView? {
            // 옆으로 넘기는 탭 화면은 안 보이는 쪽에도 목록이 있다 — 지금 보이는 것만
            if let s = v as? UIScrollView, s.isScrollEnabled, s.contentSize.height > s.bounds.height + 1, let window = v.window,
               s.bounds.height > window.bounds.height * 0.4, window.bounds.contains(CGPoint(x: s.convert(s.bounds, to: window).midX, y: window.bounds.midY)) { return s }
            for sub in v.subviews.reversed() where !sub.isHidden { if let hit = find(sub) { return hit } }
            return nil
        }
        guard view.window != nil, let scroll = find(view) else { return }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: true)
    }

    /// 접고 펼 때 — 두 칸 배치 켜고 끄기. 끌 때는 오른쪽에 열려 있던 화면들을 돌려준다
    func applySplit(_ on: Bool, carry: [UIViewController]) -> [UIViewController] {
        var back: [UIViewController] = []
        for (id, page) in pages {
            let want = on && page.info.splits
            let open = page.setSplit(want, carry: id == selected ? carry : [])
            if id == selected { back = open }
        }
        return back
    }
}

extension Notification.Name {
    /// 탭 뿌리 주소에 물음표 값이 붙어 왔다 — object = 탭 id, userInfo = 값
    static let ftTabQuery = Notification.Name("ftTabQuery")
    /// 마이 탭 두 번 누름 → 계정 전환 시트
    static let ftAccountSwitcher = Notification.Name("ftAccountSwitcher")
}
