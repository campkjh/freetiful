import SwiftUI

/// 거르기 조각을 그리는 모양 — 같은 거르기를 막대 칩 · 조절 칸 · 걸린 칩으로
enum AdFilterLook { case chips, rail, set }
extension EnvironmentValues {
    @Entry var adFilterLook = AdFilterLook.chips
    /// 조절 칸 펼치기(기본값 칩을 누르면)
    @Entry var adRailOpen: () -> Void = {}
}

/// 걸린 거르기 수
struct DASetCount: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

/// 칩 단추 32 · r10 — ad3-chip
struct DAChipStyle: ButtonStyle {
    var on = false
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(DAChipFace(on: on)).scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed) }
}
struct DAChipFace: ViewModifier {
    var on = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content.lineLimit(1).fixedSize().padding(.horizontal, 11).frame(height: 32)
            .ftGlass(shape, tint: .white.opacity(0.9), interactive: true)
            .overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
            .contentShape(shape)
    }
}
struct DASetChip: View {
    let text: String
    let clear: (() -> Void)?
    @Environment(\.adRailOpen) private var open
    init(_ text: String, _ clear: (() -> Void)? = nil) { self.text = text; self.clear = clear }
    var body: some View {
        Button { if let clear { clear() } else { open() } } label: { HStack(spacing: 5) { Text(text).ft(13, .medium, DA.text); if clear != nil { Mo("x", 12, DA.mute).padding(.trailing, -3) } } }
            .buttonStyle(DAChipStyle()).help(clear == nil ? "거르기 열기" : "누르면 풀려요")
            .preference(key: DASetCount.self, value: 1)
    }
}

