import SwiftUI

// 맥 — 페이지별 인사이트. 웹 landing-analytics/PageInsights 의 조절 칸 · 숫자 여섯 · 날마다 막대 · 상세

/// 조절 칸(기간 → 막대로 볼 것 → 찾기 → 등급)과 걸린 칩(기간 → 등급 → 찾는 말)
struct InsightRail: View {
    @Binding var range: AdRange
    @Binding var by: String
    @Binding var query: String
    @Binding var tier: String
    let tiers: [(id: String, title: String, n: Int?)]
    let presets: [OpsRange.Preset]
    @Environment(\.adFilterLook) private var look
    static let help = "방문자가 많은 순으로 더해 전체의 절반까지는 메인, 85%까지는 서브, 나머지는 마이너예요. 관리자 화면과 로봇은 세지 않아요."
    var body: some View {
        OpsRangeChip(range: $range, presets: presets, base: OpsRange.d7)
        if look == .rail {
            DAGroup("막대로 볼 것") { DASeg(items: [("visitors", "방문자"), ("views", "페이지뷰")], value: $by) }
            DAGroup("찾기") { DASearch("화면 이름 · 주소", $query) }
            DAGroup("등급", help: Self.help) { OpsPicks(options: tiers, value: $tier) }
        } else {
            if tier != "all", let hit = tiers.first(where: { $0.id == tier }) { DASetChip(hit.title) { tier = "all" } }
            if !query.isEmpty { DASetChip("‘\(query)’") { query = "" } }
        }
    }
}

/// 숫자 여섯(한 줄 여섯 칸, 좁으면 세 칸 · 두 칸) → 날마다 막대
struct InsightDesk: View {
    let d: J?
    let period: String
    let by: String
    let failed: Bool
    let retry: () async -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if failed { OpsErr(what: "방문 기록을", retry: retry) }
            AdStats(people + times).gridded().padding(.top, 1).padding(.bottom, 30)
            if let d { InsightFlow(flow: OpsFlow(d, by: by), by: by).id("\(by)\(d.range.from.str)\(d.range.to.str)") } else if !failed { FTSkeleton(nil, 250, radius: 18).padding(.bottom, 30) }
        }
        // 묶음이 이미 아래 30 을 띄운다
        .padding(.bottom, -20)
    }
    private var totals: J? { d?.totals }
    private func versus(_ now: Double, _ was: Double?) -> Text? { OpsTrend.text(now, was).map { Text("앞 기간보다 \($0)") } }
    private var people: [AdStat] {
        let t = totals, prev = d?.prev, views = t?.views.int ?? 0, visitors = t?.visitors.int ?? 0
        let since = d?.since.date.map { "\(OpsText.md(AdText.ymd($0)))부터 기록" }
        let first = AdStat("\(period) 방문자", t?.visitors.int, unit: "명", sub: since, help: "같은 기기는 기간 안에 여러 번 와도 1명이에요.")
        return [prev?.exists == true ? first.noted(versus(Double(visitors), prev?.visitors.d) ?? Text("앞 기간보다 그대로")) : first,
                AdStat("페이지뷰", t?.views.int, unit: "회", sub: visitors > 0 ? "1명이 \(String(format: "%.1f", Double(views) / Double(visitors)))페이지" : nil)]
    }
    private var times: [AdStat] {
        let t = totals, views = t?.views.int ?? 0, avg = t?.avgMs.d ?? 0, was = d?.prev.avgMs.d ?? 0
        func share(_ n: Int?) -> Int? { views > 0 ? Int((Double(n ?? 0) / Double(views) * 100).rounded()) : nil }
        let long = avg >= 60_000 ? OpsPageRow.dur(avg) : nil, move = avg > 0 && was > 0 ? versus(avg, was) : nil
        let note: Text? = if let long, let move { Text("\(long) · \(move)") } else if let long { Text(long) } else { move }
        let out = (t?.sessions.int ?? 0) > 0 ? Int(((t?.bounceRate.d ?? 0) * 100).rounded()) : nil, mobile = share(t?.mobile.int)
        return [
            AdStat("평균 체류시간", t.map { _ in Int((avg / 1000).rounded()) }, unit: "초", help: "화면이 실제로 보이던 시간이에요.", tone: .ftBlueDeep).noted(note),
            AdStat("바로 나감", out, unit: "%", help: "첫 화면만 보고 나간 비율이에요."),
            AdStat("앱에서 본 비율", share(t?.app.int), unit: "%", help: "아이폰 · 안드로이드 앱으로 본 비율이에요."),
            AdStat("모바일 비율", mobile, unit: "%", sub: mobile.map { "PC \(100 - $0)%" }),
        ]
    }
}

