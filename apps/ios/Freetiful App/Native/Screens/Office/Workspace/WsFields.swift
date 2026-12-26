import SwiftUI

/// 칸 한 줄 — 이름 왼쪽 · 값 오른쪽(긴 글은 아래로). 체크 = 스위치, 고르기 = 시스템 메뉴, 날짜 = 달력, 글 = 그 자리에서 적기
struct WsFieldLine: View {
    let sheet: WsSheet
    let row: WsRow
    let c: Int
    var need = false
    var miss = false
    var last = false
    let put: (Int, String) -> Void

    @State private var draft: String?
    @State private var day = false
    @State private var own = false
    @State private var ownText = ""
    @FocusState private var typing: Bool
    @State private var spot = UUID()
    @Environment(\.ftReveal) private var reveal

    private var raw: String { row.cell(c) }
    private var name: String { sheet.title(c).replacing(/\s*\n\s*/, with: " ") }
    private var locked: Bool { sheet.locked(row.r, c) }

    var body: some View {
        content
            .overlay(alignment: .bottom) { if !last { Color(ft: 0xEEF0F3).frame(height: 1) } }
            .id(spot)
            .alert(name, isPresented: $own) {
                TextField("새 값", text: $ownText)
                Button("취소", role: .cancel) {}
                Button("넣기") { let v = ownText.trimmingCharacters(in: .whitespacesAndNewlines); if !v.isEmpty { put(c, v) } }
            }
    }

    @ViewBuilder private var content: some View {
        switch sheet.op(c) {
        case .check: check
        case .choice: if locked { line(value: raw, nil: "없음") } else { WsChoice(sheet: sheet, row: row, c: c, pick: { put(c, $0) }, own: { ownText = ""; own = true }) { line(value: raw, nil: "고르기", color: tone, icon: "arrowDown") } }
        case .day: date
        case .text, .auto: text
        }
    }

    // MARK: 날짜

    /// 폰 · 듀오는 칸 바로 아래로 달력이 펼쳐진다(띄우면 자리가 모자라 잘린다). 맥은 옆에 뜬다
    #if targetEnvironment(macCatalyst)
    private let unfolds = false
    #else
    private let unfolds = true
    #endif
    @ViewBuilder private var date: some View {
        let field = Button { FTHaptic.tap(); ftHideKeyboard(); show(!day) } label: { line(value: sheet.text(row, c).replacingOccurrences(of: "오전 ", with: "오전\u{a0}").replacingOccurrences(of: "오후 ", with: "오후\u{a0}"), nil: locked ? "없음" : "고르기", color: day ? .ftPrimary : nil, icon: locked ? nil : "arrowDown", turn: day && unfolds) }
            .buttonStyle(FTRowPress()).disabled(locked)
        if unfolds {
            VStack(spacing: 0) {
                field
                if day { pop(true).padding(.bottom, 8).transition(.opacity) }
            }
            .clipped()
        } else { field.popover(isPresented: $day, attachmentAnchor: .rect(.bounds), arrowEdge: .leading) { pop(false).presentationCompactAdaptation(.popover) } }
    }
    private func pop(_ fold: Bool) -> some View {
        WsDayPop(value: sheet.day(row, c), timed: sheet.withTime(row, c), fold: fold, wait: row.r > 0, close: { show(false) }) { put(c, $0.isEmpty ? "" : sheet.dayCell(c, $0)) }
    }
    private func show(_ on: Bool) {
        guard unfolds else { day = on; return }
        withAnimation(.ftOut(0.3)) { day = on }
        reveal?(spot, on)
    }

    // MARK: 줄 모양

