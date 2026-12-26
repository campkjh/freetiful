import SwiftUI

/// TM 상담의 표 칸 — 웹 admin/tm/* 의 cols 와 같은 폭 · 차례
@MainActor
enum TmCols {
    /// '보일 칸'으로 끌 수 없는 표(웹에서도 고르기가 없는 것)
    private static func still(_ cols: [AdCol<TmRow>]) -> [AdCol<TmRow>] { cols.map { var c = $0; c.fixed = true; return c } }
    private static func num(_ text: String) -> some View { DA1(text, color: DA.text).monospacedDigit() }
    /// 두 줄까지 보이는 행사 이름
    private static func event(_ text: String?) -> some View {
        Text(text ?? "—").ft(14, .medium, DA.ink, lh: 1.4).lineLimit(2).multilineTextAlignment(.leading).help(text ?? "")
    }
    private static func host(_ name: String?) -> some View { Group { if let name { DA1(name) } else { DA2("미배정") } } }
    static func star(_ rate: String) -> some View {
        HStack(spacing: 3) { spark; DA1(rate).monospacedDigit() }
    }
    /// 평점 별 — 웹 IcStar 13(그림 자체는 그 안의 10.5)
    static var spark: some View { Mo("star", 10.5, Color(ft: 0xFFC342)).frame(width: 13, height: 13) }

    static let pages: [AdCol<TmRow>] = [
        AdCol("page", "페이지") { p, narrow in VStack(alignment: .leading, spacing: 1) { DA1(p.id, bold: true); if narrow { DA2("신청 \(p.j.applies.int.comma)건") } } },
        AdCol("kind", "구분", .px(90), p: 3) { AdTag($0.j.kind.str).small() },
        AdCol("visits", "방문", .px(100), align: .trailing) { num("\($0.j.visits.int.comma)회") },
        AdCol("applies", "신청", .px(90), p: 2, align: .trailing) { num("\($0.j.applies.int.comma)건") },
        AdCol("rate", "전환율", .px(96), align: .trailing) { p in AdTag(TmText.percent(p.j.rate.d ?? 0), (p.j.rate.d ?? 0) >= 10 ? .green : .gray).small() },
    ]

    static let customers: [AdCol<TmRow>] = [
        AdCol("who", "고객") { c in
            HStack(spacing: 11) {
                DAAvatar(nil, c.j.name.str, 36)
                VStack(alignment: .leading, spacing: 1) { DA1(c.j.name.str); DATel(c.id, size: 12.5) }
            }
        },
        AdCol("n", "신청", .px(110), p: 3) { DATwo("\($0.j.count.int.comma)건", $0.j.paid.int > 0 ? "계약 \($0.j.paid.int.comma)건" : nil) },
        AdCol("last", "최근 신청", p: 2) { DATwo($0.j["last"].ev.text ?? "—", $0.j["last"].region.text) },
        AdCol("by", "마지막 답장", .px(140), p: 4) { DA1($0.j["last"].lastBy.text ?? "—") },
        AdCol("st", "상태", .px(96)) { AdTag(tm: $0.j["last"].status).small() },
        AdCol("at", "첫 신청일", .px(110), p: 3, align: .trailing) { num(TmText.day($0.j.firstAt)) },
    ]
    static let hosts: [AdCol<TmRow>] = still([
        AdCol("who", "사회자") { DAWho($0.j.name.str, $0.j.area.str, photo: $0.j.photo.text) },
        AdCol("y", "경력", .px(80), p: 3, align: .trailing) { num("\($0.j.years.int)년") },
        AdCol("r", "평점", .px(90), align: .trailing) { star($0.j.rate.str) },
        AdCol("v", "후기", .px(80), p: 3, align: .trailing) { num("\($0.j.reviews.int.comma)건") },
        AdCol("t", "분야", p: 2) { m in let tags = m.j.tags.strings.joined(separator: " · "); DA1(tags).help(tags) },
    ])

    static func payments(_ feed: TmFeed, confirm: @escaping (J) -> Void) -> [AdCol<TmRow>] {
        [
            AdCol("who", "고객", .px(150)) { x, narrow in
                VStack(alignment: .leading, spacing: 1) { DATwo("\(x.j.customer.str)님", x.j.staff.text, bold: true); if narrow, let event = x.j.event.text { DA2(event) } }
            },
            AdCol("mc", "사회자", .px(110), p: 4) { host($0.j.mc.text) },
            AdCol("ev", "행사", p: 2) { event($0.j.event.text) },
            AdCol("amt", "결제 금액", .px(124), align: .trailing) { DATwo(AdText.won($0.j.amount.int), $0.j.method.str, bold: true, align: .trailing) },
            AdCol("at", "결제일", .px(104), p: 3, align: .trailing) { num($0.j.when.str) },
            AdCol("rf", "환불", .px(100), p: 5) { AdTag($0.j.refund.str).small() },
            AdCol("st", "상태", .px(156)) { x in
                HStack(spacing: 5) {
                    AdTag(tm: x.j.tag).small()
                    if x.j.settle.isObject { AdTag(tm: x.j.settle).small() }
                    if x.j.confirm.isObject { DAButton(x.j.confirm.label.str, .blue, small: true, flat: true) { confirm(x.j) }.disabled(feed.busy).opacity(feed.busy ? 0.45 : 1) }
                }
            },
        ]
    }

