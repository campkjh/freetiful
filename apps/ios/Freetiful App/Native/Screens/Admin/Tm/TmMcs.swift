import SwiftUI

/// TM 사회자(웹 /admin/tm/mcs) — 응대 관리(지원 → 배정) | 현황(지원 · 선정 · 정산 · 프로필 카드)
struct TmMcsPage: View {
    @State private var feed = TmFeed("mcs")
    @State private var list = AdList<TmRow>()
    @State private var t: String
    @State private var q: String
    @State private var sort: String
    @State private var naming = false
    @State private var alone = false
    @Environment(\.adTop) private var top
    private let opening: String
    private static let sorts = [("won", "선정 많은순"), ("applied", "지원 많은순"), ("pend", "정산 대기 금액순"), ("rate", "평점순")]

    init(_ open: AdOpen) {
        _t = State(initialValue: open["t"] == "people" ? "people" : ""); _q = State(initialValue: open["q"]); _sort = State(initialValue: open.or("sort", "won"))
        opening = open["open"]
    }
    var body: some View {
        TmPage("사회자", feed) { if t == "people" { people } else if AdLook.desk { manage } else { desk } }
            .tmTabs("/admin/tm/mcs", t, $alone) { t = $0 }
    }
    private var tabs: [FTBarItem] { TmTab.items(alone, "/admin/tm/mcs", t) { t = $0 } }
    /// 맥 — 왼쪽 설정 칸(정원 · 실명 · 선점 화면) | 배정
    private var manage: some View {
        AdDeskSplit(title: "사회자", rail: "설정", items: tabs, refresh: { await feed.pull() }) {
            TmDeskFilters(feed: feed) { cap($0, was: $1) }
        } content: {
            TmFail(feed: feed, what: "사회자를")
            if feed.data != nil || feed.error == nil { TmDeskView(d: feed.data?.desk, feed: feed) }
        }
    }
    private var segment: some View { TmSegment($t, [("", "응대 관리"), ("people", "현황")]) }

    // MARK: 응대 관리