    private var label: some View {
        HStack(spacing: 6) {
            Text(name).ft(15, .medium, .ftHint).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if need { Text("필수").ft(12, .semibold, miss ? .ftRed : .ftPrimary) }
        }
    }
    private var tone: Color? { sheet.kinds[c] == .status && !raw.isEmpty ? WsText.tone(raw).fg : nil }
    private func line(value: String, nil hint: String, color: Color? = nil, icon: String? = nil, turn: Bool = false) -> some View {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 6) {
            label.frame(minWidth: 64, maxWidth: .infinity, alignment: .leading)
            Text(v.isEmpty ? hint : v).ft(16, v.isEmpty ? .medium : .semibold, v.isEmpty ? .ftMute : color ?? .ftInk, ls: -0.2).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            if let icon { OfIcon(icon, 15, .ftMute).rotationEffect(.degrees(turn ? 180 : 0)) }
        }
        .padding(.vertical, 8).frame(minHeight: 54).contentShape(Rectangle())
    }

    private var check: some View {
        let on = sheet.isOn(c, raw), p = sheet.pair(c), t = row.trimmed(c)
        // 체크 칸에 다른 말이 적혀 있으면(예: '보류') 그 말도 보여 준다
        let odd = !t.isEmpty && !on && t != p.off && !["false", "x"].contains(t.lowercased()) ? t : ""
        return HStack(spacing: 10) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            if !odd.isEmpty { Text(odd).ft(15, .semibold, .ftInk2).lineLimit(1) }
            FTToggle(isOn: Binding { on } set: { FTHaptic.select(); put(c, $0 ? p.on : p.off) }).disabled(locked).accessibilityLabel(name)
        }
        .frame(minHeight: 54).contentShape(Rectangle())
        .onTapGesture { guard !locked else { return }; FTHaptic.select(); put(c, on ? p.off : p.on) }
    }

    // MARK: 글

    private var long: Bool { let t = draft ?? raw; return t.count > 24 || t.contains("\n") || sheet.kinds[c] == .notes }
    @ViewBuilder private var text: some View {
        if draft != nil { editor } else {
            let v = sheet.text(row, c), stack = v.count > 22 || v.contains("\n")
            HStack(spacing: 6) {
                Button { begin() } label: {
                    if stack {
                        VStack(alignment: .leading, spacing: 5) {
                            label
                            Text(v).ft(16, .medium, .ftInk, lh: 1.55, ls: -0.2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    } else { line(value: v, nil: locked ? "없음" : "적기") }
                }
                .buttonStyle(FTRowPress()).disabled(locked)
                if sheet.uses[c] == .link, v.hasPrefix("http") {
                    Button { FTHaptic.tap(); ofOpenGoogle(v) } label: { OfIcon("link", 18, .ftPrimary).frame(width: 40, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(FTPress(scale: 0.9)).padding(.trailing, -10).accessibilityLabel("링크 열기")
                }
            }
        }
    }
    private var editor: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                label
                Spacer(minLength: 8)
                Button { FTHaptic.tap(); typing = false } label: { Text("완료").ft(15, .semibold, .ftPrimary).frame(height: 28).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.95))
            }
            TextField("", text: Binding { draft ?? "" } set: { draft = $0 }, axis: startLong ? .vertical : .horizontal)
                .font(.ft(16, .medium)).foregroundStyle(Color.ftInk).lineLimit(startLong ? 3...10 : 1...1)
                .keyboardType(sheet.uses[c] == .phone ? .phonePad : sheet.kinds[c] == .amount ? .decimalPad : .default)
                .textInputAutocapitalization(.never).submitLabel(.done).focused($typing).onSubmit { typing = false }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftPrimary, lineWidth: 1.5))
        }
        .padding(.vertical, 12)
        .onChange(of: typing) { _, on in reveal?(spot, on); if !on { finish() } }
        .onAppear { DispatchQueue.main.async { typing = true } }
        .onDisappear { finish() }
    }
    /// 쓰는 도중에 한 줄 ↔ 여러 줄로 바뀌면 자판이 내려가므로 처음 값으로만 정한다
    @State private var startLong = false
    private func begin() { FTHaptic.tap(); startLong = long; draft = raw }
    private func finish() {
        guard let v = draft?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        draft = nil
        if v != row.trimmed(c) { put(c, v) }
    }
}

/// 고르기 — 쓰던 값 · 직접 쓰기 · 비우기(시스템 메뉴)
struct WsChoice<Label: View>: View {
    let sheet: WsSheet
    let row: WsRow
    let c: Int
    let pick: (String) -> Void
    let own: () -> Void
    @ViewBuilder let label: () -> Label
    var body: some View {
        let now = row.trimmed(c), list = sheet.options(c), all = now.isEmpty || list.contains(now) ? list : [now] + list
        Menu {
            Picker(sheet.title(c), selection: Binding { now } set: { FTHaptic.select(); pick($0) }) { ForEach(all, id: \.self) { Text($0).tag($0) } }.pickerStyle(.inline).labelsHidden()
            Section {
                Button("직접 쓰기", action: own)
                if !now.isEmpty { Button("비우기") { pick("") } }
            }
        } label: { label() }
        .accessibilityLabel("\(sheet.title(c)) \(now.isEmpty ? "비어 있음" : now)")
    }
}

