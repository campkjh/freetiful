import SwiftUI
import Charts

/// 어드민 홈 — 숫자 여섯 · 수입 달력 · 할 일 · 최근 14일 · 전환 퍼널 · 사회자 순위 · 새로운 퀵매칭
struct AdHomePage: View {
    @State private var model = AdHomeModel()
    @State private var pref = AdHomePref.load()
    @State private var editing = false
    @State private var briefing = false
    @State private var away = false
    @Environment(\.adWide) private var wide
    @Environment(\.adActive) private var active
    @Environment(\.adTop) private var top
    @Environment(\.ftNav) private var nav

    var body: some View {
        if AdLook.desk { DeskHome(model: model, pref: $pref).task { await model.load(pref) }.onChange(of: pref.days) { _, days in Task { await model.loadFunnel(days) } }.onChange(of: pref) { _, next in next.save() } } else { phone }
    }
    private var phone: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    hello.id("위")
                    AdAIAlert()
                    if model.stats?.degraded.bool == true { AdNote("통계 서버가 답하지 않아 일부 숫자가 비어 있어요", .orange) }
                    AdCard { AdStats(model.numbers) }
                    if pref.shows("cal") { money }
                    pair("todo", "trend") { todo } _: { trend }
                    if pref.shows("funnel") { AdFunnelCard(days: pref.days, data: model.funnel, failed: model.funnelFailed) { Task { await model.loadFunnel(pref.days) } } }
                    pair("top", "quick") { ranking } _: { quick }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 4).padding(.bottom, 32)
            }
            .ftRefresh { await model.load(pref) }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
            // 목록을 내리면 구슬이 비켜나고, 올리거나 끝에 닿으면 돌아온다(웹과 같게)
            .onScrollGeometryChange(for: [CGFloat].self) { [$0.contentOffset.y + $0.contentInsets.top, $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height] } action: { old, now in
                guard abs(now[0] - old[0]) > 2 else { return }
                away = now[0] > old[0] && now[0] > 24 && now[0] < now[1] - 60
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button { FTHaptic.tap(); briefing = true } label: { FTPuriOrb(size: 76, live: active && !briefing && !away).contentShape(Circle()) }
                .buttonStyle(FTPress(scale: 0.94)).accessibilityLabel("푸리링 · 오늘 하루 요약")
                .padding(.trailing, 10).padding(.bottom, 8)
                .offset(y: away ? 150 : 0).opacity(away ? 0 : 1).animation(.ftSlide(), value: away)
        }
        .adBar("관리자", items: [
            FTBarItem("search", .icon("ic-HeaderSearch"), "전체 찾기") { nav.push("/admin/search") },
            .bell(dot: AdIssues.shared.unseen > 0) { nav.push("/admin/issues") },
            .more([FTMenuItem("푸리링 · 오늘 하루 요약", symbol: "sparkles") { briefing = true },
                   FTMenuItem("보기 바꾸기", symbol: "slider.horizontal.3") { editing = true }]),
        ])
        .task { await model.load(pref) }
        .task(id: active) { if active { await AdIssues.shared.watch() } }
        .onChange(of: pref.days) { _, days in Task { await model.loadFunnel(days) } }
        .onChange(of: pref) { _, next in next.save() }
        .ftSheet(isPresented: $editing) { AdHomeEditor(pref: $pref) }
        .ftSheet(isPresented: $briefing, large: true) { AdBriefingSheet() }
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(FTDate.text(Date(), "M월 d일 EEEE")).ft(14, .medium, .ftSub)
            Text("안녕하세요, \(FTSession.shared.user?.name ?? "관리자")님").ft(24, .bold, .ftInk, lh: 1.33)
        }
        .padding(.horizontal, 4).padding(.vertical, 6)
    }

    /// 넓으면 나란히, 좁으면 위아래
    @ViewBuilder private func pair<A: View, B: View>(_ a: String, _ b: String, @ViewBuilder _ first: () -> A, @ViewBuilder _ second: () -> B) -> some View {
        if wide, pref.shows(a), pref.shows(b) {
            HStack(alignment: .top, spacing: 12) { first(); second() }
        } else {
            if pref.shows(a) { first() }
            if pref.shows(b) { second() }
        }
    }

    @ViewBuilder private var money: some View {
        if let data = model.money {
            AdCard {
                VStack(spacing: 16) {
                    Button { nav.push("/admin/payments") } label: { AdMoneyLine(data: data) }.buttonStyle(FTPress())
                    AdMoneyCalendar(data: data) { day in if let day { nav.push("/admin/payments?from=\(day)&to=\(day)") } }
                }
            }
        } else if !model.moneyDone { AdCardSkeleton(220) }
    }

    private var todo: some View {
        AdCard("할 일", inset: 0) {
            if let rows = model.todo {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        Button { nav.push(row.path) } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(row.id).ft(16, .semibold, .ftInk)
                                    Text(row.sub).ft(13, .medium, .ftHint).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Text("\(row.n.comma)\(row.unit)").ft(17, .bold, row.n > 0 && row.hot ? .ftBlue : row.n > 0 ? .ftInk2 : .ftMute).monospacedDigit().contentTransition(.numericText())
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
                            }
                            .padding(.horizontal, 18).padding(.vertical, 11).contentShape(Rectangle())
                        }
                        .buttonStyle(FTRowPress())
                    }
                }
            } else { AdTopSkeleton(n: 4) }
        }
    }

    @ViewBuilder private var trend: some View {
        if let points = model.points {
            if points.isEmpty { AdCard("최근 14일") { Text("아직 기록이 없어요").ft(15, .medium, .ftHint) } } else { AdTrendCard(points: points, metric: $pref.metric) }
        } else { AdCardSkeleton(300) }
    }

    private var ranking: some View {
        AdCard(pref.top == "viewed" ? "많이 본 사회자" : pref.top == "reply" ? "답장이 빠른 사회자" : "매출이 높은 사회자", inset: 0) {
            Menu {
                Picker("순위 기준", selection: $pref.top) { Text("매출").tag("revenue"); Text("조회").tag("viewed"); Text("응답").tag("reply") }
            } label: { AdChipLabel(text: pref.top == "viewed" ? "조회" : pref.top == "reply" ? "응답" : "매출", arrow: true) }
        } content: {
            if let rows = model.top(pref.top) {
                if rows.isEmpty { Text("아직 순위가 없어요").ft(15, .medium, .ftHint).padding(.horizontal, 18) } else { AdTopRows(rows: rows).id(pref.top) }
            } else { AdTopSkeleton() }
        }
    }

    private var quick: some View {
        AdCard("새로운 퀵매칭", note: model.quick.map { "오늘 \($0.today.int)건 · 7일 \($0.last7d.int)건" }, inset: 0) {
            if let rows = model.quickRows {
                if rows.isEmpty { Text("아직 퀵매칭이 없어요").ft(15, .medium, .ftHint).padding(.horizontal, 18) } else { AdTopRows(rows: rows) }
            } else { AdTopSkeleton() }
        }
    }
}

