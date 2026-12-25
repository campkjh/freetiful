import Charts
import SwiftUI

// 유입 분석의 조각 — 달력 · 그래프 / 유입 경로 / 광고 효율 / 유입 상세

private let good = Color(ft: 0x35B47E)

/// 그달 날마다 — 달력으로 보거나 그래프로 본다. 날을 누르면 그날 기준으로
struct LandingCalendar: View {
    let model: LandingModel
    @State private var look = "cal"
    @State private var chosen: String?

    /// 지난달 같은 기간과 견준 한마디
    private var say: Text? {
        guard let data = model.data else { return nil }
        let a = data.exact.visits, b = data.before.visits
        if a == 0, b == 0 { return Text("아직 방문이 없어요") }
        if b == 0 { return Text("지난달 같은 기간에는 방문이 없었어요") }
        let p = Int((Double(abs(a - b)) / Double(b) * 100).rounded())
        if p < 5 { return Text("지난달 같은 기간과 비슷해요") }
        return Text("지난달 같은 기간보다 방문이 ") + Text("\(p)%").foregroundStyle(a > b ? AdTone.green.fg : AdTone.red.fg) + Text(a > b ? " 늘었어요" : " 줄었어요")
    }
    /// 그날의 방문 · 신청 / 하루 광고비로 나눈 비용(광고비가 있을 때만)
    private func tip(_ d: String) -> [String] {
        let v = model.data?.days[d], daily = model.total.daily, conv = model.page.conv
        var cost: [String] = []
        if daily > 0, let v, v.visits > 0 { cost.append("방문 1회당 \(OpsText.won(Double(daily) / Double(v.visits)))") }
        if daily > 0, let v, v.conversions > 0 { cost.append("\(conv) 1건당 \(OpsText.won(Double(daily) / Double(v.conversions)))") }
        return ["\(OpsText.md(d)) 방문 \((v?.visits ?? 0).comma)회 · \(conv) \((v?.conversions ?? 0).comma)건", cost.joined(separator: " · ")].filter { !$0.isEmpty }
    }
    private func tips(_ d: String) -> some View {
        let lines = tip(d)
        return VStack(alignment: .leading, spacing: 3) {
            Text(lines[0]).ft(15, .semibold, .ftInk2)
            Text(lines.count > 1 ? lines[1] : " ").ft(13, .medium, .ftSub)
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
    }

    var body: some View {
        let cur = model.cur, today = AdText.ymd()
        AdCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    (say ?? Text(AdMonthChip.text(model.month))).ft(17, .bold, .ftInk, lh: 1.4).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Picker("보는 모양", selection: $look.animation(.ftSpring)) { Text("달력").tag("cal"); Text("그래프").tag("chart") }.pickerStyle(.segmented).fixedSize()
                }
                if look == "cal" { grid(cur, today) } else { chart(cur.cells.filter { $0 >= cur.first && $0 <= min(cur.last, today) }) }
                if let day = look == "cal" ? model.picked : nil, day >= cur.first, day <= cur.last { tips(day) }
                HStack(spacing: 12) { Text("방문").ft(13, .semibold, .ftInk3); Text(model.page.conv).ft(13, .semibold, AdTone.green.fg) }
            }
        }
        .onChange(of: model.month) { _, _ in chosen = nil }
        .onChange(of: model.picked) { _, _ in chosen = nil }
    }

    private func grid(_ cur: OpsMonth, _ today: String) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { Text($0).ft(12, .medium, .ftHint).frame(height: 24) }
            ForEach(cur.cells, id: \.self) { d in
                let off = d < cur.first || d > cur.last || d > today, v = off ? nil : model.data?.days[d], on = model.picked == d
                Button { FTHaptic.select(); withAnimation(.easeOut(duration: 0.2)) { model.toggle(d) } } label: {
                    VStack(spacing: 1) {
                        Text("\(Int(d.suffix(2)) ?? 0)").ft(14, d == today || on ? .bold : .medium, off ? .ftDash : d == today || on ? .ftBlueDeep : .ftInk2)
                        Text((v?.visits ?? 0) > 0 ? (v?.visits ?? 0).comma : " ").ft(12, .semibold, .ftSub).minimumScaleFactor(0.7)
                        Text((v?.conversions ?? 0) > 0 ? "+\((v?.conversions ?? 0).comma)" : " ").ft(11, .bold, AdTone.green.fg).minimumScaleFactor(0.7)
                    }
                    .monospacedDigit().lineLimit(1).frame(maxWidth: .infinity).frame(height: 56)
                    .background(on ? Color.ftBlueSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.94)).disabled(off)
                .accessibilityLabel(off ? OpsText.md(d) : tip(d).joined(separator: " · ")).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func chart(_ days: [String]) -> some View {
        let now = chosen ?? model.picked.flatMap { days.contains($0) ? $0 : nil } ?? days.last, step = max(1, Int((Double(days.count) / 6).rounded(.up)))
        let labels = Set(days.enumerated().filter { ($0.offset - days.count + 1) % step == 0 }.map(\.element))
        VStack(alignment: .leading, spacing: 10) {
            if let now { tips(now) }
            Chart(days, id: \.self) { d in
                let v = model.data?.days[d]
                BarMark(x: .value("날", d), y: .value("방문", v?.visits ?? 0), width: .ratio(0.62), stacking: .unstacked)
                    .foregroundStyle(d == now ? Color.ftBlue : Color(ft: 0xC9DEFB)).clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4, style: .continuous))
                BarMark(x: .value("날", d), y: .value(model.page.conv, v?.conversions ?? 0), width: .ratio(0.62), stacking: .unstacked)
                    .foregroundStyle(good).clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous))
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { v in AxisValueLabel(collisionResolution: .disabled) { if let d = v.as(String.self), labels.contains(d) { Text(OpsText.dot(d)).ft(11, .medium, .ftHint).fixedSize() } } } }
            .opsScrub($chosen)
            .frame(height: 180)
        }
    }
}