    private var desk: some View {
        let d = feed.data?.desk
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    TmFail(feed: feed, what: "사회자를").id("위")
                    if d != nil || feed.error == nil { TmDeskView(d: d, feed: feed) }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 32)
            }
            .ftRefresh { await feed.pull() }
            .adTopBar {
                VStack(spacing: 0) {
                    segment
                    if let d {
                        AdFilterBar {
                            TmSetChip("응대 정원", d.cap.str, d.caps.arr.map { ($0.str, "정원 \($0.str)명") }) { cap(Int($0) ?? 0, was: d.cap.int) }
                            Button { naming = true } label: { AdChipLabel(text: "사회자 이름") }.buttonStyle(.plain)
                            Button { FTNav.shared.openExternal(d.pageUrl.str) } label: { AdChipLabel(text: "선점 화면 열기") }.buttonStyle(.plain).accessibilityHint("사회자가 지원할 때 보는 화면이에요")
                        }
                    }
                }
            }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
        .adBar("사회자", items: [.more(TmAccount.menu())])
        .ftSheet(isPresented: $naming) { TmNamesSheet(feed: feed) }
    }
    private func cap(_ value: Int, was: Int) {
        guard value > 0, value != was, !feed.busy else { return }
        Task {
            if await feed.act(["action": "config", "key": "mcCap", "value": value]) != nil {
                TmUndo.shared.show("응대 정원을 \(value)명으로 바꿨어요") { Task { await feed.act(["action": "config", "key": "mcCap", "value": was]) } }
            }
        }
    }

    // MARK: 현황

    private var people: some View {
        AdListPage("사회자", list: list, key: "\(sort)|\(q)",
                   fetch: AdList.local(feed, "사회자를") { d in
                       func by(_ x: J) -> Double { sort == "applied" ? x.applied.d ?? 0 : sort == "pend" ? x.pending.amount.d ?? 0 : sort == "rate" ? x.rate.d ?? 0 : x.won.d ?? 0 }
                       return d.people.arr.filter { TmText.hit(q, $0.name.str + $0.area.str + $0.tags.strings.joined()) }.enumerated()
                           .sorted { a, b in by(a.element) == by(b.element) ? a.offset < b.offset : by(a.element) > by(b.element) }.map { TmRow($0.element) }
                   },
                   unit: "명", search: ("이름 · 지역 · 분야", $q), open: t == "people" ? opening : "", menu: TmAccount.menu(), items: tabs, empty: "찾는 사회자가 없어요",
                   blank: AdLook.desk ? FTEmpty("찾는 사회자가 없어요", button: "찾는 말 지우기") { q = "" } : nil, cols: AdLook.desk ? TmCols.people : []) {
            VStack(spacing: 0) { segment; AdFilterBar { TmSortChip(value: $sort, options: Self.sorts) } }
        } summary: {
            let all = feed.data?.people.arr
            func total(_ f: (J) -> Int) -> Int? { all.map { $0.reduce(0) { $0 + f($1) } } }
            return TmStats(feed, "사회자를", [
                AdStat("등록 사회자", all?.count, unit: "명"),
                AdStat("누적 지원", total { $0.applied.int }, unit: "회", help: "시연용 기준값에 실제 지원을 더한 숫자예요."),
                AdStat("누적 선정", total { $0.won.int }, unit: "회", help: "시연용 기준값에 실제 배정을 더한 숫자예요."),
                AdStat("정산 대기", total { $0.pending.count.int }, unit: "건", sub: total { $0.pending.amount.int }.map { "보낼 금액 \(AdText.won($0))" }),
            ])
        } row: { x in
            AdRow(x.j.name.str, photo: .some(x.j.photo.text), lines: [[x.j.area.str, x.j.tags.strings.joined(separator: " · ")].filter { !$0.isEmpty }.joined(separator: " · "), "평점 \(x.j.rate.str) · 지원 \(x.j.applied.int.comma) · 선정 \(x.j.won.int.comma)회(\(x.j.winRate.str)%)"],
                  right: x.j.pending.count.int > 0 ? AdText.won(x.j.pending.amount.int) : nil, rightSub: x.j.pending.count.int > 0 ? "정산 대기 \(x.j.pending.count.int.comma)건" : nil)
        } detail: { id in TmMcDetail(id: id) }
        .panel(500)
        .tmFresh(feed, list)
    }
}

/// 맥 조절 칸 — 응대 정원 · 사회자 실명 · 사회자가 보는 화면
private struct TmDeskFilters: View {
    let feed: TmFeed
    let cap: (Int, Int) -> Void
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if let d = feed.data?.desk {
            TmSetChip("응대 정원", d.cap.str, d.caps.arr.map { ($0.str, "\($0.str)명") }, help: "결제 전 신청 한 건에 응대할 수 있는 사회자 수예요. 차면 닫혀요.", chip: "정원 \(d.cap.str)명") { cap(Int($0) ?? 0, d.cap.int) }
            if look == .rail {
                DAGroup("사회자 이름", help: TmNamesSheet.help) { TmNameFields(feed: feed) }
                DAGroup("사회자 선점 화면", help: "사회자가 지원할 때 보는 화면이에요.") { DAWide("새 창으로 열기") { FTNav.shared.openExternal(d.pageUrl.str) } }
            }
        }
    }
}

/// 결제 완료 고객에게 사회자 배정 · 결제 전 신청
private struct TmDeskView: View {
    let d: J?
    let feed: TmFeed
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav

    private func name(_ mc: String) -> String { d?.names.arr.first { $0.mc.str == mc }?.name.text ?? "" }
    private func shown(_ mc: String) -> String { let n = name(mc); return n.isEmpty ? mc : n }
    private var stats: [AdStat] {
        [
            AdStat("결제 완료 · 배정 대기", d?.toAssign.int, unit: "건", tone: (d?.toAssign.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
            AdStat("응대 모집 중", d?["open"].int, unit: "건", sub: "정원 미달"),
            AdStat("응대 마감", d?.full.int, unit: "건", sub: d.map { "정원 \($0.cap.int)명" }, help: AdLook.desk ? nil : "결제 전 신청 한 건에 응대할 수 있는 사회자 수예요. 차면 닫혀요."),
            AdStat("배정 완료", d?.assigned.int, unit: "건"),
        ]
    }

    var body: some View { if AdLook.desk { desk } else { phone } }

    // MARK: 맥 — 웹과 같은 배치

    @ViewBuilder private var desk: some View {
        let rows = d?.paid.arr ?? [], before = d?.before.arr, cap = max(1, d?.cap.int ?? 3)
        AdStats(stats).padding(.bottom, 20)
        DABlock("결제 완료 고객", note: rows.isEmpty ? nil : "\(rows.count)") {
            if d == nil { FTSkeleton(nil, 220, radius: 14) } else if rows.isEmpty { TmNone("결제를 마친 고객이 없어요") } else {
                TmLines { ForEach(rows.map { TmRow($0, id: $0.room.str) }) { p in line(p.j) } }
            }
        }
        DABlock("결제 전 신청", note: before?.isEmpty == false ? "\(before?.count ?? 0)" : nil) {
            TmTable(rows: before?.map { TmRow($0, id: $0.room.str) }, cols: TmCols.before(cap, open: { TmGo.room($0, nav) }, name: shown), empty: "결제 전 신청이 없어요", skeleton: 6)
        }
    }
    private func line(_ p: J) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Button { TmGo.room(p.room.int, nav) } label: { Text(p.name.str).ft(14, .semibold, DA.ink, lh: 1.45) }.buttonStyle(.plain)
                Text([p.region.text, p.ev.text].compactMap { $0 }.joined(separator: " · ")).ft(12.5, .regular, DA.mute, lh: 1.45)
                if let place = p.place.text { Text(place).ft(12.5, .regular, DA.mute, lh: 1.45) }
            }
            .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
            if let who = p.claimedBy.text { AdTag("\(shown(who)) 배정", .green) }
            else if p.apps.strings.isEmpty { Text("지원한 사회자가 아직 없어요").ft(12.5, .regular, DA.mute, lh: 1.45) }
            else { HStack(spacing: 5) { ForEach(p.apps.strings, id: \.self) { mc in DAButton("\(shown(mc)) 배정", .blue, small: true, flat: true) { assign(p, mc) } } }.fixedSize().disabled(feed.busy).opacity(feed.busy ? 0.45 : 1) }
        }
        .padding(.vertical, 10)
    }

    // MARK: 아이폰

    @ViewBuilder private var phone: some View {
        AdCard { AdStats(stats, columns: wide ? 4 : 2) }
        if wide { HStack(alignment: .top, spacing: 12) { paid; before } } else { paid; before }
    }
    private var paid: some View {
        let rows = d?.paid.arr ?? []
        return AdCard("결제 완료 고객", note: rows.isEmpty ? nil : "\(rows.count)") {
            if d == nil { FTSkeleton(nil, 150, radius: 16) } else if rows.isEmpty { TmNone("결제를 마친 고객이 없어요") } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(rows.map { TmRow($0, id: $0.room.str) }) { p in
                        VStack(alignment: .leading, spacing: 8) {
                            TmLine(p.j.name.str, [[p.j.region.text, p.j.ev.text].compactMap { $0 }.joined(separator: " · "), p.j.place.text],
                                   tags: p.j.claimedBy.text.map { [AdTag("\(shown($0)) 배정", .green)] } ?? []) { TmGo.room(p.j.room.int, nav) }
                            if p.j.claimedBy.text == nil {
                                if p.j.apps.strings.isEmpty { Text("지원한 사회자가 아직 없어요").ft(14, .medium, .ftHint) } else {
                                    FTFlow(gap: 8, lineGap: 8) { ForEach(p.j.apps.strings, id: \.self) { mc in FTPill(title: "\(shown(mc)) 배정", height: 36) { assign(p.j, mc) }.disabled(feed.busy) } }
                                }
                            }
                        }
                        .padding(.bottom, 10)
                    }
                }
            }
        }
    }
    private var before: some View {
        let rows = d?.before.arr ?? [], cap = max(1, d?.cap.int ?? 3)
        return AdCard("결제 전 신청", note: rows.isEmpty ? nil : "\(rows.count)") {
            if d == nil { FTSkeleton(nil, 260, radius: 16) } else if rows.isEmpty { TmNone("결제 전 신청이 없어요") } else {
                LazyVStack(spacing: 0) {
                    ForEach(rows.map { TmRow($0, id: $0.room.str) }) { r in
                        let apps = r.j.apps.strings
                        TmLine(r.j.name.str, [[r.j.region.text, r.j.ev.text, r.j["product"].text].compactMap { $0 }.joined(separator: " · "), "\(apps.isEmpty ? "응대 사회자 없음" : apps.map(shown).joined(separator: ", ")) · \(TmText.ago(r.j.at))"],
                               tags: [AdTag("\(apps.count)/\(cap)", apps.count >= cap ? .red : .orange)]) { TmGo.room(r.j.room.int, nav) }
                    }
                }
            }
        }
    }
    /// 배정 — 선정 · 미선정 알림과 고객 알림톡이 바로 나가고 되돌릴 수 없다
    private func assign(_ p: J, _ mc: String) {
        guard !feed.busy else { return }
        let real = name(mc), who = real.isEmpty ? mc : real, others = p.apps.arr.count - 1
        let message = "\(mc)에게 선정 알림\(others > 0 ? ", 다른 지원자 \(others)명에게 미선정 알림" : "")이 바로 가요."
            + (real.isEmpty ? "\n사회자 실명이 비어 있어서 고객에게는 배정 알림톡이 가지 않아요." : "\n고객에게는 ‘\(real)’ 이름으로 배정 알림톡이 가요.") + "\n배정한 뒤에는 되돌릴 수 없어요."
        Task {
            guard await nav.confirm("\(p.name.str)님 예식을 \(who)에게 배정할까요?", message, ok: "배정하기") else { return }
            await feed.act(["action": "assign", "room": p.room.int, "mc": mc], ok: "\(p.name.str)님 예식을 \(who)에게 배정했어요")
        }
    }
}

