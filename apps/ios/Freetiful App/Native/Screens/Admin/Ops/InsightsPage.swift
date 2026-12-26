import Charts
import SwiftUI

/// 페이지별 인사이트 — 어떤 화면에 몇 명이 와서 얼마나 머물렀는지. 메인 · 서브 · 마이너는 방문자 비중으로 나눈다
struct InsightsPage: View {
    @State private var list = AdList<OpsPageRow>()
    @State private var all = OpsAll<OpsPageRow>()
    @State private var range: AdRange
    @State private var tier: String
    @State private var query: String
    @State private var by: String
    private let opening: String
    private static var presets: [OpsRange.Preset] { [OpsRange.today, OpsRange.d7, OpsRange.d30, OpsRange.d90, OpsRange.all] }

    init(_ open: AdOpen) {
        _range = State(initialValue: OpsRange.of(open, Self.presets, OpsRange.d7))
        _tier = State(initialValue: open.or("tier", "all"))
        _query = State(initialValue: open["q"])
        _by = State(initialValue: open["by"] == "views" ? "views" : "visitors")
        opening = open["open"]
    }

    private var period: String { range.isAll ? "전체 기간" : OpsRange.text(range, Self.presets) }
    private func count(_ tier: OpsTier) -> Int { all.rows.reduce(0) { $0 + ($1.tier == tier ? 1 : 0) } }

    private var tiers: [OpsOption] {
        func option(_ id: String, _ name: String, _ n: Int) -> OpsOption { OpsOption(id, name, sub: all.loaded ? "\(n.comma)곳" : nil) }
        return [option("all", "방문 있는 화면", all.rows.count - count(.none))] + OpsTier.allCases.map { option($0.rawValue, $0.name, count($0)) }
    }

    private func part() async throws -> AdPart<OpsPageRow> {
        let word = query.trimmingCharacters(in: .whitespaces).lowercased(), tier = tier, range = range
        return try await all.part(net: "\(range.from)|\(range.to)", view: "\(tier)|\(query)") {
            let d = try await AdAPI.get("/landing-analytics/pages", OpsText.query(range))
            return (OpsPageRow.rank(d.pages.arr), d)
        } keep: { row in
            if !word.isEmpty { let m = row.meta; return "\(m.name) \(m.desc) \(row.path)".lowercased().contains(word) && (tier == "all" || row.tier.rawValue == tier) }
            return tier == "all" ? row.tier != .none : row.tier.rawValue == tier
        }
    }

    var body: some View {
        let most = Double(max(1, all.rows.first?.visitors ?? 1))
        AdListPage("페이지별 인사이트", list: list, key: "\(range.from)|\(range.to)|\(tier)|\(query)", fetch: { _, _ in try await part() }, unit: "곳",
                   search: AdLook.desk ? nil : ("화면 이름 · 주소", $query), open: opening, menu: [FTMenuItem("엑셀 내려받기", symbol: "square.and.arrow.down") { excel() }],
                   empty: !query.isEmpty || tier != "all" ? "여기에 맞는 화면이 없어요" : range.day == AdText.ymd() ? "오늘 첫 방문을 기다리고 있어요" : "이 기간에는 방문이 없어요",
                   blank: AdLook.desk ? blank : nil, cols: AdLook.desk ? OpsCols.pages(most) : []) {
            if AdLook.desk { InsightRail(range: $range, by: $by, query: $query, tier: $tier, tiers: tierRows, presets: Self.presets) } else { AdFilterBar {
                OpsRangeChip(range: $range, presets: Self.presets, base: OpsRange.d7)
                OpsMenuChip(title: "등급", value: $tier, options: tiers, always: true)
            } }
        } summary: {
            if AdLook.desk { InsightDesk(d: all.loaded ? all.extra : nil, period: period, by: by, failed: list.error != nil && all.loaded) { await list.again() } } else { VStack(spacing: 12) {
                if list.error != nil, all.loaded { OpsRetry(what: "방문 기록을") { await list.again() } }
                AdCard { InsightNumbers(d: all.loaded ? all.extra : nil, period: period) }
                if all.loaded { FlowCard(d: all.extra, by: $by) } else { AdCardSkeleton(250) }
            } }
        } row: { row in PageRow(row: row, most: most) } detail: { id in PageDetail(id, list: list, all: all) }
            .desk(rail: "보기 바꾸기", counted: true).plainExcel()
    }
    private var tierRows: [(id: String, title: String, n: Int?)] {
        [("all", "방문 있는 화면", all.loaded ? all.rows.count - count(.none) : nil)] + OpsTier.allCases.map { ($0.rawValue, $0.name, all.loaded ? count($0) : nil) }
    }
    /// 맥의 빈 화면
    private var blank: FTEmpty {
        if !query.isEmpty || tier != "all" { return FTEmpty("여기에 맞는 화면이 없어요", button: "모두 보기") { query = ""; tier = "all" } }
        return FTEmpty("이 기간에는 방문이 없어요", range.day == AdText.ymd() ? "오늘 첫 방문을 기다리고 있어요" : nil)
    }

