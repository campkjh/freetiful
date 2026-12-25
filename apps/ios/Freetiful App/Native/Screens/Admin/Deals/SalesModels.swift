import SwiftUI

// 플래너 판매 · 플래너 업체가 함께 읽는 것 — /admin/planner-sales/*. 달 합계는 서버가 센 값 그대로 쓴다

/// 한 달 합계(플래너 · 업체 · 전체가 같은 모양)
struct DealTally {
    let sent: Int, paid: Int, sales: Int, refunds: Int, net: Int, commission: Int, freetiful: Int
    init(_ j: J) {
        sent = j.sent.int; paid = j.paidCount.int; sales = j["sales"].int; refunds = j.refunds.int; net = j.net.int; commission = j.commission.int; freetiful = j.freetiful.int
    }
}

struct DealPlanner: Identifiable {
    struct User { let id: String; let name: String; let email: String?; let phone: String?; let role: String }
    let id: String
    let name: String
    let phone: String?
    let active: Bool
    let createdAt: Date?
    let user: User?
    let tally: DealTally
    let partnerId: String
    let partnerName: String

    init?(_ j: J, partner: (id: String, name: String)) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.name.str; active = j.isActive.bool; createdAt = j.createdAt.date; tally = DealTally(j.tally)
        let u = j.user
        user = u.id.text.map { User(id: $0, name: u.name.str, email: u.email.text, phone: u.phone.text, role: u.role.str) }
        phone = u.phone.text ?? j.phone.text
        partnerId = partner.id; partnerName = partner.name
    }
    /// 배정은 풀렸지만 판매 기록이 남은 플래너
    var loose: Bool { user == nil && (tally.sent > 0 || tally.paid > 0) }
    var roleName: String? { user.map { Self.roles[$0.role] ?? $0.role } }
    static let roles = ["general": "고객", "user": "고객", "pro": "사회자", "business": "비즈", "admin": "관리자", "planner": "플래너"]
}

struct DealPartner: Identifiable {
    struct Product: Identifiable, Equatable { let id: String; let name: String; var price: Int }
    let id: String
    let name: String
    let rate: Int
    let active: Bool
    let token: String
    let products: [Product]
    let tally: DealTally
    let planners: [DealPlanner]

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        let name = j.name.str
        self.id = id; self.name = name; rate = j.commissionRate.int; active = j.isActive.bool; token = j.accessToken.str; tally = DealTally(j.tally)
        products = j.products.arr.compactMap { p in p.key.text.map { Product(id: $0, name: p.name.str, price: p.price.int) } }
        planners = j.planners.arr.compactMap { DealPlanner($0, partner: (id, name)) }
    }
    var label: String { active ? name : "\(name) (쉬는 중)" }
    var linked: [DealPlanner] { planners.filter { $0.user != nil } }
    /// 화면에 보이는 플래너 — 이어진 사람 먼저, 기록만 남은 사람은 뒤에
    var shown: [DealPlanner] { linked + planners.filter(\.loose) }
}

/// 견적서 한 장
struct DealOrder: Identifiable {
    let id: String
    let code: String
    let partnerId: String, plannerId: String, partnerName: String, plannerName: String
    let product: String
    let amount: Int
    let customer: String
    let phone: String?
    let day: String?
    let time: String?
    let venue: String?
    let detail: String?
    let depositor: String?
    let status: String
    let method: String?
    let paidAt: Date?
    let refunded: Int
    let refundedAt: Date?
    let refundReason: String?
    let rate: Int
    let commission: Int
    let toss: Bool
    let assign: String
    let proId: String?
    let proName: String?
    let note: String
    let createdAt: Date?

    init?(_ j: J) {
        guard let id = j.id.text, j.code.exists else { return nil }
        self.id = id; code = j.code.str; partnerId = j.partnerId.str; plannerId = j.plannerId.str; partnerName = j.partnerName.str; plannerName = j.plannerName.str
        product = j.productName.str; amount = j.amount.int; customer = j.customerName.str; phone = j.customerPhone.text
        day = j.weddingDate.text.map { String($0.prefix(10)) }; time = j.weddingTime.text; venue = j.venue.text; detail = j.detail.text ?? j.memo.text
        depositor = j.depositorName.text; status = j.status.str; method = j.payMethod.text; paidAt = j.paidAt.date
        refunded = j.refundAmount.int; refundedAt = j.refundedAt.date; refundReason = j.refundReason.text
        rate = j.commissionRate.int; commission = j.commission.int; toss = j.tossPaid.bool
        assign = j.assignStatus.text ?? "waiting"; proId = j.assignedProProfileId.text; proName = j.assignedProName.text; note = j.adminNote.str; createdAt = j.createdAt.date
    }

    static let statuses = [("all", "전체"), ("sent", "결제 전"), ("waiting_for_deposit", "입금 대기"), ("paid_all", "결제 완료"), ("refunded", "전액 환불"), ("cancelled", "취소")]
    static let steps = [("waiting", "배정 전"), ("assigned", "배정했어요"), ("confirmed", "고객이 확정했어요"), ("done", "본식을 마쳤어요")]

