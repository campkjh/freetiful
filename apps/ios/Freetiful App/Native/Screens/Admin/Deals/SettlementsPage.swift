import SwiftUI

/// 정산 한 건(GET /admin/settlements)
struct DealSettle: Identifiable {
    let id: String
    let payId: String
    let proId: String
    let pro: String?
    let proEmail: String?
    let customer: String?
    let phone: String?
    let method: String?
    let paidAt: Date?
    let event: AdEvent
    let amount: Int
    let fee: Int
    let net: Int
    var status: String
    var settledAt: Date?
    var settledBy: String?
    let note: String?
    let createdAt: Date?
    /// 결제가 환불됐나 — 정산 기록이 '대기'여도 고객에게 돌려준 돈
    let refunded: Bool
    let refundAmount: Int
    let refundedAt: Date?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        let pay = j.payment, quote = pay.quotations[0]
        self.id = id; payId = j.paymentId.text ?? pay.id.str; proId = j.proProfileId.text ?? j.proProfile.id.text ?? id; pro = j.proProfile.user.name.text; proEmail = j.proProfile.user.email.text
        customer = pay.user.name.text; phone = pay.customerPhone.text ?? pay.user.phone.text; method = pay.method.text
        paidAt = pay.paidAt.date ?? pay.createdAt.date
        // 새 서버는 event 를 주고, 옛 서버면 견적 제목 · 날짜로
        event = AdEvent(J(["title": pay.event.title.text ?? quote.title.text as Any, "kind": pay.event.kind.text as Any,
                           "date": pay.event["date"].text ?? quote.eventDate.text as Any, "time": pay.event.time.text as Any, "location": pay.event.location.text as Any]))
        amount = j.amount.int; fee = j.platformFee.int; net = j.netAmount.int; status = j.status.str; settledAt = j.settledAt.date; settledBy = j.settledBy.name.text
        note = j.note.text; createdAt = j.createdAt.date
        refunded = pay.status.str == "refunded"; refundAmount = pay.refundAmount.i ?? pay.amount.int; refundedAt = pay.refundedAt.date
    }

    static let statuses: [String: (String, AdTone)] = ["pending": ("정산 대기", .orange), "settled": ("정산 완료", .green), "cancelled": ("취소", .gray)]
    var tag: AdTag { let s = Self.statuses[status] ?? (status, .gray); return AdTag(s.0, s.1) }
    var name: String { pro ?? "사회자" }
    /// 환불된 결제는 정산하기 없음(서버도 막는다) · 취소된 줄은 되돌리기 없음
    var canSettle: Bool { status == "pending" && !refunded }
    var refundLine: String { "\(AdText.won(refundAmount)) 환불" + (refundedAt.map { " · " + AdText.day($0) } ?? "") }
}

/// 정산하기 · 되돌리기 — 목록 · 상세 · 여럿 고르기가 같은 손잡이를 쓴다
@MainActor @Observable
final class DealSettling {
    let list = AdList<DealSettle>()
    private(set) var busy: String?
    /// 처리한 뒤 목록(거르기)에서 빠진 줄 — 열어 둔 상세는 바뀐 채로 남는다
    private(set) var kept: [String: DealSettle] = [:]

    subscript(_ id: String) -> DealSettle? { list[id] ?? kept[id] }
    func keep(_ row: DealSettle) { kept[row.id] = row }

    func settle(_ it: DealSettle) async {
        guard busy == nil, await FTDialog.ask("정산을 마쳤나요?", "\(it.name)님에게 \(AdText.won(it.net))을 보냈다고 표시하고, 알림도 보내요.", ok: "정산 완료") else { return }
        busy = it.id
        defer { busy = nil }
        do {
            _ = try await AdAPI.post("/settlements/\(FTRoutes.escape(it.id))/settle")
            FTHaptic.success(); FTToast.show("정산 완료로 바꿨어요")
            var done = it
            done.status = "settled"; done.settledAt = Date(); done.settledBy = FTSession.shared.user?.name
            kept[it.id] = done
            await list.again()
            SettlementBill.open(it.id, fresh: true)
        } catch { FTHaptic.error(); FTToast.show(DealText.fail(error, "정산 완료로 바꾸지 못했어요"), error: true) }
    }

