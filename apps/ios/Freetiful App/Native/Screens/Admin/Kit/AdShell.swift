import SwiftUI

// 어드민 뼈대 — 아래 탭(듀오는 옆 기둥) 다섯 칸: 홈 · 회원 · 채팅 · 거래 · 전체.
// 화면 하나 = 웹과 같은 주소 하나. 묶음 파일에서 AdPages.add("/admin/payments") { c in PaymentsPage(c) } 로 등록한다.
// 같은 메뉴의 화면들(유저 | 사회자 | 랭킹)은 머리의 밑줄 메뉴로 바로 바꾸고, 본 화면은 그대로 남는다.

/// 메뉴 안의 화면 하나(웹 nav.ts 의 탭) — 주소 하나에 화면 하나. 한 화면을 ?p= · ?t= 로 나눈 것도 따로 센다
struct AdItem: Identifiable, Equatable {
    let path: String
    /// 메뉴 안에서 부르는 이름(판 머리의 탭 · 위 칸)
    let title: String
    /// 메뉴 이름 없이 혼자 보일 때(거래 탭의 칸 · 최근 본 화면)
    let alone: String
    /// ⓘ 설명
    var desc: String?
    /// 전체 찾기에서 함께 찾는 말(옛 이름 등)
    var keys = ""
    var id: String { path }

    init(_ path: String, _ title: String, alone: String? = nil, keys: String = "", desc: String? = nil) {
        self.path = path; self.title = title; self.alone = alone ?? title; self.keys = keys; self.desc = desc
    }
}

/// 메뉴 하나 — 컬러 아이콘과 그 뒤의 옅은 바탕, 그 안의 화면들
struct AdGroup: Identifiable, Equatable {
    let id: String
    let title: String
    /// Icons.xcassets 의 am-<icon> · 웹 public/images/admin-menu/<icon>.svg
    let icon: String
    let tint: UInt32
    let items: [AdItem]
}