/// 조절 칸의 묶음 — 제목 14/600 + 내용
struct DAGroup<Content: View>: View {
    let title: String
    var help: String?
    let content: Content
    init(_ title: String, help: String? = nil, @ViewBuilder content: () -> Content) { self.title = title; self.help = help; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) { Text(title).ft(14, .semibold, DA.ink); if let help { AdHelp(help) } }.frame(minHeight: 20)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
/// 줄 고르기 36 · r10
struct DAPickRow: View {
    let title: String
    var count: String?
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: tap) {
            HStack(spacing: 14) {
                Mo("check-large", 14, on ? DA.dark : DA.off)
                Text(title).ft(14, on ? .semibold : .medium, on ? DA.ink : over ? DA.text : DA.mute).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let count { Text(count).ft(12.5, .medium, on ? DA.sub : DA.dis).monospacedDigit() }
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(over && !on ? Color(ft: 0xFBFBFC) : .white, in: shape)
            .overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }
            .contentShape(shape)
        }
        .buttonStyle(DAPress(scale: 0.985)).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct DACheckRow: View {
    let title: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) { HStack(spacing: 9) { DACheck(on: on); Text(title).ft(14, .medium, DA.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 33).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// 두세 칸 고르기 36
struct DASeg: View {
    let items: [(value: String, label: String)]
    @Binding var value: String
    var body: some View {
        HStack(spacing: -1) {
            ForEach(Array(items.enumerated()), id: \.element.value) { i, it in
                let on = it.value == value
                let shape = UnevenRoundedRectangle(topLeadingRadius: i == 0 ? 10 : 0, bottomLeadingRadius: i == 0 ? 10 : 0, bottomTrailingRadius: i == items.count - 1 ? 10 : 0, topTrailingRadius: i == items.count - 1 ? 10 : 0, style: .continuous)
                Button { FTHaptic.select(); withAnimation(DA.ease) { value = it.value } } label: {
                    HStack(spacing: 5) { if on { Mo("check-large", 13, DA.ink).transition(.opacity.combined(with: .scale(scale: 0.4))) }; Text(it.label).ft(14, on ? .semibold : .medium, on ? DA.ink : DA.mute).lineLimit(1).minimumScaleFactor(0.8) }
                        .padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 36).background(.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
                }
                .buttonStyle(.plain).zIndex(on ? 1 : 0).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
/// 바로가기 칸 32(기간)
struct DAPre: View {
    let title: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: tap) {
            Text(title).ft(13, on ? .semibold : .medium, on ? DA.ink : DA.mute).lineLimit(1).frame(maxWidth: .infinity).frame(height: 32)
                .background(.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(DAPress())
    }
}
/// 찾기 칸 36 · r10 — 쓰는 대로 0.35초 뒤에 찾는다
struct DASearch: View {
    let placeholder: String
    @Binding var query: String
    @State private var text = ""
    @FocusState private var focused: Bool
    init(_ placeholder: String, _ query: Binding<String>) { self.placeholder = placeholder; _query = query }
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 6) {
            Mo("search", 15, DA.dis)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(DA.dis)).textFieldStyle(.plain).font(.ft(14, .medium)).foregroundStyle(DA.ink).focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never).onSubmit { query = clean }
            if !text.isEmpty { Button { text = ""; query = "" } label: { Mo("x-circle", 17, Color(ft: 0xC4C4CC)) }.buttonStyle(.plain).accessibilityLabel("지우기") }
        }
        .padding(.horizontal, 12).frame(height: 36)
        .background(.white, in: shape).overlay { shape.strokeBorder(focused ? DA.dark : DA.box, lineWidth: 1) }
        .contentShape(shape).onTapGesture { focused = true }
        .onAppear { text = query }
        .onChange(of: query) { _, next in if next != clean { text = next } }
        .onReceive(NotificationCenter.default.publisher(for: .adFind)) { _ in focused = true }
        .task(id: text) { guard clean != query else { return }; try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled { query = clean } }
    }
}
extension Notification.Name { static let adFind = Notification.Name("adFind") }
/// 넓은 단추 36
struct DAWide: View {
    enum Kind { case gray, green, blue }
    let title: String
    var icon: String?
    var kind: Kind = .gray
    let action: () -> Void
    @State private var over = false
    init(_ title: String, icon: String? = nil, _ kind: Kind = .gray, action: @escaping () -> Void) { self.title = title; self.icon = icon; self.kind = kind; self.action = action }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let ink: Color = kind == .green ? Color(ft: 0x11804F) : kind == .blue ? .ftBlueDeep : DA.text
        let back: Color = kind == .green ? Color(ft: over ? 0xD3F0E0 : 0xE3F6EC) : kind == .blue ? Color(ft: over ? 0xDCEBFE : 0xE8F3FF) : over ? DA.press : DA.fill
        Button(action: action) {
            HStack(spacing: 6) { if let icon { Mo(icon, 16, ink) }; Text(title).ft(13, .semibold, ink) }.frame(maxWidth: .infinity).frame(height: 36)
                .ftGlass(shape, tint: back.opacity(0.92), interactive: true).contentShape(shape)
        }
        .buttonStyle(DAPress(scale: 0.985)).onHover { over = $0 }
    }
}
/// 날짜 칸 오른쪽의 달력 그림 — 웹 AdminDatePop 과 같은 선(24 칸 기준)
private struct DADateMark: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.width / 24
        var p = Path(roundedRect: CGRect(x: 3.5 * k, y: 5 * k, width: 17 * k, height: 15.5 * k), cornerRadius: 3.5 * k)
        for (a, b) in [(CGPoint(x: 3.5, y: 10), CGPoint(x: 20.5, y: 10)), (CGPoint(x: 8, y: 3), CGPoint(x: 8, y: 7)), (CGPoint(x: 16, y: 3), CGPoint(x: 16, y: 7))] {
            p.move(to: CGPoint(x: a.x * k, y: a.y * k)); p.addLine(to: CGPoint(x: b.x * k, y: b.y * k))
        }
        return p
    }
}
/// 날짜 한 칸 36 — 누르면 달력이 뜬다
struct DADate: View {
    let placeholder: String
    @Binding var ymd: String
    /// 양식 안의 긴 칸 — 글 14 · 해까지 · 오른쪽 달력 그림. must = 비울 수 없다
    var long = false
    var must = false
    @State private var on = false
    init(_ placeholder: String, _ ymd: Binding<String>, long: Bool = false, must: Bool = false) { self.placeholder = placeholder; _ymd = ymd; self.long = long; self.must = must }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button { on = true } label: {
            HStack(spacing: 6) {
                Text(AdText.date(ymd).map { long ? FTDate.text($0, "yyyy.M.d (E)") : AdText.day($0) } ?? placeholder).ft(long ? 14 : 13, .medium, ymd.isEmpty ? DA.dis : DA.ink).monospacedDigit().lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if long { DADateMark().stroke(DA.mute, style: StrokeStyle(lineWidth: 1.35, lineCap: .round)).frame(width: 18, height: 18) }
            }
                .padding(.horizontal, long ? 11 : 10).frame(height: 36).background(.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $on) {
            VStack(spacing: 8) {
                DatePicker("", selection: Binding(get: { AdText.date(ymd) ?? Date() }, set: { ymd = AdText.ymd($0); on = false }), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                    .environment(\.locale, Locale(identifier: "ko_KR")).environment(\.timeZone, FTDate.seoul).tint(.ftBlue)
                if !ymd.isEmpty, !must { DAButton("지우기") { ymd = ""; on = false } }
            }
            .padding(14).frame(width: 300)
        }
    }
}
/// 한 묶음 기간 — 바로가기 + 시작일 · 종료일
struct DARange: View {
    let title: String
    var help: String?
    @Binding var range: AdRange
    let presets: [(String, AdRange)]
    var body: some View {
        DAGroup(title, help: help) {
            VStack(spacing: 6) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(presets.indices, id: \.self) { i in DAPre(title: presets[i].0 == "전체 기간" ? "전체" : presets[i].0, on: presets[i].1 == range) { FTHaptic.select(); withAnimation(DA.ease) { range = presets[i].1 } } }
                }
                HStack(spacing: 6) {
                    DADate("시작일", Binding(get: { range.from }, set: { range.from = $0; if !range.to.isEmpty, range.to < $0 { range.to = $0 } }))
                    DADate("종료일", Binding(get: { range.to }, set: { range.to = $0; if !$0.isEmpty, !range.from.isEmpty, range.from > $0 { range.from = $0 } }))
                }
            }
        }
    }
}
/// 달 넘기기 36
struct DAMonth: View {
    @Binding var month: String
    var back = 18
    private var months: [String] { (0..<back).map { String(AdRange.month($0).from.prefix(7)) } }
    var body: some View {
        let all = months, i = all.firstIndex(of: month) ?? 0, shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 0) {
            arrow("arrow-left", "지난달", i + 1 < all.count) { month = all[i + 1] }
            Text(AdMonthChip.text(month)).ft(14, .semibold, DA.ink).monospacedDigit().contentTransition(.numericText()).frame(maxWidth: .infinity)
            arrow("arrow-right", "다음 달", i > 0) { month = all[i - 1] }
        }
        .frame(height: 36).background(.white, in: shape).overlay { shape.strokeBorder(DA.box, lineWidth: 1) }
    }
    private func arrow(_ icon: String, _ label: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); withAnimation(DA.ease) { tap() } } label: { Mo(icon, 18, DA.sub).frame(width: 36, height: 34).contentShape(Rectangle()) }.buttonStyle(DAPress()).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(label)
    }
}
/// 표 안의 켜고 끄기 — 맥 스위치 그대로
struct DASwitch: View {
    let label: String
    let on: Bool
    var enabled = true
    let set: (Bool) -> Void
    init(_ label: String, _ on: Bool, enabled: Bool = true, set: @escaping (Bool) -> Void) { self.label = label; self.on = on; self.enabled = enabled; self.set = set }
    var body: some View {
        Toggle(label, isOn: Binding(get: { on }, set: { set($0) })).labelsHidden().toggleStyle(.switch).tint(.ftBlue).disabled(!enabled).fixedSize().scaleEffect(0.78).frame(width: 46, height: 26).accessibilityLabel(label)
    }
}
/// 이름 + ⓘ + 스위치 한 줄 36 — ad3-sw
struct DASwitchRow: View {
    let title: String
    var help: String?
    let on: Bool
    var enabled = true
    let set: (Bool) -> Void
    init(_ title: String, help: String? = nil, on: Bool, enabled: Bool = true, _ set: @escaping (Bool) -> Void) { self.title = title; self.help = help; self.on = on; self.enabled = enabled; self.set = set }
    var body: some View {
        HStack(spacing: 4) { Text(title).ft(14, .medium, DA.text); if let help { AdHelp(help) }; Spacer(minLength: 10); DASwitch(title, on, enabled: enabled, set: set) }.frame(minHeight: 36)
    }
}
/// 고르기 칸 32 — 누르면 시스템 메뉴
struct DASelect: View {
    let label: String
    let options: [(value: String, label: String)]
    let value: String
    var width: CGFloat?
    /// 조절 칸 · 양식 안(36 · r10 · 글 14)
    private var big = false
    func tall() -> DASelect { var s = self; s.big = true; return s }
    let set: (String) -> Void
    init(_ label: String, _ options: [(String, String)], _ value: String, width: CGFloat? = nil, set: @escaping (String) -> Void) { self.label = label; self.options = options.map { (value: $0.0, label: $0.1) }; self.value = value; self.width = width; self.set = set }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: big ? 10 : 9, style: .continuous)
        Menu {
            Picker(label, selection: Binding(get: { value }, set: { set($0) })) { ForEach(options, id: \.value) { Text($0.label).tag($0.value) } }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 4) {
                Text(options.first { $0.value == value }?.label ?? value).ft(big ? 14 : 13, .medium, DA.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Mo("arrow-down", big ? 17 : 14, big ? DA.dis : DA.mute)
            }
            .padding(.leading, big ? 12 : 11).padding(.trailing, 8).frame(width: width).frame(height: big ? 36 : 30).background(.white, in: shape).overlay { shape.strokeBorder(DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel(label)
    }
}

// MARK: - 입력 칸(조절 칸 · 창 안)

/// 이름 붙은 칸 — ad3-f
struct DAField<Content: View>: View {
    let label: String
    var help: String?
    var required = false
    /// 오른쪽 글자 수
    var count: String?
    let content: Content
    init(_ label: String, help: String? = nil, required: Bool = false, count: String? = nil, @ViewBuilder content: () -> Content) { self.label = label; self.help = help; self.required = required; self.count = count; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 3) { Text(label).ft(13, .medium, DA.sub).frame(minHeight: 18); if required { Text("*").ft(13, .medium, Color(ft: 0xE5484D)) }; if let help { AdHelp(help) }; if let count { Spacer(minLength: 8); Text(count).ft(12, .regular, DA.dis).monospacedDigit() } }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
/// 글 한 줄 36 · r10 — 단위(원 · %)는 오른쪽에
struct DAInput: View {
    let placeholder: String
    @Binding var text: String
    var unit: String?
    var bad = false
    var enabled = true
    /// 칸을 벗어났을 때(저절로 저장)
    var leave: (() -> Void)?
    @FocusState private var on: Bool
    init(_ placeholder: String, _ text: Binding<String>, unit: String? = nil, bad: Bool = false, enabled: Bool = true, leave: (() -> Void)? = nil) { self.placeholder = placeholder; _text = text; self.unit = unit; self.bad = bad; self.enabled = enabled; self.leave = leave }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        HStack(spacing: 6) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(DA.dis)).textFieldStyle(.plain).ft(14, .medium, DA.ink).focused($on)
            if let unit { Text(unit).ft(13.5, .medium, DA.sub) }
        }
        .padding(.horizontal, 12).frame(height: 36).background(enabled ? .white : Color(ft: 0xF9F9FA), in: shape)
        .overlay { shape.strokeBorder(bad ? Color(ft: 0xE5484D) : on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
        .contentShape(shape).onTapGesture { on = true }.disabled(!enabled).animation(.easeOut(duration: 0.18), value: on)
        .onChange(of: on) { _, now in if !now { leave?() } }
    }
}
/// 칸 여럿을 두른 상자 — ad3-boxed
struct DABoxed<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }.padding(.horizontal, 12).padding(.top, 13).padding(.bottom, 12)
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(ft: 0xEFEFF3), lineWidth: 1).allowsHitTesting(false) }
    }
}
