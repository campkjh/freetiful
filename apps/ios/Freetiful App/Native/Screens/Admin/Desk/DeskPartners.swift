import SwiftUI

/// 플래너 업체(맥) — 왼쪽 [업체 · 이름과 수수료 · 가격 · 쓰기 · 링크] | 소속 플래너 표 | 플래너 화면 미리보기.
/// 웹 _components/plannerPartnersAdmin.tsx 와 같은 배치. 값을 바꾸면 머리에 [되돌리기 · 저장하기]가 뜬다
struct DeskPartners: View {
    private struct Draft: Equatable { var name = "", rate = "30", prices: [String] = [] }
    private static let new = "new"
    private static let base = [DealPartner.Product(id: "standard", name: "스탠다드 사회자", price: 350_000), .init(id: "premium", name: "프리미엄 사회자", price: 450_000)]

    @State private var desk = PartnersDesk()
    @State private var rows = AdList<DealPlanner>()
    @State private var pick: String
    @State private var draft = Draft()
    @State private var saved = Draft()
    @State private var saving = false
    private let opening: String
    @Environment(\.ftNav) private var nav

    init(partner: String, planner: String) { _pick = State(initialValue: partner); opening = planner }

    private var making: Bool { pick == Self.new }
    private var partners: [DealPartner] { desk.list.rows }
    private var p: DealPartner? { making ? nil : desk.list[pick] ?? partners.first }
    private var products: [DealPartner.Product] { p?.products ?? Self.base }
    private var clean: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dirty: Bool { draft != saved }
    private var ready: Bool { !clean.isEmpty && !draft.rate.isEmpty && draft.prices.allSatisfy { (Int($0) ?? 0) > 0 } }
    private var shape: [(name: String, price: Int)] { products.enumerated().map { ($0.element.name, draft.prices.indices.contains($0.offset) ? Int(draft.prices[$0.offset]) ?? 0 : $0.element.price) } }

    var body: some View {
        let partner = p?.id ?? pick
        AdListPage("플래너 업체", list: rows, key: "\(partner)|\(desk.stamp)", fetch: { page, _ in try await load(page) }, unit: "명", open: opening,
                   items: dirty ? [FTBarItem("undo", .text("되돌리기"), "되돌리기", enabled: !saving) { withAnimation(DA.ease) { draft = saved } },
                                   FTBarItem("save", .text(making ? "만들기" : "저장하기"), making ? "만들기" : "저장하기", enabled: ready && !saving, strong: true) { Task { await save() } }] : [],
                   empty: "아직 배정된 플래너가 없어요", blank: blank, cols: cols) {
            controls
        } summary: {
            if let p {
                AdStats([AdStat("플래너", p.linked.count, unit: "명"), AdStat("이 달 결제", p.tally.paid, unit: "건"), AdStat("이 달 판매", p.tally.net, unit: "원"), AdStat("업체 수수료", p.tally.commission, unit: "원", tone: .ftBlueDeep)])
            }
        } row: { DA1($0.name) } detail: { id in PartnerPlannerDetail(id: id, partnerId: partner, desk: desk) }
        .dim { $0.user == nil || !$0.active }
        .desk(rail: "업체 · 가격", hidesCount: true, aside: p != nil || making ? AnyView(phone) : nil, head: making ? nil : AnyView(head))
        .onChange(of: p?.id, initial: true) { _, _ in reset() }
        .onChange(of: desk.stamp) { _, _ in if !dirty || saving { reset() } }
        .onChange(of: rows.loaded) { _, _ in reset() }
    }

    private var head: some View {
        HStack { Text("소속 플래너").ft(16, .semibold, DA.ink); Spacer(); if let p { DAButton("플래너 추가", icon: "plus", .blue) { FTDialog.present(large: true) { _ in PlannerAdd(partner: p, desk: desk) } } } }
    }
    private var blank: FTEmpty? {
        if making { return FTEmpty("업체를 만들면 플래너를 배정할 수 있어요", "왼쪽에 이름과 수수료를 적고 [만들기]를 눌러 주세요.\n플래너는 앱 하단 플래너 탭에서 견적서를 써요.") }
        guard p != nil else { return FTEmpty("플래너 업체가 없어요", "제휴 업체를 먼저 만들어 주세요", button: "업체 추가하기") { go(Self.new) } }
        return FTEmpty("아직 배정된 플래너가 없어요", "회원 관리에서 권한을 플래너로 바꿔도 배정돼요")
    }
    private var cols: [AdCol<DealPlanner>] {
        [
            AdCol("name", "플래너") { DATwo($0.name, $0.user.map { $0.email ?? "이메일 없음" } ?? "배정이 풀려 기록만 남았어요", bold: true) },
            AdCol("phone", "연락처", .px(128), p: 3) { DATel($0.phone) },
            AdCol("role", "권한", .px(88), p: 2) { pl in if let user = pl.user { AdTag(pl.roleName ?? "", user.role == "planner" ? .green : .gray) } else { DA1("—") } },
            AdCol("net", "이 달 결제", .px(114), align: .trailing) { DATwo(AdText.won($0.tally.net), "\($0.tally.paid.comma)건", bold: true, align: .trailing) },
            AdCol("use", "사용", .px(66), align: .trailing) { pl in if pl.user != nil { DASwitch("\(pl.name) 사용", pl.active, enabled: !desk.busy) { on in Task { await desk.use(pl, on) } } } },
        ]
    }

