import SwiftUI

// 파트너스 신청 · 사회자 프로필 수정이 같이 쓰는 모양 — 웹 pro-register/_components/RegisterKit.tsx

/// 신청 한 단계 — 진행 막대 · 큰 제목 · 본문 칸(오른쪽에서 차례로) · 아래 고정 버튼
struct RegisterStep<Sub: View, Content: View, Bar: View>: View {
    let step: Int
    var eyebrow: String?
    let title: String
    /// 진행 막대 오른쪽 '중간저장'
    var onKeep: (() -> Void)?
    @ViewBuilder var sub: () -> Sub
    @ViewBuilder var content: () -> Content
    @ViewBuilder var bar: () -> Bar

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    RegisterProgress(step: step)
                    if let onKeep { RegisterKeepButton(action: onKeep) }
                }
                .frame(height: 32)   // 중간저장이 있든 없든 막대가 같은 자리 — 단계를 넘겨도 이어서 차오르게
                if let eyebrow { Text(eyebrow).ft(15, .semibold, .ftBlue).padding(.top, 12).myTitleIn() }
                Text(title).ft(24, .semibold, .ftInk, lh: 1.4, ls: -0.4).padding(.top, eyebrow == nil ? 12 : 6).myTitleIn().accessibilityAddTraits(.isHeader)
                sub().padding(.top, 10).mySubIn()
                content().padding(.top, 20)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, FTLayout.shared.hasRail ? 16 : 0)
            .padding(.bottom, 24)
            .registerTapAway()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white.ignoresSafeArea())
        .registerBar(bar)
        .ftBar("파트너스 신청", style: FTLayout.shared.hasRail ? .hidden : .clear)
    }
}

/// 진행 막대 'N / 5' — 앞 단계 자리에서 차오르고, 뒤로 돌아오면 그 자리에서 줄어든다
struct RegisterProgress: View {
    static let total = 5
    let step: Int
    @State private var at: Int
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    init(step: Int) { self.step = step; _at = State(initialValue: step - 1) }

