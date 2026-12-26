import SwiftUI

/// 홈(맥) — 웹 admin/page.tsx 와 같은 배치. 왼쪽에서 볼 것과 기준을 고르면 오른쪽이 바로 바뀌고, 고른 것은 이 맥에 남는다
struct DeskHome: View {
    let model: AdHomeModel
    @Binding var pref: AdHomePref
    @Environment(\.ftNav) private var nav

    var body: some View {
        AdDeskSplit(title: "홈", rail: "보기 바꾸기", refresh: { await model.load(pref) }) { DeskHomeRail(pref: $pref) } content: {
            hello
            AdAIAlert().padding(.bottom, 8)
            if model.stats?.degraded.bool == true { AdNote("통계 서버가 답하지 않아 목록으로 대신 셌어요. 일부 숫자는 비어 있어요", .orange).padding(.bottom, 20) }
            AdStats(model.numbers).gridded().padding(.bottom, 30)
            if pref.shows("cal") { money }
            pair("todo", "trend") { todo } _: { trend }
            if pref.shows("funnel") { funnel }
            pair("top", "quick") { ranking } _: { quick }
        }
    }
    private var hello: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(FTDate.text(Date(), "M월 d일 EEEE")).ft(13, .medium, DA.mute)
            Text("안녕하세요, \(FTSession.shared.user?.name ?? "관리자")님").ft(22, .bold, DA.ink, lh: 1.35, ls: -0.77)
        }
        .padding(.top, 4).padding(.bottom, 22)
    }
    @ViewBuilder private func pair<A: View, B: View>(_ a: String, _ b: String, @ViewBuilder _ first: @escaping () -> A, @ViewBuilder _ second: @escaping () -> B) -> some View {
        if pref.shows(a), pref.shows(b) { DACols(a: first, b: second) } else if pref.shows(a) { first() } else if pref.shows(b) { second() }
    }
    @ViewBuilder private var money: some View {
        if let data = model.money {
            VStack(spacing: 12) {
                Button { nav.push("/admin/payments") } label: { AdMoneyLine(data: data).contentShape(Rectangle()) }.buttonStyle(DAPress(scale: 0.995))
                AdMoneyCalendar(data: data) { day in if let day { nav.push("/admin/payments?from=\(day)&to=\(day)") } }
            }
            .padding(.bottom, 30)
        } else if !model.moneyDone { FTSkeleton(nil, 196, radius: 18).padding(.bottom, 30) }
    }
    private var todo: some View {
        DABlock("할 일") {
            if let rows = model.todo {
                VStack(spacing: 0) {
                    ForEach(rows) { r in
                        DAHoverRow(tap: { nav.push(r.path) }) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) { Text(r.id).ft(14, .medium, DA.ink); Text(r.sub).ft(12.5, .regular, DA.mute) }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(r.n.comma)\(r.unit)").ft(16, .semibold, r.n == 0 ? DA.off : r.hot ? Color(ft: 0xD9620B) : DA.ink).monospacedDigit().contentTransition(.numericText())
                                Mo("arrow-right", 16, DA.off).padding(.leading, -6)
                            }
                            .padding(.vertical, 7).frame(minHeight: 58)
                        }
                    }
                }
            } else { DARowsSkeleton(n: 4) }
        }
    }
    @ViewBuilder private var trend: some View {
        if let points = model.points {
            if points.isEmpty { DABlock("최근 14일") { FTEmpty("지금은 그래프를 불러오지 못해요", paper: 0).frame(maxWidth: .infinity, minHeight: 160) } } else { DeskTrend(points: points, metric: pref.metric).id(pref.metric) }
        } else { FTSkeleton(nil, 270, radius: 18) }
    }
    private var funnel: some View {
        DABlock("전환 퍼널", note: "최근 \(pref.days)일", help: "오른쪽 비율은 바로 앞 단계에서 넘어온 비율이에요. 견적 요청부터는 같은 사람들을 따라가요.") {
            if let steps = model.funnel?.steps.arr, !steps.isEmpty { DeskFunnel(days: pref.days, data: model.funnel, steps: steps) }
            else if model.funnelFailed { FTEmpty("퍼널을 불러오지 못했어요", button: "다시 불러오기", paper: 0) { Task { await model.loadFunnel(pref.days) } }.frame(maxWidth: .infinity, minHeight: 160) }
            else { FTSkeleton(nil, 300, radius: 24) }
        }
    }
    private var ranking: some View {
        DABlock(pref.top == "viewed" ? "많이 본 사회자" : pref.top == "reply" ? "답장이 빠른 사회자" : "매출이 높은 사회자") {
            if let rows = model.top(pref.top) { if rows.isEmpty { FTEmpty("아직 순위가 없어요", paper: 64).frame(maxWidth: .infinity, minHeight: 160) } else { DATopRows(rows: rows, unit: "명").id(pref.top) } } else { DARowsSkeleton() }
        }
    }
    private var quick: some View {
        DABlock("새로운 퀵매칭", note: model.quick.map { "오늘 \($0.today.int.comma)건 · 7일 \($0.last7d.int.comma)건" }) {
            if let rows = model.quickRows { if rows.isEmpty { FTEmpty("아직 퀵매칭이 없어요", paper: 64).frame(maxWidth: .infinity, minHeight: 160) } else { DATopRows(rows: rows, unit: "건") } } else { DARowsSkeleton() }
        }
    }
}
struct DARowsSkeleton: View {
    var n = 5
    var body: some View { VStack(spacing: 10) { ForEach(0..<n, id: \.self) { _ in FTSkeleton(nil, 46, radius: 12) } } }
}

