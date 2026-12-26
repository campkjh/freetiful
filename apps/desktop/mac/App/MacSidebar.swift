import Observation
import SwiftUI
import UIKit

/// 왼쪽 사이드바 — 톡방 · 캘린더 · 워크스페이스, 그 아래 어드민 메뉴(접고 펼치는 묶음). 맨 아래 내 계정과 설정
final class MacSidebar: UIViewController, UICollectionViewDelegate {
    private enum Part: Hashable { case office, admin(Int) }
    private struct Line: Hashable {
        let id: String
        let title: String
        var icon = ""
        /// 묶음(누르면 접고 펼친다) — 안에 화면이 있다
        var group: String?
        var inner = false
        static func == (a: Line, b: Line) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    private let onPick: (String) -> Void
    private var list: UICollectionView!
    private var data: UICollectionViewDiffableDataSource<Part, Line>!
    private var shown: [String] = []
    private var badges: [String: String] = [:]
    private var current = ""
    private let foot = UIHostingController(rootView: MacAccountRow())

    init(onPick: @escaping (String) -> Void) { self.onPick = onPick; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        var config = UICollectionLayoutListConfiguration(appearance: .sidebar)
        config.headerMode = .supplementary
        config.showsSeparators = false
        config.backgroundColor = .clear
        list = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: config))
        list.backgroundColor = .clear
        list.delegate = self
        list.selectionFollowsFocus = true
        list.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(list)
        addChild(foot)
        foot.view.backgroundColor = .clear
        foot.view.translatesAutoresizingMaskIntoConstraints = false
        foot.sizingOptions = .intrinsicContentSize
        view.addSubview(foot.view)
        foot.didMove(toParent: self)
        NSLayoutConstraint.activate([
            list.topAnchor.constraint(equalTo: view.topAnchor), list.leadingAnchor.constraint(equalTo: view.leadingAnchor), list.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: foot.view.topAnchor),
            foot.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), foot.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            foot.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
        source()
        watch()
    }

    private func source() {
        let cell = UICollectionView.CellRegistration<UICollectionViewListCell, Line> { [weak self] cell, _, line in
            var c = UIListContentConfiguration.sidebarCell()
            c.text = line.title
            c.textProperties.font = .ft(line.inner ? 13 : 13.5, .medium)
            if !line.icon.isEmpty {
                c.image = Self.glyph(line.icon)
                c.imageProperties.maximumSize = CGSize(width: 17, height: 17)
                c.imageProperties.reservedLayoutSize = CGSize(width: 20, height: 18)
            }
            cell.contentConfiguration = c
            var parts: [UICellAccessory] = []
            if let text = self?.badges[line.id] { parts.append(.customView(configuration: .init(customView: Self.badge(text, strong: line.id == "chat"), placement: .trailing(displayed: .always)))) }
            if line.group != nil { parts.append(.outlineDisclosure(options: .init(style: .header))) }
            cell.accessories = parts
        }
        let head = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(elementKind: UICollectionView.elementKindSectionHeader) { [weak self] cell, _, at in
            var c = UIListContentConfiguration.sidebarHeader()
            switch self?.data.sectionIdentifier(for: at.section) {
            case .office: c.text = "사내"
            case .admin(let i): c.text = i < 0 ? "어드민" : AdMenu.sections[i].title
            case nil: break
            }
            c.textProperties.font = .ft(11, .semibold)
            c.textProperties.color = .secondaryLabel
            cell.contentConfiguration = c
        }
        data = UICollectionViewDiffableDataSource(collectionView: list) { v, at, line in v.dequeueConfiguredReusableCell(using: cell, for: at, item: line) }
        data.supplementaryViewProvider = { v, _, at in v.dequeueConfiguredReusableSupplementary(using: head, for: at) }
        data.sectionSnapshotHandlers.willExpandItem = { MacPrefs.fold($0.id, false) }
        data.sectionSnapshotHandlers.willCollapseItem = { MacPrefs.fold($0.id, true) }
    }

    private static func glyph(_ name: String) -> UIImage? { FTGlyph.image(name, 17)?.withRenderingMode(.alwaysTemplate) }
    private static func badge(_ text: String, strong: Bool) -> UIView {
        let l = MacBadge()
        l.text = text
        l.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        l.textColor = strong ? .white : .secondaryLabel
        l.backgroundColor = strong ? UIColor(ft: 0xF0573B) : .clear
        l.frame.size = l.intrinsicContentSize
        return l
    }

    /// 볼 수 있는 칸이 바뀌었을 때만 다시 짠다
    private func rebuild() {
        guard let tabs = FTNav.shared.root?.tabs else { return }
        tabs.refreshItems()
        let ids = tabs.items.map(\.id)
        guard ids != shown else { return }
        shown = ids
        var top = NSDiffableDataSourceSnapshot<Part, Line>()
        let office = tabs.items.filter { MacPlace.section($0.id) != nil }.map { Line(id: $0.id, title: $0.title, icon: $0.icon) }
        let admin = ids.contains("/admin")
        if !office.isEmpty { top.appendSections([.office]) }
        if admin { top.appendSections([.admin(-1)] + AdMenu.sections.indices.map { .admin($0) }) }
        data.apply(top, animatingDifferences: false)
        if !office.isEmpty { var s = NSDiffableDataSourceSectionSnapshot<Line>(); s.append(office); data.apply(s, to: .office, animatingDifferences: false) }
        if admin {
            var s = NSDiffableDataSourceSectionSnapshot<Line>()
            s.append([Line(id: "/admin", title: "홈", icon: "nav-home")])
            data.apply(s, to: .admin(-1), animatingDifferences: false)
            for (i, section) in AdMenu.sections.enumerated() {
                var s = NSDiffableDataSourceSectionSnapshot<Line>()
                for g in section.groups {
                    if g.items.count == 1 { s.append([Line(id: g.items[0].path, title: g.title, icon: g.items[0].icon)]); continue }
                    let parent = Line(id: "group:" + g.id, title: g.title, icon: g.items[0].icon, group: g.id)
                    s.append([parent])
                    s.append(g.items.map { Line(id: $0.path, title: $0.short, inner: true) }, to: parent)
                    if !MacPrefs.folded(parent.id) { s.expand([parent]) }
                }
                data.apply(s, to: .admin(i), animatingDifferences: false)
            }
        }
        mark(current, force: true)
    }

    /// 안 읽은 수 · 승인 대기 — 값이 바뀌면 그 줄만
    private func watch() {
        withObservationTracking {
            _ = ChatOffice.shared.me
            var next: [String: String] = [:]
            let n = ChatOffice.shared.unread
            if n > 0 { next["chat"] = n > 300 ? "300+" : "\(n)" }
            if FTSession.shared.user?.isAdmin == true {
                for g in AdMenu.groups { if let t = AdBadge.shared.text(g) { next[g.items.count == 1 ? g.items[0].path : "group:" + g.id] = t } }
            }
            let old = badges
            badges = next
            rebuild()
            let changed = Set(old.keys).union(next.keys).filter { old[$0] != next[$0] }
            guard !changed.isEmpty else { return }
            var s = data.snapshot()
            s.reconfigureItems(s.itemIdentifiers.filter { changed.contains($0.id) })
            data.apply(s, animatingDifferences: false)
        } onChange: { [weak self] in DispatchQueue.main.async { self?.watch() } }
    }

    /// 지금 보는 칸 표시. 접힌 묶음 안이면 펼친다
    func mark(_ id: String, force: Bool = false) {
        guard force || id != current || list?.indexPathsForSelectedItems?.isEmpty == true else { return }
        current = id
        guard data != nil, !id.isEmpty else { return }
        for part in data.snapshot().sectionIdentifiers {
            var s = data.snapshot(for: part)
            guard let line = s.items.first(where: { $0.id == id }) else { continue }
            if let up = s.parent(of: line), !s.isExpanded(up) { s.expand([up]); data.apply(s, to: part, animatingDifferences: false); MacPrefs.fold(up.id, false) }
            if let at = data.indexPath(for: line), list.indexPathsForSelectedItems != [at] { list.selectItem(at: at, animated: false, scrollPosition: []) }
            return
        }
    }

    func collectionView(_ v: UICollectionView, shouldSelectItemAt at: IndexPath) -> Bool { data.itemIdentifier(for: at)?.group == nil }
    func collectionView(_ v: UICollectionView, didSelectItemAt at: IndexPath) {
        guard let line = data.itemIdentifier(for: at), line.group == nil else { return }
        current = line.id
        onPick(line.id)
    }
    /// 오른쪽 클릭 — 톡방 · 어드민 화면을 새 창으로
    func collectionView(_ v: UICollectionView, contextMenuConfigurationForItemsAt list: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
        guard let at = list.first, let line = data.itemIdentifier(for: at), line.group == nil, line.id.hasPrefix("/admin") else { return nil }
        return UIContextMenuConfiguration(actionProvider: { _ in
            UIMenu(children: [UIAction(title: "새 창으로 열기", image: UIImage(systemName: "macwindow.badge.plus")) { _ in MacWindows.open(path: line.id, title: line.title) }])
        })
    }
}