/// 사회자 실명 — 배정 완료 알림톡에 나가는 이름
private struct TmNamesSheet: View {
    static let help = "배정 완료 알림톡에 이 이름이 나가요. 비워 두면 고객에게 배정 알림톡을 보내지 않아요."
    let feed: TmFeed
    var body: some View { FTSheet("사회자 이름", desc: Self.help) { TmNameFields(feed: feed) } }
}
private struct TmNameFields: View {
    let feed: TmFeed
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach((feed.data?.desk.names.arr ?? []).map { TmRow($0, id: $0.mc.str) }) { x in
                TmSaveField(label: x.id, placeholder: "실명", value: x.j.name.str, limit: 20) { name in
                    await feed.act(["action": "mcName", "mc": x.id, "name": name], ok: "\(x.id) 이름을 저장했어요") != nil
                }
            }
        }
    }
}

/// 사회자 한 명 — 활동 · 정산 | 프로필 카드
struct TmMcDetail: View {
    let id: String
    @State private var feed: TmFeed
    @State private var tab = "work"
    init(id: String) { self.id = id; _feed = State(initialValue: TmFeed("mcs", open: id)) }

    var body: some View {
        let m = feed.data.flatMap { $0.detail.id.str == id ? $0.detail : nil }
        AdDetail(m.map { "\($0.name.str) 사회자" } ?? "사회자") {
            if let m {
                if AdLook.desk {
                    VStack(alignment: .leading, spacing: 18) {
                        DASeg(items: [("work", "활동 · 정산"), ("card", "프로필 카드")], value: $tab)
                        if tab == "card" { deskCard(m) } else { facts(m) }
                    }
                    .padding(.bottom, -14) // 회색 칸 바로 아래에 금이 선다(웹 ad3-tm-kv 아래 4)
                    if tab == "card" { cardMore(m) } else { workMore(m) }
                } else {
                    Picker("사회자 상세", selection: $tab) { Text("활동 · 정산").tag("work"); Text("프로필 카드").tag("card") }.pickerStyle(.segmented)
                    if tab == "card" { card(m) } else { facts(m); workMore(m) }
                }
            } else if feed.data != nil, feed.fresh { FTEmpty("이 사회자를 찾지 못했어요").frame(minHeight: 260) }
            else if feed.error != nil { TmFail(feed: feed, what: "사회자를") } else { AdDetailSkeleton() }
        } foot: {
            if let m, tab == "card", let url = m.cardUrl.text { FTButton("고객에게 보이는 카드 열기") { FTNav.shared.openExternal(url) } }
        }
        .tmDetail(feed, own: true)
    }