    private func excel() {
        func pct(_ a: Int, _ b: Int) -> String { b > 0 ? (Double(a) / Double(b) * 100).formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) : "" }
        func sec(_ ms: Double, _ timed: Int) -> String { timed > 0 ? (ms / 1000).formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) : "" }
        let period = period
        AdExcel.share("페이지별 인사이트 \(period)", all.rows, [
            .init("순위") { $0.tier == .none ? "" : "\($0.rank)" }, .init("구분") { $0.tier.name }, .init("화면") { $0.meta.name }, .init("어떤 화면") { $0.meta.desc }, .init("주소") { $0.meta.url }, .init("분류") { $0.meta.group },
            .init("방문자(명)") { "\($0.visitors)" }, .init("방문자 비중(%)") { pct(Int(($0.share * 100_000).rounded()), 100_000) }, .init("앞 기간 방문자(명)") { $0.before.map(String.init) }, .init("페이지뷰(회)") { "\($0.views)" },
            .init("세션") { "\($0.sessions)" }, .init("첫 화면으로 들어옴(회)") { "\($0.entries)" }, .init("바로 나감(%)") { pct($0.bounces, $0.entries) }, .init("평균 체류(초)") { sec($0.avgMs, $0.timed) }, .init("중간 체류(초)") { sec($0.medianMs, $0.timed) },
            .init("모바일 비율(%)") { pct($0.mobile, $0.views) }, .init("앱 비율(%)") { pct($0.app, $0.views) }, .init("기간") { _ in period },
        ])
    }
}

// MARK: - 숫자 여섯

private struct InsightNumbers: View {
    let d: J?
    let period: String
    var body: some View {
        let t = d?.totals, prev = d?.prev
        let compare = prev?.exists == true
        func versus(_ now: Double?, _ was: Double?) -> String? { compare ? OpsPageRow.trend(now ?? 0, was).map { "앞 기간보다 \($0)" } : nil }
        let views = t?.views.int ?? 0, visitors = t?.visitors.int ?? 0, avg = t?.avgMs.d ?? 0
        let mobile = views > 0 ? Int((Double(t?.mobile.int ?? 0) / Double(views) * 100).rounded()) : nil
        return AdStats([
            AdStat("\(period) 방문자", t?.visitors.int, unit: "명", sub: compare ? versus(t?.visitors.d, prev?.visitors.d) : d?.since.date.map { "\(OpsText.md(AdText.ymd($0)))부터 기록" },
                   help: "같은 기기는 기간 안에 여러 번 와도 1명이에요."),
            AdStat("페이지뷰", t?.views.int, unit: "회", sub: visitors > 0 ? "1명이 \(String(format: "%.1f", Double(views) / Double(visitors)))페이지" : nil),
            AdStat("평균 체류시간", t.map { _ in Int((avg / 1000).rounded()) }, unit: "초",
                   sub: avg > 0 ? [avg >= 60_000 ? OpsPageRow.dur(avg) : nil, (prev?.avgMs.d ?? 0) > 0 ? versus(avg, prev?.avgMs.d) : nil].compactMap { $0 }.joined(separator: " · ") : nil,
                   help: "화면이 실제로 보이던 시간이에요. 다른 앱이나 탭으로 가면 멈추고, 30분까지만 세요.", tone: .ftBlueDeep),
            AdStat("바로 나감", (t?.sessions.int ?? 0) > 0 ? Int(((t?.bounceRate.d ?? 0) * 100).rounded()) : nil, unit: "%", help: "첫 화면만 보고 나간 비율이에요."),
            AdStat("앱에서 본 비율", views > 0 ? Int((Double(t?.app.int ?? 0) / Double(views) * 100).rounded()) : nil, unit: "%", help: "아이폰 · 안드로이드 앱으로 본 비율이에요."),
            AdStat("모바일 비율", mobile, unit: "%", sub: mobile.map { "PC \(100 - $0)%" }),
        ])
    }
}

