import SwiftUI

extension EnvironmentValues {
    /// 쓰는 칸이 자판 · 아래 단추에 반쯤 가리지 않게 통째로 끌어 올리는 길(시트가 넣어 준다)
    @Entry var ftReveal: ((_ field: UUID, _ typing: Bool) -> Void)?
}
private struct FTRevealing: ViewModifier {
    let on: Bool
    @State private var id = UUID()
    @Environment(\.ftReveal) private var reveal
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 10).id(id).padding(.vertical, -10)   // 자리는 그대로, 끌어 올릴 때만 위아래 10 여유
            .onChange(of: on) { _, now in reveal?(id, now) }
    }
}

/// 입력칸 — 높이 52 · 모서리 14 · 테두리 1.5(쓰는 중 파랑 · 틀리면 빨강). 이름표가 있으면 위에 15
struct FTField: View {
    var label: String?
    var placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var secure = false
    var required = false
    var helper: String?
    var error: String?
    var limit: Int?
    var submit: SubmitLabel = .done
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    init(_ label: String? = nil, _ placeholder: String = "", text: Binding<String>, keyboard: UIKeyboardType = .default, content: UITextContentType? = nil,
         secure: Bool = false, required: Bool = false, helper: String? = nil, error: String? = nil, limit: Int? = nil, submit: SubmitLabel = .done, onSubmit: @escaping () -> Void = {}) {
        self.label = label; self.placeholder = placeholder; _text = text; self.keyboard = keyboard; self.content = content; self.secure = secure
        self.required = required; self.helper = helper; self.error = error; self.limit = limit; self.submit = submit; self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { FTLabel(label, required: required) }
            HStack(spacing: 8) {
                Group {
                    if secure { SecureField("", text: $text, prompt: prompt) } else { TextField("", text: $text, prompt: prompt) }
                }
                .font(.ft(17))
                .foregroundStyle(Color.ftInk)
                .keyboardType(keyboard)
                .textContentType(content)
                .autocorrectionDisabled(keyboard != .default || secure)
                .textInputAutocapitalization(.never)
                .submitLabel(submit)
                .focused($focused)
                .onSubmit(onSubmit)
                if focused, !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(Color.ftMute) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("지우기")
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(error != nil ? Color.ftRed : focused ? .ftBlue : .ftLine, lineWidth: 1.5))
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .animation(.easeOut(duration: 0.15), value: focused)
            FTFieldNote(helper: helper, error: error)
        }
        .modifier(FTRevealing(on: focused))
        .onChange(of: text) { _, next in if let limit, next.count > limit { text = String(next.prefix(limit)) } }
    }
    private var prompt: Text { Text(placeholder).font(.ft(17)).foregroundStyle(Color.ftMute) }
}

/// 여러 줄 입력칸 — 쓰는 만큼 늘어난다
struct FTTextArea: View {
    var label: String?
    var placeholder: String
    @Binding var text: String
    var minLines = 4
    var limit: Int?
    var required = false
    var error: String?
    @FocusState private var focused: Bool

    init(_ label: String? = nil, _ placeholder: String = "", text: Binding<String>, minLines: Int = 4, limit: Int? = nil, required: Bool = false, error: String? = nil) {
        self.label = label; self.placeholder = placeholder; _text = text; self.minLines = minLines; self.limit = limit; self.required = required; self.error = error
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { FTLabel(label, required: required) }
            TextField("", text: $text, prompt: Text(placeholder).font(.ft(17)).foregroundStyle(Color.ftMute), axis: .vertical)
                .font(.ft(17))
                .foregroundStyle(Color.ftInk)
                .lineSpacing(5)
                .lineLimit(minLines...14)
                .focused($focused)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(error != nil ? Color.ftRed : focused ? .ftBlue : .ftLine, lineWidth: 1.5))
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .animation(.easeOut(duration: 0.15), value: focused)
            HStack(alignment: .top) {
                FTFieldNote(helper: nil, error: error)
                Spacer(minLength: 0)
                if let limit { Text("\(text.count)/\(limit)").ft(13, .regular, .ftHint, ls: 0) }
            }
        }
        .modifier(FTRevealing(on: focused))
        .onChange(of: text) { _, next in if let limit, next.count > limit { text = String(next.prefix(limit)) } }
    }
}

struct FTLabel: View {
    let text: String
    var required = false
    init(_ text: String, required: Bool = false) { self.text = text; self.required = required }
    var body: some View {
        HStack(spacing: 2) {
            Text(text).ft(15, .semibold, .ftInk3)
            if required { Text("*").ft(15, .semibold, .ftBlue) }
        }
    }
}

struct FTFieldNote: View {
    let helper: String?
    let error: String?
    var body: some View {
        if let line = error ?? helper {
            Text(line).ft(13, .regular, error != nil ? .ftRed : .ftHint, lh: 1.45).fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        }
    }
}

/// 고르는 칸(날짜 · 지역 등) — 누르면 시트를 연다
struct FTPickerField: View {
    var label: String?
    var placeholder: String
    var value: String?
    var icon: String?
    var required = false
    var error: String?
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { FTLabel(label, required: required) }
            Button { ftHide(); action() } label: {
                HStack(spacing: 10) {
                    if let icon { FTIcon(icon, 22, .ftHint) }
                    Text(value ?? placeholder).ft(17, value == nil ? .regular : .medium, value == nil ? .ftMute : .ftInk).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(error != nil ? Color.ftRed : .ftLine, lineWidth: 1.5))
            }
            .buttonStyle(FTPress(scale: 0.985))
            FTFieldNote(helper: nil, error: error)
        }
    }
    private func ftHide() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
}

/// 검색칸 — 높이 46 알약, 돋보기, 지우기
struct FTSearchField: View {
    var placeholder: String
    @Binding var text: String
    var autofocus = false
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    init(_ placeholder: String, text: Binding<String>, autofocus: Bool = false, onSubmit: @escaping () -> Void = {}) {
        self.placeholder = placeholder; _text = text; self.autofocus = autofocus; self.onSubmit = onSubmit
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftHint)
            TextField("", text: $text, prompt: Text(placeholder).font(.ft(16)).foregroundStyle(Color.ftHint))
                .font(.ft(16, .medium))
                .foregroundStyle(Color.ftInk)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = ""; focused = true } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.ftMute) }
                    .buttonStyle(.plain).accessibilityLabel("지우기").transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .ftButtonGlass(Color.ftFill.opacity(0.7), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { focused = true }
        .animation(.easeOut(duration: 0.15), value: text.isEmpty)
        .onAppear { if autofocus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true } } }
    }
}

/// 전화번호 하이픈(숫자만 받아 010-1234-5678 로)
enum FTPhone {
    static func digits(_ s: String) -> String { s.filter(\.isNumber) }
    static func pretty(_ s: String) -> String {
        let d = String(digits(s).prefix(11))
        if d.count <= 3 { return d }
        if d.hasPrefix("02") {
            if d.count <= 5 { return "02-" + d.dropFirst(2) }
            return "02-" + d.dropFirst(2).prefix(d.count - 6) + "-" + d.suffix(4)
        }
        if d.count <= 7 { return d.prefix(3) + "-" + d.dropFirst(3) }
        return d.prefix(3) + "-" + d.dropFirst(3).prefix(d.count - 7) + "-" + d.suffix(4)
    }
}
