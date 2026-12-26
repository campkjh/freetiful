import SwiftUI

/// 예식 일시 시트 — 달력 + 시간 칩을 한 장에. 달력 줄부터 버튼까지 한 줄씩 아래에서 올라온다(달을 넘기면 달력 줄만 다시)
struct QuickDateSheet: View {
    let flow: QuickFlow
    /// 다음 — 날짜 · 시간을 반영한 뒤
    let onNext: () -> Void
    @Environment(\.ftDismissSheet) private var close
    @State private var day: Date?
    @State private var hour: Int
    @State private var minute: Int
    /// 이번 달에서 몇 달 뒤를 보는가
    @State private var month: Int
    @State private var turned = false
    @State private var ended = false
    private let now = Date()
    private static let calendar = FTDate.calendar
    private static let ahead = 36

    init(flow: QuickFlow, onNext: @escaping () -> Void) {
        self.flow = flow
        self.onNext = onNext
        let c = Self.calendar, today = c.startOfDay(for: Date())
        let chosen = flow.date.isEmpty ? nil : FTDate.parse(flow.date + "T00:00:00+09:00").flatMap { $0 >= today ? $0 : nil }
        let clock = flow.time.split(separator: ":").compactMap { Int($0) }
        _day = State(initialValue: chosen)
        _hour = State(initialValue: clock.first ?? 9)
        _minute = State(initialValue: clock.count == 2 ? min(50, Int((Double(clock[1]) / 10).rounded()) * 10) : 0)
        _month = State(initialValue: chosen.map { max(0, c.dateComponents([.month], from: Self.first(today), to: Self.first($0)).month ?? 0) } ?? 0)
    }

    private static func first(_ date: Date) -> Date { calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date }
    private var opened: Date { Self.calendar.date(byAdding: .month, value: month, to: Self.first(now)) ?? now }
    private func past(_ h: Int) -> Bool { day.map { Self.calendar.isDate($0, inSameDayAs: now) } == true && h <= Self.calendar.component(.hour, from: now) }
    private var timeOK: Bool { !past(hour) }
    /// 키 작은 화면(접은 듀오)은 줄을 조금 낮춰 한 화면에
    private var row: CGFloat { FTLayout.shared.height < 720 ? 40 : 46 }

