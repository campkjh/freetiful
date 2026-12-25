import SwiftUI

/// 날마다 결제 완료(서버 money-summary · 지난달 1일 ~ 오늘) — 홈과 결제 조회가 함께 쓴다
struct AdMoney {
    let today: String
    let thisMonth: String
    let lastMonth: String
    let income: [(date: String, won: Int)]
    let byDate: [String: Int]

    init?(_ j: J) {
        guard j.daily.isArray, let today = j.today.text else { return nil }
        self.today = today; thisMonth = j.thisMonth.str; lastMonth = j.lastMonth.str
        income = j.daily.arr.map { ($0.date_, $0.income.int) }
        byDate = Dictionary(income.map { ($0.date, $0.won) }, uniquingKeysWith: +)
    }
    var monthSum: Int { income.filter { $0.date.hasPrefix(thisMonth) }.reduce(0) { $0 + $1.won } }
    var monthNo: Int { Int(thisMonth.suffix(2)) ?? 0 }
    /// 그 달 1일부터 쌓인 금액
    func run(_ month: String) -> [Int] { var sum = 0; return income.filter { $0.date.hasPrefix(month) }.map { sum += $0.won; return sum } }
    static func load() async -> AdMoney? { (try? await AdAPI.get("/money-summary")).flatMap(AdMoney.init) }
}
private extension J { var date_: String { self["date"].str } }

/// 수입 달력 — 이번 주, 누르면 이번 달. pick 을 주면 날짜를 누를 수 있다(다시 누르면 풀림)
struct AdMoneyCalendar: View {
    let data: AdMoney
    var picked: String?
    var pick: ((String?) -> Void)?
    @State private var open = false

    private struct Day: Identifiable { let id: Int; let ymd: String?; let no: Int }
    private static let week = ["일", "월", "화", "수", "목", "금", "토"]
    private var cal: Calendar { FTDate.calendar }
    private var todayDate: Date { AdText.date(data.today) ?? Date() }

    private var weekDays: [Day] {
        let start = cal.date(byAdding: .day, value: 1 - cal.component(.weekday, from: todayDate), to: todayDate) ?? todayDate
        return (0..<7).map { i in let d = cal.date(byAdding: .day, value: i, to: start) ?? start; return Day(id: i, ymd: AdText.ymd(d), no: cal.component(.day, from: d)) }
    }
    private var monthDays: [Day] {
        guard let first = AdText.date(data.thisMonth + "-01"), let count = cal.range(of: .day, in: .month, for: first)?.count else { return [] }
        let lead = cal.component(.weekday, from: first) - 1
        return (0..<((lead + count + 6) / 7 * 7)).map { k in
            let no = k - lead + 1
            return no >= 1 && no <= count ? Day(id: k, ymd: data.thisMonth + String(format: "-%02d", no), no: no) : Day(id: k, ymd: nil, no: 0)
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) { ForEach(Self.week, id: \.self) { Text($0).ft(12, .medium, .ftHint).frame(maxWidth: .infinity) } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) { ForEach(open ? monthDays : weekDays) { cell($0) } }
            Button { FTHaptic.select(); withAnimation(.ftSpring) { open.toggle() } } label: {
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ftHint).rotationEffect(.degrees(open ? 180 : 0))
                    .frame(maxWidth: .infinity).frame(height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(open ? "이번 주만 보기" : "이번 달 달력 보기")
        }
        .onAppear { if let picked, picked.hasPrefix(data.thisMonth), !weekDays.contains(where: { $0.ymd == picked }) { open = true } }
    }

    @ViewBuilder private func cell(_ day: Day) -> some View {
        if let ymd = day.ymd {
            let future = ymd > data.today, won = data.byDate[ymd] ?? 0, on = picked == ymd, isToday = ymd == data.today
            Button { FTHaptic.select(); pick?(on ? nil : ymd) } label: {
                VStack(spacing: 2) {
                    Text("\(day.no)").ft(15, isToday || on ? .bold : .medium, on ? .white : isToday ? .ftBlue : future ? .ftMute : .ftInk2).monospacedDigit()
                        .frame(width: 30, height: 30).background(on ? Color.ftBlue : isToday ? .ftBlueSoft : .clear, in: Circle())
                    Text(won > 0 && !future ? "+" + Self.short(won) : " ").ft(11, .semibold, .ftBlue).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity).frame(height: 50).contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.92)).allowsHitTesting(pick != nil && !future)
            .accessibilityLabel("\(day.no)일 결제 \(won.comma)원")
        } else { Color.clear.frame(height: 50) }
    }
    static func short(_ n: Int) -> String { n >= 10_000 ? "\(Int((Double(n) / 10_000).rounded()).comma)만" : n.comma }
}

/// '지난달보다 120만원 더 버는 중' + 이번 달 · 지난달 누적 선
struct AdMoneyLine: View {
    let data: AdMoney
    @State private var drawn = false
    var body: some View {
        let cur = data.run(data.thisMonth), last = data.run(data.lastMonth)
        let day = min(Int(data.today.suffix(2)) ?? 1, last.count) - 1
        let diff = (cur.last ?? 0) - (day >= 0 && day < last.count ? last[day] : 0)
        let man = Int((Double(abs(diff)) / 10_000).rounded()), up = diff >= 0
        HStack(alignment: .center, spacing: 12) {
            (man == 0 ? Text("지난달과 비슷하게\n버는 중")
             : Text("지난달보다\n\(Text("\(man.comma)만원").foregroundStyle(up ? Color.ftBlue : Color(ft: 0xE5484D))) \(up ? "더" : "덜") 버는 중"))
                .ft(19, .bold, .ftInk, lh: 1.42)
            Spacer(minLength: 0)
            GeometryReader { box in
                let n = max(cur.count, last.count, 2), top = Double(max(cur.max() ?? 0, last.max() ?? 0, 1))
                let at: (Int, Int) -> CGPoint = { v, i in
                    CGPoint(x: 4 + CGFloat(i) / CGFloat(n - 1) * (box.size.width - 12), y: box.size.height - 6 - CGFloat(Double(v) / top) * (box.size.height - 16))
                }
                line(last, at).stroke(Color.ftDash, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                line(cur, at).trim(from: 0, to: drawn ? 1 : 0).stroke(up ? Color.ftBlue : Color(ft: 0xE5484D), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                if let v = cur.last { Circle().fill(up ? Color.ftBlue : Color(ft: 0xE5484D)).frame(width: 10, height: 10).position(at(v, cur.count - 1)).opacity(drawn ? 1 : 0) }
            }
            .frame(width: 140, height: 64)
            .accessibilityHidden(true)
        }
        .onAppear { withAnimation(.ftOut(1.1)) { drawn = true } }
    }
    private func line(_ values: [Int], _ at: (Int, Int) -> CGPoint) -> Path {
        Path { p in for (i, v) in values.enumerated() { if i == 0 { p.move(to: at(v, i)) } else { p.addLine(to: at(v, i)) } } }
    }
}
