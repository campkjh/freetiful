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

final class FTRootController: UISplitViewController, UISplitViewControllerDelegate {
    let tabs = FTTabsController()
    private(set) lazy var main = FTNavController(rootViewController: tabs)
    private(set) lazy var side = MacSidebar { [weak self] id in self?.pick(id) }
    /// 이 창의 도구 막대(제목 · ← · 단추)
    weak var toolbar: MacToolbar?

    init() {
        super.init(style: .doubleColumn)
        primaryBackgroundStyle = .sidebar
        preferredDisplayMode = .oneBesideSecondary
        preferredSplitBehavior = .tile
        minimumPrimaryColumnWidth = 208
        maximumPrimaryColumnWidth = 300
        preferredPrimaryColumnWidth = 232
        delegate = self
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        FTNav.shared.root = self
        main.onChange = { [weak self] in self?.screenChanged() }
        let left = UINavigationController(rootViewController: side)
        left.setNavigationBarHidden(true, animated: false)
        setViewController(left, for: .primary)
        setViewController(main, for: .secondary)
        FTNav.shared.observeLinks()
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.userChanged() }
        }
        watch()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        FTNav.shared.openWaiting()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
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
    private var picking = false
    private func follow(_ id: String) {
        guard !picking, tabs.items.contains(where: { $0.id == id }), id != tabs.selected || main.viewControllers.count > 1 else { return }
        FTNav.shared.selectTab(id)
    }

    /// 사이드바에서 골랐다
    func pick(_ id: String) {
        Task {
            // 고치던 것이 있으면 그 화면이 먼저 묻는다
            for case let s as FTScreenController in main.viewControllers.reversed() where s.model.onBack != nil {
                if !(s.model.onBack?() ?? true) { side.mark(tabs.selected); return }
            }
            guard await tabs.mayLeave() else { side.mark(tabs.selected); return }
            picking = true
            if let s = MacPlace.section(id), ChatOffice.shared.section != s || !ChatOffice.shared.query.isEmpty { ChatOffice.shared.pick(s) }
            FTNav.shared.selectTab(id)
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
        push(vc, on: main, replace: replace, animated: animated)
    }
    private func push(_ vc: UIViewController, on nav: UINavigationController, replace: Bool, animated: Bool) {
        if replace, nav.viewControllers.count > (nav === main ? 1 : 0) {
            nav.setViewControllers(Array(nav.viewControllers.dropLast()) + [vc], animated: animated)
        } else { nav.pushViewController(vc, animated: animated) }
    }

    func goBack(animated: Bool) {
        let nav = activeNav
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
    var canGoBack: Bool { activeNav.viewControllers.count > 1 && !(owner?.model.bar.hidesBack ?? false) }
    /// 머리 단추는 모두 창의 도구 막대가 갖는다
    func takesBarItems(of screen: FTScreenController) -> Bool { true }
    func screenChanged(force: Bool = false) {
        guard isViewLoaded else { return }
        side.mark(tabs.selected)
        showPaneHead()
        toolbar?.sync()
    }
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
        pages = [:]; recent = []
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
        return items.first { $0.path == path }
    }

    func mayLeave() async -> Bool {
        for case let s as FTScreenController in (page?.detail?.viewControllers ?? []) + (page?.list.viewControllers ?? []) { if let ask = s.model.onBack, !ask() { return false } }
        return true
    }

    func select(_ id: String, force: Bool = false) {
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
        recent.removeAll { $0 == id }; recent.append(id)
        if next.parent == nil {
            addChild(next)
            next.view.frame = view.bounds
            next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(next.view)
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