// MARK: - 보기 바꾸기

struct AdHomePref: Equatable {
    var show = Set(blocks.map(\.0))
    var metric = "revenue"
    var days = 30
    var top = "revenue"
    static let blocks = [("cal", "날마다 수입"), ("todo", "할 일"), ("trend", "최근 14일"), ("funnel", "전환 퍼널"), ("top", "사회자 순위"), ("quick", "새로운 퀵매칭")]
    func shows(_ id: String) -> Bool { show.contains(id) }
    static func load() -> AdHomePref {
        var p = AdHomePref()
        if FTStore.string("ad-home-set") != nil { p.show = Set(FTStore.list("ad-home-show")) }
        p.metric = FTStore.string("ad-home-metric") ?? p.metric
        p.top = FTStore.string("ad-home-top") ?? p.top
        if let d = FTStore.string("ad-home-days").flatMap(Int.init) { p.days = d }
        return p
    }
    func save() {
        FTStore.set("ad-home-set", "1"); FTStore.set("ad-home-show", Array(show))
        FTStore.set("ad-home-metric", metric); FTStore.set("ad-home-top", top); FTStore.set("ad-home-days", "\(days)")
    }
}
private struct AdHomeEditor: View {
    @Binding var pref: AdHomePref
    var body: some View {
        FTSheet("홈에 보일 것") {
            VStack(spacing: 0) {
                ForEach(AdHomePref.blocks, id: \.0) { id, name in
                    Toggle(isOn: Binding(get: { pref.shows(id) }, set: { on in withAnimation(.ftSpring) { if on { pref.show.insert(id) } else { pref.show.remove(id) } } })) { Text(name).ft(16, .semibold, .ftInk2) }
                        .tint(.ftBlue).frame(height: 50)
                }
                HStack {
                    Text("전환 퍼널 기간").ft(16, .semibold, .ftInk2)
                    Spacer()
                    Picker("기간", selection: $pref.days) { ForEach([7, 30, 90], id: \.self) { Text("\($0)일").tag($0) } }.pickerStyle(.segmented).frame(width: 180)
                }
                .frame(height: 56)
            }
        }
    }
}

