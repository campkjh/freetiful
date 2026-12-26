import SwiftUI

/// 줄 창의 칸 하나 — 칸 뜻에 맞는 입력(날짜 · 시각 바퀴, 상태 칩, 금액 숫자판, 긴 글)
struct WsField: View {
    let label: String, kind: WsKind
    @Binding var text: String
    /// 시트에 보이는 그대로(읽기 전용일 때)
    let shown: String
    let statuses: [String]
    let locked: Bool, formula: Bool, changed: Bool
    let need: WsAddRules.Need?
    let missing: Bool
    /// 표에서 이 칸을 눌러 들어왔다
    let start: Bool
    @State private var spot = UUID()
    @Environment(\.ftReveal) private var reveal

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            name
            if locked {
                Text(shown.ofNil ?? "비어 있음").ft(15.5, .regular, shown.isEmpty ? .ftMute : .ftInk2, lh: 1.5)
                    .padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else { input }
        }
        .padding(.top, 16)
        .id(spot)
        .task {
            guard start else { return }
            try? await Task.sleep(for: .milliseconds(420))
            reveal?(spot, true)
        }
    }

    private var name: some View {
        HStack(spacing: 6) {
            Text(label).ft(13.5, .semibold, missing ? .ftRed : changed ? .ftPrimary : .ftHint)
            switch need {
            case .must: tag("필수", missing ? .ftRed : .ftPrimary, missing ? .ftRedSoft : Color(ft: 0xEDF4FF), .bold)
            case .maybe: tag("선택", .ftHint, .ftFill, .semibold)
            case .auto: tag("자동", .ftInk2, .ftFill, .semibold)
            case nil: EmptyView()
            }
            if formula { Text("수식 · 시트에서 계산돼요").ft(13.5, .medium, .ftMute) } else if changed { Text("고침").ft(13.5, .medium, .ftPrimary).transition(.opacity) }
        }
        .padding(.horizontal, 2)
        .animation(.easeOut(duration: 0.15), value: changed)
    }
    private func tag(_ t: String, _ fg: Color, _ bg: Color, _ weight: FTWeight) -> some View {
        Text(t).ft(11.5, weight, fg, ls: 0).padding(.horizontal, 6).frame(height: 19).background(bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous)).fixedSize()
    }

    @ViewBuilder private var input: some View {
        switch kind {
        case .date, .endDate: date
        case .time: time
        case .status: status
        case .amount: WsInput(text: $text, keyboard: .decimalPad, bad: missing, start: start)
        case .title: WsInput(text: $text, lines: 2, weight: .semibold, bad: missing, start: start)
        // 길어지면 여러 줄 칸 — 쓰는 도중에 칸이 바뀌면 자판이 내려가므로 처음 값으로만 정한다
        default: WsInput(text: $text, lines: kind == .notes || shown.count > 40 || shown.contains("\n") ? 3 : 1, bad: missing, start: start)
        }
    }

    // MARK: 날짜 · 시각

    @ViewBuilder private var date: some View {
        HStack(spacing: 8) {
            if let day = CalDay(text) {
                pick(day.full, "날짜", short: "\(day.parts.y). \(day.parts.m). \(day.parts.d).(\(CalDate.dow[day.dow]))") { CalPick.date(day) { put($0.ymd + (text.count > 10 ? String(text.dropFirst(10)) : "")) } }
                if text.count > 10 { pick(WsText.time(String(text.dropFirst(11).prefix(5))) ?? "", "시각") { CalPick.time(String(text.dropFirst(11).prefix(5))) { if let t = $0 { put(day.ymd + "T" + t) } } }.fixedSize() }
            } else if text.isEmpty {
                pick(nil, "날짜") { CalPick.date(.today) { put($0.ymd) } }
            } else { WsInput(text: $text, hint: "예: 2026-12-24", bad: missing, start: start) }
            if !text.isEmpty { clear }
        }
    }
    @ViewBuilder private var time: some View {
        if text.isEmpty || text.wholeMatch(of: /\d{2}:\d{2}/) != nil {
            HStack(spacing: 8) {
                pick(WsText.time(text), "시각") { CalPick.time(text.ofNil ?? "09:00") { if let t = $0 { put(t) } } }
                if !text.isEmpty { clear }
            }
        } else { WsInput(text: $text, start: start) }
    }
    private func put(_ v: String) { withAnimation(.ftSnappy) { text = v } }
    private var clear: some View {
        Button { FTHaptic.tap(); put("") } label: {
            Text("지우기").ft(15, .semibold, .ftBlueDeep, ls: -0.2).frame(width: 64, height: 52).ftButtonGlass(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.96)).accessibilityLabel("\(label) 지우기").transition(.opacity)
    }
    /// short = 자리가 좁을 때(날짜 옆에 시각까지 있을 때) 쓸 짧은 글
    private func pick(_ value: String?, _ what: String, short: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            FTHaptic.tap()
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            action()
        } label: {
            let words = { (s: String) in Text(s).ft(16, value == nil ? .regular : .medium, value == nil ? .ftMute : .ftInk, ls: -0.3).lineLimit(1) }
            HStack(spacing: 8) {
                if let value, let short { ViewThatFits(in: .horizontal) { words(value); words(short); words(short).minimumScaleFactor(0.75) } } else {
                    words(value ?? (what == "시각" ? "시간을 골라 주세요" : "날짜를 골라 주세요")).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(height: 52)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(missing ? Color.ftRed : .ftLine, lineWidth: 1.5))
        }
        .buttonStyle(FTPress(scale: 0.985)).accessibilityLabel("\(label) \(what) \(value ?? "")")
    }

    // MARK: 상태

    private var status: some View {
        let options = statuses + (text.isEmpty || statuses.contains(text) ? [] : [text])
        return VStack(alignment: .leading, spacing: 8) {
            FTFlow(gap: 6, lineGap: 6) {
                ForEach(options, id: \.self) { s in
                    let on = s == text, tone = WsText.tone(s)
                    Button { FTHaptic.select(); put(on ? "" : s) } label: {
                        Text(s).ft(14.5, on ? .bold : .semibold, on ? tone.fg : .ftInk2, ls: -0.2).lineLimit(1).padding(.horizontal, 14).frame(height: 38)
                            .ftButtonGlass(on ? tone.bg : .ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tone.fg, lineWidth: 1.5).opacity(on ? 1 : 0))
                    }
                    .buttonStyle(FTPress(scale: 0.96)).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .ftGlassGroup(4)
            WsInput(text: $text, hint: "직접 쓰기", height: 44)
        }
    }
}

