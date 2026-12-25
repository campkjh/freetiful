import SwiftUI

// 거르기 — 목록 위에 떠 있는 유리 칩들. 고르는 것은 시스템 메뉴로 뜬다.
//   AdFilterBar { AdMenuChip("상태", $status, [("all","전체"), …]); AdRangeChip($range); AdToggleChip("보류만", $held) }

/// 유리 칩 한 줄(가로로 민다)
struct AdFilterBar<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            glass.padding(.horizontal, FT.gutter).padding(.vertical, 6)
        }
        .scrollClipDisabled()
        // 유리 그림자는 위아래로 살리고, 넘친 칩이 시계 기둥이나 상세 판 밑으로 비치지 않게 옆만 자른다
        .clipShape(AdSideClip())
    }
    @ViewBuilder private var glass: some View {
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 8) { HStack(spacing: 8) { content } } } else { HStack(spacing: 8) { content } }
    }
}

struct AdSideClip: Shape { func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -24)) } }

/// 칩 겉모양 — 고른 것이 있으면 파랑
struct AdChipLabel: View {
    let text: String
    var on = false
    var arrow = false
    var icon: String?
    var body: some View {
        HStack(spacing: 5) {
            if let icon { FTIcon(icon, 16, on ? .ftBlueDeep : .ftInk3) }
            Text(text).ft(14, .semibold, on ? .ftBlueDeep : .ftInk3).lineLimit(1)
            if arrow { Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(on ? Color.ftBlueDeep : .ftHint) }
        }
        .fixedSize()
        .padding(.horizontal, 13).frame(height: 36)
        .ftGlass(Capsule(), tint: on ? Color.ftBlueSoft.opacity(0.85) : .white.opacity(0.55), interactive: true)
        .contentShape(Capsule())
    }
}

/// 하나 고르기 — 첫 값이 '전체'(고르지 않은 상태)
struct AdMenuChip: View {
    let title: String
    @Binding var value: String
    let options: [(value: String, label: String)]
    /// 첫 값도 늘 이름으로 보인다(정렬처럼 '전체'가 없는 것)
    var always = false
    init(_ title: String, _ value: Binding<String>, _ options: [(String, String)], always: Bool = false) {
        self.title = title; _value = value; self.options = options.map { (value: $0.0, label: $0.1) }; self.always = always
    }
    private var on: Bool { value != options.first?.value }
    var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { value }, set: { next in FTHaptic.select(); value = next })) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
        } label: {
            AdChipLabel(text: on || always ? options.first { $0.value == value }?.label ?? title : title, on: on, arrow: true)
        }
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.value == value }?.label ?? "")
    }
}

