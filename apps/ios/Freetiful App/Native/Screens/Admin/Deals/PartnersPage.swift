import SwiftUI

/// 플래너 업체 자료와 일 — 바꾸면 업체 목록(이 달 합계 포함)을 다시 받는다
@MainActor @Observable
final class PartnersDesk {
    let list = AdList<DealPartner>()
    private(set) var busy = false
    /// 처리하고 다시 받은 횟수 — 맥의 표가 따라 바뀐다
    private(set) var stamp = 0
    @ObservationIgnored var fresh = false

    static func fetch() async throws -> AdPart<DealPartner> {
        let j = try await DealText.ask("플래너 업체를") { try await AdAPI.get("/planner-sales/overview") }
        let rows = j.partners.arr.compactMap(DealPartner.init)
        return AdPart(rows: rows, total: rows.count, extra: j.summary)
    }
    func planner(_ id: String, in partner: String) -> DealPlanner? { list[partner]?.planners.first { $0.id == id } }

    @discardableResult
    func act(_ done: String, _ fail: String, _ run: () async throws -> J) async -> J? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            let j = try await run()
            await list.again()
            fresh = true; stamp += 1
            FTHaptic.success(); FTToast.show(done)
            return j
        } catch {
            FTHaptic.error(); FTToast.show(DealText.fail(error, fail), error: true)
            return nil
        }
    }

    func use(_ p: DealPartner, _ on: Bool) async {
        await act(on ? "다시 켰어요" : "껐어요", "바꾸지 못했어요") { try await AdAPI.patch("/planner-sales/partners/\(FTRoutes.escape(p.id))", ["isActive": on]) }
    }
    func use(_ p: DealPlanner, _ on: Bool) async {
        await act(on ? "\(p.name) 플래너를 다시 켰어요" : "\(p.name) 플래너를 껐어요", "바꾸지 못했어요") { try await AdAPI.patch("/planner-sales/planners/\(FTRoutes.escape(p.id))", ["isActive": on]) }
    }
    func renewLink(_ p: DealPartner) async {
        guard await FTDialog.ask("링크를 새로 만들까요?", "지금 링크는 바로 못 쓰게 돼요.", ok: "새로 만들기") else { return }
        await act("새 링크를 만들었어요. 복사해서 다시 보내 주세요", "새로 만들지 못했어요") { try await AdAPI.patch("/planner-sales/partners/\(FTRoutes.escape(p.id))", ["rotateToken": true]) }
    }
    func unlink(_ p: DealPlanner) async {
        await act("배정을 풀었어요", "배정을 풀지 못했어요") { try await AdAPI.post("/planner-sales/planners/\(FTRoutes.escape(p.id))/unlink") }
    }
    func assign(user: String, name: String, to p: DealPartner) async {
        await act("\(name)님을 \(p.name) 플래너로 배정했어요", "배정하지 못했어요") {
            try await AdAPI.post("/planner-sales/users/\(FTRoutes.escape(user))/assign", ["partnerId": p.id, "setRole": false])
        }
    }
}

/// 플래너 업체 — 업체 → 소속 플래너 · 가격 · 쓰기 · 관리자 링크
///   주소: ?p=업체(new 면 새로 만들기) · ?open=플래너
struct PartnersPage: View {
    @State private var desk = PartnersDesk()
    private let opening: String
    private let planner: String
    private let making: Bool
    @State private var asked = false
    @Environment(\.ftNav) private var nav
    @Environment(\.adWide) private var wide

    init(_ open: AdOpen) {
        making = open["p"] == "new"
        opening = making ? "" : open["p"]
        planner = open["open"]
    }

    var body: some View {
        if AdLook.desk { DeskPartners(partner: making ? "new" : opening, planner: planner) } else { phone }
    }
    @ViewBuilder private var phone: some View {
        let list = desk.list
        AdListPage("플래너 업체", list: list, key: "업체",
                   fetch: { page, _ in page == 1 ? try await PartnersDesk.fetch() : AdPart(rows: [], total: 0) },
                   unit: "곳", open: opening, items: [FTBarItem("partner-add", .symbol("plus"), "업체 추가하기") { make() }], empty: "플래너 업체가 없어요") { p in
            DealCell(p.label, right: AdText.won(p.tally.net), lines: ["플래너 \(p.linked.count)명 · 수수료 \(p.rate)%", "이 달 결제 \(p.tally.paid.comma)건 · 업체 수수료 \(AdText.won(p.tally.commission))"]) { EmptyView() }
                .opacity(p.active ? 1 : 0.5)
        } detail: { id in PartnerDetail(id: id, desk: desk, opening: id == opening ? planner : "") }
        .dealReset(list.loaded && list.rows.isEmpty ? DealReset(text: "제휴 업체를 먼저 만들어 주세요", button: "업체 추가하기") { make() } : nil)
        .onAppear { if making, !asked { asked = true; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { make() } } }
    }