    // MARK: 왼쪽

    private var controls: some View {
        DeskPartnerRail(name: making ? "새 업체" : p?.name ?? "업체") {
            DAGroup("업체") {
                VStack(spacing: 6) {
                    if !desk.list.loaded { FTSkeleton(nil, 36, radius: 10) }
                    ForEach(partners) { x in DAPickRow(title: x.label, count: "\(x.linked.count)명", on: x.id == p?.id) { go(x.id) } }
                    if making { DAPickRow(title: clean.isEmpty ? "새 업체" : clean, on: true) {} } else if desk.list.loaded { DAWide("업체 추가하기", icon: "plus") { go(Self.new) } }
                }
            }
            if p != nil || making {
                DAGroup("이름과 수수료", help: "수수료는 결제 금액에서 업체가 가져가는 몫이에요.") {
                    DABoxed {
                        DAField("업체 이름", required: true) { DAInput("예) 예시플랜 웨딩", Binding(get: { draft.name }, set: { draft.name = String($0.prefix(40)) })) }
                        DAField("업체 수수료", required: true) { DAInput("30", Binding(get: { draft.rate }, set: { let d = $0.filter(\.isNumber); draft.rate = d.isEmpty ? "" : "\(min(90, Int(d.prefix(3)) ?? 0))" }), unit: "%") }
                    }
                }
                DAGroup("사회자 가격", help: making ? "새 업체는 이 가격으로 만들어져요. 만든 뒤에 고칠 수 있어요." : "VAT 포함이에요. 플래너는 둘 중 하나를 고르고 금액은 못 바꿔요. 이미 쓴 견적서는 쓴 때 금액 그대로예요.") {
                    DABoxed {
                        ForEach(Array(products.enumerated()), id: \.element.id) { i, x in
                            DAField(x.name) { DAInput("0", won(i), unit: "원", bad: draft.prices.indices.contains(i) && (Int(draft.prices[i]) ?? 0) == 0, enabled: !making) }
                        }
                    }
                }
            }
            if let p {
                DAGroup("쓰기") {
                    HStack(spacing: 4) {
                        Text("이 업체 쓰기").ft(14, .medium, DA.text); AdHelp("끄면 소속 플래너가 견적서를 새로 못 써요. 쓴 견적서는 그대로예요."); Spacer()
                        DASwitch("\(p.name) 쓰기", p.active, enabled: !desk.busy) { on in Task { await desk.use(p, on) } }
                    }
                    .frame(minHeight: 36)
                }
                DAGroup("업체 관리자 링크", help: "플래너별 판매와 수수료를 읽기만 하는 링크예요. 업체 담당자에게 직접 보내 주세요.") {
                    VStack(spacing: 6) {
                        DAWide("링크 복사하기") { DealText.copy("https://freetiful.com/partner/\(p.token)", "업체 관리자 링크를 복사했어요") }
                        DAWide("새 링크 만들기") { Task { await desk.renewLink(p) } }.disabled(desk.busy)
                    }
                }
            }
        }
    }
    private func won(_ i: Int) -> Binding<String> {
        Binding(get: { draft.prices.indices.contains(i) ? (Int(draft.prices[i]).map { $0.comma } ?? "") : "" },
                set: { if draft.prices.indices.contains(i) { draft.prices[i] = String($0.filter(\.isNumber).prefix(9)) } })
    }

    // MARK: 오른쪽