/// 켜고 끄는 칩
struct AdToggleChip: View {
    let title: String
    @Binding var on: Bool
    init(_ title: String, _ on: Binding<Bool>) { self.title = title; _on = on }
    var body: some View {
        Button { FTHaptic.select(); on.toggle() } label: { AdChipLabel(text: title, on: on) }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 가로로 미는 고르기 칩 줄(칸이 여섯을 넘는 묶음)
struct AdChipRow: View {
    let items: [(id: String, title: String)]
    @Binding var selection: String
    init(_ items: [(String, String)], selection: Binding<String>) { self.items = items.map { (id: $0.0, title: $0.1) }; _selection = selection }
    var body: some View {
        ScrollViewReader { reader in
            AdFilterBar {
                ForEach(items, id: \.id) { item in
                    Button { selection = item.id } label: { AdChipLabel(text: item.title, on: item.id == selection) }
                        .buttonStyle(.plain).id(item.id).accessibilityAddTraits(item.id == selection ? .isSelected : [])
                }
            }
            .onChange(of: selection) { _, id in withAnimation(.ftSlide(0.3)) { reader.scrollTo(id, anchor: .center) } }
            .onAppear { reader.scrollTo(selection, anchor: .center) }
        }
    }
}

/// 기간 — 한국 날짜 YYYY-MM-DD. 둘 다 비면 전체 기간
struct AdRange: Equatable {
    var from = ""
    var to = ""
    var isAll: Bool { from.isEmpty && to.isEmpty }
    /// 하루만 골랐을 때 그날
    var day: String? { !from.isEmpty && from == to ? from : nil }
    static let all = AdRange()
    static func day(_ ymd: String) -> AdRange { AdRange(from: ymd, to: ymd) }
    static func last(_ days: Int) -> AdRange { AdRange(from: AdText.ymd(daysAgo: days - 1), to: AdText.ymd()) }
    static func month(_ back: Int) -> AdRange {
        let cal = FTDate.calendar
        let start = cal.date(byAdding: .month, value: -back, to: cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()) ?? Date()
        let end = cal.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? start
        return AdRange(from: AdText.ymd(start), to: AdText.ymd(back == 0 ? Date() : end))
    }
    /// 웹 LIST_PRESETS 와 같은 다섯
    static var presets: [(String, AdRange)] { [("전체 기간", .all), ("어제", .day(AdText.ymd(daysAgo: 1))), ("최근 7일", .last(7)), ("지난달", .month(1)), ("이번 달", .month(0))] }
    var text: String {
        if let hit = Self.presets.first(where: { $0.1 == self }) { return hit.0 }
        func short(_ s: String) -> String { AdText.date(s).map { FTDate.text($0, "yy.MM.dd") } ?? "" }
        if let day { return short(day) }
        return "\(short(from)) ~ \(short(to))"
    }
}
struct AdRangeChip: View {
    @Binding var range: AdRange
    var presets: [(String, AdRange)]
    @State private var picking = false
    init(_ range: Binding<AdRange>, presets: [(String, AdRange)]? = nil) { _range = range; self.presets = presets ?? AdRange.presets }
    var body: some View {
        Menu {
            Picker("기간", selection: Binding(get: { presets.firstIndex { $0.1 == range } ?? -1 }, set: { i in if presets.indices.contains(i) { FTHaptic.select(); range = presets[i].1 } })) {
                ForEach(presets.indices, id: \.self) { Text(presets[$0].0).tag($0) }
            }
            Divider()
            Button("날짜 직접 고르기", systemImage: "calendar") { picking = true }
        } label: {
            AdChipLabel(text: range == presets.first?.1 ? "기간" : range.text, on: range != presets.first?.1, arrow: true)
        }
        .ftSheet(isPresented: $picking) { AdRangeSheet(range: range) { range = $0 } }
    }
}
private struct AdRangeSheet: View {
    @State private var from: Date
    @State private var to: Date
    let done: (AdRange) -> Void
    @Environment(\.ftDismissSheet) private var dismiss
    init(range: AdRange, done: @escaping (AdRange) -> Void) {
        _from = State(initialValue: AdText.date(range.from) ?? AdText.date(AdText.ymd(daysAgo: 6)) ?? Date())
        _to = State(initialValue: AdText.date(range.to) ?? Date())
        self.done = done
    }
    var body: some View {
        FTSheet("기간 고르기") {
            VStack(spacing: 4) {
                DatePicker("시작한 날", selection: $from, displayedComponents: .date)
                DatePicker("끝난 날", selection: $to, in: from..., displayedComponents: .date)
            }
            .font(.ft(16, .semibold)).foregroundStyle(Color.ftInk2)
            .environment(\.locale, Locale(identifier: "ko_KR")).environment(\.timeZone, FTDate.seoul)
            .frame(minHeight: 100)
            .onChange(of: from) { _, day in if to < day { to = day } }
        } footer: {
            FTButton("보기") { done(AdRange(from: AdText.ymd(from), to: AdText.ymd(max(from, to)))); dismiss() }
        }
    }
}

/// 달 고르기 — YYYY-MM
struct AdMonthChip: View {
    @Binding var month: String
    var back = 18
    init(_ month: Binding<String>, back: Int = 18) { _month = month; self.back = back }
    static var now: String { String(AdText.ymd().prefix(7)) }
    static func text(_ m: String) -> String { let p = m.split(separator: "-").compactMap { Int($0) }; return p.count == 2 ? "\(p[0])년 \(p[1])월" : m }
    private var months: [String] { (0..<back).map { String(AdRange.month($0).from.prefix(7)) } }
    var body: some View {
        Menu {
            Picker("달", selection: $month) { ForEach(months, id: \.self) { Text(Self.text($0)).tag($0) } }
        } label: { AdChipLabel(text: Self.text(month), on: true, arrow: true) }
    }
}

/// 찾기 칸(유리) — 쓰는 대로 0.35초 뒤에 찾는다
struct AdSearchBar: View {
    let placeholder: String
    @Binding var query: String
    var autofocus = false
    let close: (() -> Void)?
    @State private var text = ""
    @FocusState private var focused: Bool
    init(_ placeholder: String, _ query: Binding<String>, autofocus: Bool = false, close: (() -> Void)? = nil) {
        self.placeholder = placeholder; _query = query; self.autofocus = autofocus; self.close = close
    }
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                FTIcon("ic-Search", 18, .ftSub)
                TextField(placeholder, text: $text).font(.ft(16, .medium)).foregroundStyle(Color.ftInk).focused($focused)
                    .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .onSubmit { query = clean }
                if !text.isEmpty {
                    Button { text = ""; query = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.ftMute) }.buttonStyle(.plain).accessibilityLabel("지우기")
                }
            }
            .padding(.horizontal, 14).frame(height: 44)
            .ftGlass(Capsule(), tint: .white.opacity(0.55), interactive: true)
            if let close {
                Button { focused = false; text = ""; query = ""; close() } label: { Text("취소").ft(16, .semibold, .ftInk3).padding(.vertical, 10) }.buttonStyle(FTPress())
            }
        }
        .padding(.horizontal, FT.gutter)
        .onAppear { text = query; if autofocus { focused = true } }
        .onChange(of: query) { _, next in if next != clean { text = next } }
        .task(id: text) {
            guard clean != query else { return }
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { query = clean }
        }
    }
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