    func unsettle(_ it: DealSettle) async {
        guard busy == nil, await FTDialog.ask("정산을 되돌릴까요?", "다시 ‘정산 대기’로 돌아가요. 이미 보낸 돈은 바뀌지 않아요.", ok: "되돌리기") else { return }
        busy = it.id
        defer { busy = nil }
        do {
            _ = try await AdAPI.post("/settlements/\(FTRoutes.escape(it.id))/unsettle")
            FTHaptic.success(); FTToast.show("정산 대기로 되돌렸어요")
            var back = it
            back.status = it.refunded ? "cancelled" : "pending"; back.settledAt = nil; back.settledBy = nil
            kept[it.id] = back
            await list.again()
        } catch { FTHaptic.error(); FTToast.show(DealText.fail(error, "되돌리지 못했어요"), error: true) }
    }

    /// 여럿 한 번에 — 보낼 수 있는 것만 차례로
    func settle(all ids: [String]) async {
        let rows = ids.compactMap { list[$0] }.filter(\.canSettle)
        guard !rows.isEmpty else { FTToast.show("정산할 수 있는 것이 없어요", error: true); return }
        let sum = rows.reduce(0) { $0 + $1.net }
        guard await FTDialog.ask("정산을 마쳤나요?", "사회자 \(Set(rows.map(\.proId)).count)명에게 \(rows.count)건 · \(AdText.won(sum))을 보냈다고 표시하고, 알림도 보내요.", ok: "정산 완료") else { return }
        var done = 0, why: String?
        for row in rows {
            do { _ = try await AdAPI.post("/settlements/\(FTRoutes.escape(row.id))/settle"); done += 1 } catch { why = DealText.fail(error, "정산 완료로 바꾸지 못했어요") }
        }
        await list.again()
        if done == rows.count { FTHaptic.success(); FTToast.show("\(done)건을 정산 완료로 바꿨어요") }
        else { FTHaptic.error(); FTToast.show(done == 0 ? why ?? "정산 완료로 바꾸지 못했어요" : "\(done)건은 바꿨고 \(rows.count - done)건은 못 바꿨어요. \(why ?? "")", error: true) }
    }
}

