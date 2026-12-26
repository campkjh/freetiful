import Observation
import SwiftUI
import UIKit

/// 머리줄(내비게이션 막대) 단추 하나. 화면은 단추를 직접 그리지 말고 이걸로 알린다 —
/// 보통 아이폰은 머리줄 오른쪽 유리 단추, 아이폰 듀오는 옆 기둥 위 유리 알약으로 저절로 옮겨 간다.
struct FTBarItem: Identifiable, Equatable {
    enum Look: Equatable {
        /// 아이콘 에셋 이름(ic-… · tm-… · lu-…)
        case icon(String)
        case symbol(String)
        case text(String)
    }
    let id: String
    var look: Look
    /// 읽어 주기 이름
    var label: String
    var dot = false
    var enabled = true
    /// 강조(파랑)
    var strong = false
    var menu: [FTMenuItem] = []
    let action: () -> Void

    init(_ id: String, _ look: Look, _ label: String, dot: Bool = false, enabled: Bool = true, strong: Bool = false,
         menu: [FTMenuItem] = [], action: @escaping () -> Void = {}) {
        self.id = id; self.look = look; self.label = label; self.dot = dot; self.enabled = enabled; self.strong = strong; self.menu = menu; self.action = action
    }

    static func search(_ action: @escaping () -> Void) -> FTBarItem { FTBarItem("search", .icon("ic-HeaderSearch"), "검색", action: action) }
    static func bell(dot: Bool, _ action: @escaping () -> Void) -> FTBarItem { FTBarItem("bell", .icon("ic-HeaderBell"), "알림", dot: dot, action: action) }
    static func share(_ action: @escaping () -> Void) -> FTBarItem { FTBarItem("share", .icon("lu-Share2"), "공유하기", action: action) }
    static func more(_ menu: [FTMenuItem]) -> FTBarItem { FTBarItem("more", .symbol("ellipsis"), "더보기", menu: menu) }

    static func == (a: FTBarItem, b: FTBarItem) -> Bool {
        a.id == b.id && a.look == b.look && a.label == b.label && a.dot == b.dot && a.enabled == b.enabled && a.strong == b.strong && a.menu == b.menu
    }

    @MainActor var image: UIImage? {
        switch look {
        case .icon(let name):
            if name == "ic-HeaderBell" { return RailIcon.draw(.bell, dot: dot) }
            if name == "ic-HeaderSearch" { return RailIcon.draw(.search, dot: false) }
            if name == "lu-Share2" { return RailIcon.draw(.share, dot: false) }
            return FTGlyph.image(name, 24, tint: strong ? .ftBlue : .ftInk, dot: dot)
        case .symbol(let name):
            return UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))?
                .withTintColor(strong ? .ftBlue : .ftInk, renderingMode: .alwaysOriginal)
        case .text: return nil
        }
    }
}

/// ⋮ 메뉴 한 줄(시스템 메뉴로 뜬다)
struct FTMenuItem: Identifiable, Equatable {
    let id: String
    var title: String
    var icon: String?
    var symbol: String?
    var on = false
    var danger = false
    /// 이 줄 위에 가는 금
    var separated = false
    let action: () -> Void

    init(_ title: String, icon: String? = nil, symbol: String? = nil, on: Bool = false, danger: Bool = false, separated: Bool = false, action: @escaping () -> Void) {
        id = title; self.title = title; self.icon = icon; self.symbol = symbol; self.on = on; self.danger = danger; self.separated = separated; self.action = action
    }
    static func == (a: FTMenuItem, b: FTMenuItem) -> Bool {
        a.title == b.title && a.icon == b.icon && a.symbol == b.symbol && a.on == b.on && a.danger == b.danger && a.separated == b.separated
    }

