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
        #if targetEnvironment(macCatalyst)
        let listWidth: CGFloat = 280
        #else
        let listWidth = min(400, max(330, (usable * 0.42).rounded()))
        #endif
        // 기둥이 왼쪽이면 목록 칸이 기둥 옆까지, 오른쪽이면 상세 칸이 기둥 옆까지 안전영역을 갖는다
        list.view.frame = CGRect(x: 0, y: 0, width: safe.left + listWidth, height: view.bounds.height)
        line.frame = CGRect(x: safe.left + listWidth, y: 0, width: 0.5, height: view.bounds.height)
        detail.view.frame = CGRect(x: safe.left + listWidth + 0.5, y: 0, width: view.bounds.width - safe.left - listWidth - 0.5, height: view.bounds.height)
    }

    #if targetEnvironment(macCatalyst)
    /// 사이드바를 접거나 폭을 바꾸면 안전영역만 달라진다
    override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); DispatchQueue.main.async { [weak self] in self?.view.setNeedsLayout() } }
    #endif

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

extension Notification.Name {
    /// 탭 뿌리 주소에 물음표 값이 붙어 왔다 — object = 탭 id, userInfo = 값
    static let ftTabQuery = Notification.Name("ftTabQuery")
    /// 마이 탭 두 번 누름 → 계정 전환 시트
    static let ftAccountSwitcher = Notification.Name("ftAccountSwitcher")
}
