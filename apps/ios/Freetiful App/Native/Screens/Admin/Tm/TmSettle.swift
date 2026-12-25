import SwiftUI

/// TM 정산(웹 /admin/tm/settlements) — 사회자별(예식이 있는 달로 묶음) | 계약별
struct TmSettlementsPage: View {
    @State private var feed = TmFeed("settlements")
    @State private var people = AdList<TmRow>()
    @State private var deals = AdList<TmRow>()
    @State private var t: String
    @State private var q: String
    @State private var m: String
    @State private var st: String
    @State private var range: AdRange
    @State private var sort: String
    private let opening: String

    init(_ open: AdOpen) {
        _t = State(initialValue: open["t"] == "deal" ? "deal" : ""); _q = State(initialValue: open["q"]); _m = State(initialValue: open["m"])
        _st = State(initialValue: open.or("st", "wait")); _range = State(initialValue: AdRange(from: open["from"], to: open["to"])); _sort = State(initialValue: open.or("sort", "new"))
        opening = open["open"]
    }

    static func pct(_ v: Double?) -> String { "\(Int(((v ?? 0) * 100).rounded()))%" }
    static func done(_ on: Bool) -> AdTag { AdTag(on ? "정산 완료" : "정산 대기", on ? .green : .orange) }
    private func month(_ d: J) -> J? { d.months.arr.first { $0.key.str == m } ?? d.months.arr.first }
    private func found(_ d: J) -> [J] {
        d["rows"].arr.filter { x in TmText.hit(q, x.customer.str + x.mc.str + x.event.str) && TmText.inside(x.at, range) }
    }

    var body: some View {
        TmPage("정산", feed) { if t == "deal" { byDeal } else { byMc } }
    }
    private var segment: some View { TmSegment(Binding(get: { t }, set: { t = $0; q = "" }), [("", "사회자별"), ("deal", "계약별")]) }

