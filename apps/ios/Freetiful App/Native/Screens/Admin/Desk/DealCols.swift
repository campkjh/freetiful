import SwiftUI

/// 거래 화면들의 표 칸 — 웹 admin/settlements · payments · chat-connections · planner-* 의 cols 와 같은 폭 · 차례
@MainActor
enum DealCols {
    static func settle(_ work: DealSettling, _ sort: Binding<String>) -> [AdCol<DealSettle>] {
        [
            AdCol("who", "사회자 · 고객") { it, narrow in DAParty(pro: it.pro, customer: it.customer, phone: it.phone, narrow: narrow ? "정산액 " + AdText.won(it.net) : nil) },
            AdCol("event", "행사", .part(0.25), p: 3, sort: .pair(sort, down: "event_desc", up: "event_asc")) { DAEvent(ev: $0.event) },
            AdCol("paid", "결제일", .px(108), p: 4, sort: .pair(sort, down: "paid_desc", up: "paid_asc")) { paid($0.paidAt, $0.method) },
            AdCol("amount", "결제 금액", .px(116), p: 5, align: .trailing) { DATwo(AdText.won($0.amount), "수수료 " + AdText.won($0.fee), align: .trailing) },
            AdCol("net", "정산액", .px(106), p: 2, align: .trailing, help: "결제 금액에서 플랫폼 수수료를 뺀, 사회자에게 보낼 돈이에요.") { DA1(AdText.won($0.net), bold: true).monospacedDigit() },
            AdCol("status", "상태", .px(98), p: 2, align: .center) { it in
                VStack(spacing: 2) {
                    it.tag
                    if it.refunded { DA2("결제 환불됨", color: AdTone.red.fg).help(it.refundLine) } else if let d = it.settledAt, it.status == "settled" { DA2(AdText.day(d)).monospacedDigit() }
                }
            },
            AdCol("act", "", .px(138), align: .trailing) { it in
                HStack(spacing: 6) {
                    DAButton("빌지", .line, small: true, flat: true) { SettlementBill.open(it.id) }.help("정산 명세서 · 카카오톡으로 이미지 보내기")
                    if it.canSettle { DAButton("정산하기", .blue, small: true, busy: work.busy == it.id, flat: true) { Task { await work.settle(it) } } }
                    if it.status == "settled" { DAButton("되돌리기", .line, small: true, busy: work.busy == it.id, flat: true) { Task { await work.unsettle(it) } } }
                }
            },
        ]
    }
    static func payments(_ sort: Binding<String>) -> [AdCol<AdPayment>] {
        [
            AdCol("who", "사회자 · 고객") { p, narrow in DAParty(pro: p.pro, customer: p.customer, phone: p.phone, narrow: narrow ? AdText.won(p.amount) + " · " + AdText.day(p.paidAt) : nil) },
            AdCol("event", "행사", .part(0.23), p: 3, sort: .pair(sort, down: "event_desc", up: "event_asc")) { DAEvent(ev: $0.event) },
            AdCol("amount", "금액", .px(104), p: 2, align: .trailing) { DATwo(AdText.won($0.amount), $0.method, bold: true, align: .trailing) },
            AdCol("paid", "결제일", .px(108), p: 2, sort: .pair(sort, down: "paid_desc", up: "paid_asc")) { paid($0.paidAt, $0.elapsedText) },
            AdCol("refund", "환불", .px(152), p: 4, help: PaymentDetail.rule) { p in
                if let r = p.refundState {
                    VStack(alignment: .leading, spacing: 2) {
                        AdTag(r.label, r.tone).small()
                        DA2([r.sub, p.status == "refunded" ? p.refundReason ?? "" : ""].filter { !$0.isEmpty }.joined(separator: " · ")).help(p.refundReason ?? "")
                    }
                } else { DA2("—") }
            },
            AdCol("status", "상태", .px(88), align: .trailing) { p in
                VStack(alignment: .trailing, spacing: 2) { p.tag; if let s = p.settleName, p.status != "refunded" { DA2(s) } }
            },
        ]
    }
    static let chats: [AdCol<DealChat>] = [
        AdCol("who", "고객") { r, narrow in
            VStack(alignment: .leading, spacing: 1) {
                DA1(r.user, bold: true)
                if let c = r.contact { if c.contains("@") { DA2(c) } else { DATel(c, size: 12.5) } } else { DA2("연락처 없음") }
                if narrow { HStack(spacing: 4) { DA2(r.pro + " ·"); r.response.small() } }
            }
        },
        AdCol("pro", "사회자", .px(78), p: 2) { DA1($0.pro) },
        AdCol("kind", "문의", .px(92), p: 4, help: DealChat.kindHelp) { $0.kindTag },
        AdCol("src", "들어온 곳", .px(104), p: 5) { r in if let s = r.source { DA1(s) } else { DA2("기록 없음") } },
        AdCol("event", "행사", .px(140), p: 3) { r in
            if r.eventDay != nil || r.kind != nil { DATwo(r.eventDay ?? "날짜 미정", [r.eventTime, r.kind, r.place].compactMap { $0 }.joined(separator: " · ")) } else { DA1("—") }
        },
        AdCol("when", "요청 · 답장", .px(132), p: 3) { DATwo(AdText.time($0.askedAt), $0.replyText) },
        AdCol("resp", "응답", .px(132), p: 2, help: DealChat.gradeHelp) { $0.response },
        AdCol("quote", "견적 · 결제", .px(98), align: .trailing) { r in
            if let tag = r.quoteTag {
                VStack(alignment: .trailing, spacing: 2) { tag.small(); if r.quoteAmount > 0 { DA2(AdText.won(r.quoteAmount)).monospacedDigit() } }
            } else { DA2("—") }
        },
    ]
    static let planners: [AdCol<DealPlanner>] = [
        AdCol("name", "플래너") { DATwo($0.name, $0.partnerName + ($0.active ? "" : " · 꺼 둠"), bold: true) },
        AdCol("sent", "견적서", .px(76), p: 3, align: .trailing) { DA1($0.tally.sent.comma, color: DA.text).monospacedDigit() },
        AdCol("paid", "결제", .px(70), p: 2, align: .trailing) { DA1($0.tally.paid.comma, bold: $0.tally.paid > 0, color: $0.tally.paid > 0 ? DA.ink : DA.text).monospacedDigit() },
        AdCol("net", "판매 금액", .px(122), align: .trailing) { DA1(AdText.won($0.tally.net), bold: true).monospacedDigit() },
        AdCol("refund", "환불", .px(104), p: 4, align: .trailing) { DA1($0.tally.refunds > 0 ? AdText.won($0.tally.refunds) : "—", color: $0.tally.refunds > 0 ? AdTone.red.fg : DA.text).monospacedDigit() },
        AdCol("cut", "업체 수수료", .px(112), p: 2, align: .trailing) { DA1(AdText.won($0.tally.commission), color: DA.text).monospacedDigit() },
        AdCol("free", "프리티풀 몫", .px(112), p: 4, align: .trailing) { DA1(AdText.won($0.tally.freetiful), color: DA.text).monospacedDigit() },
    ]
    static let orders: [AdCol<DealOrder>] = [
        AdCol("who", "고객") { x, narrow in
            VStack(alignment: .leading, spacing: 1) {
                DA1(x.customer, bold: true)
                if let d = x.depositor { DA2("입금자 \(d)") } else if x.phone != nil { DATel(x.phone, size: 12.5) } else { DA2("연락처 없음") }
                if narrow { HStack(spacing: 4) { x.tag.small(); DA2("\(x.plannerName) · \(x.day == nil ? "예식일 미정" : x.dayText)") } }
            }
        },
        AdCol("planner", "플래너", .px(100), p: 3) { DATwo($0.plannerName, $0.partnerName) },
        AdCol("event", "예식", .px(132), p: 2) { DATwo($0.dayText, [$0.time, $0.venue].compactMap { $0 }.joined(separator: " · ")) },
        AdCol("amount", "금액", .px(138), align: .trailing) { DATwo(AdText.won($0.amount), "수수료 " + $0.cutText, bold: true, align: .trailing) },
        AdCol("pay", "결제", .px(118), p: 2) { x in
            VStack(alignment: .leading, spacing: 2) {
                x.tag.small()
                if x.refunded > 0 { DA2("환불 " + AdText.won(x.refunded)) } else if let at = x.paidAt { DA2([x.method, AdText.day(at)].compactMap { $0 }.joined(separator: " ")) }
            }
        },
        AdCol("pro", "사회자", .px(88), p: 3) { x in
            if x.isPaid { VStack(alignment: .leading, spacing: 2) { x.assignTag.small(); if let name = x.proName { DA2(name) } } } else { DA2("결제 뒤 배정") }
        },
        AdCol("made", "쓴 날", .px(104), p: 4) { DATwo(AdText.day($0.createdAt), [$0.createdAt.map { FTDate.text($0, "HH:mm") }, $0.note.isEmpty ? nil : "메모 있음"].compactMap { $0 }.joined(separator: " · ")) },
    ]
    /// 12.26 (토) / 13:47 · 카드
    @ViewBuilder static func paid(_ at: Date?, _ sub: String?) -> some View {
        if let at { DATwo(AdText.day(at), [FTDate.text(at, "HH:mm"), sub].compactMap { $0 }.joined(separator: " · ")) } else { DA2("—") }
    }
}
