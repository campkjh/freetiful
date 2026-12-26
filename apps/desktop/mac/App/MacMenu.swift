import Observation
import SwiftUI
import UIKit

/// 어드민 메뉴 — 웹 _components/ad3/nav.ts 의 NAV · TAB_GROUPS 와 같은 묶음(메뉴 하나 = 넓은 화면 한 장, 그 안의 화면은 머리의 탭)
struct MacMenu: Identifiable {
    let title: String
    let desc: String?
    let tabs: [AdItem]
    /// 메뉴 숫자(승인 5 · 보류 2)
    var badge: AdGroup?
    var id: String { tabs[0].path }
    func has(_ path: String) -> Bool { tabs.contains { $0.path == path } }

    static let home = MacMenu(title: "홈", desc: "", tabs: [AdItem("/admin", "홈")])
    static let sections: [(title: String, menus: [MacMenu])] = [
        ("", [home]),
        ("회원", [MacMenu(title: "회원 관리", desc: "가입한 고객과 사회자를 한곳에서 관리해요.", tabs: AdMenu.members.items, badge: AdMenu.members)]),
        ("거래", AdMenu.deals.items.map(one)),
        ("TM 상담", AdMenu.tm.items.map(tm)),
        ("운영", [
            MacMenu(title: "알림톡 발송", desc: AdMenu.alimtalk.items[0].desc, tabs: AdMenu.alimtalk.items),
            MacMenu(title: "신규 가입 미션", desc: AdMenu.mission.items[0].desc, tabs: AdMenu.mission.items),
        ]),
        ("분석 · 콘텐츠", [
            MacMenu(title: "페이지별 유입 분석", desc: AdMenu.landing.items[0].desc, tabs: AdMenu.landing.items),
            MacMenu(title: "리뷰 관리", desc: AdMenu.reviews.items[0].desc, tabs: AdMenu.reviews.items),
            MacMenu(title: "커뮤니티 관리", desc: AdMenu.community.items[0].desc, tabs: AdMenu.community.items),
            MacMenu(title: "운영 콘텐츠", desc: AdMenu.operator.items[0].desc, tabs: AdMenu.operator.items),
            MacMenu(title: "웨딩런 기록", desc: AdMenu.run.items[0].desc, tabs: AdMenu.run.items, badge: AdMenu.run),
        ]),
    ]
    private static func one(_ i: AdItem) -> MacMenu { MacMenu(title: i.title, desc: i.desc, tabs: [i]) }
    /// TM 메뉴 — 한 화면 안의 두 칸(운영 현황 | 페이지별 유입 …)도 머리의 탭으로(TmTab)
    private static func tm(_ i: AdItem) -> MacMenu {
        guard let all = TmTab.all[i.path] else { return one(i) }
        return MacMenu(title: i.title, desc: i.desc, tabs: all.map { t, title in AdItem(t.isEmpty ? i.path : "\(i.path)?t=\(t)", title) })
    }
    static func at(_ path: String) -> (section: String, menu: MacMenu)? {
        for s in sections { if let m = s.menus.first(where: { $0.has(path) }) { return (s.title, m) } }
        return nil
    }
}

/// 어드민 틀이 그릴 지금 상태 — FTRootController 가 화면이 바뀔 때마다 적는다
@MainActor @Observable
final class MacAdmin {
    static let shared = MacAdmin()
    private(set) var path = "/admin"
    /// 탭 밑으로 더 들어간 화면 이름(사회자 고치기 등)
    private(set) var deep: String?
    private(set) var items: [FTBarItem] = []
    /// 메뉴마다 마지막에 보던 탭
    @ObservationIgnored private var last: [String: String] = [:]

    func show(path: String, deep: String?, items: [FTBarItem]) {
        if self.path != path { withAnimation(DA.ease) { self.path = path } }
        if self.deep != deep { self.deep = deep }
        if self.items != items { self.items = items }
        if let m = MacMenu.at(path)?.menu { last[m.id] = path }
    }
    func target(_ m: MacMenu) -> String { last[m.id] ?? m.id }
}

/// 어드민 틀 — 왼쪽 글자 메뉴 242 | 떠 있는 흰 판(머리 54). 화면은 판 안에 따로 얹힌다(MacWell)
struct MacAdminFrame: View {
    static let side: CGFloat = 242, gap: CGFloat = 13, head: CGFloat = 54, corner: CGFloat = 20
    let pick: (String) -> Void
    let pop: () -> Void
    @State private var tall: CGFloat = 800
    var body: some View {
        HStack(spacing: 0) {
            MacAdminSide(tall: tall, pick: pick).frame(width: Self.side)
            VStack(spacing: 0) {
                MacAdminHead(pick: pick, pop: pop)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Self.corner, style: .continuous).strokeBorder(DA.frame, lineWidth: 1) }
            .padding(.vertical, Self.gap).padding(.trailing, Self.gap)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
        .background(DA.bg.ignoresSafeArea())
        .task { await AdBadge.shared.watch() }
    }
}