// MARK: - 유입 경로

struct SourceCard: View {
    let title: String
    let rows: [OpsBucket]?
    let conv: String
    let empty: String
    var body: some View {
        AdCard(title, inset: 0) {
            if let rows { if SourceRows.live(rows).isEmpty { Text(empty).ft(15, .medium, .ftHint).padding(.horizontal, 18) } else { SourceRows(rows: rows, conv: conv).id(title) } } else { AdTopSkeleton(n: 4) }
        }
    }
}
/// 들어온 곳마다 — 순위 · 아이콘 · 비중 막대 · 방문과 신청
struct SourceRows: View {
    let rows: [OpsBucket]
    let conv: String
    var icon = true
    var first = 5
    @State private var all = false
    @State private var grown = false
    static func live(_ rows: [OpsBucket]) -> [OpsBucket] { rows.filter { $0.visits > 0 || $0.conversions > 0 } }

    var body: some View {
        let live = Self.live(rows), total = live.reduce(0) { $0 + $1.visits }, most = Double(max(1, live.map(\.visits).max() ?? 1))
        VStack(spacing: 0) {
            ForEach(Array((all ? live : Array(live.prefix(first))).enumerated()), id: \.element.key) { i, r in
                HStack(spacing: 10) {
                    Text("\(i + 1)").ft(15, .bold, i < 3 ? .ftBlue : .ftHint).monospacedDigit().frame(width: 18)
                    if icon { OpsSourceIcon(key: r.key) }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(OpsSource.name(r.key)).ft(15, .semibold, .ftInk).lineLimit(1)
                            if total > 0 { Text(OpsText.pct1(Double(r.visits) / Double(total))).ft(13, .medium, .ftHint).monospacedDigit().lineLimit(1).layoutPriority(1) }
                        }
                        GeometryReader { box in
                            Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(Color(ft: 0x9CC3FA)).frame(width: grown ? max(3, box.size.width * Double(r.visits) / most) : 0) }
                        }
                        .frame(height: 4)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(r.visits.comma)회").ft(15, .semibold, .ftInk)
                        Text("\(conv) \(r.conversions.comma)").ft(13, .medium, r.conversions > 0 ? AdTone.green.fg : .ftHint)
                    }
                    .monospacedDigit().lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 18).padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
            if live.count > first {
                Button { withAnimation(.ftSpring) { all.toggle() } } label: {
                    Text(all ? "접기" : "\(live.count - first)곳 더 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
        }
        .onAppear { withAnimation(.ftOut(0.8)) { grown = true } }
    }
}

// MARK: - 광고 효율

struct LandingAds: View {
    let model: LandingModel
    let edit: () -> Void
    var body: some View {
        let rows = model.ads, conv = model.page.conv
        AdCard("\(model.cur.no)월 광고 효율", help: "하루 광고비 × \(model.spendDays)일로 계산해요. 이번 달은 오늘까지만 세요.", inset: 0) { FTPill(title: "하루 광고비", action: edit) } content: {
            if model.data == nil { AdTopSkeleton(n: 5) } else {
                VStack(spacing: 0) {
                    ForEach(rows + [model.total]) { r in
                        if r.id == "all" { Rectangle().fill(Color.ftFill).frame(height: 1).padding(.horizontal, 18).padding(.vertical, 6) }
                        line(r, conv)
                    }
                }
            }
        }
    }
    private func line(_ r: OpsAdRow, _ conv: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if r.id != "all" { OpsSourceIcon(key: r.id).padding(.top, 4) }
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).ft(15, .semibold, .ftInk)
                Text(r.daily > 0 ? "하루 \(AdText.won(r.daily))" : "광고비 없음").ft(13, .medium, .ftHint)
                HStack(spacing: 4) {
                    Text("방문 \(r.visits.comma)").foregroundStyle(Color.ftSub)
                    Text("· \(conv) \(r.conversions.comma)").foregroundStyle(r.conversions > 0 ? AdTone.green.fg : Color.ftSub)
                    if r.visits > 0 { Text("(\(OpsText.pct1(Double(r.conversions) / Double(r.visits))))").foregroundStyle(Color.ftHint) }
                }
                .font(.ft(13, .medium)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                price("1건당", r.perConversion, 15, .ftInk)
                price("방문 1회당", r.perVisit, 13, .ftSub)
            }
            .fixedSize()
        }
        .monospacedDigit()
        .padding(.horizontal, 18).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
    private func price(_ name: String, _ value: Double?, _ size: CGFloat, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(name).ft(12, .medium, .ftHint)
            Text(value.map(OpsText.won) ?? "—").ft(size, .semibold, value == nil ? .ftMute : color).contentTransition(.numericText())
        }
    }
}