// MARK: - 자료

struct AdTodo: Identifiable { let id: String; let sub: String; let n: Int; let unit: String; let path: String; var hot = false }
struct AdPoint: Identifiable {
    let id: String
    let date: String
    let values: [String: Int]
    init(_ j: J) { id = j.dateKey.str; date = j.date_.str; values = ["revenue": j.revenue.int, "users": j.users.int, "matchRequests": j.matchRequests.int, "payments": j.payments.int] }
}
private extension J { var date_: J { self["date"] } }

@MainActor @Observable
final class AdHomeModel {
    private(set) var stats: J?
    private(set) var points: [AdPoint]?
    private(set) var money: AdMoney?
    private(set) var moneyDone = false
    private(set) var visits: J?
    private(set) var replies: [J]?
    private(set) var funnel: J?
    private(set) var funnelFailed = false
    private(set) var quick: J?
    private(set) var quickRows: [AdTopRow]?

    func load(_ pref: AdHomePref) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadStats() }
            group.addTask { let m = await AdMoney.load(); await MainActor.run { withAnimation(.easeOut(duration: 0.2)) { self.money = m ?? self.money; self.moneyDone = true } } }
            group.addTask { if let v = try? await AdAPI.get("/visits") { await MainActor.run { self.visits = v } } }
            group.addTask { let r = try? await AdAPI.get("/chat-response-stats", ["limit": 60]); await MainActor.run { self.replies = r?.rows ?? self.replies ?? [] } }
            group.addTask { await self.loadFunnel(pref.days) }
            group.addTask { let q = try? await AdAPI.get("/quick-matches", ["limit": 20]); await MainActor.run { self.quick = q ?? self.quick; self.quickRows = (q ?? self.quick)?.rows.map(Self.quickRow) ?? [] } }
        }
    }
    private func loadStats() async {
        guard let s = try? await AdAPI.get("/stats") else { if stats == nil { stats = J(["degraded": true]); points = [] }; return }
        stats = s
        points = s.dailySeries.arr.map(AdPoint.init)
        AdBadge.shared.set(pending: s.pendingPros.int, today: s.newUsersToday.int)
    }
    func loadFunnel(_ days: Int) async {
        funnelFailed = false
        if let f = try? await AdAPI.get("/funnel", ["days": days]) { withAnimation(.easeOut(duration: 0.25)) { funnel = f } } else { funnelFailed = funnel == nil }
    }

    var numbers: [AdStat] {
        let s = stats
        func n(_ j: J?) -> Int? { j?.i }
        let wait = s?.settlements.pending.i
        return [
            AdStat("이번 달 수입", money?.monthSum, unit: "원", pre: (money?.monthSum ?? 0) > 0 ? "+" : "", sub: money.map { AdLook.desk ? "\($0.monthNo)월 1일부터" : "\($0.monthNo)월 1일부터 오늘까지" }, help: "이번 달에 결제 완료된 금액이에요.", path: "/admin/payments"),
            AdStat("오늘 매출", n(s?.revenue.today), unit: "원", sub: s?.revenue.last7d.i.map { "7일 \(AdText.won($0))" }, path: "/admin/payments"),
            AdStat("오늘 방문", visits?.today.i, unit: "명", sub: visits.map { "웹 \($0.todayWeb.int.comma) · 앱 \($0.todayApp.int.comma) · 어제 \($0.yesterday.int.comma)" }, path: "/admin/landing-analytics"),
            AdStat("오늘 신규 가입", n(s?.newUsersToday), unit: "명", sub: s?.newUsers7d.i.map { "7일 \($0.comma)명" }, path: "/admin/users"),
            AdStat("한 달 누적 매출", n(s?.revenue.last30d), unit: "원", help: "최근 30일 동안 결제 완료된 금액이에요.", path: "/admin/payments"),
            AdStat("정산 대기", wait, unit: "건", sub: s?.settlements.pendingAmount.i.map { "보낼 금액 \(AdText.won($0))" }, tone: (wait ?? 0) > 0 ? Color(ft: 0xD9620B) : .ftInk, path: "/admin/settlements"),
        ]
    }
    var todo: [AdTodo]? {
        guard let s = stats else { return nil }
        var out = [
            AdTodo(id: "사회자 승인 대기", sub: "프로필을 보고 승인하거나 반려해요", n: s.pendingPros.int, unit: "명", path: "/admin/pros?status=pending", hot: true),
            AdTodo(id: "정산 대기", sub: "보낼 금액 \(AdText.won(s.settlements.pendingAmount.int))", n: s.settlements.pending.int, unit: "건", path: "/admin/settlements", hot: true),
            AdTodo(id: "결제 확인", sub: "결제 대기 · 실패", n: s.payments.pending.int + s.payments.failed.int, unit: "건", path: "/admin/payments"),
        ]
        if s.matchRequests.exists { out.append(AdTodo(id: "진행 중인 견적 요청", sub: "사회자 답장을 기다리는 요청", n: s.matchRequests.open.int, unit: "건", path: "/admin/chat-connections")) }
        return out
    }
    func top(_ kind: String) -> [AdTopRow]? {
        let reply = Dictionary((replies ?? []).map { ($0.proProfileId.str, $0) }, uniquingKeysWith: { a, _ in a })
        if kind == "reply" {
            guard replies != nil else { return nil }
            return reply.values.filter { $0.medianSec.d != nil && $0.repliedCount.int > 0 }
                .sorted { ($0.medianSec.d ?? 0, -$0.repliedCount.int) < ($1.medianSec.d ?? 0, -$1.repliedCount.int) }.prefix(20).enumerated()
                .map { i, r in AdTopRow(id: r.proProfileId.str, no: i + 1, title: r.proName.text ?? "이름 없음", right: "보통 \(Self.sec(r.medianSec.d) ?? "")", rightSub: "답장 \(r.repliedCount.int.comma)건", path: "/admin/pros?open=\(r.proProfileId.str)") }
        }
        guard let s = stats else { return nil }
        let viewed = kind == "viewed"
        return (viewed ? s.topLists.viewedPros : s.topLists.revenuePros).arr.prefix(20).enumerated().map { i, x in
            let r = reply[x.id.str]
            let tag = r.flatMap { row -> AdTag? in Self.sec(row.medianSec.d).map { AdTag("답장 보통 \($0)", (row.medianSec.d ?? 0) <= 300 ? .green : .orange) } }
            return AdTopRow(id: x.id.str, no: i + 1, title: x.name.str, tags: tag.map { [$0] } ?? [], right: viewed ? "\(x.value.int.comma)회" : AdText.won(x.value.int),
                            rightSub: !viewed && x.count.int > 0 ? "결제 \(x.count.int.comma)건" : nil, path: "/admin/pros?open=\(x.id.str)")
        }
    }
    static func sec(_ v: Double?) -> String? {
        guard let v, v.isFinite else { return nil }
        if v < 60 { return "\(max(1, Int(v.rounded())))초" }
        let m = Int((v / 60).rounded())
        return m < 60 ? "\(m)분" : m % 60 > 0 ? "\(m / 60)시간 \(m % 60)분" : "\(m / 60)시간"
    }
    /// 어디까지 왔나 — 결제 > 견적 > 답장 > 답장 대기
    static func quickRow(_ r: J) -> AdTopRow {
        let sent = r.pros.sent.int, replied = r.pros.replied.int
        let state = r.test.bool ? AdTag("테스트") : r.paid.bool ? AdTag("결제 완료", .dark) : r.quotes.int > 0 ? AdTag("견적 \(r.quotes.int)건", .blue)
            : sent == 0 ? AdTag("보낸 사회자 없음") : replied > 0 ? AdTag("답장 \(replied)/\(sent)", .green) : AdTag("답장 대기 0/\(sent)", .orange)
        let made = r.createdAt.date
        let fresh = made.map { Date().timeIntervalSince($0) < 86_400 } ?? false
        let e = r.event
        var day = ""
        if let d = AdText.date(String(e["date"].str.prefix(10))) {
            let sameYear = FTDate.text(d, "yyyy") == FTDate.text(Date(), "yyyy")
            day = FTDate.text(d, sameYear ? "M월 d일(E)" : "yy년 M월 d일(E)")
        }
        let when = [day, String(e.time.str.prefix(5))].filter { !$0.isEmpty }.joined(separator: " ")
        let place = e.location.text ?? [e.region.str, e.venue.str].filter { !$0.isEmpty }.joined(separator: " ")
        let line = [when, place, e.part.str.replacingOccurrences(of: "\\s*\\(.*?\\)\\s*", with: "", options: .regularExpression)].filter { !$0.isEmpty }.joined(separator: " · ")
        return AdTopRow(id: r.id.str, title: r.customer.name.text ?? "고객", tags: [state] + (fresh ? [AdTag("새 요청", .red)] : []), sub: line.isEmpty ? "행사 정보가 없어요" : line,
                        right: FTDate.relative(made), rightSub: r.contactMethod.text, path: "/admin/chat-connections?mr=\(r.id.str)")
    }
}