private struct MacAdminSide: View {
    let tall: CGFloat
    let pick: (String) -> Void
    @Namespace private var pill
    private var row: CGFloat { tall <= 720 ? 28 : tall <= 831 ? 30 : 32 }
    private var gap: CGFloat { tall <= 720 ? 9 : tall <= 831 ? 14 : 20 }
    private var inner: CGFloat { tall <= 720 ? 0 : tall <= 831 ? 2 : 4 }
    private var top: CGFloat { tall <= 720 ? 54 : tall <= 831 ? 60 : 68 }

    var body: some View {
        let now = MacAdmin.shared.path
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Button { pick("/admin") } label: {
                    HStack(spacing: 7) {
                        Image("logo-wordmark").resizable().scaledToFit().frame(height: 21)
                        Text("관리자").ft(12, .medium, DA.mute).fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("프리티풀 관리자 홈")
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    DAIcon("search", "전체 찾기  ⌘K") { MacPalette.open() }
                    MacIssueBell()
                }
            }
            .padding(.leading, 22).padding(.trailing, 13).frame(height: top)
            ScrollView {
                VStack(alignment: .leading, spacing: gap) {
                    ForEach(MacMenu.sections, id: \.title) { s in
                        VStack(alignment: .leading, spacing: inner) {
                            if !s.title.isEmpty { Text(s.title).ft(12, .medium, DA.mute).padding(.horizontal, 8).frame(height: 16).padding(.bottom, tall <= 720 ? 0 : tall <= 831 ? 2 : 4) }
                            ForEach(s.menus) { m in
                                MacMenuRow(menu: m, on: m.has(now), height: row, pill: pill) { pick(m.has(now) ? now : MacAdmin.shared.target(m)) }
                            }
                        }
                    }
                }
                .padding(.leading, 16).padding(.trailing, 17).padding(.top, tall <= 720 ? 2 : 6).padding(.bottom, 14)
            }
            .scrollIndicators(.never)
            .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 16) } }
            VStack(spacing: tall <= 831 ? 2 : 4) {
                foot("home", "서비스 홈") { if let u = URL(string: "https://freetiful.com/main") { UIApplication.shared.open(u) } }
                MacMeRow(height: row)
            }
            .padding(.leading, 16).padding(.trailing, 17).padding(.bottom, tall <= 831 ? 10 : 16)
        }
    }
    private func foot(_ icon: String, _ title: String, _ tap: @escaping () -> Void) -> some View { MacFootRow(icon: icon, title: title, height: row, tap: tap) }
}