    @MainActor static func menu(_ items: [FTMenuItem], run: @escaping (FTMenuItem) -> Void) -> UIMenu {
        var groups: [[UIMenuElement]] = [[]]
        for item in items {
            if item.separated, groups.last?.isEmpty == false { groups.append([]) }
            let image = item.icon.flatMap { FTGlyph.image($0, 24, tint: item.danger ? .ftRed : .ftInk3) } ?? item.symbol.flatMap { UIImage(systemName: $0) }
            groups[groups.count - 1].append(UIAction(title: item.title, image: image, attributes: item.danger ? .destructive : [], state: item.on ? .on : .off) { _ in run(item) })
        }
        guard groups.count > 1 else { return UIMenu(children: groups[0]) }
        return UIMenu(children: groups.map { UIMenu(options: .displayInline, children: $0) })
    }
}

/// 에셋 아이콘을 UIKit 단추에 쓸 그림으로(크기 · 색 · 빨간 점)
@MainActor
enum FTGlyph {
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String, _ size: CGFloat, tint: UIColor = .ftInk, dot: Bool = false) -> UIImage? {
        let key = "\(name)|\(size)|\(tint.description)|\(dot)"
        if let hit = cache[key] { return hit }
        guard let source = UIImage(named: name) else { return nil }
        let pad: CGFloat = dot ? 4 : 0
        let box = CGSize(width: size + pad * 2, height: size + pad * 2)
        let image = UIGraphicsImageRenderer(size: box).image { _ in
            let fit = min(size / max(source.size.width, 1), size / max(source.size.height, 1))
            let w = source.size.width * fit, h = source.size.height * fit
            let rect = CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
            (source.renderingMode == .alwaysOriginal ? source : source.withTintColor(tint, renderingMode: .alwaysOriginal)).draw(in: rect)
            if dot {
                UIColor(ft: 0xEC6964).setFill()
                UIBezierPath(arcCenter: CGPoint(x: box.width - 4, y: 5), radius: 3.6, startAngle: 0, endAngle: .pi * 2, clockwise: true).fill()
            }
        }.withRenderingMode(.alwaysOriginal)
        cache[key] = image
        return image
    }
}

/// 머리줄 모양
struct FTBar: Equatable {
    enum Style: Equatable {
        /// ← 옆 왼쪽 제목(웹 하위 화면과 같은 모양)
        case title
        /// 제목 없이 유리 단추만 떠 있다(큰 사진 · 그림 위). 밀면 제목이 나타난다
        case clear
        /// 머리줄 없음 — 화면이 직접 그린다(홈 등)
        case hidden
    }
    var title = ""
    var style: Style = .title
    var items: [FTBarItem] = []
    /// ← 대신 할 일이 있을 때(쓰던 글 확인 등)는 onBack
    var hidesBack = false
    var lightStatusBar = false
}

@MainActor
@Observable
final class FTScreenModel {
    @ObservationIgnored var bar = FTBar() { didSet { if bar != oldValue || force { force = false; onBar?() } } }
    @ObservationIgnored var onBar: (() -> Void)?
    @ObservationIgnored private var force = false
    /// 첫 머리줄을 이미 알렸는가(화면을 밀기 전에 한 번 그려 제목 · 단추가 전환 때부터 있게)
    @ObservationIgnored var announced = false
    /// ← 를 누르거나 밀어서 닫으려 할 때 — false 를 돌려주면 닫지 않는다(FTNav.confirm 을 띄우고 직접 pop)
    @ObservationIgnored var onBack: (() -> Bool)?
    /// 단추 동작은 늘 마지막 그림의 것을 쓴다(닫힌 값이 옛것으로 남지 않게)
    @ObservationIgnored var actions: [String: () -> Void] = [:]
    @ObservationIgnored var menus: [String: [FTMenuItem]] = [:]
    /// 화면이 보이는 중인가(실시간 · 영상 재생 판단용)
    var isVisible = false
    /// 맨 위로(탭을 다시 눌렀을 때) — onChange 로 받는다
    var scrollToTop = 0
    /// 머리 단추가 듀오 기둥으로 가 있는가 — 머리줄을 직접 그리는 화면(style: .hidden)은 이때 자기 단추를 숨긴다
    fileprivate(set) var barInRail = false
    /// 이 화면 묶음이 스스로 갖는 아래 탭(.ftDock)
    @ObservationIgnored var dock: FTDock? { didSet { if dock != oldValue { DispatchQueue.main.async { FTNav.shared.root?.screenChanged() } } } }
    @ObservationIgnored var dockAction: ((String) -> Void)?

