import Observation
import SwiftUI
import UIKit

// 맥의 뿌리 — 아이폰의 Shell/FTRoot.swift · FTTabsController.swift 자리에 대신 들어간다(이름과 부르는 법이 같다).
// 왼쪽 = 맥 사이드바, 오른쪽 = 고른 칸(톡방은 목록 | 방). 화면 자체는 아이폰과 같은 코드(Native/Screens)다.

/// 사이드바에서 고를 수 있는 한 칸
@MainActor
enum MacPlace {
    static let talk = FTTab(id: "chat", title: "톡방", path: "/mac/talk", icon: "nav-chat", login: true, splits: true)
    static let calendar = FTTab(id: "calendar", title: "캘린더", path: "/mac/calendar", icon: "lu-CalendarCheck", login: true)
    static let workspace = FTTab(id: "workspace", title: "워크스페이스", path: "/mac/workspace", icon: "lu-Briefcase", login: true)
    static let home = FTTab(id: "/admin", title: "어드민 홈", path: "/admin", icon: "nav-home", login: true)
    static func page(_ item: AdItem) -> FTTab { FTTab(id: item.path, title: item.title, path: item.path, icon: item.icon, login: true) }

    static func register() {
        FTRoutes.register("/mac/talk", login: true) { _ in MacTalk() }
        FTRoutes.register("/mac/calendar", login: true) { _ in MacOffice(section: .schedule) { CalScreen(query: $0) } }
        FTRoutes.register("/mac/workspace", login: true) { _ in MacOffice(section: .workspace) { WorkspaceScreen(query: $0) } }
        FTRoutes.register("/admin", login: true, full: true) { _ in MacAdminHome() }
    }
    static func section(_ id: String) -> ChatOffice.Section? { switch id { case "chat": .office; case "calendar": .schedule; case "workspace": .workspace; default: nil } }
}

private struct MacTalk: View {
    var body: some View { let o = ChatOffice.shared; OfficeRoomsPane(query: o.section == .office ? o.query : [:]) }
}
/// 캘린더 · 워크스페이스 — 다른 화면의 [바로가기]가 준 값(ws_… · m)은 그 칸일 때만 넘긴다
private struct MacOffice<Content: View>: View {
    let section: ChatOffice.Section
    @ViewBuilder let make: ([String: String]) -> Content
    var body: some View { let o = ChatOffice.shared; make(o.section == section ? o.query : [:]) }
}
private struct MacAdminHome: View {
    var body: some View {
        AdHomePage().adMeasure().background(Color.adBack.ignoresSafeArea()).task { await AdBadge.shared.watch() }
    }
}

final class FTRootController: UIViewController {
    static let railWidth: CGFloat = 96
    let tabs = FTTabsController()
    private(set) lazy var main = FTNavController(rootViewController: tabs)
    private lazy var rail = MacRailController { [weak self] id in self?.place(id) }
    private let line = UIView()
    /// 이 창의 도구 막대(제목 · ← · 단추)
    weak var toolbar: MacToolbar?

