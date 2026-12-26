import SwiftUI

/// TM 결제(웹 /admin/tm/payments) — 입금을 눈으로 본 뒤 [입금 확인] 하면 예약이 확정된다
struct TmPaymentsPage: View {
    @State private var feed = TmFeed("payments")
    @State private var list = AdList<TmRow>()
    @State private var st: String
    @State private var q: String
    @State private var range: AdRange
    @State private var sort: String
    @Environment(\.ftNav) private var nav
    private let opening: String
    static let states = [("all", "전체"), ("완료", "완료"), ("입금대기", "입금 대기"), ("대기", "대기"), ("실패", "실패"), ("환불", "환불")]
    static let sorts = [("new", "최신순"), ("old", "오래된순"), ("amt", "금액순")]

    init(_ open: AdOpen) {
        _st = State(initialValue: open.or("st", "all")); _q = State(initialValue: open["q"])
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"])); _sort = State(initialValue: open.or("sort", "new"))
        opening = open["open"]
    }

    /// 찾기 · 기간을 건 줄 — 상태별 수는 이것으로 센다
    private func found(_ d: J) -> [J] {
        d["rows"].arr.filter { p in TmText.hit(q, p.customer.str + p.mc.str + p.event.str + p.staff.str) && TmText.inside(p.at, range) }
    }
    var body: some View {
        let base = feed.data.map(found)
        TmPage("결제", feed) {
            AdListPage("결제", list: list, key: [st, sort, range.from, range.to, q].joined(separator: "|"),
                       fetch: AdList.local(feed, "결제를") { d in
                           found(d).filter { st == "all" || $0.status.str == st }
                               .sorted { a, b in sort == "amt" ? a.amount.int > b.amount.int : sort == "old" ? (a.at.d ?? 0) < (b.at.d ?? 0) : (a.at.d ?? 0) > (b.at.d ?? 0) }
                               .map { TmRow($0) }
                       },
                       search: ("고객 · 사회자 · 행사", $q), open: opening,
                       menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down", action: excel)] + TmAccount.menu(separated: true),
                       empty: q.isEmpty && range.isAll && st == "all" ? "아직 결제가 없어요" : "찾는 결제가 없어요",
                       blank: AdLook.desk && !(q.isEmpty && range.isAll && st == "all") ? FTEmpty("찾는 결제가 없어요", button: "거르기 풀기") { q = ""; range = .all; st = "all" } : nil,
                       cols: AdLook.desk ? TmCols.payments(feed) { p in Task { _ = await TmPayDo.confirm(p, feed, nav) } } : []) {
                AdFilterBar {
                    AdMenuChip("상태", $st, Self.states.map { s in (s.0, base.map { b in "\(s.1) \(b.filter { s.0 == "all" || $0.status.str == s.0 }.count)" } ?? s.1) })
                    AdRangeChip($range)
                    TmDayChip(range: $range)
                    TmQuiet { AdMenuChip("순서", $sort, Self.sorts, always: true) }
                }
            } summary: {
                let d = feed.data
                TmStats(feed, "결제를", [
                    AdStat("\(d?.month.label.text ?? "이번 달") 결제 완료", d?.month.amount.int, unit: "원", sub: d.map { "\($0.month.count.int.comma)건" }),
                    AdStat("입금 대기", d?.waiting.int, unit: "건", tone: (d?.waiting.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
                    AdStat("환불", d?.refunded.int, unit: "건"),
                ])
            } row: { p in
                AdRow("\(p.j.customer.str)님", tags: p.j.settle.isObject ? [AdTag(tm: p.j.settle)] : [], lines: [p.j.event.text ?? "—", "\(p.j.when.str) · \(p.j.mc.text ?? "미배정") · \(p.j.method.str)"],
                      right: AdText.won(p.j.amount.int), off: p.j.status.str == "환불" || p.j.status.str == "실패")
                    .overlay(alignment: .bottomTrailing) { AdTag(tm: p.j.tag) }
            } detail: { id in TmPaymentDetail(id: id, feed: feed) }
            .desk(counted: true).excel("지금 거른 결제 그대로 내려받아요.")
            .tmFresh(feed, list)
        }
    }
    private func excel() {
        AdExcel.share("TM_결제", list.rows, [
            .init("고객") { $0.j.customer.str }, .init("사회자") { $0.j.mc.str }, .init("TM") { $0.j.staff.str }, .init("행사") { $0.j.event.str }, .init("상품") { $0.j["product"].str },
            .init("금액") { "\($0.j.amount.int)" }, .init("수단") { $0.j.method.str }, .init("결제일") { $0.j.when.str }, .init("환불") { $0.j.refund.str }, .init("상태") { $0.j.tag["text"].str },
        ])
    }
}

/// 하루만 보기 — 최근 7일
struct TmDayChip: View {
    @Binding var range: AdRange
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if AdLook.desk, look == .rail { rail } else if !AdLook.desk { phone }
    }
    /// 맥 — 하루씩 작은 단추 일곱(막대의 칩은 기간 칩이 대신한다)
    private var rail: some View {
        DAGroup("하루만 보기", help: "최근 7일이에요. 날짜를 누르면 그날 결제만, 다시 누르면 전체를 봐요.") {
            DAFlow(gap: CGSize(width: 6, height: 6)) {
                ForEach((0..<7).reversed().map { AdText.ymd(daysAgo: $0) }, id: \.self) { d in
                    OpsPickChip(title: FTDate.text(AdText.date(d), "E d"), on: range.day == d) { FTHaptic.select(); range = range.day == d ? .all : .day(d) }
                }
            }
        }
    }
    private var phone: some View {
        let days = (0..<7).reversed().map { AdText.ymd(daysAgo: $0) }
        let on = range.day.map(days.contains) ?? false
        return Menu {
            Picker("하루만 보기", selection: Binding(get: { on ? range.day ?? "" : "" }, set: { d in FTHaptic.select(); range = d.isEmpty ? .all : .day(d) })) {
                Text("모두 보기").tag("")
                ForEach(days, id: \.self) { Text(FTDate.text(AdText.date($0), "M월 d일 EEEE")).tag($0) }
            }
        } label: { AdChipLabel(text: on ? FTDate.text(AdText.date(range.day ?? ""), "E d") : "하루만 보기", on: on, arrow: true) }
    }
}

private struct TmPaymentDetail: View {
    let id: String
    let feed: TmFeed
    /// 확인하면 서버가 새 결제 줄을 만든다 — 보던 상세가 그 줄을 따라간다
    @State private var moved: String?
    @Environment(\.ftNav) private var nav
    private var rows: [J] { feed.data?["rows"].arr ?? [] }