    var body: some View {
        HStack(spacing: 12) {
            GeometryReader { box in
                Capsule().fill(Color.ftFill).overlay(alignment: .leading) {
                    Capsule().fill(Color.ftBlue).frame(width: box.size.width * CGFloat(at) / CGFloat(Self.total))
                }
            }
            .frame(height: 4)
            (Text("\(step)").font(.ft(13, .semibold)).foregroundStyle(Color.ftBlue) + Text(" / \(Self.total)").font(.ft(13, .medium)).foregroundStyle(Color.ftHint)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("전체 \(Self.total)단계 중 \(step)단계")
        .onChange(of: screen?.isVisible, initial: true) { _, on in
            if on == true { withAnimation(.mySoft(0.5)) { at = step } }
            else if at == step, let host = nav.host, host.navigationController?.topViewController !== host { at = min(step + 1, Self.total) }
        }
    }
}

/// 중간저장 — 늘 저장되고 있지만, 누르면 저장됐다는 체크가 잠깐 뜬다
private struct RegisterKeepButton: View {
    let action: () -> Void
    @State private var kept = 0
    @State private var done = false
    var body: some View {
        Button { FTHaptic.success(); action(); kept += 1 } label: {
            HStack(spacing: 3) {
                if done { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                Text("중간저장").font(.ft(13, .medium))
            }
            .foregroundStyle(done ? Color.ftBlue : .ftHint)
            .padding(.horizontal, 10).frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.95))
        .padding(.trailing, -10)
        .task(id: kept) {
            guard kept > 0 else { return }
            withAnimation(.ftSnappy) { done = true }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { done = false } }
        }
    }
}

/// 선택 카드 — 60 · 테두리 1.5 · 모서리 16, 고르면 파랑
struct RegisterOption: View {
    let title: String
    let on: Bool
    let action: () -> Void
    init(_ title: String, on: Bool, action: @escaping () -> Void) { self.title = title; self.on = on; self.action = action }

    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 14) {
                RegisterCheck(on: on)
                Text(title).ft(17, .semibold, on ? .ftBlue : .ftInk2, lh: 1.35, ls: -0.3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(minHeight: 60)
            .myCard(fill: on ? Color(ft: 0xEDF4FF) : .white, line: on ? .ftBlue : .ftLine)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
        .animation(.easeOut(duration: 0.15), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 동그라미 체크 — 켜지면 체크가 톡 튀어나온다
struct RegisterCheck: View {
    let on: Bool
    var size: CGFloat = 26
    var body: some View {
        ZStack {
            Circle().fill(on ? Color.ftBlue : .white)
            Circle().strokeBorder(on ? Color.ftBlue : .ftDash, lineWidth: 2)
            Image(systemName: "checkmark").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(.white)
                .scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0)
                .animation(.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.28), value: on)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 칸 이름(15) + '필수 · 선택' 표시
struct RegisterLabel: View {
    enum Need { case must, optional }
    let text: String
    var need: Need?
    init(_ text: String, _ need: Need? = nil) { self.text = text; self.need = need }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(text).ft(15, .semibold, .ftInk3)
            if let need { Text(need == .must ? "필수" : "선택").ft(13, need == .must ? .semibold : .medium, need == .must ? .ftBlue : .ftHint) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 이름 붙은 칸 하나
struct RegisterField<Content: View>: View {
    let label: String
    var need: RegisterLabel.Need?
    var gap: CGFloat = 8
    @ViewBuilder var content: () -> Content
    init(_ label: String, _ need: RegisterLabel.Need? = nil, gap: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.label = label; self.need = need; self.gap = gap; self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            RegisterLabel(label, need)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 입력칸 — 공용 FTField 와 같은 모양(52 · 모서리 14 · 테두리 1.5). '다음' 을 누르면 바깥에서 초점을 옮길 수 있다
struct RegisterInput<Key: Hashable>: View {
    let placeholder: String
    @Binding var text: String
    let key: Key
    var focus: FocusState<Key?>.Binding
    /// 주소 칸은 .asciiCapable — .URL 은 한글 자판을 쓰던 사람에게 한글로 뜬다
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var limit: Int?
    var submit: SubmitLabel = .done
    var enabled = true
    var onSubmit: () -> Void = {}

    var body: some View {
        let on = focus.wrappedValue == key
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text(placeholder).font(.ft(17)).foregroundStyle(Color.ftMute))
                .font(.ft(17))
                .foregroundStyle(Color.ftInk)
                .keyboardType(keyboard)
                .textContentType(content)
                .autocorrectionDisabled(keyboard != .default)
                .textInputAutocapitalization(.never)
                .submitLabel(submit)
                .focused(focus, equals: key)
                .onSubmit(onSubmit)
            if on, !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(Color.ftMute) }
                    .buttonStyle(.plain).accessibilityLabel("지우기").transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(enabled ? Color.white : .ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = key }
        .disabled(!enabled)
        .animation(.easeOut(duration: 0.15), value: on)
        // 손으로 더 쓸 때만 자른다 — 서버에서 온 긴 글을 화면이 멋대로 줄이지 않게
        .onChange(of: text) { old, next in
            guard let limit, on, next.count > limit, next.count > old.count else { return }
            text = old.count >= limit ? old : String(next.prefix(limit))
        }
    }
}

extension RegisterInput {
    /// 휴대폰 번호 — 적는 대로 010-0000-0000, 다 적으면 자판을 내린다
    static func phone(_ text: Binding<String>, key: Key, focus: FocusState<Key?>.Binding) -> some View {
        RegisterInput(placeholder: "010-0000-0000", text: text, key: key, focus: focus, keyboard: .numberPad, content: .telephoneNumber)
            .onChange(of: text.wrappedValue) { old, next in
                guard focus.wrappedValue == key else { return }   // 서버에서 온 번호는 손대기 전까지 그대로
                let pretty = RegisterPhone.pretty(next)
                if pretty != next { text.wrappedValue = pretty }
                if pretty.count == 13, old.count < 13 { focus.wrappedValue = nil }
            }
    }
}

/// 전화번호 모양 — 웹 formatPhoneNumber 와 같다(언제나 3-4-4)
enum RegisterPhone {
    static func pretty(_ text: String) -> String {
        let d = String(text.filter { $0.isASCII && $0.isNumber }.prefix(11))
        if d.count <= 3 { return d }
        if d.count <= 7 { return "\(d.prefix(3))-\(d.dropFirst(3))" }
        return "\(d.prefix(3))-\(d.dropFirst(3).prefix(4))-\(d.dropFirst(7))"
    }
    static func isValid(_ text: String) -> Bool { text.range(of: "^010-\\d{4}-\\d{4}$", options: .regularExpression) != nil }
}

/// 시트로 고르는 칸 — 입력칸과 같은 모양 + 꺾쇠. 시트가 떠 있는 동안 파란 테두리 · 꺾쇠가 뒤집힌다
struct RegisterPick: View {
    let placeholder: String
    let value: String
    let open: Bool
    let action: () -> Void
    var body: some View {
        Button { ftHideKeyboard(); FTHaptic.tap(); action() } label: {
            HStack(spacing: 12) {
                Text(value.isEmpty ? placeholder : value).ft(17, .regular, value.isEmpty ? .ftMute : .ftInk).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ftMute).rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(open ? Color.ftBlue : .ftLine, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
        .animation(.easeOut(duration: 0.2), value: open)
        .accessibilityLabel(placeholder)
        .accessibilityValue(value)
    }
}

/// 하나만 고르는 시트(성별 · 사회자분류) — 체크가 톡 튄 뒤 내려간다
struct RegisterChoice: View {
    let title: String
    var desc: String?
    let items: [String]
    let selected: String
    let onPick: (String) -> Void
    @Environment(\.ftDismissSheet) private var close
    @State private var picked: String?

    var body: some View {
        FTSheet(title, desc: desc) {
            VStack(spacing: 10) {
                ForEach(items, id: \.self) { item in
                    RegisterOption(item, on: (picked ?? selected) == item) {
                        picked = item
                        onPick(item)
                        Task { try? await Task.sleep(for: .milliseconds(180)); close() }
                    }
                }
            }
        }
    }
}

/// 아래 고정 버튼 줄 — 공용 .ftBottomBar 와 같은 모양. 글을 쓰는 동안은 줄을 걷어 쓰는 칸에 자리를 내준다
private struct RegisterBar<Bar: View>: ViewModifier {
    let shown: Bool
    let ground: Color
    @ViewBuilder let bar: () -> Bar
    @State private var typing = false
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if shown, !typing {
                bar()
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, FT.gutter)
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                    .background(alignment: .top) {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [ground.opacity(0), ground], startPoint: .top, endPoint: .bottom).frame(height: 14)
                            ground
                        }
                        .ignoresSafeArea(edges: [.bottom, .horizontal])
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if typing {
                // 쓰는 칸의 아랫변까지 자판 위로 올라오게(글줄만 보이고 칸이 잘리지 않게)
                Color.clear.frame(height: 28).allowsHitTesting(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            // 물리 키보드를 쓰면 얇은 줄만 올라온다 — 그때는 걷지 않는다
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, frame.height > 120 else { return }
            withAnimation(.ftOut(0.25)) { typing = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.ftOut(0.3)) { typing = false } }
    }
}

extension View {
    func registerBar<Bar: View>(shown: Bool = true, ground: Color = .white, @ViewBuilder _ bar: @escaping () -> Bar) -> some View { modifier(RegisterBar(shown: shown, ground: ground, bar: bar)) }
    /// 가로로 넘기는 줄이 끝에서 옅어진다 — 듀오에서 칩이 기둥(시계 · 단추) 밑으로 흐르지 않게
    func registerFade() -> some View { mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24) } } }
    /// 빈 곳을 누르면 자판을 내린다(숫자 자판에는 '완료' 가 없다)
    func registerTapAway() -> some View { background { Color.clear.contentShape(Rectangle()).onTapGesture { ftHideKeyboard() } } }
}

/// 고르기 창이 닫힌 뒤에도 파일을 읽는 중이면(여러 장 · 긴 영상 · iCloud) 그때부터 알린다 — 창이 떠 있는 동안 뒤 화면이 '올리는 중' 으로 바뀌지 않게
@MainActor
func registerPicking<T>(_ reading: @escaping () -> Void, _ pick: () async throws -> T) async rethrows -> T {
    let home = FTNav.shared.top
    let watch = Task {
        var opened = false, calm = 0
        while !Task.isCancelled, calm < 3 {
            try? await Task.sleep(for: .milliseconds(100))
            if FTNav.shared.top !== home { opened = true; calm = 0 } else if opened { calm += 1 }
        }
        if !Task.isCancelled { reading() }
    }
    defer { watch.cancel() }
    return try await pick()
}