/// 어드민 메뉴 — 웹 _components/ad3/nav.ts 의 NAV 와 같은 구성(한쪽을 바꾸면 다른 쪽도).
/// TM 상담은 따로 묶지 않고 같은 일을 하는 메뉴 안에 칸으로 넣는다(결제 = 프리티풀 | TM 상담)
enum AdMenu {
    static let home = AdGroup(id: "home", title: "홈", icon: "home", tint: 0xE8F1FF, items: [AdItem("/admin", "홈")])
    static let members = AdGroup(id: "members", title: "회원 관리", icon: "members", tint: 0xE1F6F5, items: [
        AdItem("/admin/users", "유저", desc: "가입한 고객과 사회자를 한곳에서 관리해요."),
        AdItem("/admin/pros", "사회자", desc: "사회자 승인 · 노출 · 프로필을 관리해요."),
        AdItem("/admin/pro-ranking", "사회자 랭킹", desc: "앱에 보이는 사회자 순서를 정해요."),
        AdItem("/admin/tm/customers", "TM 고객", desc: "가입 없이 TM 신청서를 낸 고객이에요(연락처 기준)."),
        AdItem("/admin/tm/mcs?t=people", "TM 사회자", desc: "TM 서비스에 등록된 사회자의 지원 · 선정 · 정산이에요."),
    ])
    static let chat = AdGroup(id: "chat", title: "채팅", icon: "chat", tint: 0xE3F2FF, items: [
        AdItem("/admin/chat-connections", "채팅 매칭", desc: "고객과 사회자가 이어진 채팅방이에요. 줄을 누르면 대화를 볼 수 있어요."),
        AdItem("/admin/tm/chat", "TM 상담", keys: "상담 채팅", desc: "상담원이 고객과 대화하는 곳이에요. 보낸 말은 고객에게 바로 가요."),
    ])
    static let tm = AdGroup(id: "tm", title: "TM 운영", icon: "tm", tint: 0xFFEDE4, items: [
        AdItem("/admin/tm", "현황", alone: "TM 현황", keys: "TM 홈 TM 상담", desc: "웨딩MC 광고로 들어온 신청을 상담원이 직접 응대하는 TM 서비스의 오늘이에요."),
        AdItem("/admin/tm/mcs", "사회자 배정", keys: "응대 관리", desc: "사회자가 지원하고, 배정은 프리티풀이 해요(포인트 없음)."),
        AdItem("/admin/tm/staff", "직원", alone: "TM 직원", desc: "이메일을 넣으면 그 이메일로 로그인할 수 있어요. 근무시간에 신규 고객이 들어오면 근무 중인 사람에게 알림톡·이메일 알림이 가요."),
        AdItem("/admin/tm/bot", "챗봇", alone: "TM 챗봇", desc: "신청 고객에게 자동답변을 어디까지 할지 정해요."),
    ])
    static let pay = AdGroup(id: "pay", title: "결제", icon: "pay", tint: 0xF6E9FC, items: [
        AdItem("/admin/payments", "프리티풀", alone: "결제", keys: "결제 조회", desc: "결제 · 환불 내역이에요. 달력에서 날짜를 누르면 그날 결제만 봐요."),
        AdItem("/admin/payments/links", "결제 링크", keys: "외부결제 수강료 결제 페이지", desc: "금액을 정해 링크를 보내면 고객이 카드나 계좌로 결제해요."),
        AdItem("/admin/tm/payments", "TM 상담", alone: "TM 결제", desc: "TM 상담으로 들어온 결제·환불 내역이에요."),
    ])
    static let settle = AdGroup(id: "settle", title: "정산", icon: "settle", tint: 0xDFF6EA, items: [
        AdItem("/admin/settlements", "프리티풀", alone: "정산", keys: "정산 내역", desc: "사회자에게 보낼 정산과 그 행사 정보예요."),
        AdItem("/admin/tm/settlements", "TM 사회자별", alone: "TM 정산", desc: "TM 상담으로 맡은 사회자에게 보낼 정산이에요. 월 1회, 예식이 끝난 달 기준으로 모아서 보내요."),
        AdItem("/admin/tm/settlements?t=deal", "TM 계약별"),
    ])
    static let planner = AdGroup(id: "planner", title: "플래너", icon: "planner", tint: 0xFFF0D6, items: [
        AdItem("/admin/planner-sales", "판매", alone: "플래너 판매", desc: "제휴 웨딩플래너가 판 사회자예요. 모든 숫자는 결제한 달 기준이에요."),
        AdItem("/admin/planner-partners", "업체", alone: "플래너 업체", desc: "제휴 웨딩플래너 업체와 소속 플래너예요."),
    ])
    static let alimtalk = AdGroup(id: "alimtalk", title: "알림톡", icon: "alimtalk", tint: 0xFFF5D9, items: [
        AdItem("/admin/alimtalk", "프리티풀", alone: "알림톡", keys: "알림톡 발송", desc: "카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 발송 대행사 기록으로 확인해요."),
        AdItem("/admin/tm/alimtalk", "TM 발송", desc: "TM 상담에서 나간 카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 대행사 기록으로 확인해요."),
        AdItem("/admin/tm/alimtalk?t=tpl", "TM 템플릿"),
    ])
    static let mission = AdGroup(id: "mission", title: "신규 가입 미션", icon: "mission", tint: 0xFFE8EA, items: [
        AdItem("/admin/welcome-mission", "5,000원 신청", desc: "미션을 마친 신규 가입자의 5,000원 신청을 보고, 보낸 뒤 표시해요."),
        AdItem("/admin/welcome-mission/secret", "시크릿 미션"),
    ])
    static let inflow = AdGroup(id: "inflow", title: "유입 분석", icon: "inflow", tint: 0xE8F1FF, items: [
        AdItem("/admin/landing-analytics", "페이지별 인사이트", keys: "페이지별 유입 분석", desc: "모든 화면의 방문자 · 체류시간과 광고 유입, 견적 전환을 봐요."),
        AdItem("/admin/landing-analytics?p=quick-match", "퀵매칭"),
        AdItem("/admin/landing-analytics?p=wedding-mc", "웨딩MC"),
        AdItem("/admin/landing-analytics?p=corporate-mc", "비즈MC"),
        AdItem("/admin/tm?t=traffic", "TM 상담", alone: "TM 유입", keys: "페이지별 유입", desc: "TM 서비스의 어느 화면으로 사람이 오고 신청으로 이어지는지 봐요."),
    ])
    static let reviews = AdGroup(id: "reviews", title: "리뷰 관리", icon: "reviews", tint: 0xFFF5D9, items: [
        AdItem("/admin/reviews", "리뷰 관리", desc: "고객 리뷰를 살피고 고쳐요."),
    ])
    static let community = AdGroup(id: "community", title: "커뮤니티", icon: "community", tint: 0xE2F5E8, items: [
        AdItem("/admin/community", "글", alone: "커뮤니티 글", keys: "커뮤니티 관리 웨딩숲", desc: "웨딩숲 글 · 댓글 · 신고 · 닉네임을 살피고 고쳐요."),
        AdItem("/admin/community/comments", "댓글"),
        AdItem("/admin/community/reports", "신고"),
        AdItem("/admin/community/members", "닉네임"),
        AdItem("/admin/operator", "운영팀 글", keys: "운영 콘텐츠 운영 글", desc: "운영팀 이름으로 웨딩숲 글을 쓰고 반응을 봐요. 앱에는 늘 '운영팀' 표시가 붙어요."),
        AdItem("/admin/operator/profiles", "운영 프로필"),
        AdItem("/admin/operator/metrics", "반응 수치"),
        AdItem("/admin/operator/history", "변경 이력"),
    ])
    static let run = AdGroup(id: "run", title: "웨딩런 기록", icon: "run", tint: 0xFFE8EA, items: [
        AdItem("/admin/wedding-run", "웨딩런 기록", desc: "자동 보류된 판을 확인하고 랭킹에 반영하거나 보류를 유지해요."),
    ])

