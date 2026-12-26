import SwiftUI
import UIKit

/// 날짜 · 시간 고르기 시트(달력과 시간 바퀴는 시스템 그대로, 한국 시각)
///   .ftSheet(isPresented: $open) { FTDateSheet("행사 날짜를 골라 주세요", date: date) { date = $0 } }
struct FTDateSheet: View {
    enum Kind { case date, time, dateTime }
    let title: String
    var desc: String?
    var kind: Kind
    var range: ClosedRange<Date>?
    var minuteStep: Int
    /// 있으면 왼쪽에 '아직 정하지 않았어요' 같은 보조 단추
    var skip: (title: String, action: () -> Void)?
    let onPick: (Date) -> Void

    @Environment(\.ftDismissSheet) private var close
    @State private var value: Date
    @State private var step: Kind

    init(_ title: String, desc: String? = nil, date: Date? = nil, kind: Kind = .date, range: ClosedRange<Date>? = nil, minuteStep: Int = 10,
         skip: (title: String, action: () -> Void)? = nil, onPick: @escaping (Date) -> Void) {
        self.title = title; self.desc = desc; self.kind = kind; self.range = range; self.minuteStep = minuteStep; self.skip = skip; self.onPick = onPick
        var start = date ?? FTDate.calendar.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date()
        if let range { start = min(max(start, range.lowerBound), range.upperBound) }
        _value = State(initialValue: start)
        _step = State(initialValue: kind == .time ? .time : .date)
    }

    var body: some View {
        FTSheet(title, desc: desc, inset: 16) {
            VStack(spacing: 14) {
                if kind == .dateTime {
                    HStack(spacing: 8) {
                        FTChip(title: FTDate.text(value, "M월 d일 (E)"), on: step == .date) { withAnimation(.ftSnappy) { step = .date } }
                        FTChip(title: FTDate.text(value, "a h:mm"), on: step == .time) { withAnimation(.ftSnappy) { step = .time } }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                }
                if step == .date {
                    FTDatePicker(date: $value, mode: .date, style: .inline, range: range)
                        .frame(maxWidth: 420).frame(height: 340)
                        .transition(.opacity)
                } else {
                    FTDatePicker(date: $value, mode: .time, style: .wheels, range: kind == .time ? nil : range, minuteStep: minuteStep)
                        .frame(maxWidth: 360).frame(height: FTDatePicker.wheel(214))
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                if let skip { FTButton(skip.title, .secondary) { close(); skip.action() } }
                if kind == .dateTime, step == .date {
                    FTButton("시간 고르기") { withAnimation(.ftSnappy) { step = .time } }
                } else {
                    FTButton("선택하기") { onPick(value); close() }
                }
            }
        }
    }
}

/// UIDatePicker(분 간격 · 한국 달력을 쓰려고)
#if !targetEnvironment(macCatalyst)
typealias FTDatePicker = FTDateCore   // 맥은 돌림판이 없어 따로 만든다(desktop/mac/App/MacTime.swift)
#endif
struct FTDateCore: UIViewRepresentable {
    @Binding var date: Date
    var mode: UIDatePicker.Mode = .date
    var style: UIDatePickerStyle = .inline
    var range: ClosedRange<Date>?
    var minuteStep = 1

    func makeUIView(context: Context) -> UIDatePicker {
        let p = UIDatePicker()
        p.calendar = FTDate.calendar
        p.timeZone = FTDate.seoul
        p.locale = Locale(identifier: "ko_KR")
        p.datePickerMode = mode
        p.preferredDatePickerStyle = style
        p.minuteInterval = minuteStep
        p.tintColor = .ftBlue
        p.overrideUserInterfaceStyle = .light
        p.setContentHuggingPriority(.defaultLow, for: .horizontal)
        p.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        p.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .valueChanged)
        return p
    }
    func updateUIView(_ p: UIDatePicker, context: Context) {
        context.coordinator.parent = self
        p.minimumDate = range?.lowerBound
        p.maximumDate = range?.upperBound
        if abs(p.date.timeIntervalSince(date)) > 1 { p.setDate(date, animated: false) }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 340, height: proposal.height ?? 340)
    }
    /// 돌림판이 서는 높이
    static func wheel(_ height: CGFloat) -> CGFloat { height }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject {
        var parent: FTDateCore
        init(_ parent: FTDateCore) { self.parent = parent }
        @objc func changed(_ p: UIDatePicker) { FTHaptic.select(); parent.date = p.date }
    }
}

/// 날짜 칸 — 누르면 위 시트가 열린다
struct FTDateField: View {
    var label: String?
    var placeholder = "날짜를 골라 주세요"
    @Binding var date: Date?
    var kind: FTDateSheet.Kind = .date
    var range: ClosedRange<Date>?
    var required = false
    var error: String?
    @State private var open = false

    var body: some View {
        FTPickerField(label: label, placeholder: placeholder, value: date.map(text), icon: kind == .time ? "ic-Clock" : "ic-Calendar", required: required, error: error) { open = true }
            .ftSheet(isPresented: $open) {
                FTDateSheet(label ?? placeholder, date: date, kind: kind, range: range) { date = $0 }
            }
    }
    private func text(_ d: Date) -> String {
        switch kind {
        case .date: FTDate.text(d, "yyyy년 M월 d일 (E)")
        case .time: FTDate.text(d, "a h:mm")
        case .dateTime: FTDate.text(d, "yyyy년 M월 d일 (E) a h:mm")
        }
    }
}

/// 여러 개 중 하나 고르기 시트(지역 · 분류 · 은행 …). 많으면 위에 검색칸
struct FTPickSheet<ID: Hashable>: View {
    let title: String
    let items: [(id: ID, title: String)]
    let selected: ID?
    var searchable: Bool
    let onPick: (ID) -> Void
    @Environment(\.ftDismissSheet) private var close
    @State private var query = ""

    init(_ title: String, items: [(id: ID, title: String)], selected: ID? = nil, searchable: Bool = false, onPick: @escaping (ID) -> Void) {
        self.title = title; self.items = items; self.selected = selected; self.searchable = searchable; self.onPick = onPick
    }
    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = q.isEmpty ? items : items.filter { $0.title.localizedCaseInsensitiveContains(q) }
        FTSheet(title, inset: 0) {
            VStack(spacing: 0) {
                if searchable { FTSearchField("검색", text: $query).padding(.horizontal, 24).padding(.bottom, 8) }
                ForEach(list, id: \.id) { item in
                    FTSheetRow(item.title, on: item.id == selected) { onPick(item.id); close() }
                }
                if list.isEmpty { FTEmpty("찾는 결과가 없어요").padding(.vertical, 40) }
            }
        }
    }
}