    override func viewDidLoad() {
        super.viewDidLoad()
        FTNav.shared.root = self
        view.backgroundColor = UIColor(ft: 0xF0F0F1)
        main.onChange = { [weak self] in self?.screenChanged() }
        for c in [main, rail] as [UIViewController] { addChild(c); view.addSubview(c.view); c.didMove(toParent: self) }
        line.backgroundColor = UIColor(ft: 0xE2E3E6)
        view.addSubview(line)
        FTNav.shared.observeLinks()
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.userChanged() }
        }
        watch()
        watchPlaces()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        FTNav.shared.openWaiting()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = Self.railWidth, b = view.bounds
        rail.view.frame = CGRect(x: 0, y: 0, width: w, height: b.height)
        line.frame = CGRect(x: w - 1, y: 0, width: 1, height: b.height)
        main.view.frame = CGRect(x: w, y: 0, width: b.width - w, height: b.height)
        FTLayout.shared.update(bounds: main.view.bounds.size, safe: main.view.safeAreaInsets)
    }

    private func userChanged() {
        if main.viewControllers.count > 1 { main.popToRootViewController(animated: false) }
        tabs.rebuild(keepSelected: true)
        screenChanged()
    }

    /// 다른 화면이 ChatOffice.open(["office": "schedule"]) 처럼 칸을 바꾸라고 하면 그 칸으로
    private func watch() {
        withObservationTracking { _ = ChatOffice.shared.section; _ = ChatOffice.shared.query } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.watch()
                switch ChatOffice.shared.section {
                case .office: self.follow("chat")
                case .schedule: self.follow("calendar")
                case .workspace: self.follow("workspace")
                case .chat: break
                }
            }
        }
    }
    /// 사내 권한이 뒤늦게 오면 볼 수 있는 칸을 맞춘다
    private func watchPlaces() {
        withObservationTracking { _ = ChatOffice.shared.me } onChange: { [weak self] in
            DispatchQueue.main.async { self?.watchPlaces(); self?.tabs.refreshItems(); self?.screenChanged() }
        }
    }
    private var picking = false
    private func follow(_ id: String) {
        guard !picking, tabs.items.contains(where: { $0.id == id }), id != tabs.selected || main.viewControllers.count > 1 else { return }
        FTNav.shared.selectTab(id)
    }

    /// 왼쪽 얇은 메뉴 — 어드민은 마지막에 보던 화면으로
    func place(_ id: String) {
        guard id == "/admin" else { pick(id); return }
        if tabs.isAdmin, main.viewControllers.count == 1 { return }
        pick(tabs.lastAdmin)
    }
    /// 찾기 창 · 이슈에서 고른 주소로 — 고치던 것이 있으면 먼저 묻는다
    func travel(_ path: String) { Task { if await tabs.mayLeave() { FTNav.shared.push(path) } } }
    /// 칸 하나를 골랐다(어드민 메뉴는 주소 그대로)
    func pick(_ id: String) {
        Task {
            // 고치던 것이 있으면 그 화면이 먼저 묻는다
            for case let s as FTScreenController in main.viewControllers.reversed() where s.model.onBack != nil {
                if !(s.model.onBack?() ?? true) { return }
            }
            guard await tabs.mayLeave() else { return }
            picking = true
            if let s = MacPlace.section(id), ChatOffice.shared.section != s || !ChatOffice.shared.query.isEmpty { ChatOffice.shared.pick(s) }
            if tabs.isAdmin, id.hasPrefix("/admin"), id != tabs.selected { tabs.note() }   // ← 로 보던 메뉴에
            FTNav.shared.selectTab(id)
            // 같은 메뉴를 다시 누르면 그 메뉴의 첫 화면으로
            if tabs.isAdmin, let page = tabs.page, page.list.viewControllers.count > 1 { page.list.popToRootViewController(animated: false) }
            DispatchQueue.main.async { self.picking = false }
        }
    }

    // MARK: 화면 올리기(FTNav 가 부른다)

    func show(_ vc: UIViewController, from: UIViewController?, route: FTRoutes.Route?, replace: Bool, animated: Bool) {
        // 톡방을 따로 띄운 창에서 누른 것은 그 창 안에서
        if let nav = from?.navigationController, nav.viewIfLoaded?.window != nil, nav.view.window !== view.window { push(vc, on: nav, replace: replace, animated: animated); return }
        if main.viewControllers.count == 1, let page = tabs.page, let detail = page.detail, !(route?.full ?? false) {
            if let from, from.navigationController === detail { push(vc, on: detail, replace: replace, animated: animated); return }
            if from?.navigationController === page.list && from != nil || from == nil && route?.tab == page.info.id { page.showDetail(vc); return }
        }
        // 워크스페이스 시트 · 사진첩은 앱에서 채팅 탭 안이지만 맥에서는 제 칸이 있다 — 보던 칸 위로 올려 ← 로 돌아온다
        let sheet = (vc as? FTScreenController)?.path.hasPrefix("/office/") == true
        if from == nil, !sheet, let tab = route?.tab, tab != tabs.selected, let hit = tabs.items.first(where: { $0.id == tab && $0.splits }) {
            main.popToRootViewController(animated: false)
            tabs.select(hit.id)
            tabs.page?.showDetail(vc)
            return
        }
        if let s = vc as? FTScreenController, s.path.hasPrefix("/admin"), tabs.canAdmin { showAdmin(s, replace: replace, animated: animated); return }
        push(vc, on: main, replace: replace, animated: animated)
    }
    /// 어드민 안의 이동은 흰 판 안에서 — 메뉴에 있는 화면이면 그 메뉴를 고르고, 하위 화면이면 판 안에 한 겹 더
    private func showAdmin(_ s: FTScreenController, replace: Bool, animated: Bool) {
        let clean = FTRoutes.parse(s.path).0
        switch clean {
        case "/admin/search": MacPalette.open(); return
        case "/admin/issues": MacIssueDrawer.open(); return
        default: break
        }
        if main.viewControllers.count > 1 { main.popToRootViewController(animated: false) }
        if tabs.items.contains(where: { $0.id == clean }) { tabs.land(clean, s); return }
        if !tabs.isAdmin || !clean.hasPrefix(tabs.selected) {
            let home = tabs.items.filter { $0.id != "/admin" && clean.hasPrefix($0.id + "/") }.max { $0.id.count < $1.id.count }?.id
            if let home, home != tabs.selected { tabs.select(home, trail: true) } else if !tabs.isAdmin { tabs.select(tabs.lastAdmin, trail: true) }
        }
        if let list = tabs.page?.list { push(s, on: list, replace: replace && list.viewControllers.count > 1, animated: animated) }
    }
    private func push(_ vc: UIViewController, on nav: UINavigationController, replace: Bool, animated: Bool) {
        if replace, nav.viewControllers.count > (nav === main ? 1 : 0) {
            nav.setViewControllers(Array(nav.viewControllers.dropLast()) + [vc], animated: animated)
        } else { nav.pushViewController(vc, animated: animated) }
    }

    func goBack(animated: Bool) {
        let nav = activeNav
        if nav.viewControllers.count <= 1, tabs.isAdmin { Task { if await tabs.mayLeave() { tabs.goBack() } }; return }
        guard nav.viewControllers.count > 1 else { return }
        if let block = (nav.topViewController as? FTScreenController)?.model.onBack, !block() { return }
        if let web = nav.topViewController as? FTWebController, web.goBackInPage() { return }
        nav.popViewController(animated: animated)
    }
    func closeDetail(_ nav: UINavigationController) -> Bool {
        guard main.viewControllers.count == 1, let page = tabs.page, nav === page.detail else { return false }
        page.clearDetail()
        return true
    }
    private var activeNav: UINavigationController {
        if main.viewControllers.count > 1 { return main }
        if let page = tabs.page, let detail = page.detail, !page.detailScreens.isEmpty { return detail }
        return tabs.page?.list ?? main
    }

    // MARK: 도구 막대

    /// 지금 도구 막대가 따라가는 화면
    var owner: FTScreenController? { activeNav.topViewController as? FTScreenController }
    /// 오른쪽 칸 안에서 더 들어간 화면(파일 미리보기 · 톡방 설정)의 ← 와 제목은 그 칸 위에 선다
    private let paneHead = MacPaneHead()
    private func showPaneHead() {
        let nav = activeNav, top = nav.topViewController as? FTScreenController
        guard nav === tabs.page?.detail, canGoBack, let top, MacWindows.roomId(top.path) == nil else {
            if paneHead.superview != nil { paneHead.removeFromSuperview(); if let w = view.window { MacDesk.shared.kit?.spot(w, .zero, nil) } }
            return
        }
        paneHead.show(top.model.bar.title) { [weak self] in self?.goBack(animated: true) }
        if paneHead.superview !== nav.view { nav.view.addSubview(paneHead) }
        nav.view.bringSubviewToFront(paneHead)
        paneHead.frame = CGRect(x: 10, y: 4, width: max(120, nav.view.bounds.width - 180), height: 44)
    }
    /// 창 도구 막대에 ← 를 세울까
    var backInBar: Bool { canGoBack && !paneTitled }
    var paneTitled: Bool { paneHead.superview != nil }
    var canGoBack: Bool { activeNav.viewControllers.count > 1 && !(owner?.model.bar.hidesBack ?? false) || isAdmin && tabs.canBack }
    /// 지금 칸에서 더 들어간 화면이 있나
    var isDeep: Bool { activeNav.viewControllers.count > 1 }
    /// 지금 어드민 틀을 보고 있나(위에 다른 화면이 덮이지 않고)
    var isAdmin: Bool { tabs.isAdmin && main.viewControllers.count == 1 }
    var isTalk: Bool { tabs.selected == "chat" && main.viewControllers.count == 1 }
    /// 머리 단추는 모두 창의 도구 막대가 갖는다
    func takesBarItems(of screen: FTScreenController) -> Bool { true }
    func screenChanged(force: Bool = false) {
        guard isViewLoaded else { return }
        showPaneHead()
        toolbar?.sync()
    }
    /// 레일과 어드민 틀에 지금 상태를 알린다(도구 막대가 맞춰질 때 함께)
    func publish() {
        let r = MacRailModel.shared, places = Set(tabs.items.map(\.id)), now = tabs.isAdmin ? "/admin" : tabs.selected
        if r.places != places { r.places = places }
        if r.now != now { r.now = now }
        guard tabs.isAdmin, let list = tabs.page?.list else { return }
        let top = list.topViewController as? FTScreenController
        // 동작은 누를 때 그 화면에서 찾는다
        let items = (top?.model.bar.items ?? []).map { i in
            var c = FTBarItem(i.id, i.look, i.label, dot: i.dot, enabled: i.enabled, strong: i.strong) { FTNav.shared.root?.adminTop?.model.run(i.id) }
            c.menu = i.menu.map { m in FTMenuItem(m.title, icon: m.icon, symbol: m.symbol, on: m.on, danger: m.danger, separated: m.separated) { FTNav.shared.root?.adminTop?.model.runMenu(i.id, m) } }
            return c
        }
        MacAdmin.shared.show(path: tabs.selected, deep: list.viewControllers.count > 1 ? top?.model.bar.title ?? "" : nil, items: items)
    }
    var adminTop: FTScreenController? { tabs.isAdmin ? tabs.page?.list.topViewController as? FTScreenController : nil }
    /// 아이폰 비즈 묶음의 탭 — 맥에는 없다
    var dockScreen: FTScreenController? { nil }
}

