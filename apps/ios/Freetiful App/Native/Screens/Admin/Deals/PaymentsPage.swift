import SwiftUI

/// 결제 한 건(GET /admin/payments)
struct AdPayment: Identifiable {
    let id: String
    let amount: Int
    let status: String
    let method: String?
    let customer: String?
    let pro: String?
    let phone: String?
    /// 입금일(환불 규정 기준일) — 가상계좌는 입금 확인 시각
    let paidAt: Date?
    let elapsed: Int
    let event: AdEvent
    let refund: J
    let refundAmount: Int?
    let refundReason: String?
    let refundedAt: Date?
    let settle: String?
    let settledAt: Date?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; amount = j.amount.int; status = j.status.str; method = j.method.text; customer = j.userName.text; pro = j.proName.text; phone = j.customerPhone.text
        let paid = j.paidAt.date ?? j.createdAt.date
        paidAt = paid
        elapsed = j.elapsedDays.i ?? paid.flatMap { AdText.days(from: AdText.ymd($0), to: AdText.ymd()) } ?? 0
        event = AdEvent(j.event); refund = j.refund; refundAmount = j.refundAmount.i; refundReason = j.refundReason.text; refundedAt = j.refundedAt.date
        settle = j.settlement.status.text; settledAt = j.settlement.settledAt.date
    }

    static let statuses = [("completed", "완료"), ("waiting_for_deposit", "입금 대기"), ("pending", "대기"), ("failed", "실패"), ("refunded", "환불"), ("escrowed", "보관"), ("settled", "정산됨")]
    var statusName: String { Self.statuses.first { $0.0 == status }?.1 ?? status }
    var tag: AdTag {
        let tone: AdTone = switch status { case "completed": .green; case "waiting_for_deposit", "pending": .orange; case "failed": .red; case "escrowed", "settled": .blue; default: .gray }
        return AdTag(statusName, tone)
    }
    var elapsedText: String { elapsed <= 0 ? "오늘" : "\(elapsed)일 지남" }
    var settleName: String? { settle.map { ["pending": "정산 대기", "settled": "정산 완료", "cancelled": "정산 취소"][$0] ?? $0 } }

    /// 환불 — 지금 고객이 취소하면 몇 %, 언제까지 / 이미 환불된 건 얼마 · 언제(계산은 서버가 한다)
    var refundState: (label: String, tone: AdTone, sub: String)? {
        if status == "refunded" {
            let sum = refundAmount ?? amount, rate = amount > 0 ? Int((Double(sum) / Double(amount) * 100).rounded()) : 0
            return ("환불 완료", .gray, AdText.won(sum) + (rate > 0 && rate != 100 ? " (\(rate)%)" : "") + (refundedAt.map { " · " + AdText.day($0) } ?? ""))
        }
        guard refund.isObject else { return nil }
        if let reason = refund.reason.text { return ("환불 불가", .gray, ["expired": "입금 7일 지남", "event_within_7": "행사가 입금 7일 이내"][reason] ?? "") }
        let full = refund.rate.int == 100, until = String(refund.until.str.prefix(10)), left = AdText.days(from: AdText.ymd(), to: until) ?? 0
        return (full ? "전액 환불 가능" : "50% 환불 가능", full ? .green : .orange, left <= 0 ? "오늘까지" : "\(FTDate.text(AdText.date(until), "yy.MM.dd"))까지 · \(left)일 남음")
    }
}

enum AdPaySort {
    static let options = [("paid_desc", "결제일 최신순"), ("paid_asc", "결제일 오래된순"), ("event_asc", "예식일 빠른순"), ("event_desc", "예식일 늦은순")]
}

