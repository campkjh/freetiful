import SwiftUI

// 맥 — 퀵매칭 · 웨딩MC · 비즈MC 유입 분석. 웹 landing-analytics/Landing 과 같은 배치:
//   [조절 칸 | 숫자 여섯 / (달력 · 유입 경로 둘 · 광고 효율 · 유입 상세 | 방문 기록 292)]

struct LandingDesk: View {
    @Bindable var model: LandingModel
    let leave: () -> Bool
    @State private var dim = "source"
    var body: some View {
        AdDeskSplit(title: "페이지별 유입 분석", rail: "보기 바꾸기", key: model.page.rawValue, onBack: leave, refresh: { await model.reload() }) {
            LandingRail(model: model, dim: $dim)
        } content: {
            LandingBody(model: model, dim: dim)
        }
        .background { if model.dirty { Button("저장하기") { Task { await model.save() } }.keyboardShortcut("s", modifiers: .command).opacity(0).accessibilityHidden(true) } }
    }
    static let dims: [(id: String, title: String, n: Int?)] = [("source", "들어온 곳", nil), ("medium", "매체", nil), ("campaign", "캠페인", nil)]
}

/// 조절 칸(달 → 하루 광고비 → 기간 → 나눠 보기)과 걸린 칩
private struct LandingRail: View {
    @Bindable var model: LandingModel
    @Binding var dim: String
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if look == .rail {
            DAGroup("달", help: "달력 · 이번 달 숫자 · 광고 효율이 이 달 기준이에요.") { DAMonth(month: $model.month) }
            DAGroup("\(model.cur.no)월 하루 광고비", help: "채널마다 하루에 쓰는 돈이에요. 고치면 오른쪽 비용이 바로 다시 계산되고, 저장해야 남아요. 메타는 인스타그램 · 페이스북 · 스레드를 합친 값이에요.") { spend }
        } else {
            DASetChip("\(model.cur.no)월", model.month == AdMonthChip.now ? nil : { model.month = AdMonthChip.now })
        }
        OpsRangeChip(range: Binding(get: { model.range }, set: { model.pick($0) }), presets: LandingModel.presets, base: OpsRange.d30, name: "기간", help: "유입 상세와 방문 기록이 이 기간을 따라요.")
        if look == .rail {
            DAGroup("나눠 보기", help: "유입 상세를 무엇으로 나눌지 골라요.") { OpsPicks(options: LandingDesk.dims, value: $dim) }
        } else if dim != "source", let hit = LandingDesk.dims.first(where: { $0.id == dim }) { DASetChip(hit.title) { dim = "source" } }
    }
    private var spend: some View {
        VStack(alignment: .leading, spacing: 10) {
            DABoxed { ForEach(OpsChannel.all) { c in DAField(c.name) { OpsWon(won(c.id), digits: 9) } } }
            if model.dirty {
                HStack(spacing: 6) {
                    DAButton("저장하기", .blue, busy: model.saving) { Task { await model.save() } }.help("저장하기 ⌘S")
                    DAButton("되돌리기") { withAnimation(DA.ease) { model.undoSpend() } }.disabled(model.saving)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(DA.ease, value: model.dirty)
    }
    private func won(_ id: String) -> Binding<Int> {
        Binding(get: { model.daily(id) }, set: { model.setDaily(id, $0) })
    }
}

// MARK: - 내용

private struct LandingBody: View {
    let model: LandingModel
    let dim: String
    @Environment(\.daWidth) private var room
    /// 왼쪽 묶음의 높이 — 방문 기록이 따라 내려갈 끝
    @State private var tall: CGFloat = 0
    /// 한눈에 보이는 높이
    @State private var sight: CGFloat = 700
    var body: some View {
        if !model.errors.isEmpty { OpsErr(what: "유입 기록을") { await model.reload() } }
        AdStats(numbers + money).gridded().padding(.top, 1).padding(.bottom, 30)
        if room > 860 {
            HStack(alignment: .top, spacing: 34) {
                VStack(alignment: .leading, spacing: 0) { left(30) }.frame(maxWidth: .infinity, alignment: .topLeading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                LandingLog(model: model, limit: max(320, sight - 28)).padding(.leading, 24)
                    .overlay(alignment: .leading) { Rectangle().fill(DA.line).frame(width: 1) }
                    .frame(width: 292)
                    .onGeometryChange(for: CGFloat.self) { $0.bounds(of: .scrollView)?.height ?? 700 } action: { sight = $0 }
                    // 아래로 내려가도 위에 붙어 따라온다(웹 position: sticky)
                    .visualEffect { [tall] view, at in view.offset(y: max(0, min(-at.frame(in: .scrollView).minY, tall - at.size.height))) }
            }
        } else {
            left(room > 760 ? 30 : 0)
            LandingLog(model: model, limit: 560).padding(.top, 24).overlay(alignment: .top) { Rectangle().fill(DA.line).frame(height: 1) }
        }
    }

    private var numbers: [AdStat] {
        let conv = model.page.conv, no = model.cur.no, day = model.day, data = model.data
        let visits = AdStat("\(model.dayName) 방문", day?.visits, unit: "회", sub: model.now.map { "어제 \($0.yesterday.visits.comma)회" }, help: "같은 기기가 한 번 들어오면 1회예요.")
        return [
            model.picked == nil ? visits : visits.noted(Text("오늘로 돌아가기")) { withAnimation(DA.ease) { model.backToToday() } },
            AdStat("\(model.dayName) \(conv)", day?.conversions, unit: "건", sub: "전환율 \(day?.cvr ?? "—")", help: "신청서를 끝까지 보낸 건이에요.", tone: AdTone.green.fg),
            AdStat("\(no)월 방문", data?.exact.visits, unit: "회", sub: data.map { "지난달 같은 기간 \($0.before.visits.comma)회" }),
            AdStat("\(no)월 \(conv)", data?.exact.conversions, unit: "건", sub: "전환율 \(data?.exact.cvr ?? "—")", tone: AdTone.green.fg),
        ]
    }
    private var money: [AdStat] {
        let conv = model.page.conv, data = model.data, ad = model.total
        return [
            AdStat("\(model.cur.no)월 광고비", data == nil ? nil : ad.spend, unit: "원", sub: ad.daily > 0 ? "하루 \(AdText.won(ad.daily)) × \(model.spendDays)일" : "하루 광고비를 넣어 주세요"),
            AdStat("\(conv) 1건당", data == nil ? nil : ad.perConversion.map { Int($0.rounded()) }, unit: "원", sub: ad.perVisit.map { "방문 1회당 \(OpsText.won($0))" }, help: "광고 채널로 들어온 신청 1건에 든 광고비예요.", tone: .ftBlueDeep),
        ]
    }

    @ViewBuilder private func left(_ gap: CGFloat) -> some View {
        LandingDeskCalendar(model: model)
        DACols(gap: gap) {
            DABlock("\(model.dayName) 유입 경로") { sources(model.day?.bySource, "\(model.dayName) 방문이 아직 없어요", 4).id(model.dayName) }
        } b: {
            DABlock("\(model.cur.no)월 유입 경로") { sources(model.data?.exact.bySource, "\(model.cur.no)월에는 방문이 없어요", 4).id(model.month) }
        }
        LandingDeskAds(model: model)
        inflow
    }
    @ViewBuilder private func sources(_ rows: [OpsBucket]?, _ empty: String, _ wait: Int) -> some View {
        if let rows { if SourceRows.live(rows).isEmpty { OpsNone(empty) } else { LandingDeskRows(rows: rows, conv: model.page.conv) } } else { DATopWait(n: wait) }
    }
    private var inflow: some View {
        let stat = model.shown?.stat, rows = dim == "medium" ? stat?.byMedium : dim == "campaign" ? stat?.byCampaign : stat?.bySource
        let sum = [model.range.isAll ? "전체 기간" : model.period, "방문 \((stat?.visits ?? 0).comma)회", "\(model.page.conv) \((stat?.conversions ?? 0).comma)건", "전환율 \(OpsText.pct1(stat?.rate ?? 0))"].joined(separator: " · ")
        return DABlock("유입 상세", note: sum) {
            if let rows {
                if SourceRows.live(rows).isEmpty { OpsNone("이 기간에는 기록이 없어요") } else { LandingDeskRows(rows: rows, conv: model.page.conv, icon: dim == "source", first: 8).id("\(dim)\(model.period)") }
            } else { DATopWait(n: 5) }
        }
    }
}

/// 들어온 곳마다 — 순위 · 아이콘 · 이름과 비율 · 막대 · 방문과 신청
private struct LandingDeskRows: View {
    let rows: [OpsBucket]
    let conv: String
    var icon = true
    var first = 5
    var body: some View {
        let live = SourceRows.live(rows), total = Double(live.reduce(0) { $0 + $1.visits }), most = Double(max(1, live.map(\.visits).max() ?? 1))
        let at = Dictionary(live.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        DATopRows(rows: live.enumerated().map { i, r in AdTopRow(id: r.key, no: i + 1, title: OpsSource.name(r.key), right: "\(r.visits.comma)회", rightSub: "\(conv) \(r.conversions.comma)") }, first: first, unit: "곳",
                  bar: { row in at[row.id].map { Double($0.visits) / most } },
                  lead: { row in icon ? AnyView(OpsDeskIcon(key: row.id)) : nil },
                  beside: { row in total > 0 ? at[row.id].map { OpsText.pct1(Double($0.visits) / total) } : nil },
                  good: { row in (at[row.id]?.conversions ?? 0) > 0 })
    }
}
/// 들어온 곳 아이콘 — 그림이 없으면 회색 네모에 첫 글자(ad3-src)
struct OpsDeskIcon: View {
    let key: String
    var size: CGFloat = 28
    var body: some View {
        if OpsSource.icon(key) != nil { OpsSourceIcon(key: key, size: size).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)) } else {
            Text(OpsSource.name(key).prefix(1)).ft(12, .semibold, DA.mute).frame(width: size, height: size).background(DA.frame, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).accessibilityHidden(true)
        }
    }
}
private struct DATopWait: View {
    let n: Int
    var body: some View { VStack(spacing: 14) { ForEach(0..<n, id: \.self) { _ in FTSkeleton(nil, 36, radius: 10) } } }
}

// MARK: - 달력

private struct LandingDeskCalendar: View {
    let model: LandingModel
    /// 지난달 같은 기간과 견준 한마디
    private var say: Text {
        guard let data = model.data else { return Text(AdMonthChip.text(model.month)) }
        let a = data.exact.visits, b = data.before.visits
        if a == 0, b == 0 { return Text("아직 방문이 없어요") }
        if b == 0 { return Text("지난달 같은 기간에는 방문이 없었어요") }
        let p = Int((Double(abs(a - b)) / Double(b) * 100).rounded())
        if p < 5 { return Text("지난달 같은 기간과 비슷해요") }
        return Text("지난달 같은 기간보다 방문이 \(Text("\(p)%").font(.ft(18, .bold)).foregroundStyle(a > b ? Color.ftBlue : AdTone.red.fg)) \(a > b ? "늘었어요" : "줄었어요")")
    }
    private func tip(_ d: String) -> String {
        let v = model.data?.days[d], visits = v?.visits ?? 0, got = v?.conversions ?? 0, daily = Double(model.total.daily), conv = model.page.conv
        var out = ["\(OpsText.md(d)) 방문 \(visits.comma)회", "\(conv) \(got.comma)건"]
        if daily > 0, visits > 0 { out.append("방문 1회당 \(OpsText.won(daily / Double(visits)))") }
        if daily > 0, got > 0 { out.append("\(conv) 1건당 \(OpsText.won(daily / Double(got)))") }
        return out.joined(separator: " · ")
    }
    var body: some View {
        let cur = model.cur, today = AdText.ymd(), columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        VStack(alignment: .leading, spacing: 0) {
            say.ft(18, .semibold, DA.ink, ls: -0.45).frame(minHeight: 28).padding(.bottom, 12)
            HStack(spacing: 4) { ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { Text($0).ft(12.5, .medium, DA.dis).frame(maxWidth: .infinity) } }.frame(height: 26).padding(.top, 4)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(cur.cells, id: \.self) { d in
                    let off = d < cur.first || d > cur.last || d > today
                    LandingDay(no: Int(d.suffix(2)) ?? 0, off: off, today: d == today, on: model.picked == d, visits: off ? 0 : model.data?.days[d]?.visits ?? 0, got: off ? 0 : model.data?.days[d]?.conversions ?? 0, tip: off ? "" : tip(d)) {
                        FTHaptic.select(); withAnimation(DA.ease) { model.toggle(d) }
                    }
                }
            }
            .padding(.top, 4)
            HStack(spacing: 14) { Spacer(); Text("방문").ft(12.5, .medium, .ftBlue); Text(model.page.conv).ft(12.5, .medium, AdTone.green.fg) }.padding(.top, 8)
        }
        .padding(.bottom, 30)
    }
}
/// 달력 한 칸 — 날 · 방문(파랑) · +신청(초록)
private struct LandingDay: View {
    let no: Int
    let off: Bool
    let today: Bool
    let on: Bool
    let visits: Int
    let got: Int
    let tip: String
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: tap) {
            VStack(spacing: 0) {
                Text("\(no)").ft(15.5, today || on ? .semibold : .medium, off ? DA.off : today || on ? DA.ink : DA.sub).frame(height: 20)
                Text(visits > 0 ? visits.comma : " ").ft(11.5, .semibold, .ftBlue).minimumScaleFactor(0.7).frame(height: 16).padding(.top, 2)
                Text(got > 0 ? "+\(got.comma)" : " ").ft(11.5, .semibold, AdTone.green.fg).minimumScaleFactor(0.7).frame(height: 16)
            }
            .monospacedDigit().lineLimit(1).padding(.top, 7).padding(.bottom, 7).padding(.horizontal, 2).frame(maxWidth: .infinity)
            .background(on ? .white : today || over && !off ? Color(ft: 0xF6F6F8) : .clear, in: shape).overlay { if on { shape.strokeBorder(DA.dark, lineWidth: 1) } }.contentShape(shape)
        }
        .buttonStyle(DAPress(scale: 0.98)).allowsHitTesting(!off).onHover { over = $0 }.help(tip)
        .accessibilityLabel(tip.isEmpty ? "\(no)일" : tip).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - 광고 효율 표

private struct LandingDeskAds: View {
    let model: LandingModel
    @Environment(\.daWidth) private var room
    /// 칸의 몫(채널 · 방문 · 견적 · 1건당 · 방문 1회당) — 좁으면 마지막 칸을 접는다
    private var tight: Bool { room <= 540 }
    private var parts: [CGFloat] { tight ? [1.4, 0.6, 0.7, 1] : [1.5, 0.7, 0.8, 1, 1] }
    private var gap: CGFloat { tight ? 6 : 10 }
    var body: some View {
        DABlock("\(model.cur.no)월 광고 효율", help: "하루 광고비 × \(model.spendDays)일로 계산해요. 이번 달은 오늘까지만 세요.") {
            VStack(spacing: 0) {
                head
                ForEach(model.ads) { line($0) }
                line(model.total)
            }
        }
    }
    private var head: some View {
        OpsShare(parts: parts, gap: gap) {
            ForEach(Array(["채널", "방문", model.page.conv, "1건당", "방문 1회당"].prefix(parts.count).enumerated()), id: \.offset) { i, name in
                Text(name).ft(12.5, .medium, DA.mute).lineLimit(1).frame(maxWidth: .infinity, alignment: i == 0 ? .leading : .trailing)
            }
        }
        .frame(height: 36).overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
    }
    private func line(_ r: OpsAdRow) -> some View {
        let all = r.id == "all", size: CGFloat = tight ? 13 : 14
        return OpsShare(parts: parts, gap: gap) {
            HStack(spacing: 10) {
                if !all { OpsDeskIcon(key: r.id, size: 24) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.name).ft(size, all ? .semibold : .medium, DA.ink)
                    Text(r.daily > 0 ? "하루 \(AdText.won(r.daily))" : "광고비 없음").ft(12, all ? .semibold : .regular, DA.mute)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            cell(r.visits.comma, size, all)
            VStack(alignment: .trailing, spacing: 1) {
                Text(r.conversions.comma).ft(size, .semibold, r.conversions > 0 ? AdTone.green.fg : all ? DA.ink : DA.text)
                Text(r.visits > 0 ? OpsText.pct1(Double(r.conversions) / Double(r.visits)) : "—").ft(12, all ? .semibold : .regular, DA.mute)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            cell(r.perConversion.map(OpsText.won) ?? "—", size, all)
            if !tight { cell(r.perVisit.map(OpsText.won) ?? "—", size, all) }
        }
        .monospacedDigit().lineLimit(1).frame(minHeight: 56)
        .overlay(alignment: .bottom) { if !all { Rectangle().fill(DA.hair).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }
    private func cell(_ text: String, _ size: CGFloat, _ all: Bool) -> some View {
        Text(text).ft(size, all ? .semibold : .regular, all ? DA.ink : DA.text).contentTransition(.numericText()).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// 몫대로 나눈 한 줄(grid 의 fr) — 세로는 가운데
struct OpsShare: Layout {
    let parts: [CGFloat]
    let gap: CGFloat
    private func widths(_ all: CGFloat, _ n: Int) -> [CGFloat] {
        let use = Array(parts.prefix(n)), sum = max(0.01, use.reduce(0, +)), rest = max(0, all - gap * CGFloat(max(0, n - 1)))
        return use.map { rest * $0 / sum }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let all = proposal.width.map { $0.isFinite ? $0 : 600 } ?? 600, w = widths(all, subviews.count)
        return CGSize(width: all, height: zip(subviews, w).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (v, w) in zip(subviews, widths(bounds.width, subviews.count)) { v.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .init(width: w, height: nil)); x += w + gap }
    }
}

// MARK: - 방문 기록

/// 날마다 묶어 최근 순. 높이가 넘치면 이 칸만 따로 넘기고, 아래는 흐리게 사라진다
private struct LandingLog: View {
    let model: LandingModel
    let limit: CGFloat
    @State private var high: CGFloat = 200
    private struct Day: Identifiable { let id: String; let got: Int; let rows: [OpsVisit] }
    private func days(_ visits: [OpsVisit]) -> [Day] {
        var order: [String] = [], groups: [String: [OpsVisit]] = [:]
        for v in visits { if groups[v.day] == nil { order.append(v.day) }; groups[v.day, default: []].append(v) }
        return order.map { d in let rows = groups[d] ?? []; return Day(id: d, got: rows.filter(\.converted).count, rows: rows) }
    }
    private func name(_ d: String) -> String { d == AdText.ymd() ? "오늘" : d == AdText.ymd(daysAgo: 1) ? "어제" : OpsText.md(d) }
    private static let help = "들어온 곳은 광고 주소의 표시로 알고, 없으면 바로 앞에 보던 사이트로 짐작해요. 의뢰 · 연결 · 결제는 이 방문에서 보낸 의뢰를 따라가요. 예전 기록은 누구인지 모를 수 있어요."

    var body: some View {
        let visits = model.shown?.visits
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                Text("방문 기록").ft(16, .semibold, DA.ink, ls: -0.4)
                if let visits { Text("\(model.range.isAll ? "전체 기간" : model.period) · 최근 \(visits.count.comma)건").ft(13, .medium, DA.mute).monospacedDigit() }
                AdHelp(Self.help)
                Spacer(minLength: 0)
            }
            .lineLimit(1).frame(height: 28)
            ScrollView {
                Group {
                    if let visits { if visits.isEmpty { OpsNone("이 기간에는 방문이 없어요") } else { list(days(visits)) } } else { DATopWait(n: 7) }
                }
                .padding(.bottom, 20).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
            }
            .scrollIndicators(.never).frame(height: min(high, limit - 40))
            .mask { VStack(spacing: 0) { Rectangle(); LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 36) } }
            .id("\(model.range.from)|\(model.range.to)")
        }
    }
    private func list(_ days: [Day]) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(days) { day in
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text(name(day.id)).ft(13, .semibold, DA.ink); Spacer(); Text("\(day.rows.count.comma)건" + (day.got > 0 ? " · \(model.page.conv) \(day.got)" : "")).ft(13, .medium, DA.mute) }.monospacedDigit().frame(minHeight: 20).padding(.bottom, 4)
                    ForEach(Array(day.rows.enumerated()), id: \.element.id) { i, v in
                        if i > 0 { Rectangle().fill(DA.hair).frame(height: 1) }
                        row(v)
                    }
                }
            }
        }
    }
    private func row(_ v: OpsVisit) -> some View {
        HStack(spacing: 11) {
            OpsDeskIcon(key: v.source.isEmpty ? "바로" : v.source)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(v.name).ft(14, .medium, DA.ink).lineLimit(1)
                    if v.contact { AdTag("문의한 사람").small() }
                    Spacer(minLength: 4)
                    Text(OpsText.clock(v.at)).ft(12, .regular, DA.mute).monospacedDigit()
                }
                .frame(minHeight: 21)
                Text(v.from).ft(12.5, .regular, DA.mute).lineLimit(1).frame(minHeight: 18).padding(.top, 1)
                HStack(spacing: 4) {
                    ForEach(v.steps, id: \.yes) { step in AdTag(step.on == true ? step.yes : step.on == false ? step.no : "\(step.no.prefix(2)) 모름", step.on == true ? step.tone : .gray).small() }
                }
                .padding(.top, 7)
            }
        }
        .padding(.vertical, 10).accessibilityElement(children: .combine)
    }
}