// MARK: - 최근 14일

struct AdTrendCard: View {
    let points: [AdPoint]
    @Binding var metric: String
    @State private var chosen: String?
    @State private var days: [String: J] = [:]
    @Environment(\.ftNav) private var nav

    static let metrics = [("revenue", "매출", "원"), ("users", "가입", "명"), ("matchRequests", "견적 요청", "건"), ("payments", "결제", "건")]
    private var m: (String, String, String) { Self.metrics.first { $0.0 == metric } ?? Self.metrics[0] }
    private var now: AdPoint? { points.first { $0.id == chosen } ?? points.last }

    var body: some View {
        let sum = points.reduce(0) { $0 + ($1.values[metric] ?? 0) }
        AdCard("최근 14일", note: "합계 \(sum.comma)\(m.2)") {
            Menu { Picker("지표", selection: $metric) { ForEach(Self.metrics, id: \.0) { Text($0.1).tag($0.0) } } } label: { AdChipLabel(text: m.1, arrow: true) }
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                if let now {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\((now.values[metric] ?? 0).comma)\(m.2)").ft(22, .bold, .ftInk).monospacedDigit().contentTransition(.numericText())
                        Text(now.date).ft(13, .medium, .ftHint)
                    }
                }
                Chart(points) { p in
                    BarMark(x: .value("날", p.id), y: .value(m.1, p.values[metric] ?? 0), width: .ratio(0.62))
                        .foregroundStyle(p.id == now?.id ? Color.ftBlue : Color(ft: 0xC9DEFB))
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5, style: .continuous))
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks { v in
                    // 오늘부터 사흘 걸러 하나씩만 — 좁은 화면에서 날짜가 붙지 않게
                    AxisValueLabel { if (v.index - points.count + 1) % 3 == 0, let id = v.as(String.self) { Text(Self.short(id)).ft(11, .medium, .ftHint).fixedSize() } }
                } }
                .opsScrub($chosen)
                .frame(height: 150)
                .animation(.ftSpring, value: metric)
                if metric == "revenue", let now, let pros = days[now.id]?.pros.arr, !pros.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(pros.prefix(3).enumerated()), id: \.offset) { _, pro in
                            Button { nav.push("/admin/pros?open=\(pro.id.str)") } label: {
                                HStack(spacing: 10) {
                                    FTAvatar(pro.imageUrl.text, seed: pro.name.str, size: 32)
                                    Text(pro.name.str).ft(15, .semibold, .ftInk2).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(AdText.won(pro.amount.int)).ft(15, .semibold, .ftInk).monospacedDigit()
                                }
                                .frame(height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress())
                        }
                        if pros.count > 3 {
                            Button { nav.push("/admin/payments?from=\(now.id)&to=\(now.id)") } label: { Text("이날 결제 모두 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 40).contentShape(Rectangle()) }.buttonStyle(FTPress())
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
        .task(id: points.first?.id) {
            guard let from = points.first?.id, let to = points.last?.id, let j = try? await AdAPI.get("/revenue-breakdown", ["from": from, "to": to]) else { return }
            withAnimation(.easeOut(duration: 0.2)) { days = Dictionary(j.days.arr.map { ($0["date"].str, $0) }, uniquingKeysWith: { a, _ in a }) }
        }
    }
    static func short(_ ymd: String) -> String { let p = ymd.split(separator: "-").compactMap { Int($0) }; return p.count == 3 ? "\(p[1]).\(p[2])" : ymd }
}

// MARK: - 전환 퍼널

struct AdFunnelCard: View {
    let days: Int
    let data: J?
    let failed: Bool
    let retry: () -> Void

    struct Art { let name: String; let file: String; let tint: UInt32; let key: UInt32; let sub: UInt32; let ink: UInt32 }
    static let art: [String: Art] = [
        "home": Art(name: "홈 방문", file: "01-home", tint: 0xE6DEFA, key: 0x6530CF, sub: 0x503E74, ink: 0x2A1C45),
        "quickMatch": Art(name: "퀵매칭", file: "02-quick-match", tint: 0xEAF0E0, key: 0x587B24, sub: 0x44532D, ink: 0x35451C),
        "request": Art(name: "견적 요청", file: "03-request", tint: 0xDFECFB, key: 0x2E70C2, sub: 0x374D67, ink: 0x1C2E45),
        "talk": Art(name: "사회자 대화", file: "04-talk", tint: 0xF6E7EB, key: 0xCF3068, sub: 0x713D4F, ink: 0x451C2A),
        "quote": Art(name: "견적 받음", file: "05-quote", tint: 0xDEECE6, key: 0x257E5C, sub: 0x2D5344, ink: 0x1C4535),
        "paid": Art(name: "결제 완료", file: "06-paid", tint: 0xD7DDF7, key: 0x304DCF, sub: 0x39426A, ink: 0x1C2445),
    ]

    var body: some View {
        AdCard("전환 퍼널", note: "최근 \(days)일", help: "오른쪽 비율은 바로 앞 단계에서 넘어온 비율이에요. 견적 요청부터는 같은 사람들로 세요.", inset: 0) {
            if let steps = data?.steps.arr, !steps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) { ForEach(steps.indices, id: \.self) { i in card(steps, i) } }.scrollTargetLayout().padding(.horizontal, 18)
                }
                .scrollTargetBehavior(.viewAligned)
            } else if failed {
                Button(action: retry) { Text("퍼널을 불러오지 못했어요 · 다시 불러오기").ft(15, .semibold, .ftSub).padding(.horizontal, 18).frame(height: 44) }.buttonStyle(FTPress())
            } else {
                HStack(spacing: 10) { ForEach(0..<3, id: \.self) { _ in FTSkeleton(196, 147, radius: 20) } }.padding(.horizontal, 18).frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).clipped()
            }
        }
    }

    private func card(_ steps: [J], _ i: Int) -> some View {
        let s = steps[i], a = Self.art[s.key.str]
        let tint = Color(ft: a?.tint ?? 0xE8F3FF)
        return ZStack(alignment: .bottomLeading) {
            FTImage(a.map { "/admin/funnel/\($0.file).webp" }, side: 240, placeholder: tint).frame(width: 196, height: 147).clipped()
            LinearGradient(stops: [.init(color: tint.opacity(0), location: 0.3), .init(color: tint.opacity(0.8), location: 0.66), .init(color: tint.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                HStack { Text(a?.name ?? s.label.str).ft(13, .semibold, Color(ft: a?.sub ?? 0x4E5968)); Spacer(); if let rate = rate(steps, i) { Text(rate).ft(13, .bold, Color(ft: a?.key ?? 0x3182F6)) } }
                HStack(alignment: .firstTextBaseline, spacing: 1) { Text(s.value.int.comma).ft(23, .bold, Color(ft: a?.ink ?? 0x191F28)).monospacedDigit().contentTransition(.numericText()); Text(s.unit.str).ft(14, .semibold, Color(ft: a?.ink ?? 0x191F28)) }
            }
            .padding(12)
        }
        .frame(width: 196, height: 147)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .ftRise(0.05 * Double(i))
    }
    /// 앞 단계에서 넘어온 비율 — 방문 기록이 기간 중간부터 시작됐으면 '기록 중'
    func rate(_ steps: [J], _ i: Int) -> String? {
        guard i > 0 else { return nil }
        let p = steps[i - 1], s = steps[i]
        let since = data?.trackingSince.home.date ?? data?.trackingSince.quickMatch.date, from = data?.from.date ?? AdText.date(data?.from.str ?? "")
        let partial = since == nil || (from != nil && since! > from!)
        let visit = p.basis.str == "session"
        if visit, s.basis.str == "user", partial { return "기록 중" }
        guard p.value.int > 0 else { return visit ? "기록 중" : nil }
        let r = Double(s.value.int) / Double(p.value.int) * 100
        return r > 100 ? String(format: "×%.1f", r / 100) : r < 10 ? String(format: "%.1f%%", r) : "\(Int(r.rounded()))%"
    }
}

// MARK: - AI 경고 · 하루 요약

/// AI 크레딧이 떨어졌거나 연결이 안 될 때만 뜬다
struct AdAIAlert: View {
    @State private var status = ""
    @State private var code = 0
    @State private var busy = false
    private var text: (String, String)? {
        let rule = "자동답변 · 답장 추천 · 리뷰 요약 · 웨딩숲 태그가 규칙으로만 돌고 있어요."
        return switch status {
        case "credits": ("푸리링(AI) 크레딧이 다 떨어졌어요", rule + " 충전하면 다시 켜져요.")
        case "nokey": ("푸리링(AI) 키가 없어요", rule + " 서버의 Gemini 키 설정을 확인해 주세요.")
        case "error": ("푸리링(AI) 연결에 문제가 있어요", rule + " 서버의 Gemini 키 설정을 확인해 주세요.")
        default: nil
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            if let text {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text.0).ft(16, .bold, Color(ft: 0xD9620B))
                    Text(text.1 + (code > 0 ? " (\(code))" : "")).ft(14, .medium, .ftInk3, lh: 1.5)
                    HStack(spacing: 8) {
                        if status == "credits" { FTPill(title: "충전하러 가기") { FTNav.shared.openExternal("https://aistudio.google.com/") } }
                        FTPill(title: busy ? "확인하는 중" : "다시 확인") { Task { busy = true; await load(force: true); busy = false } }
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                .background(Color(ft: 0xFFF2E6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .task { await load() }
    }
    private func load(force: Bool = false) async {
        guard let h = try? await AdAPI.get("/ai-health", force ? ["force": 1] : [:]) else { return }
        withAnimation(.ftSpring) { status = h.status.str; code = h.probe.code.i ?? h.lastError.code.int }
    }
}

struct AdBriefingSheet: View {
    @State private var data: J?
    @State private var failed = false
    @Environment(\.ftDismissSheet) private var dismiss
    private static let metrics = [("revenue", "완료 매출", "원"), ("payments", "완료 결제", "건"), ("requests", "견적 의뢰", "건"), ("connected", "사회자 연결", "건"),
                                  ("visits", "방문 세션", "회"), ("signups", "신규 가입", "명")]
    var body: some View {
        FTSheet {
            VStack(spacing: 6) {
                FTPuriOrb(size: 128, busy: data == nil && !failed)
                Text("푸리링").ft(21, .bold, lh: 1.42, ls: -0.4).accessibilityAddTraits(.isHeader)
                Text(data.map { "\(FTDate.text($0.generatedAt.date, "M월 d일 HH:mm"))까지 정리했어요" } ?? "오늘의 운영 숫자를 살펴볼게요").ft(15, .regular, .ftSub)
            }
            .frame(maxWidth: .infinity).padding(.top, -14).padding(.bottom, 24)
            if let data {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(data.source.str == "rule" ? "숫자로 정리한 오늘" : "푸리링이 정리한 오늘의 흐름").font(.ft(14, .bold)).foregroundStyle(FTPuri.ink)
                        Text(data.summary.str).ft(16, .medium, .ftInk2, lh: 1.56)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(18).background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay { FTPuriGlow(radius: 20, soft: 7) }
                    AdStats(Self.metrics.filter { data.today[$0.0].exists }.map { AdStat($0.1, data.today[$0.0].int, unit: $0.2, sub: data.previous[$0.0].i.map { "어제 \($0.comma)" }) }, columns: 2)
                    if !data.insights.strings.isEmpty {
                        AdSec("확인할 흐름") { VStack(alignment: .leading, spacing: 10) { ForEach(data.insights.strings, id: \.self) { Text($0).ft(15, .medium, .ftInk3, lh: 1.53) } } }
                    }
                    HStack(spacing: 8) {
                        FTPill(title: "응답 대기 \(data.today.unresponded.int.comma)건") { go("/admin/chat-connections") }
                        FTPill(title: "승인 대기 \(data.pendingPros.int.comma)명") { go("/admin/pros?status=pending") }
                    }
                    Text("AI가 쓴 요약이에요 · 2시간마다 새로 정리해요\(data.expiresAt.date.map { " · 다음 " + FTDate.text($0, "HH:mm") } ?? "")").ft(13, .medium, .ftHint)
                }
                .padding(.bottom, 24)
            } else if failed {
                FTErrorView(message: "요약을 불러오지 못했어요") { Task { await load() } }.frame(minHeight: 280)
            } else {
                VStack(spacing: 14) { FTSkeleton(nil, 130, radius: 20); FTSkeleton(nil, 60); FTSkeleton(nil, 60); FTSkeleton(nil, 60) }
            }
        }
        .task { await load() }
    }
    private func go(_ path: String) { dismiss(); FTNav.shared.push(path) }
    private func load() async {
        failed = false
        do { let j = try await AdAPI.get("/daily-briefing"); if j.summary.text == nil { failed = true } else { withAnimation(.easeOut(duration: 0.25)) { data = j } } } catch { failed = data == nil }
    }
}