/// 날마다(시간마다 · 주마다) 막대 — 올린 막대의 값이 오른쪽 위에
private struct InsightFlow: View {
    let flow: OpsFlow
    let by: String
    @State private var hover: Int?
    var body: some View {
        let bars = flow.bars, now = hover.flatMap { bars.indices.contains($0) ? $0 : nil } ?? bars.lastIndex { $0.value > 0 } ?? bars.indices.last
        DABlock("\(flow.every) \(by == "visitors" ? "방문자" : "페이지뷰")") {
            if let now {
                HStack(spacing: 4) { Text(bars[now].tip).ft(14, .medium, DA.ink); Text(bars[now].value.comma + (by == "visitors" ? "명" : "회")).ft(14, .bold, .ftBlue) }.monospacedDigit().lineLimit(1)
            }
        } content: {
            DABars(bars: bars.map { .init(id: $0.id, label: $0.label, tip: $0.tip, v: $0.value) }, active: now, short: { $0.comma }, hover: { hover = $0 }, tap: { hover = $0 })
        }
    }
}

/// 상세 — 이름과 숫자 셋 / 자세히 / 휴대폰에 담은 화면 그림
struct PageDeskDetail: View {
    let row: OpsPageRow
    @State private var ratio: CGFloat = 0.5
    var body: some View {
        let meta = row.meta
        VStack(alignment: .leading, spacing: 20) {
            OpsHero(title: meta.name, sub: meta.desc, tag: row.tag)
            if row.tier != .none { numbers.padding(.bottom, 2) }
        }
        VStack(spacing: 36) {
            AdSec("자세히") { info }
            if let image = meta.image {
                DAPhone(height: 465, width: 249) {
                    FTImage(image, side: 900, fit: .fit) { ratio = $0.size.width / max(1, $0.size.height) }
                        .aspectRatio(ratio, contentMode: .fit).frame(width: 375).accessibilityLabel("\(meta.name) 화면")
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
    private var numbers: some View {
        let out = row.entries > 0 ? Int((Double(row.bounces) / Double(row.entries) * 100).rounded()) : nil
        return DAFlow {
            AdStats([AdStat("방문자", row.visitors, unit: "명").noted(OpsTrend.line(OpsText.pct(row.share) + " ", row.visitors, row.before)),
                     AdStat("페이지뷰", row.views, unit: "회", sub: row.perVisitor),
                     AdStat("바로 나감", out, unit: "%", sub: row.entries > 0 ? "첫 화면 \(row.entries.comma)회" : nil)])
                .environment(\.daWidth, 900)
        }
    }
    private var info: some View {
        let views = Double(max(1, row.views))
        return AdInfo([
            .init("주소", row.meta.url), .init("순위", row.rank > 0 ? "\(row.rank)위" : nil), .init("평균 체류", row.stay.map { "\($0) (중간값 \(OpsPageRow.dur(row.medianMs)))" }),
            .init("앱에서 본 비율", row.views > 0 ? OpsText.pct(Double(row.app) / views) : nil), .init("모바일 비율", row.views > 0 ? OpsText.pct(Double(row.mobile) / views) : nil),
            .init("앞 기간 방문자", row.before.map { "\($0.comma)명" }),
        ])
    }
}