    var body: some View {
        let p = rows.money(moved ?? id)
        AdDetail("결제") {
            if let p {
                TmMoney(sub: "\(p.customer.str)님 · \(p["product"].str)", amount: p.amount.int, tag: AdTag(tm: p.tag))
                AdSec("결제") {
                    AdInfo([.init("수단", p.method.str), .init("결제일", p.when.str), .init("환불", p.refund.str), p.settle.isObject ? .init("정산", p.settle["text"].str, tone: .tm(p.settle.tone.str)) : nil, .init("상담한 직원", p.staff.str)])
                }
                AdSec("행사") { AdInfo([.init("행사", p.event.text ?? "—"), .init("사회자", p.mc.text ?? "미배정")]) }
            } else if feed.data == nil { AdDetailSkeleton() } else { FTEmpty("이 결제가 이제 없어요").frame(minHeight: 260) }
        } foot: {
            if let p, p.confirm.isObject {
                FTButton("상담 보기", .secondary) { TmGo.room(p.confirm.room.int, nav) }
                FTButton("\(p.confirm.label.str)하기", loading: feed.busy) { confirm(p) }
            }
        }
        .tmDetail(feed)
    }
    private func confirm(_ p: J) { Task { if let next = await TmPayDo.confirm(p, feed, nav) { moved = next } } }
}

/// 입금 확인 — 상세의 단추와 맥 표의 단추가 같이 쓴다. 됐으면 새로 생긴 결제 줄을 준다
@MainActor
enum TmPayDo {
    static func confirm(_ p: J, _ feed: TmFeed, _ nav: FTNavProxy) async -> String? {
        guard !feed.busy, await nav.confirm("\(p.customer.str)님 \(AdText.won(p.amount.int)), \(p.confirm.label.str)할까요?",
                                "\(p["product"].str) · \(p.method.str)\n확인하면 예약이 확정되고 고객과 직원에게 알림이 가요.", ok: p.confirm.label.str) else { return nil }
        let had = Set((feed.data?["rows"].arr ?? []).map(\.id.str))
        guard await feed.act(["action": "payConfirm", "room": p.confirm.room.int, "ts": p.confirm.ts.raw ?? 0], ok: "\(p.customer.str)님 결제를 확인했어요") != nil else { return nil }
        // 잔금 줄이 같이 생기므로 금액까지 같은 새 줄
        return (feed.data?["rows"].arr ?? []).filter { $0.customer.str == p.customer.str && $0.amount.int == p.amount.int && !had.contains($0.id.str) }.max { ($0.at.d ?? 0) < ($1.at.d ?? 0) }?.id.str
    }
}