    var tag: AdTag {
        switch status {
        case "paid": refunded > 0 ? AdTag("부분 환불", .red) : AdTag("결제 완료", .green)
        case "sent": AdTag("결제 전", .orange)
        case "waiting_for_deposit": AdTag("입금 대기", .orange)
        case "refunded": AdTag("전액 환불", .red)
        case "cancelled": AdTag("취소")
        default: AdTag(status)
        }
    }
    var isPaid: Bool { status == "paid" || status == "refunded" }
    /// 업체 수수료 — 결제 전이면 예정 금액
    var cut: Int { Self.cut(commission: commission, paid: isPaid, amount: amount, rate: rate) }
    static func cut(commission: Int, paid: Bool, amount: Int, rate: Int) -> Int {
        commission != 0 ? commission : paid ? 0 : Int((Double(amount * rate) / 100).rounded())
    }
    var cutText: String { AdText.won(cut) + (isPaid ? "" : " 예정") }
    var assignTag: AdTag {
        switch assign { case "waiting": AdTag("배정 전", .orange); case "assigned": AdTag("배정", .blue); case "confirmed": AdTag("고객 확정", .blue); case "done": AdTag("본식 완료", .green); default: AdTag(assign) }
    }
    var dayText: String { day.flatMap(AdText.date).map(AdText.day) ?? "날짜 미정" }
    var payLink: String { "https://freetiful.com/pay/\(code)" }
}

/// 판매 화면 하나의 자료와 일 — 견적서를 바꾸면 목록과 달 합계를 함께 다시 받는다
@MainActor @Observable
final class SalesDesk {
    let orders = AdList<DealOrder>()
    private(set) var summary: DealTally?
    private(set) var partners: [DealPartner] = []
    private(set) var busy = false
    /// 거르기에서 빠진 뒤에도 열어 둔 상세가 읽을 값
    private var kept: [String: DealOrder] = [:]
    @ObservationIgnored private var month: String?
    /// 견적서가 바뀌면 바깥 화면도 다시 받게
    @ObservationIgnored var changed: (() async -> Void)?

    subscript(_ id: String) -> DealOrder? { orders[id] ?? kept[id] }
    var planners: [DealPlanner] { partners.flatMap(\.planners) }
    func partner(_ id: String) -> DealPartner? { partners.first { $0.id == id } }
    func planner(_ id: String) -> DealPlanner? { planners.first { $0.id == id } }

    func load(_ month: String?) async throws {
        self.month = month
        let j = try await DealText.ask("판매 현황을") { try await AdAPI.get("/planner-sales/overview", ["month": month]) }
        guard self.month == month else { return }
        summary = DealTally(j.summary); partners = j.partners.arr.compactMap(DealPartner.init)
    }

    static func fetchOrders(status: String = "all", partner: String = "", planner: String = "", month: String? = nil, search: String = "") async throws -> AdPart<DealOrder> {
        let ask: [String: Any?] = ["status": status == "all" ? nil : status, "partnerId": partner.isEmpty ? nil : partner, "plannerId": planner.isEmpty ? nil : planner,
                                                             "month": month, "search": search.isEmpty ? nil : search]
        let j = try await DealText.ask("견적서를") { try await AdAPI.get("/planner-sales/orders", ask) }
        let rows = j.orders.arr.compactMap(DealOrder.init)
        return AdPart(rows: rows, total: rows.count)
    }

    /// 처리 → 목록 · 달 합계 다시 받기. 됐으면 true
    @discardableResult
    func act(_ id: String, done: String? = nil, _ run: () async throws -> J) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let j = try await run()
            if let next = DealOrder(j) ?? DealOrder(j.order) ?? self[id] { kept[id] = next }
            async let rows: Void = orders.again()
            if summary != nil { try? await load(month) }
            await rows
            if orders[id] == nil, DealOrder(j) == nil, DealOrder(j.order) == nil, let old = kept[id],
               let fresh = try? await Self.fetchOrders(partner: old.partnerId, planner: old.plannerId, search: old.customer).rows.first(where: { $0.id == id }) { kept[id] = fresh }
            await changed?()
            DealUndo.shared.close()   // 앞 일의 '되돌리기' 띠는 다음 일을 하면 거둔다(새 띠는 이 뒤에 뜬다)
            if let done { FTHaptic.success(); FTToast.show(done) }
            return true
        } catch {
            FTHaptic.error(); FTToast.show(DealText.fail(error, "처리하지 못했어요"), error: true)
            return false
        }
    }
    func patch(_ o: DealOrder, _ body: [String: Any]) async throws -> J { try await AdAPI.patch("/planner-sales/orders/\(FTRoutes.escape(o.id))", body) }

    func cancel(_ o: DealOrder) async {
        guard await FTDialog.ask("\(o.customer)님 견적서를 취소할까요?", "고객이 결제 링크를 열면 취소된 견적서로 보이고, 판매에서도 빠져요.", ok: "견적서 취소", cancel: "닫기") else { return }
        if await act(o.id, { try await self.patch(o, ["status": "cancelled"]) }) {
            DealUndo.shared.show("\(o.customer)님 견적서를 취소했어요") { [weak self] in await self?.revive(o) }
        }
    }
    func revive(_ o: DealOrder) async { await act(o.id, done: "되살렸어요") { try await self.patch(o, ["status": "sent"]) } }
    func unpaid(_ o: DealOrder) async {
        guard await FTDialog.ask("결제 확인을 되돌릴까요?", "결제 전으로 돌아가고 판매에서 빠져요.", ok: "되돌리기") else { return }
        await act(o.id, done: "결제 전으로 되돌렸어요") { try await AdAPI.post("/planner-sales/orders/\(FTRoutes.escape(o.id))/unpaid") }
    }
    /// 사회자 배정 — 알림이 나가지 않으니 묻지 않고 바꾸고 되돌리기를 준다
    func assign(_ o: DealOrder, _ body: [String: Any], _ done: String) async {
        guard await act(o.id, { try await self.patch(o, body) }) else { return }
        let before: [String: Any] = o.proId.map { ["assignedProProfileId": $0, "assignStatus": o.assign] } ?? ["assignedProProfileId": "", "assignStatus": "waiting"]
        DealUndo.shared.show(done) { [weak self] in _ = await self?.act(o.id, done: "되돌렸어요") { try await self?.patch(o, before) ?? .null } }
    }
}