// MARK: - 방문 흐름

private struct FlowCard: View {
    let d: J
    @Binding var by: String
    @State private var chosen: String?

    var body: some View {
        let flow = OpsFlow(d, by: by), bars = flow.bars
        let now = bars.first { $0.id == chosen } ?? bars.last { $0.value > 0 } ?? bars.last
        AdCard("\(flow.every) \(by == "visitors" ? "방문자" : "페이지뷰")") {
            Picker("막대로 볼 것", selection: $by) { Text("방문자").tag("visitors"); Text("페이지뷰").tag("views") }.pickerStyle(.segmented).fixedSize()
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\((now?.value ?? 0).comma)\(by == "visitors" ? "명" : "회")").ft(22, .bold, .ftInk).monospacedDigit().contentTransition(.numericText())
                    if let now { Text(now.tip).ft(13, .medium, .ftHint) }
                }
                OpsBarChart(bars: bars, active: now?.id, chosen: $chosen)
            }
        }
        .onChange(of: bars.first?.id) { _, _ in chosen = nil }
    }
}

/// 누르고 끌면 그 막대의 값이 위에 보이는 막대 그래프
struct OpsBarChart: View {
    let bars: [OpsFlowBar]
    let active: String?
    @Binding var chosen: String?
    var height: CGFloat = 160
    /// 아래 날짜는 대여섯 개만
    private var ticks: Set<String> {
        let step = max(1, Int((Double(bars.count) / 6).rounded(.up)))
        return Set(bars.enumerated().filter { ($0.offset - bars.count + 1) % step == 0 }.map(\.element.id))
    }
    var body: some View {
        let names = Dictionary(bars.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })
        let radius: CGFloat = bars.count > 40 ? 2 : 4, labels = ticks
        Chart(bars) { bar in
            BarMark(x: .value("때", bar.id), y: .value("값", bar.value), width: .ratio(bars.count > 40 ? 0.72 : 0.62))
                .foregroundStyle(bar.id == active ? Color.ftBlue : Color(ft: 0xC9DEFB))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous))
                .accessibilityLabel(bar.tip).accessibilityValue(bar.value.comma)
        }
        .chartYAxis(.hidden)
        .chartXAxis { AxisMarks { v in AxisValueLabel(collisionResolution: .disabled) { if let id = v.as(String.self), labels.contains(id) { Text(names[id] ?? "").ft(11, .medium, .ftHint).fixedSize() } } } }
        .opsScrub($chosen)
        .frame(height: height)
        .animation(.ftSpring, value: bars)
    }
}

// MARK: - 화면 한 줄