private struct DeskHomeRail: View {
    @Binding var pref: AdHomePref
    @Environment(\.adFilterLook) private var look
    private var metric: String { AdTrendCard.metrics.first { $0.0 == pref.metric }?.1 ?? "매출" }
    var body: some View {
        if look == .rail {
            DAGroup("홈에 보일 것", help: "고른 대로 이 맥에 남아요.") {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(AdHomePref.blocks, id: \.0) { id, name in
                        DACheckRow(title: name, on: pref.shows(id)) { withAnimation(DA.ease) { if pref.shows(id) { pref.show.remove(id) } else { pref.show.insert(id) } } }
                    }
                }
                .padding(.top, -3)
            }
            if pref.shows("trend") {
                DAGroup("최근 14일") { VStack(spacing: 6) { ForEach(AdTrendCard.metrics, id: \.0) { m in DAPickRow(title: m.1, on: m.0 == pref.metric) { pref.metric = m.0 } } } }
            }
            if pref.shows("funnel") {
                DAGroup("전환 퍼널 기간") { DASeg(items: [("7", "7일"), ("30", "30일"), ("90", "90일")], value: Binding(get: { "\(pref.days)" }, set: { pref.days = Int($0) ?? 30 })) }
            }
            if pref.shows("top") {
                DAGroup("사회자 순위", help: "응답은 최근 7일 동안 견적 요청에 답장한 보통 시간이에요.") { DASeg(items: [("revenue", "매출"), ("viewed", "조회"), ("reply", "응답")], value: $pref.top) }
            }
        } else {
            if pref.shows("trend") { DASetChip("14일 \(metric)") }
            if pref.shows("funnel") { DASetChip("퍼널 \(pref.days)일") }
            if pref.show.count < AdHomePref.blocks.count { DASetChip("\(AdHomePref.blocks.count - pref.show.count)개 숨김") { withAnimation(DA.ease) { pref.show = Set(AdHomePref.blocks.map(\.0)) } } }
        }
    }
}

/// 최근 14일 막대 — 매출이면 막대를 올렸을 때 그날 결제한 사회자가 풍선으로
private struct DeskTrend: View {
    let points: [AdPoint]
    let metric: String
    @State private var over: Int?
    /// 풍선 위에 마우스가 있다
    @State private var tip: Int?
    @State private var leaving: Task<Void, Never>?
    @State private var days: [String: J] = [:]
    @Environment(\.ftNav) private var nav

    private var m: (String, String, String) { AdTrendCard.metrics.first { $0.0 == metric } ?? AdTrendCard.metrics[0] }
    private func v(_ p: AdPoint) -> Int { p.values[metric] ?? 0 }
    var body: some View {
        let now = over ?? points.count - 1, sum = points.reduce(0) { $0 + v($1) }, money = metric == "revenue"
        DABlock("최근 14일 \(m.1)", note: "합계 \(sum.comma)\(m.2)") {
            if points.indices.contains(now) { HStack(spacing: 4) { Text(points[now].date).ft(14, .medium, DA.ink); Text("\(v(points[now]).comma)\(m.2)").ft(14, .semibold, .ftBlue) }.monospacedDigit().lineLimit(1).fixedSize() }
        } content: {
            DABars(bars: points.enumerated().map { i, p in .init(id: p.id, label: label(p.id, i), tip: "\(p.date) \(m.1)", v: v(p)) }, active: now,
                   short: { money && $0 >= 10_000 ? "\(Int((Double($0) / 10_000).rounded()).comma)만" : $0.comma }, hover: hover, tap: { if money { tip = $0 } })
                .overlay(alignment: .bottomLeading) { if money, let tip, points.indices.contains(tip) { bubble(tip) } }
        }
        .zIndex(3)
        .task(id: points.first?.id) {
            guard metric == "revenue", let from = points.first?.id, let to = points.last?.id, let j = try? await AdAPI.get("/revenue-breakdown", ["from": from, "to": to]) else { return }
            days = Dictionary(j.days.arr.map { ($0["date"].str, $0) }, uniquingKeysWith: { a, _ in a })
        }
    }
    private func label(_ ymd: String, _ i: Int) -> String { i > 0 && !ymd.hasSuffix("-01") ? "\(Int(ymd.suffix(2)) ?? 0)" : AdTrendCard.short(ymd) }
    private func hover(_ i: Int?) {
        leaving?.cancel()
        if let i { over = i; withAnimation(.ftSnappy) { tip = i } } else { later() }
    }
    private func later() { leaving = Task { try? await Task.sleep(for: .milliseconds(180)); if !Task.isCancelled { over = nil; withAnimation(.easeOut(duration: 0.16)) { tip = nil } } } }

