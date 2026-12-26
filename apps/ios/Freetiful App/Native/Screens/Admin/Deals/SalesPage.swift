import SwiftUI

/// 플래너 판매 — 제휴 웨딩플래너가 판 프리티풀 전문사회자.
///   판매 현황 = 달마다 플래너별 견적서 · 결제 · 판매 금액 · 환불 · 업체 수수료 / 견적서 = 결제 링크 · 결제 확인 · 환불 · 사회자 배정 · 메모
///   주소: ?tab=orders · month · status · partner · planner · only=1 · q · open
struct SalesPage: View {
    @State private var desk = SalesDesk()
    @State private var people = AdList<DealPlanner>()
    @State private var tab: String
    @State private var month: String
    @State private var status: String
    @State private var partner: String
    @State private var planner: String
    @State private var only: Bool
    @State private var query: String
    private let opening: String
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) {
        _tab = State(initialValue: open["tab"] == "orders" ? "orders" : "summary")
        let m = open["month"]
        _month = State(initialValue: m.range(of: "^\\d{4}-\\d{2}$", options: .regularExpression) != nil ? m : AdMonthChip.now)
        _status = State(initialValue: open.or("status", "all"))
        _partner = State(initialValue: open["partner"])
        _planner = State(initialValue: open["planner"])
        _only = State(initialValue: open["only"] == "1")
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }

    var body: some View {
        Group { if tab == "orders" { orders } else { summary } }
            .dealSwipes()
            .dealUndo()
            .task(id: "\(tab)|\(month)") { if tab == "orders" { try? await desk.load(month) } }
    }

    /// 판매 현황 | 견적서
    @ViewBuilder private var switcher: some View {
        if AdLook.desk { SalesTabSeg(tab: $tab) } else { phoneSwitcher }
    }
    private var phoneSwitcher: some View {
        Picker("보기", selection: $tab.animation(.easeOut(duration: 0.2))) { Text("판매 현황").tag("summary"); Text("견적서").tag("orders") }
            .pickerStyle(.segmented).fixedSize()
    }

    /// 고른 플래너 > 업체 > 전체
    private var tally: DealTally? { desk.planner(planner)?.tally ?? desk.partner(partner)?.tally ?? desk.summary }
    @ViewBuilder private func card(_ who: String?) -> some View {
        if AdLook.desk { DealTallyStats(tally: tally) } else { phoneCard(who) }
    }
    private func phoneCard(_ who: String?) -> some View {
        AdCard("\(AdMonthChip.text(month)) 판매", note: who, help: Self.monthHelp + (tab == "orders" ? "\n결제 완료에는 환불한 견적서도 함께 나와요." : "")) { DealTallyStats(tally: tally) }
    }
    static let monthHelp = "결제한 날 기준이에요. 지난달 결제를 이번 달에 환불하면 그만큼의 수수료가 이번 달에서 빠져요."

    // MARK: 판매 현황

    private var summary: some View {
        let month = month, partner = partner
        return AdListPage("플래너 판매", list: people, key: "\(month)|\(partner)",
                          fetch: { page, _ in
                              if page == 1 { try await desk.load(month) }
                              let rows = desk.planners.filter { partner.isEmpty || $0.partnerId == partner }.sorted { $0.tally.net == $1.tally.net ? $0.tally.sent > $1.tally.sent : $0.tally.net > $1.tally.net }
                              return AdPart(rows: page == 1 ? rows : [], total: rows.count)
                          },
                          unit: "명",
                          menu: AdLook.desk ? [] : [FTMenuItem("이름 · 수수료 · 플래너 고치기", symbol: "slider.horizontal.3") { nav.push("/admin/planner-partners" + (partner.isEmpty ? "" : "?p=\(partner)")) }],
                          empty: desk.partners.isEmpty ? "아직 제휴 업체가 없어요. 플래너 업체 화면에서 먼저 만들어 주세요" : "배정된 플래너가 없어요. 회원 관리에서 권한을 플래너로 바꾸면 배정돼요", cols: AdLook.desk ? DealCols.planners : []) {
            AdFilterBar {
                switcher
                AdMonthChip($month)
                AdMenuChip("업체", $partner, [("", desk.summary.map { "모든 업체 · \($0.paid.comma)건" } ?? "모든 업체")] + desk.partners.map { ($0.id, "\($0.label) · \($0.tally.paid.comma)건") })
                SalesManage { nav.push("/admin/planner-partners" + (partner.isEmpty ? "" : "?p=\(partner)")) }
            }
        } summary: { card(desk.partner(partner)?.name) } row: { DealPlannerRow(p: $0) } detail: { id in
            SalesPlannerDetail(id: id, month: month, desk: desk, people: people)
        }
        .dim { !$0.active }
        .desk(rail: "보기 · 달", head: AnyView(deskHead)) { p in self.partner = p.partnerId; planner = p.id; only = true; status = "all"; withAnimation(DA.ease) { tab = "orders" } }
    }

    private var deskHead: some View {
        HStack(spacing: 8) { Text("플래너별 판매").ft(16, .semibold, DA.ink); HStack(spacing: 0) { Text(people.total.comma).ft(13, .semibold, DA.ink); Text("명").ft(13, .regular, DA.mute) }.monospacedDigit(); Spacer() }
    }

    // MARK: 견적서

    private var filtered: Bool { status != "all" || !partner.isEmpty || !planner.isEmpty || only || !query.isEmpty }
    private var orders: some View {
        let month = only ? month : nil, status = status, partner = partner, planner = planner, query = query
        let list = desk.orders
        let shown = desk.planners.filter { partner.isEmpty || $0.partnerId == partner }
        return AdListPage("플래너 판매", list: list, key: [status, partner, planner, query, month ?? ""].joined(separator: "|"),
                          fetch: { page, _ in
                              page == 1 ? try await SalesDesk.fetchOrders(status: status, partner: partner, planner: planner, month: month, search: query) : AdPart(rows: [], total: 0)
                          },
                          search: ("고객 · 예식장 · 플래너 · 연락처", $query), open: opening, empty: "여기에 맞는 견적서가 없어요", cols: AdLook.desk ? DealCols.orders : []) {
            AdFilterBar {
                switcher
                AdMonthChip($month)
                AdToggleChip("이 달 것만 보기", $only)
                AdMenuChip("결제", $status, DealOrder.statuses)
                AdMenuChip("업체", Binding(get: { partner }, set: { self.partner = $0; self.planner = "" }), [("", "모든 업체")] + desk.partners.map { ($0.id, $0.name) })
                AdMenuChip("플래너", $planner, [("", "모든 플래너")] + shown.map { ($0.id, partner.isEmpty ? "\($0.name) · \($0.partnerName)" : $0.name) })
            }
        } summary: { card(desk.planner(planner)?.name ?? desk.partner(partner)?.name) } row: { o in
            DealOrderRow(o: o).dealActs([DealAct("결제 링크 복사", "link") { DealText.copy(o.payLink, "결제 링크를 복사했어요") }]
                                        + (o.status == "sent" ? [DealAct("견적서 취소", "xmark.circle", tint: .ftHint) { Task { await desk.cancel(o) } }] : []))
        } detail: { id in SalesOrderDetail(id: id, desk: desk) }
        .dim { $0.status == "cancelled" }.desk(rail: "보기 · 거르기")
        .dealReset(list.loaded && list.rows.isEmpty && filtered
                   ? DealReset(text: only ? "\(AdMonthChip.text(self.month)) 말고 다른 달도 볼까요?" : "거르기를 풀면 모두 볼 수 있어요") { self.status = "all"; self.partner = ""; self.planner = ""; only = false; self.query = "" } : nil)
    }
}