// MARK: - 유입 상세

struct LandingDetail: View {
    let model: LandingModel
    @State private var dim = "source"
    var body: some View {
        let stat = model.shown?.stat, conv = model.page.conv
        let rows = dim == "medium" ? stat?.byMedium : dim == "campaign" ? stat?.byCampaign : stat?.bySource
        AdCard("유입 상세", inset: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text([model.period, stat.map { "방문 \($0.visits.comma)회" }, stat.map { "\(conv) \($0.conversions.comma)건" }, stat.map { "전환율 \(OpsText.pct1($0.rate))" }].compactMap { $0 }.joined(separator: " · "))
                    .ft(14, .medium, .ftSub, lh: 1.5).padding(.horizontal, 18)
                Picker("나눠 보기", selection: $dim) { Text("들어온 곳").tag("source"); Text("매체").tag("medium"); Text("캠페인").tag("campaign") }.pickerStyle(.segmented).padding(.horizontal, 18)
                if let rows {
                    if SourceRows.live(rows).isEmpty { Text("이 기간에는 기록이 없어요").ft(15, .medium, .ftHint).padding(.horizontal, 18).padding(.vertical, 12) }
                    else { SourceRows(rows: rows, conv: conv, icon: dim == "source", first: 8).id("\(dim)\(model.period)") }
                } else { AdTopSkeleton(n: 5) }
            }
        }
    }
}