    var body: some View {
        let below = 0.12 + Double(weeks(opened)) * 0.05 + 0.03
        FTSheet("예식일", inset: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.horizontal, 24)
                HStack(spacing: 0) {
                    ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { Text($0).ft(13, .medium, .ftHint, ls: 0).frame(maxWidth: .infinity) }
                }
                .padding(.top, 10).padding(.horizontal, 24)
                .accessibilityHidden(true)
                grid.padding(.top, 4).padding(.horizontal, 24)
                label.padding(.top, 16).padding(.horizontal, 24).matchEnter(below, x: 0, y: 14, on: true)
                times.padding(.top, 12).matchEnter(below + 0.05, x: 0, y: 14, on: true)
                minutes.padding(.top, 8).padding(.horizontal, 24).matchEnter(below + 0.1, x: 0, y: 14, on: true)
            }
        } footer: {
            FTButton("다음", enabled: day != nil && timeOK) { ended = true; apply(); close(); onNext() }.matchEnter(below + 0.15, x: 0, y: 14, on: true)
        }
        .sensoryFeedback(.selection, trigger: day)
        .sensoryFeedback(.selection, trigger: hour)
        .sensoryFeedback(.selection, trigger: minute)
        // 밖을 눌러 닫아도 고른 데까지는 남는다(이미 지난 시각이면 날짜만)
        .onDisappear { if !ended { apply() } }
    }
    private func apply() {
        guard let day else { return }
        flow.date = FTDate.text(day, "yyyy-MM-dd")
        if timeOK { flow.time = String(format: "%02d:%02d", hour, minute) }
    }

    private var head: some View {
        HStack(spacing: 4) {
            Text(FTDate.text(opened, "yyyy년 MM월")).ft(19, .semibold, .ftInk, ls: -0.3).monospacedDigit().contentTransition(.numericText(value: Double(month)))
            Spacer(minLength: 0)
            turn("chevron.left", "이전 달", month > 0, -1)
            turn("chevron.right", "다음 달", month < Self.ahead, 1)
        }
        .frame(height: 40)
        .padding(.trailing, -10)
    }
    private func turn(_ icon: String, _ label: String, _ ok: Bool, _ step: Int) -> some View {
        Button { FTHaptic.tap(); turned = true; withAnimation(.ftOut(0.35)) { month += step } } label: {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(ok ? Color.ftSub : Color(ft: 0xD1D6DB)).frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.88))
        .disabled(!ok)
        .accessibilityLabel(label)
    }

    private func weeks(_ first: Date) -> Int {
        let c = Self.calendar, lead = c.component(.weekday, from: first) - 1
        return Int((Double(lead + (c.range(of: .day, in: .month, for: first)?.count ?? 30)) / 7).rounded(.up))
    }
    /// 높이가 달마다 출렁이지 않게 늘 6줄
    private var grid: some View {
        let c = Self.calendar, first = opened, lead = c.component(.weekday, from: first) - 1, days = c.range(of: .day, in: .month, for: first)?.count ?? 30
        return VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { w in
                        let d = r * 7 + w - lead + 1
                        if d >= 1, d <= days, let date = c.date(byAdding: .day, value: d - 1, to: first) { cell(date, d) } else { Color.clear.frame(maxWidth: .infinity) }
                    }
                }
                .frame(height: row)
                .matchEnter((turned ? 0 : 0.12) + Double(r) * 0.05, x: 0, y: 14, on: true)
            }
        }
        .id(month)
        .gesture(DragGesture(minimumDistance: 24).onEnded { g in
            guard abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
            let next = month + (g.translation.width < 0 ? 1 : -1)
            guard (0...Self.ahead).contains(next) else { return }
            turned = true
            withAnimation(.ftOut(0.35)) { month = next }
        })
    }
    private func cell(_ date: Date, _ d: Int) -> some View {
        let on = day == date, old = date < Self.calendar.startOfDay(for: now)
        return Button { day = date } label: {
            Text("\(d)").ft(19, on ? .bold : .medium, on ? .ftBlue : old ? Color(ft: 0xD1D6DB) : Color(ft: 0x333D4B), ls: -0.2)
                .frame(width: 44, height: row - 4)
                .background(on ? Color.ftBlueSoft : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.93))
        .disabled(old)
        .animation(.easeOut(duration: 0.2), value: on)
        .accessibilityLabel(FTDate.text(date, "yyyy년 M월 d일 EEEE"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var label: some View {
        var text = AttributedString(timeOK ? String(format: "%02d시", hour) + (minute > 0 ? String(format: " %02d분", minute) : "") : "")
        text.foregroundColor = .ftInk
        text.font = .ft(18, .bold)
        return Text(text + AttributedString(timeOK ? " 예식" : "예식 시간을 골라주세요")).ft(18, .semibold, .ftSub, ls: -0.3)
    }
    /// 시 칩과 분 칩은 같은 폭(보이는 칸을 여섯으로) — 09시부터 놓이면 분 칩과 칸이 맞는다
    private var times: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(0..<24, id: \.self) { h in
                        chip(String(format: "%02d시", h), on: hour == h, ok: !past(h)) { hour = h }
                            .containerRelativeFrame(.horizontal) { width, _ in (width - 40) / 6 }
                            .id(h)
                    }
                }
                .ftGlassGroup(4)
            }
            .ftChipScroll()
            .contentMargins(.horizontal, 24, for: .scrollContent)
            .scrollIndicators(.hidden)
            .onAppear { reader.scrollTo(hour, anchor: .leading) }
        }
        .frame(height: 40)
    }
    private var minutes: some View {
        HStack(spacing: 8) {
            ForEach([0, 10, 20, 30, 40, 50], id: \.self) { m in
                chip(String(format: "%02d분", m), on: minute == m, ok: true) { minute = m }.frame(maxWidth: .infinity)
            }
        }
    }
    private func chip(_ title: String, on: Bool, ok: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).ft(16, on ? .bold : .semibold, on ? .ftBlue : ok ? Color(ft: 0x6B7684) : Color(ft: 0xD1D6DB), ls: -0.2)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 40)
                .ftButtonGlass(on ? Color.ftBlueSoft : ok ? .ftFill : Color(ft: 0xF9FAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.95))
        .disabled(!ok)
        .animation(.easeOut(duration: 0.2), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
