import Observation
import SwiftUI
import UIKit

/// 왼쪽 메뉴 — 공용 AdMenu 에 홈을 얹은 것(메뉴 하나 = 넓은 화면 한 장, 그 안의 화면은 머리의 탭)
enum MacMenu {
    static let sections: [(title: String, groups: [AdGroup])] = [("", [AdMenu.home])] + AdMenu.sections
    static func at(_ path: String) -> (section: String, menu: AdGroup)? {
        for s in sections { if let m = s.groups.first(where: { $0.has(path) }) { return (s.title, m) } }
        return nil
    }
}
private extension AdGroup {
    func has(_ path: String) -> Bool { items.contains { $0.path == path } }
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
    func target(_ m: AdGroup) -> String { last[m.id] ?? m.items[0].path }
}

/// 어드민 틀 — 왼쪽 메뉴 242 | 떠 있는 흰 판(머리 56). 화면은 판 안에 따로 얹힌다(MacWell)
struct MacAdminFrame: View {
    static let side: CGFloat = 242, gap: CGFloat = 13, head: CGFloat = 56, corner: CGFloat = 20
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
    private var row: CGFloat { tall <= 720 ? 31 : tall <= 831 ? 34 : 38 }
    private var foot: CGFloat { tall <= 720 ? 28 : tall <= 831 ? 30 : 32 }
    private var gap: CGFloat { tall <= 720 ? 9 : tall <= 831 ? 13 : 18 }
    private var inner: CGFloat { tall <= 720 ? 0 : 2 }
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
                            ForEach(s.groups) { m in
                                MacMenuRow(menu: m, on: m.has(now), height: row, icon: tall <= 720 ? 24 : tall <= 831 ? 26 : 28, pill: pill) { pick(m.has(now) ? now : MacAdmin.shared.target(m)) }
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
                MacMeRow(height: foot)
            }
            .padding(.leading, 16).padding(.trailing, 17).padding(.bottom, tall <= 831 ? 10 : 16)
        }
    }
    private func foot(_ icon: String, _ title: String, _ tap: @escaping () -> Void) -> some View { MacFootRow(icon: icon, title: title, height: foot, tap: tap) }
}

private struct MacMenuRow: View {
    let menu: AdGroup
    let on: Bool
    let height: CGFloat
    let icon: CGFloat
    let pill: Namespace.ID
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 10) {
                AdMenuIcon(menu, icon)
                Text(menu.title).ft(14, .medium, on ? DA.ink : DA.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let t = AdBadge.shared.text(menu) { Text(t).ft(12, .semibold, t.hasPrefix("+") ? DA.mute : AdTone.orange.fg).monospacedDigit().fixedSize() }
            }
            .padding(.leading, 6).padding(.trailing, 8).frame(height: height)
            .background {
                if on { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(DA.on).matchedGeometryEffect(id: "pill", in: pill) }
                else if over { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(DA.ink.opacity(0.035)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .contextMenu { Button("새 창으로 열기", image: .init(name: "mo-window-right", bundle: .main)) { MacWindows.open(path: menu.items[0].path, title: menu.title) } }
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
        HStack(spacing: 14) { Mo(icon, 16, DA.text).padding(.leading, 4); Text(title).ft(14, .medium, DA.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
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

/// 판 머리 56 — 제목 20 ⓘ, 칸이 있는 메뉴면 그 옆에 밑줄 메뉴(원라인 사규관리 머리 · 웹 PanelHead 와 같다), 오른쪽에 화면 단추
private struct MacAdminHead: View {
    let pick: (String) -> Void
    let pop: () -> Void
    var body: some View {
        let m = MacAdmin.shared, at = MacMenu.at(m.path)
        HStack(spacing: 22) {
            if let at {
                if let deep = m.deep {
                    // 웹과 같이 — 탭이 있는 메뉴 밑이면 메뉴 › 탭 › 이름
                    if at.menu.items.count > 1, let tab = at.menu.items.first(where: { $0.path == m.path }) { crumb([(at.menu.title, nil), (tab.title, pop), (deep, nil)], help: nil) }
                    else { crumb([(at.section, nil), (deep, nil)], help: nil) }
                } else if at.menu.items.count > 1 {
                    HStack(spacing: 5) { Text(at.menu.title).ft(20, .bold, DA.ink); if let help = desc(at.menu, m.path) { AdHelp(help).padding(.leading, 2) } }.fixedSize()
                    tabs(at.menu, m.path)
                } else { crumb([(at.menu.title, nil)], help: desc(at.menu, m.path)) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { ForEach(FTSlot.all(m.items)) { DABarButton(item: $0.item) } }
        }
        .padding(.leading, 22).padding(.trailing, 16).frame(height: MacAdminFrame.head)
        .background(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
    }
    private func desc(_ menu: AdGroup, _ path: String) -> String? { menu.items.first { $0.path == path }?.desc }
    private func crumb(_ list: [(String, (() -> Void)?)], help: String?) -> some View {
        HStack(spacing: 5) {
            ForEach(list.indices, id: \.self) { i in
                if i > 0 { Mo("arrow-right", 16, Color(ft: 0xA5A5AF)) }
                let last = i == list.count - 1
                if let tap = list[i].1 { Button(action: tap) { Text(list[i].0).ft(14, .regular, DA.sub) }.buttonStyle(.plain) }
                else { Text(list[i].0).ft(last ? 20 : 14, last ? .bold : .regular, last ? DA.ink : DA.sub).lineLimit(1) }
            }
            if let help, !help.isEmpty { AdHelp(help).padding(.leading, 2) }
        }
    }
    private func tabs(_ menu: AdGroup, _ now: String) -> some View {
        FTUnderTabs(items: menu.items.map { ($0.path, $0.title) }, now: now, size: 16, height: MacAdminFrame.head, inset: 0, pick: pick)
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