    /// 사이드바 · '전체' 칸에 보이는 순서
    static let sections: [(title: String, groups: [AdGroup])] = [
        ("회원 · 상담", [members, chat, tm]),
        ("거래", [pay, settle, planner]),
        ("운영", [alimtalk, mission]),
        ("분석 · 콘텐츠", [inflow, reviews, community, run]),
    ]
    static let groups: [AdGroup] = sections.flatMap(\.groups)
    static let items: [AdItem] = groups.flatMap(\.items)
    static func group(of path: String) -> AdGroup? { groups.first { $0.items.contains { $0.path == path } } }
    /// 아이폰 아래 '거래' 탭 — 돈과 관련된 메뉴 셋을 칸으로 한 번에
    static let money = AdGroup(id: "money", title: "거래", icon: "pay", tint: 0xF6E9FC, items: [pay, settle, planner].flatMap(\.items).map { AdItem($0.path, $0.alone, desc: $0.desc) })
}

/// 메뉴의 컬러 아이콘 — 옅은 바탕 위에
struct AdMenuIcon: View {
    let group: AdGroup
    var size: CGFloat = 28
    init(_ group: AdGroup, _ size: CGFloat = 28) { self.group = group; self.size = size }
    var body: some View {
        Image(decorative: "am-" + group.icon).resizable().scaledToFit().frame(width: size * 0.643, height: size * 0.643)
            .frame(width: size, height: size)
            .background(Color(ft: group.tint), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

/// 화면이 열릴 때 주소에서 온 값 — ?open=<id> · ?status=pending …
struct AdOpen {
    var query: [String: String] = [:]
    subscript(_ key: String) -> String { query[key] ?? "" }
    func or(_ key: String, _ fallback: String) -> String { query[key].flatMap { $0.isEmpty ? nil : $0 } ?? fallback }
}

@MainActor
enum AdPages {
    private static var makers: [String: (AdOpen) -> AnyView] = [:]
    /// 메뉴 화면 등록 — 주소는 AdMenu 의 path 그대로(물음표가 붙은 칸도 그대로)
    static func add<V: View>(_ path: String, @ViewBuilder _ make: @escaping (AdOpen) -> V) { makers[path] = { AnyView(make($0)) } }
    static func has(_ path: String) -> Bool { makers[path] != nil }
    static func view(_ path: String, _ open: AdOpen) -> AnyView {
        makers[path]?(open) ?? AnyView(FTEmpty("준비하고 있어요", "곧 여기에서 바로 볼 수 있어요", paper: 0).frame(maxWidth: .infinity, maxHeight: .infinity)
            .adBar(AdMenu.items.first { $0.path == path }?.alone ?? "관리자"))
    }
}

// MARK: - 화면이 읽는 값

extension EnvironmentValues {
    /// 지금 보이는 칸인가 — 머리줄은 보이는 칸만 정한다
    @Entry var adActive = true
    /// 같은 칸을 다시 누르면 1씩 는다(맨 위로)
    @Entry var adTop = 0
    /// 듀오를 펼친 넓은 화면(목록 | 상세 두 칸)
    @Entry var adWide = false
    /// 오른쪽 상세 칸 안인가
    @Entry var adPane: AdPane?
    /// 아래 탭의 다른 칸으로
    @Entry var adTab: ((String) -> Void)?
    /// 칸이 있는 메뉴면 그 이름 — 머리 제목은 메뉴 이름, 어느 칸인지는 밑줄 메뉴가 말한다
    @Entry var adHead: String?
}

/// 두 칸 배치의 오른쪽 상세 칸 손잡이
struct AdPane {
    let close: () -> Void
    /// 상세가 스스로 앞뒤 줄로 넘어갔을 때 — 왼쪽 목록의 고른 표시도 따라간다
    var mark: (String) -> Void = { _ in }
    var unsaved: AdUnsaved?
    /// 앞뒤 줄로(맥 상세 판의 ↑ ↓)
    var step: ((Int) -> Void)?
    var can: (Int) -> Bool = { _ in false }
}
/// 오른쪽 칸에서 고치던 것이 있으면 다른 줄로 바꾸거나 닫기 전에 여기 적힌 대로 묻는다
@MainActor final class AdUnsaved { var ask: (() async -> Bool)? }

private struct AdUnsavedMark: ViewModifier {
    let on: Bool
    let ask: () async -> Bool
    @Environment(\.adPane) private var pane
    func body(content: Content) -> some View {
        content.onChange(of: on, initial: true) { _, now in pane?.unsaved?.ask = now ? ask : nil }
    }
}
extension View {
    /// 고치던 것이 있는 상세 — 펼친 화면에서 왼쪽의 다른 줄을 누르거나 닫을 때 먼저 묻는다
    func adUnsaved(_ on: Bool, ask: @escaping () async -> Bool) -> some View { modifier(AdUnsavedMark(on: on, ask: ask)) }
}

/// 화면 폭을 재서 adWide 를 알려 준다 — 어드민 화면 맨 바깥에 한 번
private struct AdMeasure: ViewModifier {
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .environment(\.adWide, width >= 760).environment(\.daIn, true)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct AdBarModifier: ViewModifier {
    let title: String
    let items: [FTBarItem]
    let onBack: (() -> Bool)?
    let fresh = FTFresh()   // 단추가 늘 마지막 그림의 동작을 쓰게
    @Environment(\.ftScreen) private var screen
    @Environment(\.adActive) private var active
    @Environment(\.adHead) private var head
    @Environment(\.adPane) private var pane

    private struct Key: Equatable { let bar: FTBar; let active: Bool }
    private var bar: FTBar { FTBar(title: pane == nil ? head ?? title : title, items: items) }

    func body(content: Content) -> some View {
        let _ = sync()
        content
            .onAppear { apply() }
            .onChange(of: Key(bar: bar, active: active)) { _, _ in apply() }
    }
    private func sync() {
        guard active, let screen else { return }
        for item in items {
            screen.actions[item.id] = item.action
            if !item.menu.isEmpty { screen.menus[item.id] = item.menu }
        }
        screen.onBack = onBack
        if !screen.announced { screen.announced = true; screen.bar = bar }
    }
    private func apply() { if active { screen?.bar = bar } }
}

extension View {
    /// 어드민 화면의 머리줄 — 탭 안에 있든 따로 열렸든 같은 것 하나로. (.ftBar 대신 쓴다)
    func adBar(_ title: String, items: [FTBarItem] = [], onBack: (() -> Bool)? = nil) -> some View {
        modifier(AdBarModifier(title: title, items: items, onBack: onBack))
    }
    func adMeasure() -> some View { modifier(AdMeasure()) }

    /// 목록 위에 붙는 유리 막대(칸 · 거르기) — 내용은 그 뒤로 부드럽게 사라진다
    /// back = 화면 바탕색. 유리 칩 사이로 지나가는 글자가 비치지 않게 같은 색으로 옅게 덮는다
    @ViewBuilder func adTopBar<Bar: View>(_ back: Color = .adBack, @ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        if #available(iOS 26.0, *) { safeAreaBar(edge: .top, spacing: 0) { bar().frame(maxWidth: .infinity).background { AdVeil(color: back) } } }
        else { safeAreaInset(edge: .top, spacing: 0) { bar().frame(maxWidth: .infinity).background { AdVeil(color: back) } } }
    }
    /// 아래에 뜨는 유리 막대(고른 것 처리 등)
    @ViewBuilder func adBottomBar<Bar: View>(@ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        if #available(iOS 26.0, *) { safeAreaBar(edge: .bottom, spacing: 0, content: bar) }
        else { safeAreaInset(edge: .bottom, spacing: 0, content: bar) }
    }
}

/// 위 막대 뒤의 옅은 덮개 — 아래로 갈수록 사라진다
private struct AdVeil: View {
    let color: Color
    var body: some View {
        LinearGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0.94), location: 0.72), .init(color: color.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
            .padding(.bottom, -12)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
    }
}

// MARK: - 아래 탭 뿌리

struct AdminTabsScreen: View {
    @State private var tab: String
    @State private var seen: Set<String>
    @State private var top: [String: Int] = [:]

    init(_ tab: String = "home") {
        _tab = State(initialValue: tab)
        _seen = State(initialValue: [tab])
    }

    private static let items = [
        LiquidNavItem(id: "home", title: "홈", path: "/admin", iconAssetName: "nav-home"),
        LiquidNavItem(id: "members", title: "회원", path: "/admin/users", iconAssetName: "nav-ad-users"),
        LiquidNavItem(id: "chat", title: "채팅", path: "/admin/chat-connections", iconAssetName: "nav-chat"),
        LiquidNavItem(id: "money", title: "거래", path: "/admin/payments", iconAssetName: "nav-ad-deal"),
        LiquidNavItem(id: "all", title: "전체", path: "/admin/menu", iconAssetName: "nav-ad-all"),
    ]

    var body: some View {
        if FTSession.shared.user?.isAdmin == true {
            ZStack {
                ForEach(Self.items.map(\.id).filter(seen.contains), id: \.self) { id in
                    page(id)
                        .opacity(id == tab ? 1 : 0)
                        .allowsHitTesting(id == tab)
                        .accessibilityHidden(id != tab)
                        .environment(\.adActive, id == tab)
                        .environment(\.adTop, top[id, default: 0])
                }
            }
            .environment(\.adTab, select)
            .adMeasure()
            .background(Color.adBack.ignoresSafeArea())
            .ftDock("/admin", Self.items, selected: tab, action: select)
            .task { await AdBadge.shared.watch() }
        } else {
            FTEmpty("허락받은 계정만 볼 수 있어요", "최고 관리자가 어드민을 켜 준 카카오 · 네이버 같은 소셜 계정으로 로그인해 주세요", paper: 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ftBar("관리자")
        }
    }

    @ViewBuilder private func page(_ id: String) -> some View {
        switch id {
        case "members": AdGroupView(AdMenu.members)
        case "chat": AdGroupView(AdMenu.chat)
        case "money": AdGroupView(AdMenu.money)
        case "all": AdMenuPage()
        default: AdHomePage()
        }
    }

    private func select(_ id: String) {
        if id == tab { top[id, default: 0] += 1; return }
        FTHaptic.select()
        seen.insert(id)
        withAnimation(.easeOut(duration: 0.18)) { tab = id }
    }
}

/// 따로 연 어드민 화면(메뉴 · 링크 · 홈의 줄) — 같은 묶음의 칸도 함께 보인다
struct AdPageScreen: View {
    let group: AdGroup
    let path: String
    let open: AdOpen
    var body: some View {
        AdGroupView(group, at: path, open: open)
            .adMeasure()
            .background(Color.adBack.ignoresSafeArea())
            .task { await AdBadge.shared.watch() }
    }
}

/// 한 묶음 — 머리의 밑줄 메뉴로 화면을 바꾼다(261226 사장 "원라인 사규관리 느낌"). 한 번 연 화면은 그대로 남아 있다(스크롤 · 거르기 유지)
struct AdGroupView: View {
    let group: AdGroup
    @State private var path: String
    @State private var seen: Set<String>
    @State private var open: [String: AdOpen]

    init(_ group: AdGroup, at path: String? = nil, open: AdOpen = AdOpen()) {
        self.group = group
        let first = path ?? group.items[0].path
        _path = State(initialValue: first)
        _seen = State(initialValue: [first])
        _open = State(initialValue: [first: open])
    }

    @Environment(\.adActive) private var active

    var body: some View {
        ZStack {
            ForEach(group.items.filter { seen.contains($0.path) }) { item in
                AdPages.view(item.path, open[item.path] ?? AdOpen())
                    .opacity(item.path == path ? 1 : 0)
                    .allowsHitTesting(item.path == path)
                    .accessibilityHidden(item.path != path)
                    .environment(\.adActive, active && item.path == path)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if !targetEnvironment(macCatalyst)   // 맥은 판 머리(MacAdminHead)가 그린다
        .environment(\.adHead, group.items.count > 1 ? group.title : nil)
        .modifier(AdHeadTabs(group: group, path: path, pick: pick))
        #endif
    }

    private func pick(_ next: String) {
        guard next != path else { return }
        FTHaptic.select()
        seen.insert(next)
        withAnimation(.easeOut(duration: 0.18)) { path = next }
    }
}

/// 제목 줄 밑의 밑줄 메뉴 — 제목 줄까지 한 장의 유리로 이어진다
private struct AdHeadTabs: ViewModifier {
    let group: AdGroup
    let path: String
    let pick: (String) -> Void
    func body(content: Content) -> some View {
        if group.items.count > 1 {
            if #available(iOS 26.0, *) { content.safeAreaBar(edge: .top, spacing: 0) { tabs } } else { content.safeAreaInset(edge: .top, spacing: 0) { tabs } }
        } else { content }
    }
    private var tabs: some View {
        FTUnderTabs(items: group.items.map { ($0.path, $0.title) }, now: path, height: 46, inset: FT.gutter + 4, pick: pick)
            .frame(maxWidth: .infinity)
            .background { FTHeadGlass(ground: .adBack) }
    }
}

// MARK: - 메뉴 숫자

@MainActor @Observable
final class AdBadge {
    static let shared = AdBadge()
    private(set) var pendingPros = 0
    private(set) var todayUsers = 0
    private(set) var held = 0
    @ObservationIgnored private var at = Date.distantPast

    /// 처리한 뒤 바로 다시 센다
    func recount() { Task { await load() } }
    func set(pending: Int, today: Int) { pendingPros = pending; todayUsers = today }
    /// 화면이 떠 있는 동안 1분마다
    func watch() async {
        while !Task.isCancelled {
            if Date().timeIntervalSince(at) > 55 { await load() }
            try? await Task.sleep(for: .seconds(60))
        }
    }
    private func load() async {
        at = Date()
        async let stats = try? AdAPI.get("/stats")
        async let run = try? FTAPI.get("/game/wedding-run/admin/scores", ["hidden": "auto", "limit": 1], fresh: true)
        if let s = await stats { set(pending: s.pendingPros.i ?? s.profiles.proStatus.pending.int, today: s.newUsersToday.int) }
        if let w = await run { held = max(0, w.total.int) }
    }
    func text(_ group: AdGroup) -> String? {
        switch group.id {
        case "members": pendingPros > 0 ? "승인 \(pendingPros)" : todayUsers > 0 ? "+\(todayUsers)" : nil
        case "run": held > 0 ? "보류 \(held)" : nil
        default: nil
        }
    }
}

extension Color {
    /// 어드민 바탕 — 흰 판이 떠 보이는 차가운 회색
    static let adBack = AdLook.desk ? Color.white : Color(ft: 0xF2F4F6)
}