private final class MacPaneHead: UIView {
    private let back = UIButton(type: .system), name = UILabel()
    private var tap: () -> Void = {}
    init() {
        super.init(frame: .zero)
        var c: UIButton.Configuration = if #available(macCatalyst 26.0, *) { .glass() } else { .gray() }
        c.image = UIImage(systemName: "chevron.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        c.baseForegroundColor = .ftInk
        c.cornerStyle = .capsule
        back.configuration = c
        back.preferredBehavioralStyle = .pad
        back.accessibilityLabel = "뒤로"
        back.toolTip = "뒤로"
        back.addAction(UIAction { [weak self] _ in self?.tap() }, for: .primaryActionTriggered)
        name.font = .ft(16, .bold)
        name.textColor = .ftInk
        name.lineBreakMode = .byTruncatingMiddle
        addSubview(back); addSubview(name)
        autoresizingMask = .flexibleWidth
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        back.frame = CGRect(x: 0, y: 4, width: 36, height: 36)
        if let window { MacDesk.shared.kit?.spot(window, back.convert(back.bounds, to: nil)) { [weak self] in self?.tap() } }
        name.frame = CGRect(x: 46, y: 0, width: bounds.width - 46, height: bounds.height)
    }
    func show(_ title: String, _ go: @escaping () -> Void) { name.text = title; tap = go; setNeedsLayout() }
}

/// 고른 칸을 바꿔 보여 주는 곳. 한 번 연 칸은 그대로 남는다(스크롤 · 거르기 · 쓰던 글)
final class FTTabsController: UIViewController {
    private(set) var items: [FTTab] = []
    private var pages: [String: FTTabPage] = [:]
    private var recent: [String] = []
    private(set) var selected = ""
    private var isShown = false