/// 날짜 고르기 — 오늘 · 내일 · 다음 주 · 달력(시각을 적던 칸은 시각도). 날짜만 적는 칸은 고르면 바로 닫힌다
struct WsDayPop: View {
    let value: String?
    let timed: Bool
    /// 칸 아래로 펼친 모양(아니면 옆에 뜬 판)
    var fold = false
    /// 펼친 채로 고친 것은 손을 멈추면 저장한다 — 새 줄은 바로 적는다
    var wait = true
    let close: () -> Void
    /// 'YYYY-MM-DD(THH:mm)' · 비우면 빈 글
    let pick: (String) -> Void
    @State private var at: Date
    @State private var touched = false
    @State private var over = false
    @State private var sent: String?

    init(value: String?, timed: Bool, fold: Bool = false, wait: Bool = true, close: @escaping () -> Void, pick: @escaping (String) -> Void) {
        self.value = value; self.timed = timed; self.fold = fold; self.wait = wait; self.close = close; self.pick = pick
        let day = CalDay(value) ?? .today, t = value.flatMap { $0.count > 10 ? String($0.dropFirst(11).prefix(5)) : nil }
        _at = State(initialValue: timed ? day.at(t ?? "13:00") : day.date)
        _sent = State(initialValue: value)
    }
    private var iso: String { let d = CalDay(at); return timed ? "\(d.ymd)T\(CalTime.of(at))" : d.ymd }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach([("오늘", 0), ("내일", 1), ("다음 주", 7)], id: \.1) { title, n in
                    let d = CalDay.today + n, on = (value != nil || touched) && CalDay(at) == d
                    Button { FTHaptic.select(); set(d); if !timed || !fold { done(iso) } } label: {
                        Text(title).ft(14.5, .semibold, on ? .ftPrimary : .ftInk).frame(maxWidth: .infinity).frame(height: 38)
                            .background(on ? Color(ft: 0xEDF4FF) : .ftFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.96))
                }
            }
            FTDatePicker(date: Binding { at } set: { next in
                // 달 이름을 눌러 해 · 달만 돌리는 중이면 닫지 않는다
                let a = CalDay(at).parts, b = CalDay(next).parts
                set(CalDay(next))
                if !timed, a.d != b.d || (a.y == b.y && a.m == b.m) { done(iso) }
            }, mode: .date, style: .inline)
            .frame(minWidth: 280, maxWidth: 320).frame(height: 330)
            HStack(spacing: 12) {
                if value?.isEmpty == false { word("비우기", .ftSub) { done("") } }
                Spacer(minLength: 0)
                if timed {
                    DatePicker("시각", selection: Binding { at } set: { at = $0; touched = true }, displayedComponents: .hourAndMinute).labelsHidden()
                        .environment(\.locale, Locale(identifier: "ko_KR")).environment(\.timeZone, FTDate.seoul)
                }
                if timed || touched { word(fold ? "완료" : "적용", .ftPrimary) { done(iso) } }
            }
            .frame(minHeight: 38).padding(.horizontal, 4)
        }
        .padding(fold ? 0 : 14).frame(width: fold ? nil : 332)
        .tint(.ftBlue)
        .task(id: at) {
            guard fold, touched, !over else { return }
            if wait { try? await Task.sleep(for: .seconds(0.8)) }
            if !Task.isCancelled { send(iso) }
        }
        .onDisappear { if !over, touched { over = true; send(iso) } }
    }
    private func word(_ t: String, _ color: Color, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: { Text(t).ft(15, .semibold, color).frame(height: 38).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.95))
    }
    private func set(_ d: CalDay) { at = timed ? d.at(CalTime.of(at)) : d.date; touched = true }
    private func send(_ v: String) { if v != (sent ?? "") { sent = v; pick(v) } }
    private func done(_ v: String) {
        guard !over else { return }
        over = true
        send(v)
        close()
    }
}