/// 정산 내역 — 기본은 '정산 대기'. 정산하기 → 사회자 알림 → 명세서가 바로 뜬다
struct SettlementsPage: View {
    @State private var work = DealSettling()
    @State private var status: String
    @State private var sort: String
    @State private var range: AdRange
    @State private var query: String
    private let opening: String

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "pending"))
        _sort = State(initialValue: open.or("sort", "paid_desc"))
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }

    private var filters: AdAPI.Query {
        ["sort": sort, "status": status == "all" ? nil : status, "startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to, "search": query.isEmpty ? nil : query]
    }
    private var filtered: Bool { status != "all" || !range.isAll }
    private var statuses: [(String, String)] {
        let s = work.list.extra
        func n(_ name: String, _ j: J) -> String { j.i.map { "\(name) \($0.comma)" } ?? name }
        return [("pending", n("정산 대기", s.pendingCount)), ("settled", n("정산 완료", s.settledCount)), ("cancelled", "취소"), ("all", "전체")]
    }
    private var empty: String { !query.isEmpty ? "‘\(query)’에 맞는 정산이 없어요" : status == "pending" ? "보낼 정산이 없어요" : "정산이 없어요" }
    private var reset: DealReset? {
        guard work.list.loaded, work.list.rows.isEmpty, filtered else { return nil }
        let run = { status = "all"; range = .all }
        return query.isEmpty ? DealReset(run: run) : DealReset(text: "이미 정산했을 수 있어요. 상태와 기간을 풀고 다시 찾아볼까요?", button: "전체에서 다시 찾기", run: run)
    }

    var body: some View {
        let filters = filters, list = work.list
        AdListPage("정산 내역", list: list, key: [status, query, sort, range.from, range.to].joined(separator: "|"),
                   fetch: { page, limit in
                       let j = try await DealText.ask("정산을") { try await AdAPI.get("/settlements", filters.merging(["page": page, "limit": limit]) { a, _ in a }) }
                       return AdPart(rows: j.data.arr.compactMap(DealSettle.init), total: j.meta.total.int, extra: j.summary)
                   },
                   search: ("이름 · 연락처 · 행사", $query), open: opening,
                   menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down") { Task { await excel() } }],
                   bulk: AdLook.desk ? [] : [AdBulk("정산하기") { ids in await work.settle(all: ids) }], empty: empty, cols: AdLook.desk ? DealCols.settle(work, $sort) : []) {
            AdFilterBar {
                AdMenuChip("상태", $status, statuses, always: true, base: "pending")
                if AdLook.desk { AdMenuChip("순서", $sort, AdPaySort.options, always: true) }
                AdRangeChip($range, name: "결제한 날")
                if !AdLook.desk { AdMenuChip("순서", $sort, AdPaySort.options, always: true) }
            }
        } summary: {
            let s = list.extra, wait = !list.loaded
            AdCard {
                AdStats([
                    AdStat("정산 대기", wait ? nil : s.pendingCount.int, unit: "건", help: "아직 사회자에게 보내지 않은 정산이에요.", tone: AdTone.orange.fg),
                    AdStat("보낼 돈", wait ? nil : s.pendingAmount.int, unit: "원", help: "결제 금액에서 플랫폼 수수료를 뺀, 사회자에게 보낼 돈이에요."),
                    AdStat("정산 완료", wait ? nil : s.settledCount.int, unit: "건"),
                    AdStat("보낸 돈", wait ? nil : s.settledAmount.int, unit: "원"),
                ], columns: 2)
            }
        } row: { it in
            DealSettleRow(it: it, busy: work.busy == it.id).dealActs(acts(it))
        } detail: { id in SettlementDetail(id: id, work: work) }
        .dealSwipes()
        .dealReset(reset)
    }

    private func acts(_ it: DealSettle) -> [DealAct] {
        var out: [DealAct] = []
        if it.canSettle { out.append(DealAct("정산하기", "checkmark.circle") { Task { await work.settle(it) } }) }
        if it.status == "settled" { out.append(DealAct("되돌리기", "arrow.uturn.backward", tint: .ftHint) { Task { await work.unsettle(it) } }) }
        out.append(DealAct("빌지", "doc.text", tint: .ftSub) { SettlementBill.open(it.id) })
        return out
    }

    private func excel() async {
        FTToast.show("모두 모으고 있어요")
        guard let rows = try? await work.list.all() else { FTToast.show("내려받지 못했어요", error: true); return }
        AdExcel.share("admin-settlements", Array(rows.enumerated()), [
            .init("순번") { "\($0.offset + 1)" }, .init("정산ID") { $0.element.id }, .init("결제ID") { $0.element.payId },
            .init("사회자") { $0.element.pro }, .init("사회자이메일") { $0.element.proEmail }, .init("고객") { $0.element.customer }, .init("고객연락처") { $0.element.phone.map(AdText.phone) },
            .init("행사") { $0.element.event.title }, .init("행사 종류") { $0.element.event.kind }, .init("행사일") { DealText.excel($0.element.event.date) },
            .init("행사 시간") { $0.element.event.time }, .init("행사 장소") { $0.element.event.place },
            .init("결제일") { DealText.excel($0.element.paidAt) }, .init("결제 수단") { $0.element.method },
            .init("금액") { "\($0.element.amount)" }, .init("플랫폼수수료") { "\($0.element.fee)" }, .init("정산액") { "\($0.element.net)" }, .init("상태") { $0.element.tag.text },
            .init("정산일") { DealText.excel($0.element.settledAt) }, .init("결제 환불") { $0.element.refunded ? "\($0.element.refundAmount)" : "" },
            .init("처리자") { $0.element.settledBy }, .init("메모") { $0.element.note }, .init("생성일") { DealText.excel($0.element.createdAt) },
        ])
    }
}

