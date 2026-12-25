import Observation
import SwiftUI

// 플래너(업체 플래너 계정) — 견적서 · 고객. 웹 lib/api/sales.api · components/sales/salesUi 와 같은 값 · 같은 말

enum PlannerTone {
    case gray, orange, blue, green, red
    var fg: Color {
        switch self {
        case .gray: Color(ft: 0x6B7684)
        case .orange: Color(ft: 0xE8710A)
        case .blue: Color(ft: 0x1B64DA)
        case .green: Color(ft: 0x0E9F5A)
        case .red: Color(ft: 0xE42939)
        }
    }
    var bg: Color {
        switch self {
        case .gray: .ftFill
        case .orange: Color(ft: 0xFFF3E0)
        case .blue: .ftBlueSoft
        case .green: Color(ft: 0xE5F8EE)
        case .red: Color(ft: 0xFFEEEE)
        }
    }
}

struct PlannerProduct: Identifiable, Equatable {
    let id: String
    let name: String
    let price: Int
    var isPremium: Bool { name.contains("프리미엄") }
}

struct PlannerOrder: Identifiable, Equatable {
    let id: String
    let product: String
    let amount: Int
    let customer: String
    let customerId: String?
    let day: String?
    let time: String?
    let venue: String
    let detail: String?
    var status: String
    let refund: Int
    let assign: String
    let pro: String?