    var page: FTTabPage? { pages[selected] }

    // MARK: 어드민 틀 — 왼쪽 글자 메뉴와 흰 판. 어드민 화면은 판 안(well)에 놓인다

    var isAdmin: Bool { selected.hasPrefix("/admin") }
    var canAdmin: Bool { items.contains { $0.id == "/admin" } }
    private(set) var lastAdmin = "/admin"
    private var frameHost: UIHostingController<MacAdminFrame>?
    private let well = UIView()
    /// 오른쪽 아래 AI 구슬 · 오늘 하루 요약
    private var brief: MacBriefHost?
    /// 되돌아갈 자리 — 보던 메뉴와, 같은 메뉴를 새 거르기로 바꿨으면 그때의 화면
    private var trail: [(id: String, was: [UIViewController]?)] = []
    var canBack: Bool { !trail.isEmpty }

    private func standFrame() {
        guard frameHost == nil else { return }
        let c = UIHostingController(rootView: MacAdminFrame(pick: { id in FTNav.shared.root?.pick(id) }, pop: { FTNav.shared.root?.goBack(animated: true) }))
        frameHost = c
        c.view.backgroundColor = .clear
        c.safeAreaRegions = []   // 창 도구 막대 아래부터 놓는다
        addChild(c)
        view.addSubview(c.view)
        c.didMove(toParent: self)
        well.backgroundColor = .white
        well.clipsToBounds = true
        well.layer.cornerRadius = MacAdminFrame.corner - 1
        well.layer.cornerCurve = .continuous
        well.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        view.addSubview(well)
        let b = MacBriefHost(in: self)
        brief = b
        view.addSubview(b)
        view.setNeedsLayout()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let frameHost else { return }
        let b = view.bounds, top = view.safeAreaInsets.top + MacAdminFrame.gap + MacAdminFrame.head
        frameHost.view.frame = CGRect(x: 0, y: view.safeAreaInsets.top, width: b.width, height: max(0, b.height - view.safeAreaInsets.top))
        well.frame = CGRect(x: MacAdminFrame.side + 1, y: top, width: max(0, b.width - MacAdminFrame.side - MacAdminFrame.gap - 2), height: max(0, b.height - top - MacAdminFrame.gap - 1))
        brief?.frame = well.frame
    }
    override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); view.setNeedsLayout() }

    /// 다른 화면에서 온 주소(?open=… · ?q=…) — 그 메뉴를 고르고 새 화면으로 바꾼다. ← 로 보던 자리에
    func land(_ id: String, _ screen: UIViewController) {
        let same = id == selected, was = pages[id]?.list.viewControllers
        if !same { select(id, trail: true) }
        guard let list = page?.list else { return }
        if same || was != nil { trail.append((id, was)); if trail.count > 20 { trail.removeFirst() } }
        list.setViewControllers([screen], animated: false)
        FTNav.shared.root?.screenChanged()
    }
    func goBack() {
        guard let last = trail.popLast() else { return }
        if last.id != selected { select(last.id) }
        if let was = last.was { page?.list.setViewControllers(was, animated: false) }
        // 메뉴를 옮기며 화면까지 바꾼 한 번의 이동은 한 번에 되돌린다
        if last.was != nil, let prev = trail.last, prev.was == nil, prev.id != last.id { trail.removeLast(); select(prev.id) }
        FTNav.shared.root?.screenChanged()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        rebuild()
        showEmpty()
    }
    /// 볼 수 있는 칸이 하나도 없는 계정(일반 회원)이면 빈 화면 대신 알려 준다
    private var empty: UIViewController?
    private func showEmpty() {
        if !items.isEmpty { empty?.willMove(toParent: nil); empty?.view.removeFromSuperview(); empty?.removeFromParent(); empty = nil; return }
        guard empty == nil else { return }
        let c = UIHostingController(rootView: MacNoPlace())
        empty = c
        addChild(c)
        c.view.frame = view.bounds
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(c.view)
        c.didMove(toParent: self)
    }

    /// 볼 수 있는 칸 — 사내 권한과 관리자 여부로
    private static func places() -> [FTTab] {
        guard let user = FTSession.shared.user else { return [] }
        let office = Set(ChatOffice.shared.items(chatUnread: 0).map(\.section))
        var list: [FTTab] = []
        if office.contains(.office) { list.append(MacPlace.talk) }
        if office.contains(.schedule) { list.append(MacPlace.calendar) }
        if office.contains(.workspace) { list.append(MacPlace.workspace) }
        if user.isAdmin { list.append(MacPlace.home); list += AdMenu.groups.flatMap(\.items).map(MacPlace.page) }
        return list
    }
    /// 권한이 뒤늦게 왔다 — 보던 칸은 그대로 두고 목록만 맞춘다
    func refreshItems() {
        // 사이드바가 먼저 서면 이리로 온다 — 화면을 세우는 것이 곧 만드는 것(겹쳐 두 벌이 되지 않게)
        if !isViewLoaded { loadViewIfNeeded(); return }
        let next = Self.places()
        guard next != items else { return }
        items = next
        showEmpty()
        if items.isEmpty { select("", force: true); FTNav.shared.root?.screenChanged() }
        else if !items.contains(where: { $0.id == selected }) { select(first) }
    }
    private var first: String {
        let last = MacPrefs.place
        return items.first { $0.id == last }?.id ?? items.first?.id ?? ""
    }

    /// 로그인한 사람이 바뀌면 화면을 모두 새로 만든다
    func rebuild(keepSelected: Bool = false) {
        // 화면이 아직 안 섰으면 세우는 것이 곧 새로 만드는 것(viewDidLoad) — 겹쳐 두 벌이 되지 않게
        if !isViewLoaded { loadViewIfNeeded(); return }
        for page in pages.values { drop(page) }
        pages = [:]; recent = []; trail = []
        MacBrief.shared.reset()
        items = Self.places()
        showEmpty()
        select(keepSelected && items.contains { $0.id == selected } ? selected : first, force: true)
    }
    private func drop(_ page: FTTabPage) {
        page.willMove(toParent: nil)
        page.viewIfLoaded?.removeFromSuperview()
        page.removeFromParent()
    }

    func takeQuery(_ id: String) -> [String: String]? { nil }
    func setBarHidden(_ hidden: Bool) {}

    /// 이 주소가 사이드바의 한 칸이면 그 칸. 물음표 값이 붙은 어드민 주소(?open=…)는 위로 밀어 연다(← 로 돌아오게)
    func tab(for path: String) -> FTTab? {
        let (clean, query) = FTRoutes.parse(path)
        if clean == "/chat", query["office"] != nil {
            ChatOffice.shared.open(query)
            let id = switch query["office"] { case "schedule": "calendar"; case "workspace": "workspace"; default: "chat" }
            return items.first { $0.id == id }
        }
        if clean == "/admin/menu" { return items.first { $0.id == "/admin" } }
        guard let hit = items.first(where: { $0.path == path }) else { return nil }
        // 화면 안의 링크로 옮겨 가는 것도 ← 로 돌아올 수 있게
        if hit.id.hasPrefix("/admin"), isAdmin, hit.id != selected { note() }
        return hit
    }

    func mayLeave() async -> Bool {
        for case let s as FTScreenController in (page?.detail?.viewControllers ?? []) + (page?.list.viewControllers ?? []) { if let ask = s.model.onBack, !ask() { return false } }
        return true
    }

    func note() { trail.append((selected, nil)); if trail.count > 20 { trail.removeFirst() } }
    func select(_ id: String, force: Bool = false, trail keep: Bool = false) {
        if keep, isAdmin, id != selected { note() }
        guard let tab = items.first(where: { $0.id == id }) else { if force { selected = "" }; return }
        guard force || id != selected || pages[id] == nil else { return }
        let old = pages[selected]
        let next = pages[id] ?? {
            let p = FTTabPage(tab: tab)
            p.list.onChange = { FTNav.shared.root?.screenChanged() }
            pages[id] = p
            return p
        }()
        selected = id
        if isAdmin { lastAdmin = id; standFrame() }
        frameHost?.view.isHidden = !isAdmin
        view.backgroundColor = isAdmin ? UIColor(DA.bg) : .white
        well.isHidden = !isAdmin
        brief?.isHidden = !isAdmin
        if !isAdmin { MacBrief.shared.close() }
        recent.removeAll { $0 == id }; recent.append(id)
        if next.parent == nil {
            let box: UIView = isAdmin ? well : view
            if isAdmin { viewDidLayoutSubviews() }
            addChild(next)
            next.view.frame = box.bounds
            next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            box.addSubview(next.view)
            next.didMove(toParent: self)
        }
        for (key, page) in pages where page.parent != nil { page.view.isHidden = key != id }
        if old !== next, isShown {
            if old?.parent != nil { old?.beginAppearanceTransition(false, animated: false); old?.endAppearanceTransition() }
            next.beginAppearanceTransition(true, animated: false); next.endAppearanceTransition()
        }
        next.setSplit(tab.splits)
        // 오래 안 본 어드민 화면은 놓아준다(메모리) — 최근 열 칸만 들고 있는다
        for key in recent.dropLast(10) where key.hasPrefix("/admin/") { if let p = pages.removeValue(forKey: key) { drop(p) }; recent.removeAll { $0 == key } }
        if isShown { MacPrefs.place = id }
        FTNav.shared.root?.screenChanged()
    }

    override var shouldAutomaticallyForwardAppearanceMethods: Bool { false }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); page?.beginAppearanceTransition(true, animated: animated); isShown = true }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); page?.endAppearanceTransition(); FTNav.shared.root?.screenChanged() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); page?.beginAppearanceTransition(false, animated: animated); isShown = false }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); page?.endAppearanceTransition() }
}
