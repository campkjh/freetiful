import SwiftUI
import Charts

/// TM 홈 — 운영 현황 | 페이지별 유입(웹 /admin/tm). 숫자는 TM 서비스 자료를 서버가 계산해 준다
struct TmHomePage: View {
    @State private var feed = TmFeed("home")
    @State private var t: String
    @State private var kind: String
    @Environment(\.adTop) private var top
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) {
        _t = State(initialValue: open["t"] == "traffic" ? "traffic" : "")
        _kind = State(initialValue: open.or("kind", "all"))
    }

    var body: some View {
        TmPage("TM 홈", feed) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 12) {
                        TmFail(feed: feed, what: "TM 현황을").id("위")
                        if t == "traffic" { TmTraffic(d: feed.data?.traffic, kind: $kind) } else { now }
                    }
                    .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 32)
                }
                .refreshable { await feed.pull() }
                .adTopBar { TmSegment($t, [("", "운영 현황"), ("traffic", "페이지별 유입")]) }
                .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
            }
            .adBar("TM 홈", items: [.more(TmAccount.menu())])
        }
    }

    // MARK: 운영 현황

    @ViewBuilder private var now: some View {
        let d = feed.data
        TmNow()
        if d != nil || feed.error == nil {
            AdCard {
                AdStats([
                    AdStat("오늘 신청", d?.today.int, unit: "건", sub: d.map { "전체 \($0.total.int.comma)건" }, path: "/admin/tm/chat"),
                    AdStat("TM 응대 대기", d?.waiting.int, unit: "건", sub: "빨리 응대해야 해요", tone: (d?.waiting.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk, path: "/admin/tm/chat"),
                    AdStat("상품 매출", d?.sales.int, unit: "원", help: "결제를 마친 상품 금액이에요(사회자 DB 상품은 빼요).", path: "/admin/tm/payments"),
                    AdStat("정산 대기", d?.settle.amount.int, unit: "원", sub: d.map { "\($0.settle.count.int.comma)건 · 사회자에게 보낼 금액" }, path: "/admin/tm/settlements"),
                ], columns: wide ? 4 : 2)
            }
            if wide { HStack(alignment: .top, spacing: 12) { todo(d); funnel(d) } } else { todo(d); funnel(d) }
        }
    }

    private func todo(_ d: J?) -> some View {
        AdCard("할 일", inset: 0) {
            if let d {
                VStack(spacing: 0) {
                    job("응대 대기 신청", "아직 아무도 답장하지 않은 신청", d.todo.waiting.int, "/admin/tm/chat", hot: true)
                    job("답변 대기", "답장을 보냈지만 고객이 아직 확인하지 않았어요", d.todo.noAnswer.int, "/admin/tm/alimtalk")
                    job("사회자 배정 대기", "결제를 마치고 사회자를 기다리는 고객", d.todo.toAssign.int, "/admin/tm/mcs", hot: true)
                    job("결제 대기 · 실패", "입금을 확인하거나 다시 안내해요", d.todo.payWaiting.int, "/admin/tm/payments")
                }
            } else { AdTopSkeleton(n: 4) }
        }
    }
    private func job(_ title: String, _ sub: String, _ n: Int, _ path: String, hot: Bool = false) -> some View {
        Button { nav.push(path) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).ft(16, .semibold, .ftInk)
                    Text(sub).ft(13, .medium, .ftHint).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                Text("\(n.comma)건").ft(17, .bold, n == 0 ? .ftMute : hot ? .ftBlue : .ftInk2).monospacedDigit().contentTransition(.numericText()).fixedSize()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
            }
            .padding(.horizontal, 18).padding(.vertical, 11).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }

    private func funnel(_ d: J?) -> some View {
        AdCard("전환 퍼널", note: "누적", help: "광고 방문에서 계약까지예요. 오른쪽 비율은 바로 앞 단계에서 넘어온 비율이에요. 랜딩 방문은 \(TmTraffic.base)", inset: 18) {
            if let f = d?.funnel {
                let steps = [("랜딩 방문", f.landing.int), ("신청", f.applied.int), ("TM 응대", f.answered.int), ("계약", f.contracted.int)]
                TmFunnel(steps: steps)
            } else { AdTopSkeleton(n: 4).padding(.horizontal, -18) }
        }
    }
}