/// 입력칸 — 높이 52 · 쓰는 중 파랑. 시트가 자판 위로 끌어 올린다
struct WsInput: View {
    @Binding var text: String
    var hint = ""
    var lines = 1
    var height: CGFloat = 52
    var weight: FTWeight = .regular
    var keyboard: UIKeyboardType = .default
    var bad = false
    /// 열리자마자 커서
    var start = false
    /// 주소처럼 글자 그대로여야 하는 칸
    var plain = false
    @FocusState private var typing: Bool
    @State private var spot = UUID()
    @Environment(\.ftReveal) private var reveal

    var body: some View {
        TextField("", text: $text, prompt: Text(hint).font(.ft(16)).foregroundStyle(Color.ftMute), axis: lines > 1 ? .vertical : .horizontal)
            .font(.ft(16, weight)).foregroundStyle(Color.ftInk).lineSpacing(lines > 1 ? 4 : 0).lineLimit(lines > 1 ? lines...14 : 1...1)
            .keyboardType(keyboard).autocorrectionDisabled(plain).textInputAutocapitalization(.never).submitLabel(.done).focused($typing)
            .padding(.horizontal, 16).padding(.vertical, lines > 1 ? 14 : 0).frame(minHeight: height)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(bad ? Color.ftRed : typing ? .ftBlue : .ftLine, lineWidth: 1.5))
            .contentShape(Rectangle()).onTapGesture { typing = true }
            .animation(.easeOut(duration: 0.15), value: typing)
            .padding(.vertical, 10).id(spot).padding(.vertical, -10)
            .onChange(of: typing) { _, on in reveal?(spot, on) }
            .task {
                guard start else { return }
                try? await Task.sleep(for: .milliseconds(480))
                typing = true
            }
    }
}