    private func facts(_ m: J) -> some View {
        TmFacts([("지원 횟수", "\(m.applied.int.comma)회"), ("선정 횟수", "\(m.won.int.comma)회"), ("선정률", "\(m.winRate.str)%"), ("지금 진행", "\(m.running.int.comma)건")])
    }
    /// 맥 프로필 — 큰 사진 · 별점, 한 줄 말, 분야, 숫자 네 칸
    @ViewBuilder private func deskCard(_ m: J) -> some View {
        HStack(spacing: 14) {
            DAAvatar(m.photo.text, m.name.str, 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.name.str).ft(19, .bold, DA.ink, ls: -0.57)
                HStack(spacing: 8) { HStack(spacing: 3) { TmCols.spark; Text(m.rate.str).ft(13, .regular, DA.mute, lh: 1.45) }; Text("후기 \(m.reviews.int.comma)건").ft(13, .regular, DA.mute, lh: 1.45) }.monospacedDigit()
            }
        }
        if let line = m.line.text { Text(line).ft(14, .regular, DA.text, lh: 1.65) }
        if !m.tags.strings.isEmpty { DAFlow(gap: CGSize(width: 5, height: 5)) { ForEach(m.tags.strings, id: \.self) { AdTag($0, .blue) } }.padding(.top, -8) }
        cardFacts(m)
    }
    private func cardFacts(_ m: J) -> some View {
        TmFacts([("경력", "\(m.years.int)년"), ("활동 지역", m.area.str), ("사진", "\(m.photos.arr.count)장"), ("영상", "\(m.videos.arr.count)개")])
    }
    @ViewBuilder private func workMore(_ m: J) -> some View {
        AdSec("정산") {
            TmFacts([("정산 대기", "\(m.pending.count.int.comma)건"), ("보낼 금액", AdText.won(m.pending.amount.int)), ("정산 완료", "\(m.done.count.int.comma)건"), ("보낸 금액", AdText.won(m.done.amount.int))])
        }
        AdSec("지원 현황", count: m.live.arr.isEmpty ? nil : "\(m.live.arr.count)", help: "지금 실제로 쌓인 지원만 보여 줘요.") {
            if m.live.arr.isEmpty { TmNone("지금 쌓인 지원 내역이 없어요") } else {
                TmLines { ForEach(Array(m.live.arr.enumerated()), id: \.offset) { _, l in TmLine(l.name.str, [[l.ev.text, l.region.text].compactMap { $0 }.joined(separator: " · ")], tags: [AdTag(tm: l.result)]) } }
            }
        }
        AdSec("정산 내역 (수수료 \(m.feePercent.str)% 제외)", count: m.settlements.arr.isEmpty ? nil : "\(m.settlements.arr.count)") {
            if m.settlements.arr.isEmpty { TmNone("정산 내역이 없어요") } else {
                TmLines {
                    ForEach(m.settlements.arr.map { TmRow($0) }) { x in
                        TmLine("\(x.j.customer.str)님 · \(AdText.won(x.j.net.int))", [x.j.event.text ?? "—", "결제 \(x.j.when.text ?? "—") · \(AdText.won(x.j.gross.int))"], tags: [AdTag(x.j.done.bool ? "완료" : "대기", x.j.done.bool ? .green : .orange)])
                    }
                }
            }
        }
        AdSec("진행(선정) 이력", count: m.history.arr.isEmpty ? nil : "\(m.history.arr.count)", help: "지원 · 선정 횟수와 지난 이력에는 시연용 기준값이 포함돼 있어요. ‘지원 현황’은 실제로 쌓인 것만 보여 줘요.") {
            TmLines {
                ForEach(Array(m.history.arr.enumerated()), id: \.offset) { _, h in TmLine("\(h.customer.str)님 · \(AdText.won(h.amount.int))", [h.event.str], tags: [AdTag(tm: h.run), AdTag(tm: h.state)]) }
            }
        }
    }

    @ViewBuilder private func card(_ m: J) -> some View {
        AdPersonHero(name: m.name.str, photo: m.photo.text, sub: "평점 \(m.rate.str) · 후기 \(m.reviews.int.comma)건", tags: m.tags.strings.map { AdTag($0, .blue) })
        if let line = m.line.text { Text(line).ft(17, .semibold, .ftInk2, lh: 1.5) }
        cardFacts(m)
        cardMore(m)
    }
    @ViewBuilder private func cardMore(_ m: J) -> some View {
        AdSec("주요 경력") {
            if m.career.strings.isEmpty { TmNone("등록된 경력이 없어요") } else if AdLook.desk {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(m.career.strings, id: \.self) { c in
                        HStack(alignment: .firstTextBaseline, spacing: 0) { Text(c).ft(14, .regular, DA.text, lh: 1.75).fixedSize(horizontal: false, vertical: true).padding(.leading, 18) }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) { ForEach(m.career.strings, id: \.self) { Text($0).ft(15, .medium, .ftInk2, lh: 1.5).fixedSize(horizontal: false, vertical: true) } }
            }
        }
        if let intro = m.intro.text { AdSec("소개") { Text(intro).ft(AdLook.desk ? 14 : 15, AdLook.desk ? .regular : .medium, AdLook.desk ? DA.text : .ftInk2, lh: AdLook.desk ? 1.65 : 1.6) } }
        AdSec("사진 · 영상") {
            let photos = m.photos.strings
            VStack(alignment: .leading, spacing: 10) {
                if !photos.isEmpty, AdLook.desk {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                        ForEach(Array(photos.enumerated()), id: \.offset) { i, src in
                            Button { FTPhotoViewer.show(photos, at: i) { "tm-photo-\(id)-\($0)" } } label: {
                                Color(ft: 0xF4F4F6).aspectRatio(3 / 4, contentMode: .fit).overlay(alignment: .top) { FTImage(src, side: 200) }
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).ftZoomSource("tm-photo-\(id)-\(i)", radius: 14)
                            }
                            .buttonStyle(DAPress()).accessibilityLabel("\(m.name.str) 사진 \(i + 1)")
                        }
                    }
                } else if !photos.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(Array(photos.enumerated()), id: \.offset) { i, src in
                            Button { FTPhotoViewer.show(photos, at: i) { "tm-photo-\(id)-\($0)" } } label: {
                                FTImage(src, side: 140).frame(height: 120).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).ftZoomSource("tm-photo-\(id)-\(i)", radius: 12)
                            }
                            .buttonStyle(FTPress()).accessibilityLabel("\(m.name.str) 사진 \(i + 1)")
                        }
                    }
                }
                if m.videos.arr.isEmpty { Text("등록된 영상이 없어요").ft(AdLook.desk ? 13 : 14, AdLook.desk ? .regular : .medium, AdLook.desk ? DA.mute : .ftHint) } else {
                    ForEach(m.videos.arr.map { TmRow($0, id: $0.url.str) }) { v in TmLine(v.j.title.str, ["영상 보기"]) { FTPhotoViewer.show(media: [FTMedia(src: v.id, isVideo: true)]) } }
                }
            }
        }
    }
}