    @ViewBuilder private var feeChip: some View {
        if let d = feed.data {
            AdMenuChip("수수료율", Binding(get: { d.fee.str }, set: setFee), d.fees.arr.map { ($0.str, "수수료 \(Self.pct($0.d))") }, always: true)
        }
    }
    /// 바꾸면 모든 정산액이 바로 다시 계산된다 — 6초 동안 되돌릴 수 있다
    private func setFee(_ next: String) {
        guard let d = feed.data, !feed.busy, let was = d.fee.d, let value = Double(next), value != was else { return }
        Task {
            if await feed.act(["action": "config", "key": "feeRate", "value": value]) != nil {
                TmUndo.shared.show("수수료율을 \(Self.pct(value))로 바꿨어요") { Task { await feed.act(["action": "config", "key": "feeRate", "value": was]) } }
            }
        }
    }
    private var summary: some View {
        let d = feed.data
        return VStack(spacing: 12) {
            TmFail(feed: feed, what: "정산을")
            AdCard {
                AdStats([
                    AdStat("정산 대기", d?.waiting.count.int, unit: "건", sub: d.map { "보낼 금액 \(AdText.won($0.waiting.amount.int))" }, tone: (d?.waiting.count.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
                    AdStat("정산 완료", d?.done.count.int, unit: "건", sub: d.map { "보낸 금액 \(AdText.won($0.done.amount.int))" }),
                    AdStat("수수료율", d.map { Int((($0.fee.d ?? 0) * 100).rounded()) }, unit: "%", help: "프리티풀이 가져가는 비율이에요. 바꾸면 모든 정산액이 바로 다시 계산돼요."),
                ], columns: 2)
            }
        }
    }

    // MARK: 사회자별

    private var byMc: some View {
        let months = feed.data?.months.arr ?? [], now = feed.data.flatMap(month)
        let sum = people.rows.reduce(0) { $0 + $1.j.net.int }
        return AdListPage("정산", list: people, key: "mc|\(now?.key.str ?? "")|\(q)",
                          fetch: AdList.local(feed, "정산을") { d in (month(d)?.people.arr ?? []).filter { TmText.hit(q, $0.mc.str) }.map { TmRow($0, id: $0.mc.str) } },
                          unit: "명", search: ("사회자 이름", $q), open: t == "deal" ? "" : opening, menu: TmAccount.menu(), empty: q.isEmpty ? "아직 정산할 내역이 없어요" : "찾는 사회자가 없어요") {
            VStack(spacing: 0) {
                segment
                AdFilterBar {
                    if !months.isEmpty { AdMenuChip("예식이 있는 달", Binding(get: { now?.key.str ?? "" }, set: { m = $0 }), months.map { ($0.key.str, "\($0.label.str) 예식 · \($0.people.arr.count)명") }, always: true) }
                    feeChip
                }
            }
        } summary: {
            VStack(spacing: 12) {
                summary
                if let now, !people.rows.isEmpty {
                    AdCard("\(now.label.str) 예식", help: "월 1회, 예식이 끝난 달 기준으로 모아서 보내요.") {
                        HStack(alignment: .firstTextBaseline) { Text("보낼 금액").ft(15, .medium, .ftSub); Spacer(); Text(AdText.won(sum)).ft(20, .bold, .ftInk).monospacedDigit().contentTransition(.numericText()) }
                    }
                }
            }
        } row: { g in
            AdRow(g.id, tags: [AdTag(tm: g.j.state)], lines: ["\(g.j.count.int.comma)건 · 결제 \(AdText.won(g.j.gross.int))"], right: AdText.won(g.j.net.int), rightSub: "수수료 \(AdText.won(g.j.fee.int))")
        } detail: { id in TmMcMonthDetail(mc: id, month: now?.key.str ?? "", feed: feed) }
        .tmFresh(feed, people)
    }

    // MARK: 계약별

    private var byDeal: some View {
        let base = feed.data.map(found)
        func n(_ s: String) -> String { base.map { b in " \(b.filter { s == "all" || $0.done.bool == (s == "done") }.count)" } ?? "" }
        return AdListPage("정산", list: deals, key: ["deal", st, sort, range.from, range.to, q].joined(separator: "|"),
                          fetch: AdList.local(feed, "정산을") { d in
                              found(d).filter { st == "all" || $0.done.bool == (st == "done") }
                                  .sorted { a, b in sort == "amt" ? a.gross.int > b.gross.int : sort == "old" ? (a.at.d ?? 0) < (b.at.d ?? 0) : (a.at.d ?? 0) > (b.at.d ?? 0) }
                                  .map { TmRow($0) }
                          },
                          search: ("고객 · 사회자 · 행사", $q), open: t == "deal" ? opening : "",
                          menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down", action: excel)] + TmAccount.menu(separated: true),
                          empty: !q.isEmpty || !range.isAll ? "찾는 정산이 없어요" : st == "done" ? "아직 끝난 정산이 없어요" : "기다리는 정산이 없어요") {
            VStack(spacing: 0) {
                segment
                AdFilterBar {
                    AdMenuChip("상태", $st, [("wait", "정산 대기" + n("wait")), ("done", "정산 완료" + n("done")), ("all", "전체" + n("all"))], always: true)
                    AdRangeChip($range)
                    AdMenuChip("순서", $sort, TmPaymentsPage.sorts, always: true)
                    feeChip
                }
            }
        } summary: { summary } row: { x in
            AdRow("\(x.j.customer.str)님", lines: [x.j.event.text ?? "—", "\(x.j.when.text ?? "—") · \(x.j.mc.text ?? "미배정") · 결제 \(AdText.won(x.j.gross.int))"], right: AdText.won(x.j.net.int))
                .overlay(alignment: .bottomTrailing) { Self.done(x.j.done.bool) }
        } detail: { id in TmSettleDetail(id: id, feed: feed) }
        .tmFresh(feed, deals)
    }
    private func excel() {
        AdExcel.share("TM_정산", deals.rows, [
            .init("사회자") { $0.j.mc.str }, .init("고객") { $0.j.customer.str }, .init("행사") { $0.j.event.str }, .init("결제일") { $0.j.when.str },
            .init("결제금액") { "\($0.j.gross.int)" }, .init("정산액") { "\($0.j.net.int)" }, .init("상태") { $0.j.done.bool ? "정산 완료" : "정산 대기" },
        ])
    }
}

private struct TmMcMonthDetail: View {
    let mc: String
    let month: String
    let feed: TmFeed
    var body: some View {
        let m = feed.data?.months.arr.first { $0.key.str == month }, g = m?.people.arr.first { $0.mc.str == mc }
        AdDetail("\(m?.label.str ?? "") 정산") {
            if let m, let g {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(mc) 사회자").ft(15, .medium, .ftSub)
                    AdMoneyHero(amount: g.net.int, tag: AdTag(tm: g.state))
                }
                AdNote("월 1회 정산이라 건별로 보내지 않아요. 이 달 정산액 \(AdText.won(g.net.int))을 한 번에 보내요.")
                AdSec("계산") {
                    AdInfo([.init("건수", "\(g.count.int.comma)건"), .won("결제 금액", g.gross.int), .won("수수료 \(TmSettlementsPage.pct(feed.data?.fee.d))", g.fee.int), .won("정산액", g.net.int)])
                }
                AdSec("\(m.label.str) 예식 정산 내역", count: "\(g["rows"].arr.count)") {
                    VStack(spacing: 0) {
                        ForEach(g["rows"].arr.map { TmRow($0) }) { r in
                            TmLine("\(r.j.customer.str)님 · \(AdText.won(r.j.net.int))", [r.j.event.text ?? "—", "결제 \(r.j.when.text ?? "—") · \(AdText.won(r.j.gross.int))"], tags: [TmSettlementsPage.done(r.j.done.bool)])
                        }
                    }
                }
            } else if feed.data == nil { AdDetailSkeleton() } else { FTEmpty("이 달 정산이 이제 없어요").frame(minHeight: 260) }
        }
        .tmDetail(feed)
    }
}

private struct TmSettleDetail: View {
    let id: String
    let feed: TmFeed
    var body: some View {
        let x = feed.data?["rows"].arr.first { $0.id.str == id }
        AdDetail("정산") {
            if let x {
                VStack(alignment: .leading, spacing: 6) {
                    Text(x.mc.text.map { "\($0) 사회자" } ?? "사회자 미배정").ft(15, .medium, .ftSub)
                    AdMoneyHero(amount: x.net.int, tag: TmSettlementsPage.done(x.done.bool))
                }
                AdSec("계산") {
                    AdInfo([.won("결제 금액", x.gross.int), .won("수수료 \(TmSettlementsPage.pct(feed.data?.fee.d))", x.fee.int), .won("정산액", x.net.int), .init("결제일", x.when.text ?? "—")])
                }
                AdSec("행사") { AdInfo([.init("고객", "\(x.customer.str)님"), .init("행사", x.event.text ?? "—")]) }
            } else if feed.data == nil { AdDetailSkeleton() } else { FTEmpty("이 정산이 이제 없어요").frame(minHeight: 260) }
        }
        .tmDetail(feed)
    }
}