/// 결제 · 판매 금액 · 업체 수수료 · 프리티풀 몫
struct DealTallyStats: View {
    let tally: DealTally?
    var body: some View {
        AdStats([
            AdStat("결제", tally?.paid, unit: "건", sub: tally.map { "쓴 견적서 \($0.sent.comma)건" }),
            AdStat("판매 금액", tally?.net, unit: "원", sub: tally.flatMap { $0.refunds > 0 ? "환불 \(AdText.won($0.refunds)) 뺐어요" : nil }, help: "결제 금액에서 환불을 뺀 값이에요."),
            AdStat("업체 수수료", tally?.commission, unit: "원", help: "매월 말일에 마감하고 다음 달 10일에 줘요.", tone: .ftBlueDeep),
            AdStat("프리티풀 몫", tally?.freetiful, unit: "원"),
        ], columns: 2)
    }
}

/// 플래너 한 줄 — 이름(판매 금액) / 업체 · 견적서 · 결제 / 환불 · 수수료 · 몫
struct DealPlannerRow: View {
    let p: DealPlanner
    var body: some View {
        let t = p.tally
        DealCell(p.name, right: AdText.won(t.net), lines: [
            p.partnerName + (p.active ? "" : " · 꺼 둠"), "견적서 \(t.sent.comma) · 결제 \(t.paid.comma)" + (t.refunds > 0 ? " · 환불 \(AdText.won(t.refunds))" : ""),
            "수수료 \(AdText.won(t.commission)) · 프리티풀 \(AdText.won(t.freetiful))",
        ]) { EmptyView() }
        .opacity(p.active ? 1 : 0.5)
    }
}