    init(_ j: J) {
        id = j.code.str; product = j.productName.str; amount = j.amount.int; customer = j.customerName.str; customerId = j.customerId.text
        day = j.weddingDate.text; time = j.weddingTime.text; venue = j.venue.str; detail = j.detail.text
        status = j.status.str; refund = j.refundAmount.int; assign = j.assignStatus.str; pro = j.assignedProName.text
    }
    var isOpen: Bool { status == "sent" }
    var isPaid: Bool { status == "paid" || status == "refunded" }
    var badge: (text: String, tone: PlannerTone) { Self.badge(status, refund) }
    static func badge(_ status: String, _ refund: Int = 0) -> (text: String, tone: PlannerTone) {
        switch status {
        case "paid": refund > 0 ? ("부분 환불", .red) : ("결제 완료", .green)
        case "sent": ("결제 전", .orange)
        case "waiting_for_deposit": ("입금 대기", .orange)
        case "cancelled": ("취소", .gray)
        case "refunded": ("환불", .red)
        default: (status, .gray)
        }
    }
    /// '사회자 배정 전' · '사회자 확정 김○○'
    var assigned: String {
        let label = ["waiting": "사회자 배정 전", "assigned": "사회자 배정", "confirmed": "사회자 확정", "done": "본식 완료"][assign] ?? assign
        return [label, pro ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
    var path: String { "/pay/\(id)" }
    /// 고객에게 같이 보내는 글
    var message: String { "\(customer)님, 프리티풀 \(product) 견적서예요(\(amount.won)). 링크에서 확인하고 결제할 수 있어요." }
}

struct PlannerCustomer: Identifiable, Equatable {
    enum Stage: String, CaseIterable, Identifiable {
        case lead, quoted, paid, done, lost
        var id: String { rawValue }
        var label: String { ["lead": "상담 중", "quoted": "결제 전", "paid": "결제 완료", "done": "예식 끝", "lost": "보류"][rawValue] ?? "" }
        var tone: PlannerTone {
            switch self {
            case .lead: .blue
            case .quoted: .orange
            case .paid: .green
            case .done, .lost: .gray
            }
        }
    }
    let id: String
    let name: String
    let phone: String?
    let day: String?
    let time: String?
    let venue: String?
    let memo: String?
    let stage: Stage
    let quotes: Int
    let lastQuote: String?

    init(_ j: J) {
        id = j.id.str; name = j.name.str; phone = j.phone.text; day = j.weddingDate.text; time = j.weddingTime.text
        venue = j.venue.text; memo = j.memo.text; stage = Stage(rawValue: j.stage.str) ?? .lead; quotes = j.quoteCount.int
        let q = j.lastQuote
        lastQuote = q.isObject ? "\(q.productName.str) · \(q.amount.int.won) · \(PlannerOrder.badge(q.status.str).text)" + (q.assignedProName.text.map { " · \($0) 사회자" } ?? "") : nil
    }
    /// 예식까지 며칠 — 예식이 끝난 고객은 안 적는다
    var dday: String? {
        guard stage != .done, let day, let date = PlannerDate.day(day) else { return nil }
        let c = FTDate.calendar, diff = c.dateComponents([.day], from: c.startOfDay(for: Date()), to: date).day ?? 0
        return diff == 0 ? "D-DAY" : diff > 0 ? "D-\(diff)" : "예식 끝"
    }
}

/// 예식 날짜 · 시간 — 서버는 '2027-03-14' · '13:30' 글자로 주고받는다
enum PlannerDate {
    static func day(_ value: String?) -> Date? { value.flatMap { $0.count >= 10 ? FTDate.parse($0.prefix(10) + "T00:00:00+09:00") : nil } }
    static func clock(_ value: String?) -> Date? {
        let p = (value ?? "").split(separator: ":").compactMap { Int($0) }
        return p.count >= 2 ? FTDate.calendar.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) : nil
    }
    /// '2027년 3월 14일 (일) 오후 1시 30분'
    static func text(_ day: String?, _ time: String?, year: Bool = true) -> String {
        let d = Self.day(day).map { FTDate.text($0, year ? "yyyy년 M월 d일 (E)" : "M월 d일 (E)") } ?? ""
        let t = clock(time).map { FTDate.text($0, FTDate.calendar.component(.minute, from: $0) == 0 ? "a h시" : "a h시 m분") } ?? ""
        return [d, t].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

struct PlannerHome {
    let planner: String
    let partner: String
    let products: [PlannerProduct]
    let sent: Int
    let paid: Int
    let net: Int
    var orders: [PlannerOrder]
    var customers: [PlannerCustomer]
    init(_ j: J) {
        planner = j.planner.name.str; partner = j.partner.name.str
        products = j.products.arr.map { PlannerProduct(id: $0.key.str, name: $0.name.str, price: $0.price.int) }
        sent = j.summary.sent.int; paid = j.summary.paidCount.int; net = j.summary.net.int
        orders = j.orders.arr.map(PlannerOrder.init); customers = j.customers.arr.map(PlannerCustomer.init)
    }
}

/// 견적서 쓰는 칸들(칸을 옮겨 다녀도 쓰던 것이 남는다)
struct PlannerForm: Equatable {
    var product = ""
    var customerId = ""
    var name = ""
    var phone = ""
    var day: Date?
    var time: Date?
    var venue = ""
    var detail = ""
}

enum PlannerTab: String, CaseIterable, Identifiable {
    case quote, customers, quotes
    var id: String { rawValue }
    var label: String { ["quote": "견적서 작성", "customers": "고객 관리", "quotes": "보낸 견적서"][rawValue] ?? "" }
}

@MainActor
@Observable
final class PlannerStore {
    var tab = PlannerTab.quote
    private(set) var home: PlannerHome?
    private(set) var error: String?
    /// 업체 배정이 안 된 계정(서버가 403)
    private(set) var notPlanner = false
    private(set) var busy = false
    var form = PlannerForm()
    /// 방금 만든 견적서 — 작성 칸에 완료 화면을 보인다
    var made: PlannerOrder?
    @ObservationIgnored private var loadedAt: Date?
    private static let key = "planner.home.v1", api = "/planner-sales/me"

    init() {
        if let hit = FTCache.shared.read(Self.key, user: true) { home = PlannerHome(hit.j) }
        pickOnly()
    }
    /// `loud` = 손으로 새로고침 · 다시 시도(저절로 받는 것은 실패해도 조용히)
    func load(force: Bool = false, loud: Bool = false) async {
        if !force, home != nil, let loadedAt, Date().timeIntervalSince(loadedAt) < 15 { return }
        if loud, home == nil { error = nil }
        do {
            let j = try await FTAPI.get(Self.api, fresh: true)
            FTCache.shared.write(Self.key, j, user: true)
            home = PlannerHome(j)
            error = nil; notPlanner = false; loadedAt = Date()
            pickOnly()
        } catch {
            guard let text = error.ftMessage else { return }
            notPlanner = (error as? FTAPI.Failure)?.status == 403
            if notPlanner { home = nil; FTCache.shared.remove(Self.key, user: true) }
            self.error = text
            if loud, home != nil { FTToast.show(text, error: true) }
        }
    }
    /// 등급이 하나뿐이면 미리 골라 둔다
    private func pickOnly() { if form.product.isEmpty, let list = home?.products, list.count == 1 { form.product = list[0].id } }

    var product: PlannerProduct? { home?.products.first { $0.id == form.product } }
    var picked: PlannerCustomer? { form.customerId.isEmpty ? nil : customer(form.customerId) }
    func customer(_ id: String) -> PlannerCustomer? { home?.customers.first { $0.id == id } }

    /// 이 고객으로 견적서 쓰기 — 고객 칸을 채운다
    func fill(_ c: PlannerCustomer) {
        form.customerId = c.id; form.name = c.name; form.phone = c.phone.map(FTPhone.pretty) ?? ""
        form.day = PlannerDate.day(c.day); form.time = PlannerDate.clock(c.time); form.venue = c.venue ?? ""
        made = nil
    }
    /// 고객 카드 · 시트에서 — 채우고 작성 칸으로
    func write(for c: PlannerCustomer) { fill(c); withAnimation(.ftSnappy) { tab = .quote } }
    func clearCustomer() {
        form.customerId = ""; form.name = ""; form.phone = ""; form.day = nil; form.time = nil; form.venue = ""
    }

    /// 견적서 만들기 — 빠진 칸이 있으면 그 말을 돌려준다
    func create() async -> String? {
        guard !busy else { return nil }
        let name = form.name.trimmingCharacters(in: .whitespaces), venue = form.venue.trimmingCharacters(in: .whitespaces)
        guard let product else { return "스탠다드 · 프리미엄 중에 골라 주세요" }
        guard name.count >= 2 else { return "고객 이름을 적어 주세요" }
        guard let day = form.day else { return "예식 날짜를 골라 주세요" }
        guard !venue.isEmpty else { return "예식장을 적어 주세요" }
        busy = true
        defer { busy = false }
        var body: [String: Any] = ["productKey": product.id, "customerName": name, "weddingDate": FTDate.text(day, "yyyy-MM-dd"), "venue": venue]
        if !form.customerId.isEmpty { body["customerId"] = form.customerId }
        if !form.phone.isEmpty { body["customerPhone"] = form.phone }
        if let time = form.time { body["weddingTime"] = FTDate.text(time, "HH:mm") }
        let detail = form.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detail.isEmpty { body["detail"] = detail }
        do {
            made = PlannerOrder(try await FTAPI.post(Self.api + "/bills", body))
            form = PlannerForm()
            pickOnly()
            FTHaptic.success()
            Task { await load(force: true) }
            return nil
        } catch { return message(error, "견적서를 만들지 못했어요") }
    }

    /// 먼저 '취소' 로 바꿔 보이고, 안 되면 되돌린다
    func cancel(_ o: PlannerOrder) async {
        mark(o.id, "cancelled")
        do {
            try await FTAPI.post(Self.api + "/bills/\(o.id)/cancel")
            FTToast.show("견적서를 취소했어요")
            await load(force: true)
        } catch {
            mark(o.id, o.status)
            if let text = message(error, "취소하지 못했어요") { FTToast.show(text, error: true) }
        }
    }
    private func mark(_ id: String, _ status: String) {
        guard let i = home?.orders.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.ftSnappy) { home?.orders[i].status = status }
    }

    /// 고객 추가 · 고치기 — 저장된 고객 번호(실패하면 nil)
    func save(_ body: [String: Any], id: String? = nil) async -> String? {
        do {
            let j = id == nil ? try await FTAPI.post(Self.api + "/customers", body) : try await FTAPI.patch(Self.api + "/customers/\(id!)", body)
            FTToast.show(id == nil ? "고객을 추가했어요" : "고객 정보를 고쳤어요")
            await load(force: true)
            return id ?? j.id.text
        } catch {
            if let text = message(error, "저장하지 못했어요") { FTToast.show(text, error: true) }
            return nil
        }
    }
    func remove(_ c: PlannerCustomer) async {
        let before = home?.customers ?? []
        withAnimation(.ftSnappy) { home?.customers.removeAll { $0.id == c.id } }
        do {
            try await FTAPI.delete(Self.api + "/customers/\(c.id)")
            FTToast.show("고객을 지웠어요")
            if form.customerId == c.id { form.customerId = "" }
            await load(force: true)
        } catch {
            withAnimation(.ftSnappy) { home?.customers = before }
            if let text = message(error, "지우지 못했어요") { FTToast.show(text, error: true) }
        }
    }
    private func message(_ error: Error, _ fallback: String) -> String? {
        guard error.ftMessage != nil else { return nil }
        guard let e = error as? FTAPI.Failure, !e.isOffline, e.body.message.exists else { return fallback }
        return e.message.components(separatedBy: "\n").first
    }
}