/// 단계마다 가로 막대 — 오른쪽은 수와 앞 단계에서 넘어온 비율
private struct TmFunnel: View {
    let steps: [(String, Int)]
    var body: some View {
        let top = max(1, steps.map(\.1).max() ?? 1)
        VStack(spacing: 16) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(step.0).ft(15, .semibold, .ftInk2)
                        Spacer(minLength: 8)
                        Text(step.1.comma).ft(16, .bold, .ftInk).monospacedDigit().contentTransition(.numericText())
                        if i > 0 {
                            let before = steps[i - 1].1
                            Text(before > 0 ? TmText.percent(Double(step.1) / Double(before) * 100) : "0%").ft(13, .semibold, .ftBlueDeep).monospacedDigit().frame(minWidth: 48, alignment: .trailing)
                        }
                    }
                    GeometryReader { box in
                        Capsule().fill(Color.ftFill)
                            .overlay(alignment: .leading) { Capsule().fill(i == 0 ? Color(ft: 0xC9DEFB) : .ftBlue).frame(width: max(6, box.size.width * CGFloat(step.1) / CGFloat(top))) }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.ftOut(0.7), value: steps.map(\.1))
    }
}

/// 페이지별 유입
private struct TmTraffic: View {
    static let base = "TM 서비스가 정해 둔 기준값에 실제로 들어온 수를 더한 숫자예요."
    let d: J?
    @Binding var kind: String
    @State private var chosen: String?
    @Environment(\.adWide) private var wide

    var body: some View {
        AdCard {
            AdStats([
                AdStat("누적 방문", d?.visits.int, unit: "회", help: "어느 화면에서 사람이 오고 신청으로 이어지는지 봐요. \(Self.base)"),
                AdStat("신청", d?.applied.int, unit: "건"),
                AdStat("랜딩 신청 전환", d?.landingRate.d, unit: "%", decimals: 1),
                AdStat("모바일 비율", d?.mobileRate.d, unit: "%", help: "TM 서비스가 정해 둔 기준값이에요. 실제로 재는 값은 아직 없어요."),
            ], columns: wide ? 4 : 2)
        }
        if wide { HStack(alignment: .top, spacing: 12) { week; pages } } else { week; pages }
    }

    private struct Day: Identifiable, Equatable { let id: String; let n: Int }
    @ViewBuilder private var week: some View {
        AdCard("최근 7일 흐름", note: "날짜별 방문", help: "오늘 막대만 실제 방문이 더해져요. 앞날들은 TM 서비스가 정해 둔 기준값이에요.") {
            if let d {
                let days = d.days.arr.map { Day(id: $0.label.str, n: $0.count.int) }
                let now = days.first { $0.id == chosen } ?? days.last
                VStack(alignment: .leading, spacing: 12) {
                    if let now {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(now.n.comma)회").ft(22, .bold, .ftInk).monospacedDigit().contentTransition(.numericText())
                            Text(now.id).ft(13, .medium, .ftHint)
                        }
                    }
                    Chart(days) { p in
                        BarMark(x: .value("날", p.id), y: .value("방문", p.n), width: .ratio(0.6))
                            .foregroundStyle(p.id == now?.id ? Color.ftBlue : Color(ft: 0xC9DEFB))
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous))
                            .accessibilityLabel(p.id).accessibilityValue("\(p.n)회")
                    }
                    .chartYAxis(.hidden)
                    .chartXAxis { AxisMarks { v in AxisValueLabel { if let id = v.as(String.self) { Text(id).ft(11, .medium, .ftHint) } } } }
                    .chartXSelection(value: Binding(get: { chosen }, set: { if let next = $0, next != chosen { FTHaptic.select(); chosen = next } }))
                    .frame(height: 170)
                    .animation(.ftSpring, value: days)
                }
            } else { FTSkeleton(nil, 200, radius: 18) }
        }
    }

    private var pages: some View {
        let all = d?.pages.arr ?? [], rows = all.filter { kind == "all" || $0.kind.str == kind }
        return AdCard("페이지", inset: 0) {
            Menu {
                Picker("페이지 구분", selection: $kind) {
                    Text("전체 \(all.count)").tag("all")
                    ForEach(["메인", "서브", "마이너"], id: \.self) { k in Text("\(k) \(all.filter { $0.kind.str == k }.count)").tag(k) }
                }
            } label: { AdChipLabel(text: kind == "all" ? "전체 구분" : kind, on: kind != "all", arrow: true) }
        } content: {
            if d == nil { AdTopSkeleton(n: 4) } else if rows.isEmpty {
                Text("이 구분의 페이지가 없어요").ft(15, .medium, .ftHint).padding(.horizontal, 18)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, p in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) { Text(p.page.str).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1); AdTag(p.kind.str) }
                                Text("방문 \(p.visits.int.comma)회 · 신청 \(p.applies.int.comma)건").ft(14, .medium, .ftSub).monospacedDigit()
                            }
                            Spacer(minLength: 8)
                            AdTag(TmText.percent(p.rate.d ?? 0), (p.rate.d ?? 0) >= 10 ? .green : .gray)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