    static let months: [AdCol<TmRow>] = still([
        AdCol("mc", "사회자") { DA1($0.id, bold: true) },
        AdCol("n", "건수", .px(70), p: 2, align: .trailing) { num("\($0.j.count.int.comma)건") },
        AdCol("gross", "결제 금액", .px(120), p: 3, align: .trailing) { num(AdText.won($0.j.gross.int)) },
        AdCol("fee", "수수료", .px(110), p: 4, align: .trailing) { num(AdText.won($0.j.fee.int)) },
        AdCol("net", "정산액", .px(124), align: .trailing) { DA1(AdText.won($0.j.net.int), bold: true).monospacedDigit() },
        AdCol("st", "상태", .px(96)) { AdTag(tm: $0.j.state).small() },
    ])
    static let deals: [AdCol<TmRow>] = [
        AdCol("who", "고객", .px(120)) { x, narrow in VStack(alignment: .leading, spacing: 1) { DA1("\(x.j.customer.str)님", bold: true); if narrow, let event = x.j.event.text { DA2(event) } } },
        AdCol("mc", "사회자", .px(110), p: 3) { host($0.j.mc.text) },
        AdCol("ev", "행사", p: 2) { event($0.j.event.text) },
        AdCol("at", "결제일", .px(104), p: 4, align: .trailing) { num($0.j.when.text ?? "—") },
        AdCol("gross", "결제 금액", .px(110), p: 4, align: .trailing) { num(AdText.won($0.j.gross.int)) },
        AdCol("net", "정산액", .px(124), align: .trailing) { DATwo(AdText.won($0.j.net.int), "수수료 \(AdText.won($0.j.fee.int))", bold: true, align: .trailing) },
        AdCol("st", "상태", .px(96)) { TmSettlementsPage.done($0.j.done.bool).small() },
    ]

    static func staff(_ feed: TmFeed) -> [AdCol<TmRow>] {
        still([
            AdCol("who", "계정") { x, narrow in
                let role = TmStaffPage.seat(feed.data, x.id)?.admin == true ? "관리자" : "상담원"
                VStack(alignment: .leading, spacing: 1) {
                    DATwo(x.j.name.text ?? x.id, x.j.name.text == nil ? "\(role) · 이름 없음" : "\(x.id) · \(role)", bold: true)
                    if narrow { DA2(TmStaffPage.shift(x.j)) }
                }
            },
            AdCol("phone", "전화번호", .px(134), p: 4) { num($0.j.phone.text ?? "—") },
            AdCol("mail", "이메일(로그인)", .px(210), p: 3) { DATwo($0.j.email.text ?? "—", TmStaffPage.account($0.j)?.text ?? "계정이 없어요") },
            AdCol("time", "근무시간", .px(178), p: 2) { num(TmStaffPage.shift($0.j)) },
            AdCol("on", "알림", .px(66)) { TmFlip(title: "\($0.id) 알림", seat: $0.id, key: "on", value: $0.j.on.bool, feed: feed) },
            AdCol("duty", "지금", .px(84)) { AdTag($0.j.duty.bool ? "근무 중" : "근무 외", $0.j.duty.bool ? .green : .gray).small() },
        ])
    }

    static func sent(open: @escaping (J) -> Void) -> [AdCol<TmRow>] {
        [
            AdCol("at", "보낸 시각", .px(144)) { num(TmText.when($0.j.at)) },
            AdCol("to", "받는 사람", .px(160), p: 2) { DA1($0.j.to.str) },
            AdCol("kind", "종류") { a, narrow in VStack(alignment: .leading, spacing: 1) { DA1(a.j.kind.str); if narrow { DA2(a.j.to.str) } } },
            AdCol("r", "결과", .px(150)) { AdTag(tm: $0.j.result).small() },
            AdCol("go", "열기", .px(74), p: 3, align: .trailing) { a in
                if a.j.chat.bool || a.j.url.text != nil { OpsLink(text: a.j.chat.bool ? "상담" : "열기") { open(a.j) } } else { DA2("—") }
            },
        ]
    }
    static let templates: [AdCol<TmRow>] = still([
        AdCol("name", "템플릿") { DATwo($0.id, $0.j.when.str, bold: true) },
        AdCol("to", "받는 사람", .px(90), p: 3) { AdTag($0.j.to.str, .tm($0.j.toTone.str)).small() },
        AdCol("btn", "버튼", .px(130), p: 5) { DA1($0.j.button.str) },
        AdCol("rv", "솔라피", .px(80)) { AdTag($0.j.review.str, TmAlimtalkPage.tone($0.j.review.str)).small() },
        AdCol("use", "사용", .px(80), p: 4) { AdTag($0.j.used.bool ? "사용" : "미사용", $0.j.used.bool ? .blue : .gray).small() },
        AdCol("link", "코드 연결", .px(84), p: 5, help: "지금 코드에서 발송 기록이 남는지예요.") { x in if x.j.linked.bool { DA1("연결됨") } else { DA2("없음") } },
        AdCol("sent", "누적 발송", .px(84), p: 2, align: .trailing) { num("\($0.j["sent"].int.comma)건") },
    ])