/// 견적서 한 줄
struct DealOrderRow: View {
    let o: DealOrder
    var body: some View {
        DealCell(o.customer, right: AdText.won(o.amount), rightSub: "수수료 \(o.cutText)", lines: [
            o.depositor.map { "입금자 \($0)" } ?? o.phone.map { AdText.phone($0) } ?? "연락처 없음",
            (o.day == nil ? "" : "예식 ") + [[o.day == nil ? "예식일 미정" : o.dayText, o.time].compactMap { $0 }.joined(separator: " "), o.venue].compactMap { $0 }.joined(separator: " · "), "\(o.plannerName) · \(o.partnerName)",
        ]) {
            HStack(spacing: 6) {
                o.tag
                if o.isPaid { AdTag([o.assignTag.text, o.proName].compactMap { $0 }.joined(separator: " · "), o.assignTag.tone) } else { AdTag("결제 뒤 배정") }
                if !o.note.isEmpty { Image(systemName: "note.text").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftHint).accessibilityLabel("메모 있음") }
                Spacer(minLength: 6)
                Text(o.refunded > 0 ? "환불 \(AdText.won(o.refunded))" : o.paidAt.map { [o.method, FTDate.text($0, "yy.MM.dd")].compactMap { $0 }.joined(separator: " ") } ?? "\(FTDate.text(o.createdAt, "yy.MM.dd HH:mm")) 씀")
                    .ft(13, .medium, .ftHint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .opacity(o.status == "cancelled" ? 0.5 : 1)
    }
}

/// 플래너 한 사람의 이 달 판매 — 숫자와 그 플래너가 쓴 견적서
struct SalesPlannerDetail: View {
    let id: String
    let month: String
    let desk: SalesDesk
    let people: AdList<DealPlanner>
    @Environment(\.ftNav) private var nav
    /// 이 플래너 견적서만 담는 자리(상세 · 처리가 같은 길을 쓰게)
    @State private var own = SalesDesk()

    var body: some View {
        let p = desk.planner(id)
        AdDetail("플래너 판매") {
            if let p {
                AdPersonHero(name: p.name, sub: "\(p.partnerName) · \(AdMonthChip.text(month))", tags: p.active ? [] : [AdTag("꺼 둠")])
                DealTallyStats(tally: p.tally)
                AdSec("견적서", count: own.orders.loaded ? "\(own.orders.total.comma)건" : nil) {
                    if own.orders.showsSkeleton { VStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in AdRowSkeleton().padding(.horizontal, -16) } } }
                    else if let error = own.orders.error { AdNote(error, .red) }
                    else if own.orders.rows.isEmpty { AdNote("\(AdMonthChip.text(month))에 쓰거나 결제한 견적서가 없어요") }
                    else {
                        LazyVStack(spacing: 0) {
                            ForEach(own.orders.rows) { o in
                                Button { nav.push("/admin/detail/\(FTRoutes.escape(o.id))", seed: AdDetailSeed(view: AnyView(SalesOrderDetail(id: o.id, desk: own)))) } label: {
                                    DealOrderRow(o: o).padding(.vertical, 13).contentShape(Rectangle())
                                }
                                .buttonStyle(FTRowPress())
                                if o.id != own.orders.rows.last?.id { Color.ftFill.frame(height: 1) }
                            }
                        }
                    }
                }
            } else { AdDetailSkeleton() }
        } foot: {
            if let p {
                FTButton("플래너 업체", .secondary) { nav.push("/admin/planner-partners?p=\(p.partnerId)") }
                FTButton("견적서에서 보기") { nav.push("/admin/planner-sales?tab=orders&partner=\(p.partnerId)&planner=\(p.id)&only=1&month=\(month)") }
            }
        }
        .dealUndo(lift: 84)
        .task {
            let id = id, month = month
            own.changed = { await people.again() }
            await own.orders.reload { page, _ in page == 1 ? try await SalesDesk.fetchOrders(planner: id, month: month) : AdPart(rows: [], total: 0) }
        }
    }
}
/// 판매 현황 | 견적서(맥 조절 칸)
private struct SalesTabSeg: View {
    @Binding var tab: String
    @Environment(\.adFilterLook) private var look
    var body: some View { if look == .rail { DAGroup("보기") { DASeg(items: [("summary", "판매 현황"), ("orders", "견적서")], value: $tab) } } }
}
/// 업체 관리로 가는 단추(맥 조절 칸)
private struct SalesManage: View {
    let go: () -> Void
    @Environment(\.adFilterLook) private var look
    var body: some View { if look == .rail { DAGroup("업체 관리") { DAWide("이름 · 수수료 · 플래너 고치기", action: go) } } }
}