/// 결제 조회 — 위 달력에서 날짜를 누르면 그날 결제만
struct PaymentsPage: View {
    @State private var list = AdList<AdPayment>()
    @State private var status: String
    @State private var sort = "paid_desc"
    @State private var range: AdRange
    @State private var query: String
    @State private var money: AdMoney?
    private let opening: String

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all"))
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }

    private var filters: AdAPI.Query {
        ["sort": sort, "status": status == "all" ? nil : status, "startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to, "search": query.isEmpty ? nil : query]
    }

    var body: some View {
        let filters = filters
        AdListPage("결제 조회", list: list, key: [status, sort, range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/payments", filters.merging(["page": page, "limit": limit]) { a, _ in a }, AdPayment.init) },
                   search: ("이름 · 연락처 · 행사", $query), open: opening,
                   menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down") { Task { await excel() } }], empty: "결제가 없어요") {
            AdFilterBar {
                AdMenuChip("상태", $status, [("all", "전체")] + AdPayment.statuses.prefix(5))
                AdRangeChip($range)
                AdMenuChip("순서", $sort, AdPaySort.options, always: true)
            }
        } summary: {
            if let money {
                AdCard("\(money.monthNo)월 결제 완료", note: range.day == nil ? nil : "\(FTDate.text(AdText.date(range.day ?? ""), "M월 d일")) 결제만 보는 중") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 1) { Text(money.monthSum.comma).ft(26, .bold, .ftInk).monospacedDigit(); Text("원").ft(18, .bold, .ftInk) }
                        AdMoneyCalendar(data: money, picked: range.day) { day in range = day.map(AdRange.day) ?? .all }
                    }
                }
            } else { FTSkeleton(nil, 190, radius: 22) }
        } row: { p in
            AdRow("\(p.pro ?? "—") ← \(p.customer ?? "—")", lines: [p.event.line, p.event.subline, [FTDate.text(p.paidAt, "yy.MM.dd HH:mm"), p.elapsedText, p.refundState?.label].compactMap { $0 }.joined(separator: " · ")],
                  right: AdText.won(p.amount), off: p.status == "refunded" || p.status == "failed")
                .overlay(alignment: .bottomTrailing) { p.tag }
        } detail: { id in PaymentDetail(id: id, list: list) }
        .task { money = await AdMoney.load() ?? money }
    }

    private func excel() async {
        FTToast.show("모두 모으고 있어요")
        guard let rows = try? await list.all() else { FTToast.show("내려받지 못했어요", error: true); return }
        AdExcel.share("admin-payments", rows, [
            .init("결제ID") { $0.id }, .init("사회자") { $0.pro }, .init("고객") { $0.customer }, .init("고객연락처") { $0.phone.map(AdText.phone) },
            .init("행사") { $0.event.title }, .init("행사 종류") { $0.event.kind }, .init("행사일") { $0.event.date }, .init("행사 시간") { $0.event.time }, .init("행사 장소") { $0.event.place },
            .init("금액") { "\($0.amount)" }, .init("결제 수단") { $0.method }, .init("상태") { $0.statusName }, .init("결제일") { FTDate.text($0.paidAt, "yyyy. M. d. HH:mm:ss") }, .init("경과일") { "\($0.elapsed)" },
            .init("환불") { $0.refundState?.label }, .init("환불 기한·내역") { $0.refundState?.sub }, .init("환불 사유") { $0.refundReason }, .init("정산") { $0.settleName },
        ])
    }
}

struct PaymentDetail: View {
    let id: String
    let list: AdList<AdPayment>
    @Environment(\.ftNav) private var nav
    static let rule = "플랫폼 환불 규정 제1조예요.\n입금한 날부터 4일 안이면 전액, 5~7일이면 50%, 그 뒤에는 환불할 수 없어요.\n행사일이 입금 7일 안이거나 사전 미팅을 했다면 환불할 수 없어요(사전 미팅은 시스템이 몰라요)."

    @State private var found: AdPayment?
    @State private var missing = false
    private var payment: AdPayment? { list[id] ?? found }

    var body: some View {
        AdDetail("결제 상세") {
            if let p = payment {
                AdMoneyHero(amount: p.amount, sub: [p.method, AdText.time(p.paidAt), p.elapsedText].compactMap { $0 }.joined(separator: " · "), tag: p.tag)
                AdSec("거래") { AdInfo([.init("사회자", p.pro ?? "—"), .init("고객", p.customer ?? "—"), .phone("고객 연락처", p.phone), .init("결제 수단", p.method), .init("결제 번호", p.id)]) }
                AdSec("행사") { AdEventInfo(p.event) }
                if let r = p.refundState {
                    AdSec("환불", help: Self.rule) { AdInfo([.init("지금", r.label, tone: r.tone), .init(p.status == "refunded" ? "금액" : "기한", r.sub), .init("까닭", p.refundReason)]) }
                }
                if let s = p.settleName, p.status != "refunded" {
                    AdSec("정산") { AdInfo([.init("상태", s, tone: p.settle == "settled" ? .green : p.settle == "pending" ? .orange : .gray), .time("보낸 날", p.settledAt)]) }
                }
            } else if missing { FTEmpty("이 결제를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let p = payment {
                FTButton("대화 보기", .secondary) { nav.push("/admin/chat-connections?q=\(FTRoutes.escape(p.customer ?? ""))") }
                if p.settle != nil { FTButton("정산 보기") { nav.push("/admin/settlements?status=all&q=\(FTRoutes.escape(p.customer ?? ""))") } }
            }
        }
        // 링크로 바로 연 결제가 목록 첫 쪽에 없으면 번호로 찾는다
        .task(id: list.loaded) {
            guard payment == nil, list.loaded else { return }
            found = (try? await AdAPI.page("/payments", ["page": 1, "limit": 5, "search": id], AdPayment.init))?.rows.first { $0.id == id }
            missing = found == nil
        }
    }
}