    private func make() {
        FTDialog.present(large: true) { _ in
            PartnerForm(partner: nil, planner: nil, desk: desk) { id in
                guard !wide, !id.isEmpty else { return }
                nav.push("/admin/detail/\(FTRoutes.escape(id))", seed: AdDetailSeed(view: AnyView(PartnerDetail(id: id, desk: desk))))
            }
        }
    }
}

/// 업체 하나
struct PartnerDetail: View {
    let id: String
    let desk: PartnersDesk
    var opening = ""
    @Environment(\.ftNav) private var nav
    @State private var opened = false

    var body: some View {
        let p = desk.list[id]
        AdDetail("플래너 업체", menu: p.map { p in [FTMenuItem("판매 보기", symbol: "chart.bar") { nav.push("/admin/planner-sales?partner=\(DealText.q(p.id))") },
                                               FTMenuItem("업체 관리자 링크 보내기", symbol: "square.and.arrow.up") { nav.share(path: "/partner/\(p.token)") }] } ?? []) {
            if let p { content(p) } else if desk.list.loaded { FTEmpty("이 업체를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let p {
                FTButton("이름 · 가격 고치기", .secondary) { FTDialog.present(large: true) { _ in PartnerForm(partner: p, planner: p.linked.first?.name, desk: desk) } }
                FTButton("플래너 추가") { add(p) }
            }
        }
        .onChange(of: desk.list.loaded, initial: true) { _, on in
            guard on, !opened, !opening.isEmpty, let p = desk.list[id], let pl = p.shown.first(where: { $0.id == opening }) else { return }
            opened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { open(pl, p) }
        }
    }
    private func add(_ p: DealPartner) { FTDialog.present(large: true) { _ in PlannerAdd(partner: p, desk: desk) } }
    private func open(_ pl: DealPlanner, _ p: DealPartner) {
        nav.push("/admin/detail/\(FTRoutes.escape(pl.id))", seed: AdDetailSeed(view: AnyView(PartnerPlannerDetail(id: pl.id, partnerId: p.id, desk: desk))))
    }

    @ViewBuilder private func content(_ p: DealPartner) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(p.name).ft(24, .bold, .ftInk)
                Text("업체 수수료 \(p.rate)%").ft(14, .medium, .ftSub)
            }
            Spacer(minLength: 8)
            AdTag(p.active ? "쓰는 중" : "쉬는 중", p.active ? .green : .gray).padding(.top, 5)
        }
        AdStats([
            AdStat("플래너", p.linked.count, unit: "명"), AdStat("이 달 결제", p.tally.paid, unit: "건"),
            AdStat("이 달 판매", p.tally.net, unit: "원"), AdStat("업체 수수료", p.tally.commission, unit: "원", tone: .ftBlueDeep),
        ], columns: 2)
        AdSec("소속 플래너", count: "\(p.shown.count)명") {
            if p.shown.isEmpty {
                FTEmpty("아직 배정된 플래너가 없어요", "회원 관리에서 권한을 플래너로 바꿔도 배정돼요", button: "플래너 추가") { add(p) }.padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(p.shown) { pl in
                        row(pl, p)
                        if pl.id != p.shown.last?.id { Color.ftFill.frame(height: 1) }
                    }
                }
            }
        }
        AdSec("사회자 가격", help: "VAT 포함이에요. 플래너는 둘 중 하나를 고르고 금액은 못 바꿔요. 이미 쓴 견적서는 쓴 때 금액 그대로예요.") {
            PartnerPrices(products: p.products.map { ($0.name, $0.price) }, rate: p.rate)
        }
        AdSec("쓰기") {
            DealSwitch("이 업체 쓰기", help: "끄면 소속 플래너가 견적서를 새로 못 써요. 쓴 견적서는 그대로예요.", on: p.active, busy: desk.busy) { on in Task { await desk.use(p, on) } }
        }
        AdSec("업체 관리자 링크", help: "플래너별 판매와 수수료를 읽기만 하는 링크예요. 업체 담당자에게 직접 보내 주세요.") {
            HStack(spacing: 8) {
                FTPill(title: "링크 복사하기", height: 40) { DealText.copy("https://freetiful.com/partner/\(p.token)", "업체 관리자 링크를 복사했어요") }
                FTPill(title: "새 링크 만들기", fg: .ftInk3, bg: .ftFill, height: 40) { Task { await desk.renewLink(p) } }.disabled(desk.busy)
            }
        }
    }

    private func row(_ pl: DealPlanner, _ p: DealPartner) -> some View {
        HStack(spacing: 12) {
            Button { open(pl, p) } label: {
                AdRow(pl.name, tags: pl.user.map { [AdTag(pl.roleName ?? "", $0.role == "planner" ? .green : .gray)] } ?? [],
                      lines: [pl.user.map { $0.email ?? "이메일 없음" } ?? "배정이 풀려 기록만 남았어요", pl.phone.map { AdText.phone($0) }],
                      right: AdText.won(pl.tally.net), rightSub: "\(pl.tally.paid.comma)건", off: pl.user == nil || !pl.active)
                    .padding(.vertical, 13).contentShape(Rectangle())
            }
            .buttonStyle(FTRowPress())
            if pl.user != nil {
                Toggle("\(pl.name) 사용", isOn: Binding(get: { pl.active }, set: { on in Task { await desk.use(pl, on) } })).labelsHidden().tint(.ftBlue).disabled(desk.busy)
            }
        }
    }
}