    private func bubble(_ i: Int) -> some View {
        GeometryReader { box in
            let each = box.size.width / CGFloat(points.count), w = min(300, box.size.width), x = max(0, min(each * (CGFloat(i) + 0.5) - w / 2, box.size.width - w))
            let top = max(1, points.map(v).max() ?? 1), high = (box.size.height - 49) * CGFloat(v(points[i])) / CGFloat(top)
            card(i).frame(width: w).fixedSize(horizontal: false, vertical: true)
                .onHover { if $0 { leaving?.cancel() } else { later() } }
                .frame(width: box.size.width, height: 0, alignment: .bottomLeading).offset(x: x, y: box.size.height - 25 - high - 32)
        }
        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
    }
    private func card(_ i: Int) -> some View {
        let p = points[i], day = days[p.id], pros = day?.pros.arr ?? []
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(FTDate.text(AdText.date(p.id), "M월 d일")) 매출").ft(13, .medium, DA.sub)
                Text("\(v(p).comma)원").ft(20, .bold, DA.ink, ls: -0.5).monospacedDigit()
                if let day { Text("결제 완료 \(day.paymentCount.int.comma)건 · 사회자 \(pros.count.comma)명").ft(12.5, .regular, DA.mute) }
            }
            if !pros.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(pros.prefix(4).enumerated()), id: \.offset) { _, pro in
                        DAHoverRow(tap: { nav.push("/admin/pros?open=\(pro.id.str)") }) {
                            HStack(spacing: 10) { DAAvatar(pro.imageUrl.text, pro.name.str, 32); Text(pro.name.str).ft(14, .medium, DA.ink).lineLimit(1); Spacer(minLength: 8); Text(AdText.won(pro.amount.int)).ft(14, .semibold, DA.ink).monospacedDigit() }.frame(height: 44)
                        }
                    }
                    if pros.count > 4 { DAWide("이날 결제 모두 보기") { nav.push("/admin/payments?from=\(p.id)&to=\(p.id)") }.padding(.top, 6) }
                }
            } else if day != nil { Text("이날은 결제가 없어요").ft(13, .regular, DA.mute) }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .ftGlass(RoundedRectangle(cornerRadius: 24, style: .continuous), tint: .white.opacity(0.82), interactive: false)
        .shadow(color: Color(ft: 0x14183C).opacity(0.16), radius: 28, y: 16)
    }
}

/// 전환 퍼널 그림 카드 4:3 — 한 줄에 셋(아주 좁으면 둘)
private struct DeskFunnel: View {
    let days: Int
    let data: J?
    let steps: [J]
    @Environment(\.daWidth) private var width
    var body: some View {
        let slim = width <= 760
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: slim ? 10 : 14), count: width <= 600 ? 2 : 3), spacing: slim ? 10 : 14) {
            ForEach(steps.indices, id: \.self) { i in card(i, slim).ftRise(0.04 + 0.06 * Double(i)) }
        }
    }
    private func card(_ i: Int, _ slim: Bool) -> some View {
        let s = steps[i], a = AdFunnelCard.art[s.key.str], tint = Color(ft: a?.tint ?? 0xE8F3FF), key = Color(ft: a?.key ?? 0x1B64DA), sub = Color(ft: a?.sub ?? 0x333D4B)
        let rate = AdFunnelCard(days: days, data: data, failed: false, retry: {}).rate(steps, i)
        return Color.clear.aspectRatio(4 / 3, contentMode: .fit)
            .overlay { FTImage(a.map { "/admin/funnel/\($0.file).webp" }, side: 520, placeholder: tint) }
            .overlay { LinearGradient(stops: [.init(color: tint.opacity(0), location: 0.44), .init(color: tint.opacity(0.78), location: 0.72), .init(color: tint.opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(a?.name ?? s.label.str).ft(slim ? 13 : 14.5, .semibold, sub, ls: -0.3).lineLimit(1)
                        Spacer(minLength: 0)
                        if let rate { Text(rate).ft(slim ? 11.5 : 12.5, .bold, key).monospacedDigit().padding(.horizontal, slim ? 7 : 8).frame(height: slim ? 19 : 21).background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous)) }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 1) { Text(s.value.int.comma).ft(slim ? 21 : 26, .bold, Color(ft: a?.ink ?? 0x191F28), ls: -0.78).monospacedDigit().contentTransition(.numericText()); Text(s.unit.str).ft(slim ? 13 : 15.6, .semibold, sub) }
                }
                .padding(.horizontal, slim ? 14 : 20).padding(.bottom, slim ? 12 : 17)
            }
            .clipShape(RoundedRectangle(cornerRadius: slim ? 20 : 24, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}