    /// 결제 전 신청 — name = 사회자 번호를 실명으로
    static func before(_ cap: Int, open: @escaping (Int) -> Void, name: @escaping (String) -> String) -> [AdCol<TmRow>] {
        [
            AdCol("who", "신청자", .px(130)) { r, narrow in
                VStack(alignment: .leading, spacing: 1) {
                    Button { open(r.j.room.int) } label: { DA1(r.j.name.str, bold: true) }.buttonStyle(.plain)
                    if narrow { DA2("\(r.j.region.str) · \(r.j.ev.str)") }
                }
            },
            AdCol("plan", "상품", .px(120), p: 4) { DA1($0.j["product"].str) },
            AdCol("ev", "지역 · 행사일", p: 2) { DATwo($0.j.ev.text ?? "—", $0.j.region.text) },
            AdCol("at", "등록", .px(90), p: 4, align: .trailing) { num(TmText.ago($0.j.at)) },
            AdCol("apps", "응대 사회자", .px(190)) { r in
                let apps = r.j.apps.strings
                HStack(spacing: 5) { AdTag("\(apps.count)/\(cap)", apps.count >= cap ? .red : .orange).small(); DA2(apps.isEmpty ? "—" : apps.map(name).joined(separator: ", ")) }
            },
        ]
    }
    static let people: [AdCol<TmRow>] = still([
        AdCol("who", "사회자") { x in DAWho(x.j.name.str, [x.j.area.text, x.j.tags.strings.joined(separator: " · ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "), photo: x.j.photo.text) },
        AdCol("rate", "평점 · 후기", .px(100), p: 3) { x in VStack(alignment: .leading, spacing: 1) { star(x.j.rate.str); DA2("\(x.j.reviews.int.comma)건").monospacedDigit() } },
        AdCol("app", "지원", .px(66), p: 3, align: .trailing) { num("\($0.j.applied.int.comma)회") },
        AdCol("won", "선정", .px(92), p: 2, align: .trailing) { DATwo("\($0.j.won.int.comma)회", "선정률 \($0.j.winRate.str)%", align: .trailing) },
        AdCol("pend", "정산 대기", .px(116), align: .trailing) { settle($0.j.pending, bold: true) },
        AdCol("done", "정산 완료", .px(116), p: 4, align: .trailing) { settle($0.j.done, bold: false) },
    ])
    @ViewBuilder private static func settle(_ s: J, bold: Bool) -> some View {
        if s.count.int > 0 { DATwo(AdText.won(s.amount.int), "\(s.count.int.comma)건", bold: bold, align: .trailing) } else { DA2("—") }
    }
}

/// 직원의 켜고 끄기 — 누른 것을 먼저 움직여 두고, 저장이 안 되면 앞 값으로. row = 이름이 붙은 한 줄(상세)
struct TmFlip: View {
    let title: String
    let seat: String
    let key: String
    let value: Bool
    let feed: TmFeed
    var row = false
    var help: String?
    @State private var wish: Bool?
    var body: some View {
        if row { DASwitchRow(title, help: help, on: wish ?? value, set) } else { DASwitch(title, wish ?? value, set: set) }
    }
    private func set(_ next: Bool) {
        guard wish == nil, next != value else { return }
        wish = next
        Task { await feed.act(["action": "staffSet", "id": seat, "key": key, "value": next]); wish = nil }
    }
}

/// 목록 틀 밖에 놓는 표(유입 페이지 · 발송 기록 · 결제 전 신청) — 머리 40 · 줄 62 는 공용 것 그대로. rows 가 nil 이면 뼈대
struct TmTable: View {
    let rows: [TmRow]?
    let cols: [AdCol<TmRow>]
    let empty: String
    var button: String?
    var action: () -> Void = {}
    var skeleton = 4
    /// 다음 것을 받는 동안 흐리게
    var stale = false
    @Environment(\.daWidth) private var width
    var body: some View {
        let narrow = width <= 540, pad: CGFloat = narrow ? 6 : 10, inside = width - (width <= 620 ? 28 : 48)
        let shown = AdCol.fit(cols, width), widths = AdCol.widths(shown, inside)
        LazyVStack(alignment: .leading, spacing: 0) {
            AdDeskHeadRow(cols: shown, widths: widths, pad: pad)
            if let rows {
                if rows.isEmpty { FTEmpty(empty, button: button, action: action).frame(maxWidth: .infinity, minHeight: 220) }
                ForEach(rows) { r in AdDeskRow(item: r, cols: shown, widths: widths, pad: pad, narrow: narrow, on: false, tap: {}) }
            } else { ForEach(0..<skeleton, id: \.self) { AdDeskRowSkeleton(widths: widths, pad: pad, n: $0) } }
        }
        .opacity(stale ? 0.45 : 1).animation(.easeOut(duration: 0.18), value: stale)
    }
}