/// 이름 + ⓘ + 시스템 스위치
struct DealSwitch: View {
    let title: String
    let help: String
    let on: Bool
    var busy = false
    let change: (Bool) -> Void
    init(_ title: String, help: String, on: Bool, busy: Bool = false, _ change: @escaping (Bool) -> Void) { self.title = title; self.help = help; self.on = on; self.busy = busy; self.change = change }
    var body: some View {
        if AdLook.desk { DASwitchRow(title, help: help, on: on, enabled: !busy, change) } else { phone }
    }
    private var phone: some View {
        HStack(spacing: 6) {
            Text(title).ft(16, .medium, .ftInk2)
            AdHelp(help)
            Spacer(minLength: 8)
            Toggle(title, isOn: Binding(get: { on }, set: { next in FTHaptic.select(); change(next) })).labelsHidden().tint(.ftBlue).disabled(busy)
        }
        .frame(minHeight: 44)
    }
}

/// 상품마다 가격과 업체 몫
struct PartnerPrices: View {
    let products: [(name: String, price: Int)]
    let rate: Int
    static func share(_ price: Int, _ rate: Int) -> Int { Int((Double(price * rate) / 100).rounded()) }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(products.enumerated()), id: \.offset) { _, x in
                HStack(alignment: .firstTextBaseline) {
                    Text(x.name.replacingOccurrences(of: " 사회자", with: "") + " 1건").ft(15, .medium, .ftSub)
                    Spacer(minLength: 8)
                    Text(AdText.won(x.price)).ft(16, .semibold, .ftInk).contentTransition(.numericText())
                    Text("업체 \(AdText.won(Self.share(x.price, rate)))").ft(14, .medium, .ftBlueDeep).contentTransition(.numericText())
                }
                .monospacedDigit().padding(.vertical, 8)
            }
        }
        .animation(.ftSnappy, value: products.map(\.price) + [rate])
    }
}

/// 소속 플래너 한 사람
struct PartnerPlannerDetail: View {
    let id: String
    let partnerId: String
    let desk: PartnersDesk
    @Environment(\.ftNav) private var nav

    var body: some View {
        let pl = desk.planner(id, in: partnerId)
        AdDetail("플래너") {
            if let pl {
                AdPersonHero(name: pl.name, sub: "\(pl.partnerName) 플래너", tags: [pl.user == nil ? AdTag("배정 풀림") : AdTag(pl.active ? "쓰는 중" : "꺼 둠", pl.active ? .green : .gray)])
                AdSec("계정") {
                    AdInfo([.init("회원 이름", pl.user?.name ?? "이어진 계정이 없어요"), .init("권한", pl.roleName), .init("이메일", pl.user?.email), .phone("연락처", pl.phone), .init("배정한 날", AdText.day(pl.createdAt))])
                }
                AdSec("이 달 판매") {
                    AdInfo([.init("보낸 견적서", "\(pl.tally.sent.comma)건"), .init("결제", "\(pl.tally.paid.comma)건 · \(AdText.won(pl.tally.sales))"),
                            .init("환불", pl.tally.refunds > 0 ? AdText.won(pl.tally.refunds) : nil), .won("업체 수수료", pl.tally.commission)])
                }
                if pl.user != nil {
                    AdSec("관리") {
                        VStack(alignment: .leading, spacing: 10) {
                            DealSwitch("견적서 쓰기", help: "끄면 이 플래너만 견적서를 새로 못 써요.", on: pl.active, busy: desk.busy) { on in Task { await desk.use(pl, on) } }
                            FTPill(title: "배정 풀기", height: 40) { Task { await unlink(pl) } }.disabled(desk.busy)
                        }
                    }
                }
            } else { FTEmpty("이 플래너를 찾지 못했어요").frame(minHeight: 280) }
        } foot: {
            if let pl {
                if let user = pl.user { FTButton("회원 보기", .secondary) { nav.push("/admin/users?open=\(DealText.q(user.id))") } }
                FTButton("판매 보기") { nav.push("/admin/planner-sales?tab=orders&partner=\(DealText.q(partnerId))&planner=\(DealText.q(pl.id))") }
            }
        }
    }
    private func unlink(_ pl: DealPlanner) async {
        guard await FTDialog.ask("\(pl.name)님 플래너 배정을 풀까요?", "플래너 권한이면 일반 회원으로 돌아가고 견적서 화면을 못 써요. 쓴 견적서와 판매 기록은 그대로예요.", ok: "배정 풀기") else { return }
        nav.pop()
        await desk.unlink(pl)
    }
}
