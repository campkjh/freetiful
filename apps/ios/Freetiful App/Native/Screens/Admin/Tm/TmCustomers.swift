import SwiftUI

/// TM 고객(웹 /admin/tm/customers) — 가입 없이 신청서를 낸 고객(연락처 기준) | 등록 사회자
struct TmCustomersPage: View {
    @State private var feed = TmFeed("customers")
    @State private var people = AdList<TmRow>()
    @State private var mcs = AdList<TmRow>()
    @State private var t: String
    @State private var q: String
    @State private var range: AdRange
    @State private var alone = false
    @Environment(\.ftNav) private var nav
    private let opening: String

    init(_ open: AdOpen) {
        _t = State(initialValue: open["t"] == "mc" ? "mc" : ""); _q = State(initialValue: open["q"])
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        opening = open["open"]
    }
    var body: some View {
        TmPage("고객", feed) { if t == "mc" { hosts } else { customers } }
            .tmTabs("/admin/tm/customers", t, $alone) { t = $0; q = "" }
    }
    private var tabs: [FTBarItem] { TmTab.items(alone, "/admin/tm/customers", t) { t = $0; q = "" } }
    private var segment: some View { TmSegment(Binding(get: { t }, set: { t = $0; q = "" }), [("", "고객"), ("mc", "사회자")]) }

    private var customers: some View {
        AdListPage("고객", list: people, key: ["c", range.from, range.to, q].joined(separator: "|"),
                   fetch: AdList.local(feed, "고객을") { d in
                       d.customers.arr.filter { TmText.hit(q, $0.name.str + $0.phone.str) && TmText.inside($0.firstAt, range) }.map { TmRow($0, id: $0.phone.str) }
                   },
                   unit: "명", search: ("이름 · 연락처", $q), open: t == "mc" ? "" : opening,
                   menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down", action: excel)] + TmAccount.menu(separated: true), items: tabs,
                   empty: q.isEmpty && range.isAll ? "아직 신청한 고객이 없어요" : "찾는 고객이 없어요",
                   blank: AdLook.desk && !(q.isEmpty && range.isAll) ? FTEmpty("찾는 고객이 없어요", button: "거르기 풀기") { q = ""; range = .all } : nil, cols: AdLook.desk ? TmCols.customers : []) {
            VStack(spacing: 0) {
                segment
                AdFilterBar { AdRangeChip($range, presets: [(AdLook.desk ? "전체 기간" : "첫 신청일 전체", .all)] + AdRange.presets.dropFirst(), name: "첫 신청일") }
            }
        } row: { c in
            AdRow(c.j.name.str, tags: [AdTag(tm: c.j["last"].status)],
                  lines: [c.id, [c.j["last"].ev.text, c.j["last"].region.text].compactMap { $0 }.joined(separator: " · "), "첫 신청 \(TmText.day(c.j.firstAt)) · 마지막 답장 \(c.j["last"].lastBy.text ?? "—")"],
                  right: "신청 \(c.j.count.int.comma)건", rightSub: c.j.paid.int > 0 ? "계약 \(c.j.paid.int.comma)건" : nil)
        } detail: { id in TmCustomerDetail(phone: id, last: people[id]?.j["last"].room.int ?? 0) }
        .panel(480).excel("지금 거른 고객 그대로 내려받아요.")
        .tmFresh(feed, people)
    }
    private func excel() {
        AdExcel.share("TM_고객", people.rows, [
            .init("이름") { $0.j.name.str }, .init("연락처") { $0.id }, .init("신청") { "\($0.j.count.int)" }, .init("계약") { "\($0.j.paid.int)" },
            .init("최근 예식일") { $0.j["last"].ev.str }, .init("최근 지역") { $0.j["last"].region.str }, .init("마지막 답장") { $0.j["last"].lastBy.str }, .init("첫 신청일") { TmText.day($0.j.firstAt) },
        ])
    }

    private var hosts: some View {
        AdListPage("고객", list: mcs, key: "mc|" + q,
                   fetch: AdList.local(feed, "사회자를") { d in d.mcs.arr.filter { TmText.hit(q, $0.name.str + $0.area.str) }.map { TmRow($0) } },
                   unit: "명", search: ("사회자 이름 · 활동 지역", $q), menu: TmAccount.menu(), items: tabs, empty: "찾는 사회자가 없어요",
                   blank: AdLook.desk ? FTEmpty("찾는 사회자가 없어요", button: "찾는 말 지우기") { q = "" } : nil, cols: AdLook.desk ? TmCols.hosts : []) { segment } row: { m in TmMcRow(m: m.j) } detail: { id in TmMcDetail(id: id) }
        .desk(tap: { m in nav.push("/admin/tm/mcs?t=people&open=\(FTRoutes.escape(m.id))") })
        .tmFresh(feed, mcs)
    }
}