/// 숫자 알약
private final class MacBadge: UILabel {
    override var intrinsicContentSize: CGSize { let s = super.intrinsicContentSize; return CGSize(width: max(18, s.width + 11), height: 18) }
    override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }
    override func layoutSubviews() { super.layoutSubviews(); textAlignment = .center; layer.cornerRadius = bounds.height / 2; layer.cornerCurve = .continuous; clipsToBounds = true }
    override func didMoveToSuperview() { super.didMoveToSuperview(); textAlignment = .center }
}

/// 사이드바 맨 아래 — 나 · 새 버전 · 설정
private struct MacAccountRow: View {
    private var name: String {
        let nick = ChatOffice.shared.me.nickname.str
        return nick.isEmpty ? FTSession.shared.user?.name ?? "" : nick
    }
    var body: some View {
        let update = MacUpdater.shared
        VStack(spacing: 8) {
            if let v = update.waiting {
                Button { update.install() } label: {
                    HStack(spacing: 6) {
                        if case .loading(let p) = update.phase { ProgressView(value: p).progressViewStyle(.circular).controlSize(.mini) } else { Image(systemName: "arrow.down.circle.fill") }
                        Text(update.busy ? "새 버전 받는 중" : "새 버전 \(v)").ft(12.5, .semibold, .white)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 30).ftButtonGlass(.ftBlue, in: Capsule())
                }
                .buttonStyle(.plain).disabled(update.busy)
            }
            HStack(spacing: 9) {
                Menu {
                    Button("설정…", systemImage: "gearshape") { MacWindows.settings() }
                    Divider()
                    Button("로그아웃", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { MacSession.signOut() }
                } label: {
                    HStack(spacing: 9) {
                        Text(String(name.suffix(2))).ft(11, .bold, .white).frame(width: 28, height: 28).background(Color.ftBlue.gradient, in: Circle())
                        Text(name).ft(13, .semibold, .ftInk).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).menuIndicator(.hidden)
                Button { MacWindows.settings() } label: { Image(systemName: "gearshape").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.ftInk3).frame(width: 28, height: 28).contentShape(Circle()) }
                    .buttonStyle(.plain).help("설정").accessibilityLabel("설정")
            }
        }
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 12)
    }
}
