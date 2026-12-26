import SwiftUI

// 어드민 뼈대 — 아래 탭(듀오는 옆 기둥) 다섯 칸: 홈 · 회원 · 거래 · TM 상담 · 전체.
// 화면 하나 = 웹과 같은 주소 하나. 묶음 파일에서 AdPages.add("/admin/payments") { c in PaymentsPage(c) } 로 등록한다.
// 같은 메뉴의 화면들(유저 | 사회자 | 랭킹)은 위 유리 칸으로 바로 바꾸고, 본 화면은 그대로 남는다.

/// 메뉴 한 줄(웹 nav.ts 와 같은 이름)
struct AdItem: Identifiable, Equatable {
    let path: String
    let title: String
    /// 위 칸에 쓰는 짧은 이름
    let short: String
    var icon = "lu-ListChecks"
    /// ⓘ 설명
    var desc: String?
    var id: String { path }

    init(_ path: String, _ title: String, short: String? = nil, icon: String = "lu-ListChecks", desc: String? = nil) {
        self.path = path; self.title = title; self.short = short ?? title; self.icon = icon; self.desc = desc
    }
}

/// 한 메뉴 안에서 칸으로 바꾸는 묶음
struct AdGroup: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [AdItem]
}

enum AdMenu {
    static let members = AdGroup(id: "members", title: "회원 관리", items: [
        AdItem("/admin/users", "유저", icon: "lu-Users", desc: "가입한 고객과 사회자를 한곳에서 관리해요."),
        AdItem("/admin/pros", "사회자", icon: "ic-User", desc: "사회자 승인 · 노출 · 프로필을 관리해요."),
        AdItem("/admin/pro-ranking", "사회자 랭킹", short: "랭킹", icon: "ic-Crown", desc: "앱에 보이는 사회자 순서를 정해요."),
    ])
    static let deals = AdGroup(id: "deals", title: "거래", items: [
        AdItem("/admin/chat-connections", "채팅 매칭", short: "채팅", icon: "chat-Bell", desc: "고객과 사회자가 이어진 채팅방이에요. 줄을 누르면 대화를 볼 수 있어요."),
        AdItem("/admin/payments", "결제 조회", short: "결제", icon: "chat-Card", desc: "결제 · 환불 내역이에요. 달력에서 날짜를 누르면 그날 결제만 봐요."),
        AdItem("/admin/settlements", "정산 내역", short: "정산", icon: "lu-Wallet", desc: "사회자에게 보낼 정산과 그 행사 정보예요."),
        AdItem("/admin/planner-sales", "플래너 판매", short: "판매", icon: "lu-CalendarCheck", desc: "제휴 웨딩플래너가 판 사회자예요. 모든 숫자는 결제한 달 기준이에요."),
        AdItem("/admin/planner-partners", "플래너 업체", short: "업체", icon: "lu-Users", desc: "제휴 웨딩플래너 업체와 소속 플래너예요."),
    ])
    static let alimtalk = AdGroup(id: "alimtalk", title: "알림톡 발송", items: [
        AdItem("/admin/alimtalk", "알림톡 발송", icon: "lu-Megaphone", desc: "카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 발송 대행사 기록으로 확인해요."),
    ])
    static let mission = AdGroup(id: "mission", title: "신규 가입 미션", items: [
        AdItem("/admin/welcome-mission", "5,000원 신청", icon: "lu-CheckCircle", desc: "미션을 마친 신규 가입자의 5,000원 신청을 보고, 보낸 뒤 표시해요."),
        AdItem("/admin/welcome-mission/secret", "시크릿 미션", icon: "lu-CheckCircle2"),
    ])
    static let landing = AdGroup(id: "landing", title: "페이지별 유입 분석", items: [
        AdItem("/admin/landing-analytics", "페이지별 인사이트", short: "인사이트", icon: "icon-community-chart-vote", desc: "모든 화면의 방문자 · 체류시간과 광고 유입, 견적 전환을 봐요."),
        AdItem("/admin/landing-analytics?p=quick-match", "퀵매칭"),
        AdItem("/admin/landing-analytics?p=wedding-mc", "웨딩MC"),
        AdItem("/admin/landing-analytics?p=corporate-mc", "비즈MC"),
    ])
    static let reviews = AdGroup(id: "reviews", title: "리뷰 관리", items: [
        AdItem("/admin/reviews", "리뷰 관리", icon: "chat-CheckCircle", desc: "고객 리뷰를 살피고 고쳐요."),
    ])
    static let community = AdGroup(id: "community", title: "커뮤니티 관리", items: [
        AdItem("/admin/community", "글", icon: "icon-community-check", desc: "웨딩숲 글 · 댓글 · 신고 · 닉네임을 살피고 고쳐요."),
        AdItem("/admin/community/comments", "댓글"),
        AdItem("/admin/community/reports", "신고"),
        AdItem("/admin/community/members", "닉네임"),
    ])
    static let `operator` = AdGroup(id: "operator", title: "운영 콘텐츠", items: [
        AdItem("/admin/operator", "운영 글", icon: "ic-Megaphone", desc: "운영팀 이름으로 웨딩숲 글을 쓰고 반응을 봐요. 앱에는 늘 '운영팀' 표시가 붙어요."),
        AdItem("/admin/operator/profiles", "운영 프로필", short: "프로필"),
        AdItem("/admin/operator/metrics", "반응 수치", short: "반응"),
        AdItem("/admin/operator/history", "변경 이력", short: "이력"),
    ])
    static let run = AdGroup(id: "run", title: "웨딩런 기록", items: [
        AdItem("/admin/wedding-run", "웨딩런 기록", icon: "ic-Crown", desc: "자동 보류된 판을 확인하고 랭킹에 반영하거나 보류를 유지해요."),
    ])
    static let tm = AdGroup(id: "tm", title: "TM 상담", items: [
        AdItem("/admin/tm", "TM 홈", short: "홈", icon: "lu-Headphones", desc: "웨딩MC 광고로 들어온 신청을 상담원이 직접 응대하는 TM 서비스의 오늘이에요."),
        AdItem("/admin/tm/chat", "상담 채팅", short: "채팅", icon: "lu-MessageCircle", desc: "상담원이 고객과 대화하는 곳이에요. 보낸 말은 고객에게 바로 가요."),
        AdItem("/admin/tm/customers", "고객", icon: "lu-Users", desc: "가입 없이 신청서를 낸 고객(연락처 기준)과 등록 사회자예요."),
        AdItem("/admin/tm/payments", "결제", icon: "chat-Card", desc: "TM 상담으로 들어온 결제·환불 내역이에요."),
        AdItem("/admin/tm/settlements", "정산", icon: "lu-Wallet", desc: "사회자에게 보낼 정산이에요. 월 1회, 예식이 끝난 달 기준으로 모아서 보내요."),
        AdItem("/admin/tm/staff", "직원", icon: "lu-Briefcase", desc: "이메일을 넣으면 그 이메일로 로그인할 수 있어요. 근무시간에 신규 고객이 들어오면 근무 중인 사람에게 알림톡·이메일 알림이 가요."),
        AdItem("/admin/tm/alimtalk", "알림톡", icon: "lu-Megaphone", desc: "TM 상담에서 나간 카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 대행사 기록으로 확인해요."),
        AdItem("/admin/tm/bot", "챗봇", icon: "lu-Sparkles", desc: "신청 고객에게 자동답변을 어디까지 할지 정해요."),
        AdItem("/admin/tm/mcs", "사회자", icon: "ic-User", desc: "사회자가 지원하고, 배정은 프리티풀이 해요(포인트 없음). 등록 사회자의 지원·선정·정산도 봐요."),
    ])