// MARK: - 방문 기록

/// 날마다 묶어 최근 순 — 누가 · 어디서 · 언제 · 그 뒤 어디까지 갔는지
struct VisitLog: View {
    let model: LandingModel
    /// 오른쪽 칸이면 처음부터 모두, 아래에 붙으면 열두 건 먼저
    var all = false
    @State private var more = false

    private struct Day: Identifiable { let id: String; let count: Int; let got: Int; let rows: [OpsVisit] }
    private func days(_ visits: [OpsVisit]) -> [Day] {
        var order: [String] = [], groups: [String: [OpsVisit]] = [:]
        for v in visits { if groups[v.day] == nil { order.append(v.day) }; groups[v.day, default: []].append(v) }
        var left = all || more ? Int.max : 12
        return order.compactMap { d in
            guard left > 0, let rows = groups[d] else { return nil }
            let shown = Array(rows.prefix(left))
            left -= shown.count
            return Day(id: d, count: rows.count, got: rows.filter(\.converted).count, rows: shown)
        }
    }
    private func name(_ d: String) -> String { d == AdText.ymd() ? "오늘" : d == AdText.ymd(daysAgo: 1) ? "어제" : OpsText.md(d) }

    var body: some View {
        let visits = model.shown?.visits
        AdCard("방문 기록", note: visits.map { "\(model.period) · 최근 \($0.count.comma)건" },
               help: "들어온 곳은 광고 주소의 표시로 알고, 없으면 바로 앞에 보던 사이트로 짐작해요. 의뢰 · 연결 · 결제는 이 방문에서 보낸 의뢰를 따라가요. 예전 기록은 누구인지, 이어진 의뢰 · 결제가 있는지 모를 수 있어요.", inset: 0) {
            if let visits {
                if visits.isEmpty { Text("이 기간에는 방문이 없어요").ft(15, .medium, .ftHint).padding(.horizontal, 18) } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(days(visits)) { day in
                            HStack(spacing: 6) {
                                Text(name(day.id)).ft(14, .bold, .ftInk2)
                                Text("\(day.count.comma)건" + (day.got > 0 ? " · \(model.page.conv) \(day.got)" : "")).ft(13, .medium, .ftHint)
                            }
                            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 4)
                            ForEach(day.rows) { row($0) }
                        }
                        if !all, visits.count > 12 {
                            Button { withAnimation(.ftSpring) { more.toggle() } } label: {
                                Text(more ? "접기" : "\((visits.count - 12).comma)건 더 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress())
                        }
                    }
                }
            } else { AdTopSkeleton(n: 7) }
        }
    }
    private func row(_ v: OpsVisit) -> some View {
        HStack(alignment: .top, spacing: 10) {
            OpsSourceIcon(key: v.source.isEmpty ? "바로" : v.source).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(v.name).ft(15, .semibold, .ftInk).lineLimit(1)
                    if v.contact { AdTag("문의한 사람") }
                    Spacer(minLength: 4)
                    Text(OpsText.clock(v.at)).ft(13, .medium, .ftHint).monospacedDigit()
                }
                Text(v.from).ft(13, .medium, .ftSub, lh: 1.4).lineLimit(1)
                FTFlow(gap: 4, lineGap: 4) {
                    ForEach(v.steps, id: \.yes) { step in AdTag(step.on == true ? step.yes : step.on == false ? step.no : "\(step.no.prefix(2)) 모름", step.on == true ? step.tone : .gray) }
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}