    private var phone: some View {
        VStack(spacing: 16) {
            DAPhone("플래너 화면 미리보기", height: 505, back: Color(ft: 0xF4F6FA)) { PartnerPreview(partner: clean, planner: p?.linked.first?.name, products: shape, bare: true) }
            VStack(spacing: 0) {
                ForEach(Array(shape.enumerated()), id: \.offset) { _, x in
                    HStack {
                        Text(x.name.replacingOccurrences(of: " 사회자", with: "") + " 1건").ft(14, .regular, DA.mute); Spacer()
                        Text("업체 " + AdText.won(PartnerPrices.share(x.price, Int(draft.rate) ?? 0))).ft(14, .medium, DA.ink).monospacedDigit().contentTransition(.numericText())
                    }
                    .frame(minHeight: 30)
                }
            }
            .padding(.horizontal, 6)
        }
    }

    // MARK: 일

    private final class Caught { var error: Error? }
    private func load(_ page: Int) async throws -> AdPart<DealPlanner> {
        guard page == 1 else { return AdPart(rows: [], total: 0) }
        // 방금 desk 가 다시 받았으면 그 값을 쓴다
        if desk.fresh { desk.fresh = false } else {
            let caught = Caught()
            await desk.list.reload { page, _ in
                guard page == 1 else { return AdPart(rows: [], total: 0) }
                do { return try await PartnersDesk.fetch() } catch { caught.error = error; throw error }
            }
            if let error = caught.error { throw error }
        }
        let all = p?.shown ?? []
        return AdPart(rows: all, total: all.count)
    }
    private func reset() {
        let next = making ? Draft(prices: Self.base.map { "\($0.price)" }) : p.map { Draft(name: $0.name, rate: "\($0.rate)", prices: $0.products.map { "\($0.price)" }) } ?? Draft()
        saved = next; draft = next
    }
    private func go(_ id: String) {
        guard id != pick, id != p?.id else { return }
        Task {
            if dirty, !(await FTDialog.ask("저장하지 않고 옮길까요?", "바꾼 내용이 사라져요.", ok: "옮기기", cancel: "계속 고치기")) { return }
            FTHaptic.select(); desk.fresh = desk.list.loaded
            withAnimation(DA.ease) { pick = id }
        }
    }
    private func save() async {
        guard ready, dirty, !saving else { return }
        saving = true
        defer { saving = false }
        let rate = Int(draft.rate) ?? 0
        if let p {
            let body: [String: Any] = ["name": clean, "commissionRate": rate, "products": shape.enumerated().map { ["key": products[$0.offset].id, "name": $0.element.name, "price": $0.element.price] as [String: Any] }]
            if await desk.act("저장했어요. 이미 쓴 견적서는 쓴 때 금액 그대로예요", "저장하지 못했어요", { try await AdAPI.patch("/planner-sales/partners/\(FTRoutes.escape(p.id))", body) }) != nil { reset() }
        } else if let j = await desk.act("\(clean) 업체를 만들었어요", "업체를 만들지 못했어요", { try await AdAPI.post("/planner-sales/partners", ["name": clean, "commissionRate": rate]) }) {
            pick = j.id.str; reset()
        }
    }
}

/// 조절 칸에서는 묶음 그대로, 막대에서는 업체 이름 칩 하나
private struct DeskPartnerRail<Content: View>: View {
    let name: String
    @ViewBuilder let content: () -> Content
    @Environment(\.adFilterLook) private var look
    var body: some View { if look == .rail { content() } else { DASetChip(name) } }
}

/// 이름표가 달린 휴대폰 틀 — 안은 읽기만. 375 폭으로 그려 통째로 줄인다(ad3-frame)
struct DAPhone<Content: View>: View {
    let label: String
    let height: CGFloat
    var back: Color = .white
    var width: CGFloat = 280
    /// 이름표 오른쪽(앱에 안 보여요 …)
    var tag: AdTag?
    let content: Content
    init(_ label: String = "미리보기", height: CGFloat, back: Color = .white, width: CGFloat = 280, tag: AdTag? = nil, @ViewBuilder content: () -> Content) { self.label = label; self.height = height; self.back = back; self.width = width; self.tag = tag; self.content = content() }
    var body: some View {
        let k = width / 375
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) { Text(label).ft(13, .medium, DA.sub); Spacer(minLength: 0); if let tag { tag.small() } }.padding(.horizontal, 10).frame(width: width, height: 42)
            ScrollView { content.frame(width: 375).environment(\.adWide, false) }
                .scrollIndicators(.never).frame(width: 375, height: height / k).background(back)
                .scaleEffect(k, anchor: .topLeading).frame(width: width, height: height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .padding(.horizontal, 11).padding(.bottom, 11)
        .background(Color(ft: 0xEFEFF2), in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(Color(ft: 0xE9E9EE), lineWidth: 1).allowsHitTesting(false) }
        .shadow(color: Color(ft: 0x14183C).opacity(0.10), radius: 35, y: 24)
    }
}