private struct MacMenuRow: View {
    let menu: MacMenu
    let on: Bool
    let height: CGFloat
    let pill: Namespace.ID
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 8) {
                Text(menu.title).ft(14, .medium, on ? DA.ink : DA.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let g = menu.badge, let t = AdBadge.shared.text(g) { Text(t).ft(12, .semibold, t.hasPrefix("+") ? DA.mute : AdTone.orange.fg).monospacedDigit().fixedSize() }
            }
            .padding(.horizontal, 8).frame(height: height)
            .background {
                if on { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DA.on).matchedGeometryEffect(id: "pill", in: pill) }
                else if over { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DA.ink.opacity(0.035)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .contextMenu { Button("새 창으로 열기", image: .init(name: "mo-window-right", bundle: .main)) { MacWindows.open(path: menu.id, title: menu.title) } }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
private struct MacFootRow: View {
    let icon: String
    let title: String
    let height: CGFloat
    var tap: () -> Void = {}
    @State private var over = false
    var body: some View {
        Button(action: tap) { face }.buttonStyle(.plain).onHover { over = $0 }
    }
    var face: some View {
        HStack(spacing: 8) { Mo(icon, 16, DA.text); Text(title).ft(14, .medium, DA.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
            .padding(.horizontal, 8).frame(height: height).background(DA.ink.opacity(over ? 0.035 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
    }
}
private struct MacMeRow: View {
    let height: CGFloat
    var body: some View {
        Menu {
            Button("설정…", image: .init(name: "mo-setting", bundle: .main)) { MacWindows.settings() }
            Divider()
            Button("로그아웃", image: .init(name: "mo-exit", bundle: .main), role: .destructive) { MacSession.signOut() }
        } label: { MacFootRow(icon: "user", title: FTSession.shared.user?.name.nilIfEmpty ?? "내 계정", height: height).face }
            .buttonStyle(.plain).menuIndicator(.hidden)
    }
}
private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

/// 판 머리 54 — 묶음 › 메뉴 ⓘ, 탭이 있는 메뉴면 메뉴 › [탭들], 오른쪽에 화면 단추
private struct MacAdminHead: View {
    let pick: (String) -> Void
    let pop: () -> Void
    @Namespace private var pill
    var body: some View {
        let m = MacAdmin.shared, at = MacMenu.at(m.path)
        HStack(spacing: 12) {
            if let at {
                if let deep = m.deep {
                    // 웹과 같이 — 탭이 있는 메뉴 밑이면 메뉴 › 탭 › 이름
                    if at.menu.tabs.count > 1, let tab = at.menu.tabs.first(where: { $0.path == m.path }) { crumb([(at.menu.title, nil), (tab.title, pop), (deep, nil)], help: nil) }
                    else { crumb([(at.section, nil), (deep, nil)], help: nil) }
                } else if at.menu.tabs.count > 1 {
                    HStack(spacing: 5) { Text(at.menu.title).ft(14, .regular, DA.sub); Mo("arrow-right", 16, Color(ft: 0xA5A5AF)) }.fixedSize()
                    tabs(at.menu, m.path)
                } else { crumb(at.section.isEmpty ? [(at.menu.title, nil)] : [(at.section, nil), (at.menu.title, nil)], help: at.menu.desc) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { ForEach(FTSlot.all(m.items)) { DABarButton(item: $0.item) } }
        }
        .padding(.leading, 22).padding(.trailing, 16).frame(height: MacAdminFrame.head)
        .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
    }
    private func crumb(_ list: [(String, (() -> Void)?)], help: String?) -> some View {
        HStack(spacing: 5) {
            ForEach(list.indices, id: \.self) { i in
                if i > 0 { Mo("arrow-right", 16, Color(ft: 0xA5A5AF)) }
                let last = i == list.count - 1
                if let tap = list[i].1 { Button(action: tap) { Text(list[i].0).ft(14, .regular, DA.sub) }.buttonStyle(.plain) }
                else { Text(list[i].0).ft(14, last ? .medium : .regular, last ? DA.ink : DA.sub).lineLimit(1) }
            }
            if let help, !help.isEmpty { AdHelp(help).padding(.leading, 2) }
        }
    }
    private func tabs(_ menu: MacMenu, _ now: String) -> some View {
        HStack(spacing: 2) {
            ForEach(menu.tabs) { t in
                let on = TmTab.all[now] == nil ? t.path == now : TmTab.on(t.path, now)
                Button { if !TmTab.tap(t.path, now) { pick(t.path) } } label: {
                    Text(t.title).ft(14, .medium, on ? DA.ink : DA.mute).lineLimit(1).fixedSize().padding(.horizontal, 9).frame(height: 30)
                        .background { if on { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DA.on).matchedGeometryEffect(id: "tab", in: pill) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 왼쪽 얇은 메뉴 96 — 톡방 · 캘린더 · 워크스페이스 · 어드민, 아래에 새 버전 · 설정(1.0.0 과 같은 자리)
struct MacRail: View {
    let pick: (String) -> Void
    struct Spot: Identifiable { let id: String; let title: String; let icon: String }
    static let all = [Spot(id: "chat", title: "톡방", icon: "chat-bubble"), Spot(id: "calendar", title: "캘린더", icon: "calendar-line"), Spot(id: "workspace", title: "워크스페이스", icon: "table-all"), Spot(id: "/admin", title: "어드민", icon: "graph-bar-up")]
    var body: some View {
        let m = MacRailModel.shared, update = MacUpdater.shared
        VStack(spacing: 4) {
            ForEach(Array(Self.all.filter { m.places.contains($0.id) }.enumerated()), id: \.element.id) { i, s in
                MacRailButton(title: s.title, icon: s.icon, on: m.now == s.id, badge: s.id == "chat" ? ChatOffice.shared.unread : 0) { pick(s.id) }.help("\(s.title)  ⌘\(i + 1)")
            }
            Spacer(minLength: 0)
            if let v = update.waiting {
                MacRailButton(title: update.busy ? "받는 중" : "업데이트", icon: "cloud-download", on: false, tint: .ftBlue) { update.install() }.help("새 버전이 나왔어요 · \(v)").disabled(update.busy)
            }
            MacRailButton(title: "설정", icon: "setting", on: false) { MacWindows.settings() }.help("설정  ⌘,")
        }
        .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.2), value: update.waiting)
    }
}
@MainActor @Observable
final class MacRailModel {
    static let shared = MacRailModel()
    var places: Set<String> = []
    var now = ""
}
private struct MacRailButton: View {
    let title: String
    let icon: String
    let on: Bool
    var badge = 0
    var tint: Color?
    let action: () -> Void
    @State private var over = false
    var body: some View {
        let ink = tint ?? (on ? Color(ft: 0x191F28) : Color(ft: 0x6B7684))
        Button(action: action) {
            VStack(spacing: 5) {
                Mo(icon, 22, ink)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(badge > 300 ? "300+" : "\(badge)").ft(10, .bold, .white).monospacedDigit().padding(.horizontal, 4.5).frame(minWidth: 16, minHeight: 16)
                                .background(Color(ft: 0xF04452), in: Capsule()).fixedSize().offset(x: 11, y: -6)
                        }
                    }
                Text(title).ft(10.5, .semibold, ink).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Color(ft: 0x001D3A).opacity(on ? 0.09 : over ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .animation(.easeOut(duration: 0.14), value: over).animation(.easeOut(duration: 0.14), value: on)
        .accessibilityLabel(badge > 0 ? "\(title), 안 읽은 글 \(badge)개" : title).accessibilityAddTraits(on ? .isSelected : [])
    }
}
final class MacRailController: UIHostingController<MacRail> {
    init(pick: @escaping (String) -> Void) { super.init(rootView: MacRail(pick: pick)); view.backgroundColor = .clear }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}