    func run(_ id: String) { actions[id]?() }
    func runMenu(_ id: String, _ item: FTMenuItem) { menus[id]?.first { $0.id == item.id }?.action() }
}

/// 네이티브 화면 한 장. SwiftUI 화면을 UIKit 내비게이션에 올린다 — 밀어서 뒤로 · 머리줄 · 확대 전환이 모두 시스템 그대로
final class FTScreenController: UIHostingController<AnyView> {
    let path: String
    let route: FTRoutes.Route?
    let model = FTScreenModel()

    init(path: String, route: FTRoutes.Route? = nil, content: AnyView) {
        self.path = path
        self.route = route
        super.init(rootView: AnyView(EmptyView()))
        rootView = AnyView(content.environment(\.ftNav, FTNavProxy(self)).environment(\.ftScreen, model).environment(\.ftPaper, path.hasPrefix("/admin")).modifier(FTActivePhase()).tint(.ftBlue).ftPlain())
        model.onBar = { [weak self] in self?.applyBar() }
        view.backgroundColor = .white
        hidesBottomBarWhenPushed = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// SwiftUI 가 화면에 붙은 뒤 ← 숨김을 제 기본값(보임)으로 되돌린다 — 기둥에 ← 가 있는데 머리줄에도 하나 더 생기지 않게 우리가 정한 값만 받는다
    private final class BarItem: UINavigationItem {
        func hideBack(_ hidden: Bool) { super.setHidesBackButton(hidden, animated: false) }
        override var hidesBackButton: Bool { get { super.hidesBackButton } set {} }
        override func setHidesBackButton(_ hidesBackButton: Bool, animated: Bool) {}
    }
    private let barItem = BarItem()
    override var navigationItem: UINavigationItem { barItem }

    /// 밀기 전에 한 번 그려 둔다 — 제목 · 단추가 전환이 끝난 뒤 뒤늦게 나타나지 않게
    func prepare(in bounds: CGRect) {
        guard bounds.width > 0 else { return }
        view.frame = bounds
        view.layoutIfNeeded()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { model.bar.lightStatusBar ? .lightContent : .darkContent }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyBar()
        (navigationController as? FTNavController)?.syncBar(for: self, animated: animated)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        model.isVisible = true
        FTTrack.open(path)
        FTNav.shared.root?.screenChanged()
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        model.isVisible = false
    }

    /// 듀오 기둥이면 단추가 기둥으로 가 있으니 머리줄엔 두지 않는다
    func applyBar() {
        let bar = model.bar
        let item = navigationItem
        let inRail = FTNav.shared.root?.takesBarItems(of: self) ?? false
        if model.barInRail != inRail { model.barInRail = inRail }
        item.title = bar.style == .hidden ? nil : bar.title   // 숨긴 화면은 전환 중에도 제목이 비치지 않게
        item.backButtonTitle = bar.title.isEmpty ? nil : bar.title
        item.style = .browser          // ← 옆 왼쪽 제목
        item.backButtonDisplayMode = .minimal
        barItem.hideBack(bar.hidesBack || FTLayout.shared.hasRail)   // 기둥이 있으면 ← 는 늘 기둥에(오른쪽 칸 화면 · 단추가 안 들어가는 낮은 기둥도)
        // ← 를 눌렀을 때 화면이 먼저 물어볼 수 있게(쓰던 글 확인 등)
        // (backAction 이 있으면 hidesBackButton 이어도 시스템 ← 가 나타난다 — 기둥에 ← 가 있을 때는 두지 않는다)
        item.backAction = model.onBack == nil || item.hidesBackButton ? nil : UIAction { [weak self] _ in
            guard let self else { return }
            if self.model.onBack?() ?? true { FTNav.shared.pop(from: self) }
        }
        let transparent = bar.style == .clear
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()
        edge.titleTextAttributes = [.font: UIFont.ft(19, .bold), .foregroundColor: transparent ? UIColor.clear : UIColor.ftInk]
        item.scrollEdgeAppearance = edge
        if transparent {
            let standard = UINavigationBarAppearance()
            standard.configureWithDefaultBackground()
            standard.shadowColor = .clear
            standard.titleTextAttributes = [.font: UIFont.ft(19, .bold), .foregroundColor: UIColor.ftInk]
            item.standardAppearance = standard
        }
        let list: [UIBarButtonItem] = inRail ? [] : bar.items.reversed().map(barButton)
        item.setRightBarButtonItems(list, animated: false)
        (navigationController as? FTNavController)?.syncBar(for: self, animated: false)
        setNeedsStatusBarAppearanceUpdate()
        #if targetEnvironment(macCatalyst)
        MacToolbar.syncAll()
        #else
        if viewIfLoaded?.window != nil { FTNav.shared.root?.screenChanged() }
        #endif
    }

    private func barButton(_ item: FTBarItem) -> UIBarButtonItem {
        let model = model
        let button: UIBarButtonItem
        if item.menu.isEmpty {
            let action = UIAction { _ in FTHaptic.tap(); model.run(item.id) }
            if case .text(let text) = item.look {
                action.title = text
                button = UIBarButtonItem(primaryAction: action)
                button.setTitleTextAttributes([.font: UIFont.ft(16, .semibold), .foregroundColor: item.strong ? UIColor.ftBlue : UIColor.ftInk], for: .normal)
                button.setTitleTextAttributes([.font: UIFont.ft(16, .semibold), .foregroundColor: UIColor(ft: 0xB0B8C1)], for: .disabled)
            } else {
                action.image = item.image
                button = UIBarButtonItem(primaryAction: action)
            }
        } else {
            button = UIBarButtonItem(image: item.image, menu: FTMenuItem.menu(item.menu) { model.runMenu(item.id, $0) })
        }
        button.isEnabled = item.enabled
        button.accessibilityLabel = item.label
        button.accessibilityValue = item.dot ? "새 소식 있음" : nil
        return button
    }
}

// MARK: - SwiftUI 쪽

extension EnvironmentValues {
    @Entry var ftNav = FTNavProxy()
    @Entry var ftScreen: FTScreenModel?
}

/// 그릴 때마다 새것 — 단추는 모양만 견주므로(==) 이게 없으면 SwiftUI 가 '같다'고 보고 옛 값을 쥔 동작을 그대로 쓴다
final class FTFresh {}
/// 단추 · 메뉴 줄을 ForEach 로 늘어놓을 때 — 모양이 같은 줄은 ForEach 가 통째로 건너뛰어 옛 동작이 남는다. `ForEach(FTSlot.all(items)) { $0.item }`
struct FTSlot<Item: Identifiable>: Identifiable {
    let item: Item
    private let fresh = FTFresh()
    var id: Item.ID { item.id }
    static func all(_ items: [Item]) -> [FTSlot] { items.map { FTSlot(item: $0) } }
    private init(item: Item) { self.item = item }
}

private struct FTBarModifier: ViewModifier {
    let bar: FTBar
    let onBack: (() -> Bool)?
    let fresh = FTFresh()
    @Environment(\.ftScreen) private var screen

    func body(content: Content) -> some View {
        let _ = sync()
        content
            .onAppear { screen?.bar = bar }
            .onChange(of: bar) { _, next in screen?.bar = next }
    }
    private func sync() {
        guard let screen else { return }
        for item in bar.items {
            screen.actions[item.id] = item.action
            if !item.menu.isEmpty { screen.menus[item.id] = item.menu }
        }
        screen.onBack = onBack
        if !screen.announced { screen.announced = true; screen.bar = bar }
    }
}

extension View {
    /// 머리줄: 제목 · 오른쪽 단추. 화면 맨 바깥에 한 번만 쓴다
    ///   .ftBar("알림", items: [.search { nav.push("/search") }])
    func ftBar(_ title: String = "", style: FTBar.Style = .title, items: [FTBarItem] = [], hidesBack: Bool = false, lightStatusBar: Bool = false,
               onBack: (() -> Bool)? = nil) -> some View {
        modifier(FTBarModifier(bar: FTBar(title: title, style: style, items: items, hidesBack: hidesBack, lightStatusBar: lightStatusBar), onBack: onBack))
    }
}
