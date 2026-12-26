import SwiftUI

/// 맥에는 돌림판이 없다 — 날짜는 달력, 시각은 [오전][11시][00분] 메뉴로 고른다
struct FTDatePicker: View {
    @Binding var date: Date
    var mode: UIDatePicker.Mode = .date
    var style: UIDatePickerStyle = .inline
    var range: ClosedRange<Date>?
    var minuteStep = 1

    /// 돌림판이 설 자리의 높이
    static func wheel(_ height: CGFloat) -> CGFloat { 64 }

    var body: some View {
        if style != .wheels { FTDateCore(date: $date, mode: mode, style: style, range: range, minuteStep: minuteStep) }
        else {
            HStack(spacing: 8) {
                if mode != .time { menu("\(cal.component(.month, from: date))월 \(cal.component(.day, from: date))일", days) }
                menu(hour < 12 ? "오전" : "오후", [("오전", hour < 12, { set(hour % 12, minute) }), ("오후", hour >= 12, { set(hour % 12 + 12, minute) })])
                menu("\((hour + 11) % 12 + 1)시", (0..<12).map { h in ("\(h == 0 ? 12 : h)시", hour % 12 == h, { set((hour < 12 ? 0 : 12) + h, minute) }) })
                menu(String(format: "%02d분", minute), stride(from: 0, to: 60, by: max(1, minuteStep)).map { m in (String(format: "%02d분", m), minute == m, { set(hour, m) }) })
            }
        }
    }

    private var cal: Calendar { var c = FTDate.calendar; c.timeZone = FTDate.seoul; return c }
    private var hour: Int { cal.component(.hour, from: date) }
    private var minute: Int { cal.component(.minute, from: date) }
    private func set(_ h: Int, _ m: Int) { cal.date(bySettingHour: h, minute: m, second: 0, of: date).map(put) }
    private func put(_ d: Date) { date = range.map { min(max(d, $0.lowerBound), $0.upperBound) } ?? d }
    /// 고를 수 있는 날(예약은 며칠 안쪽이다)
    private var days: [(String, Bool, () -> Void)] {
        guard let range else { return [] }
        let first = cal.startOfDay(for: range.lowerBound), n = min(60, cal.dateComponents([.day], from: first, to: range.upperBound).day ?? 0)
        return (0...max(0, n)).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: first) else { return nil }
            return (FTDate.text(d, "M월 d일 (E)"), cal.isDate(d, inSameDayAs: date), { cal.date(bySettingHour: hour, minute: minute, second: 0, of: d).map(put) })
        }
    }

    private func menu(_ now: String, _ items: [(String, Bool, () -> Void)]) -> some View {
        Menu {
            ForEach(items.indices, id: \.self) { i in
                Toggle(items[i].0, isOn: Binding { items[i].1 } set: { _ in items[i].2() })
            }
        } label: {
            HStack(spacing: 6) {
                Text(now).ft(17, .semibold, .ftInk).monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ftHint)
            }
            .padding(.horizontal, 16).frame(height: 48)
            .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .toggleStyle(.automatic)
    }
}