private struct PageRow: View {
    let row: OpsPageRow
    let most: Double
    var body: some View {
        let meta = row.meta
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(row.rank > 0 ? "\(row.rank)" : "—").ft(16, .bold, row.tier == .main ? .ftBlue : .ftHint).monospacedDigit().frame(minWidth: 20).padding(.top, 1)
                PagePic(src: meta.image)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) { Text(meta.name).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1); row.tag }
                    Text(meta.known ? meta.desc : "아직 이름을 붙이지 않은 화면이에요").ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                    Text(row.path).ft(13, .medium, .ftHint).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if row.tier != .none {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(row.visitors.comma)명").ft(16, .semibold, .ftInk).monospacedDigit()
                        Text([OpsText.pct(row.share), OpsPageRow.trend(Double(row.visitors), row.before.map(Double.init))].compactMap { $0 }.joined(separator: " ")).ft(13, .medium, .ftHint).monospacedDigit()
                        Text("평균 \(row.stay ?? "—")").ft(13, .medium, .ftHint).monospacedDigit()
                    }
                    .lineLimit(1).fixedSize()
                }
            }
            if row.tier != .none {
                GeometryReader { box in
                    Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(Color(ft: 0x9CC3FA)).frame(width: max(3, box.size.width * Double(row.visitors) / most)) }
                }
                .frame(height: 3).padding(.leading, 32)
            }
        }
    }
}
private struct PagePic: View {
    let src: String?
    var body: some View {
        Group {
            if let src { FTImage(src, side: 68, anchor: .top) } else { Color.ftFill.overlay { Image(systemName: "photo").font(.system(size: 14)).foregroundStyle(Color.ftMute) } }
        }
        .frame(width: 42, height: 60).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.05)))
        .accessibilityHidden(true)
    }
}

// MARK: - 상세

private struct PageDetail: View {
    let list: AdList<OpsPageRow>
    let all: OpsAll<OpsPageRow>
    @State private var at: String
    @State private var ratio: CGFloat = 0.5
    @Environment(\.ftNav) private var nav
    init(_ id: String, list: AdList<OpsPageRow>, all: OpsAll<OpsPageRow>) { self.list = list; self.all = all; _at = State(initialValue: id) }

    var body: some View {
        let row = all[at]
        AdDetail("화면", items: OpsStep.items(list, $at), follow: at) {
            if AdLook.desk, let row { PageDeskDetail(row: row) } else if let row {
                let meta = row.meta
                OpsHero(title: meta.name, sub: meta.desc, tag: row.tag)
                if row.tier != .none {
                    AdStats([
                        AdStat("방문자", row.visitors, unit: "명", sub: [OpsText.pct(row.share), OpsPageRow.trend(Double(row.visitors), row.before.map(Double.init))].compactMap { $0 }.joined(separator: " ")),
                        AdStat("페이지뷰", row.views, unit: "회", sub: row.perVisitor),
                        AdStat("바로 나감", row.entries > 0 ? Int((Double(row.bounces) / Double(row.entries) * 100).rounded()) : nil, unit: "%", sub: row.entries > 0 ? "첫 화면 \(row.entries.comma)회" : nil,
                               help: "이 화면으로 들어와서 다른 화면을 안 보고 나간 비율이에요."),
                    ], columns: 3)
                }
                AdSec("자세히", help: "방문자가 많은 순으로 더해 전체의 절반까지는 메인, 85%까지는 서브, 나머지는 마이너예요. 관리자 화면과 로봇은 세지 않아요.") {
                    AdInfo([.init("주소", meta.url) { OpsText.copy("https://\(meta.url)", "주소를 복사했어요") }, .init("순위", row.rank > 0 ? "\(row.rank)위" : nil),
                            .init("평균 체류", row.stay.map { "\($0) (중간값 \(OpsPageRow.dur(row.medianMs)))" }), .init("앱에서 본 비율", row.views > 0 ? OpsText.pct(Double(row.app) / Double(row.views)) : nil),
                            .init("모바일 비율", row.views > 0 ? OpsText.pct(Double(row.mobile) / Double(row.views)) : nil), .init("앞 기간 방문자", row.before.map { "\($0.comma)명" })])
                }
                if let image = meta.image {
                    FTImage(image, side: 900, fit: .fit) { ratio = $0.size.width / max(1, $0.size.height) }
                        .aspectRatio(ratio, contentMode: .fit).frame(maxWidth: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.ftLine))
                        .frame(maxWidth: .infinity).accessibilityLabel("\(meta.name) 화면")
                }
            } else if all.loaded { FTEmpty("이 화면을 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            // 아이디가 든 주소는 사람마다 달라 열 수 없다
            if let row, !row.path.contains(":id") { FTButton("이 화면 열기") { nav.open("https://\(row.meta.url)") } }
        }
        .id(at)
    }
}