/// 사회자 한 줄 — 사진 · 이름 · 지역 · 평점
struct TmMcRow: View {
    let m: J
    var body: some View {
        AdRow(m.name.str, photo: .some(m.photo.text), lines: ["\(m.area.str) · 경력 \(m.years.int)년", m.tags.strings.joined(separator: " · ")],
              right: "★ \(m.rate.str)", rightSub: "후기 \(m.reviews.int.comma)건")
    }
}

/// 고객 한 명 — 신청 · 결제 · 받은 알림톡 · 최근 상담
struct TmCustomerDetail: View {
    let phone: String
    let last: Int
    @State private var feed: TmFeed
    @Environment(\.ftNav) private var nav
    init(phone: String, last: Int) {
        self.phone = phone; self.last = last
        _feed = State(initialValue: TmFeed("customers", open: phone))
    }
    var body: some View {
        let c = feed.data.flatMap { $0.detail.phone.str == phone ? $0.detail : nil }
        AdDetail("고객") {
            if let c { content(c) } else if feed.data != nil, feed.fresh { FTEmpty("이 고객을 찾지 못했어요").frame(minHeight: 260) }
            else if feed.error != nil { TmFail(feed: feed, what: "고객을") } else { AdDetailSkeleton() }
        } foot: {
            let room = c?.rooms.arr.first?.room.int ?? last
            if room > 0 { FTButton("채팅 열어서 응대하기") { TmGo.room(room, nav) } }
        }
        .tmDetail(feed, own: true)
    }
    @ViewBuilder private func content(_ c: J) -> some View {
        if AdLook.desk {
            VStack(alignment: .leading, spacing: 18) {
                TmHero(c.name.str) { HStack(spacing: 0) { DATel(phone, size: 13); Text(" · 가입 없이 신청서로 등록된 고객").ft(13, .regular, DA.mute, lh: 1.45) } }
                facts(c)
            }
            .padding(.bottom, -14) // 회색 칸 바로 아래에 금이 선다(웹 ad3-tm-kv 아래 4)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                Text(c.name.str).ft(22, .bold, .ftInk)
                HStack(spacing: 6) {
                    Button { nav.open("tel:" + FTPhone.digits(phone)) } label: { Text(phone).ft(15, .semibold, .ftBlueDeep) }.buttonStyle(FTPress())
                    Text("가입 없이 신청서로 등록된 고객").ft(14, .medium, .ftSub).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            facts(c)
        }
        lists(c)
    }
    private func facts(_ c: J) -> some View {
        TmFacts([("신청", "\(c.count.int.comma)건"), ("계약", "\(c.paid.int.comma)건"), ("결제 완료", AdText.won(c.paidAmount.int)), ("첫 신청일", TmText.day(c.firstAt))])
    }
    @ViewBuilder private func lists(_ c: J) -> some View {
        AdSec("신청 내역", count: "\(c.rooms.arr.count)") {
            TmLines {
                ForEach(c.rooms.arr.map { TmRow($0, id: $0.room.str) }) { r in
                    TmLine(r.j.when.str, [[r.j.place.text, r.j.mc.text.map { "사회자 \($0)" }].compactMap { $0 }.joined(separator: " · "), "\(TmText.day(r.j.at)) 신청 · \(r.j.lastBy.text.map { "마지막 답장 \($0)" } ?? "답장 전")"],
                           tags: [AdTag(tm: r.j.status)]) { TmGo.room(r.j.room.int, nav) }
                }
            }
        }
        AdSec("결제 내역", count: c.pays.arr.isEmpty ? nil : "\(c.pays.arr.count)") {
            if c.pays.arr.isEmpty { TmNone("결제 내역이 없어요") } else {
                TmLines { ForEach(Array(c.pays.arr.enumerated()), id: \.offset) { _, p in TmLine("\(p["product"].str) · \(p.amount.str)", ["\(p.method.str) · \(p.when.str)"], tags: [AdTag(tm: p.status)]) } }
            }
        }
        AdSec("받은 알림톡", help: "최근 6건이에요.") {
            if c.alims.arr.isEmpty { TmNone("받은 알림톡이 없어요") } else {
                TmLines { ForEach(Array(c.alims.arr.enumerated()), id: \.offset) { _, a in TmLine(a.kind.str, [TmText.when(a.at)], tags: [AdTag(tm: a.result)]) } }
            }
        }
        AdSec("최근 상담", count: [c.chat.ev.text, c.chat.region.text].compactMap { $0 }.joined(separator: " · ")) { TmLog(msgs: c.chat.msgs.arr) }
    }
}