/// 목록 줄 — 사회자(정산액) / 고객 · 전화 / 행사 / 결제일 · 수단 · 결제 금액 · 수수료 / 상태
struct DealSettleRow: View {
    let it: DealSettle
    var busy = false
    var body: some View {
        DealCell(it.pro ?? "—", right: AdText.won(it.net), lines: [
            "고객 \(it.customer ?? "—")" + (it.phone.map { " · " + AdText.phone($0) } ?? ""), it.event.line, it.event.subline,
            ["결제 " + AdText.time(it.paidAt), it.method].compactMap { $0 }.joined(separator: " · "),
        ]) {
            HStack(spacing: 6) {
                it.tag
                if it.refunded { AdTag("결제 환불됨", .red) } else if let d = it.settledAt, it.status == "settled" { Text(AdText.day(d)).ft(13, .medium, .ftHint).monospacedDigit() }
                Spacer(minLength: 8)
                if busy { ProgressView().controlSize(.small) }
                Text("\(AdText.won(it.amount)) − 수수료 \(AdText.won(it.fee))").ft(13, .medium, .ftHint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

struct SettlementDetail: View {
    let id: String
    let work: DealSettling
    @Environment(\.ftNav) private var nav
    @State private var missing = false

    var body: some View {
        let it = work[id]
        AdDetail("정산 상세") {
            if let it {
                VStack(alignment: .leading, spacing: AdLook.desk ? 1 : 4) {
                    Text("\(it.name)님에게 \(it.status == "settled" ? "보낸" : "보낼") 돈").ft(AdLook.desk ? 13 : 14, AdLook.desk ? .regular : .medium, AdLook.desk ? DA.mute : .ftSub)
                    AdMoneyHero(amount: it.net, tag: it.tag)
                }
                if it.refunded { AdNote("고객에게 돌려준 결제예요 · \(it.refundLine)", .red) }
                AdSec("금액") {
                    AdInfo([
                        .won("결제 금액", it.amount), .init("수수료", "-" + AdText.won(it.fee)), .won("정산액", it.net),
                        .init("결제일", it.paidAt.map { [AdText.time($0), it.method].compactMap { $0 }.joined(separator: " · ") }),
                        .init("보낸 날", it.settledAt.map { [AdText.time($0), it.settledBy].compactMap { $0 }.joined(separator: " · ") }),
                        .init("결제 번호", it.payId) { DealText.copy(it.payId, "결제 번호를 복사했어요") },
                    ])
                }
                AdSec("거래", trailing: { FTPill(title: "결제 보기") { nav.push("/admin/payments?q=\(DealText.q(it.customer))") } }) {
                    AdInfo([.init("사회자", it.pro ?? "—"), .init("고객", it.customer ?? "—"), .phone("고객 연락처", it.phone), .init("사회자 이메일", it.proEmail)])
                }
                AdSec("행사") { AdEventInfo(it.event) }
                if let note = it.note { AdSec("메모") { AdNote(note) } }
            } else if missing { FTEmpty("이 정산을 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let it {
                FTButton("빌지 보기", .secondary) { SettlementBill.open(it.id) }
                if it.canSettle { FTButton("정산하기", loading: work.busy == it.id) { Task { await work.settle(it) } } }
                if it.status == "settled" { FTButton("되돌리기", loading: work.busy == it.id) { Task { await work.unsettle(it) } } }
            }
        }
        // 정산이 끝나 목록에서 빠져도 이 화면은 바뀐 채로 남는다
        .onAppear { if let it { work.keep(it) } }
        .task(id: work.list.loaded) {
            guard work[id] == nil, work.list.loaded else { return }
            let j = try? await AdAPI.get("/settlements", ["page": 1, "limit": 5, "search": id])
            if let row = j?.data.arr.compactMap(DealSettle.init).first(where: { $0.id == id }) { work.keep(row) } else { missing = true }
        }
    }
}