    /// '전체' 칸에 보이는 순서
    static let sections: [(title: String, groups: [AdGroup])] = [
        ("회원 · 거래", [members, deals]),
        ("TM", [tm]),
        ("운영", [alimtalk, mission]),
        ("분석 · 콘텐츠", [landing, reviews, community, `operator`, run]),
    ]
    static let groups: [AdGroup] = sections.flatMap(\.groups)
    static func group(of path: String) -> AdGroup? { groups.first { $0.items.contains { $0.path == path } } }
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
    /// 메뉴 화면 등록 — 주소는 AdMenu 의 path 그대로(물음표가 붙은 유입 분석 칸도 그대로)
    static func add<V: View>(_ path: String, @ViewBuilder _ make: @escaping (AdOpen) -> V) { makers[path] = { AnyView(make($0)) } }
    static func has(_ path: String) -> Bool { makers[path] != nil }
    static func view(_ path: String, _ open: AdOpen) -> AnyView {
        makers[path]?(open) ?? AnyView(FTEmpty("준비하고 있어요", "곧 여기에서 바로 볼 수 있어요").frame(maxWidth: .infinity, maxHeight: .infinity)
            .adBar(AdMenu.groups.lazy.flatMap(\.items).first { $0.path == path }?.title ?? "관리자"))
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

    private struct Key: Equatable { let bar: FTBar; let active: Bool }
    private var bar: FTBar { FTBar(title: title, items: items) }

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
        LiquidNavItem(id: "deals", title: "거래", path: "/admin/chat-connections", iconAssetName: "nav-ad-deal"),
        LiquidNavItem(id: "tm", title: "TM 상담", path: "/admin/tm", iconAssetName: "nav-ad-tm"),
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
            FTEmpty("관리자만 볼 수 있어요", "관리자 계정으로 로그인해 주세요")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ftBar("관리자")
        }
    }

    @ViewBuilder private func page(_ id: String) -> some View {
        switch id {
        case "members": AdGroupView(AdMenu.members)
        case "deals": AdGroupView(AdMenu.deals)
        case "tm": AdGroupView(AdMenu.tm)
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

/// 한 묶음 — 위 유리 칸으로 화면을 바꾼다. 한 번 연 화면은 그대로 남아 있다(스크롤 · 거르기 유지)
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
        #if !targetEnvironment(macCatalyst)
        .adTopBar { if group.items.count > 1 { switcher } }   // 맥은 왼쪽 사이드바에서 고른다
        #endif
    }

    private var binding: Binding<String> {
        Binding(get: { path }, set: { next in
            guard next != path else { return }
            FTHaptic.select()
            seen.insert(next)
            withAnimation(.easeOut(duration: 0.18)) { path = next }
        })
    }
    @ViewBuilder private var switcher: some View {
        if group.items.count <= 5 {
            Picker(group.title, selection: binding) { ForEach(group.items) { Text($0.short).tag($0.path) } }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)
                .padding(.horizontal, FT.gutter).padding(.top, 4).padding(.bottom, 8)
        } else {
            AdChipRow(group.items.map { ($0.path, $0.short) }, selection: binding).padding(.top, 4).padding(.bottom, 8)
        }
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
