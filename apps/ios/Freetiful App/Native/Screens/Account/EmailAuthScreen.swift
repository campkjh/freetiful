import SwiftUI

/// 이메일로 시작하기 — 웹 app/email/EmailAuthFlow. 한 화면에 한 질문씩 밀려 들어오고, 옆으로 밀면 앞 질문으로 돌아간다.
/// 가입 = 이름 → 이메일 → 비밀번호 → 완료 / 로그인 = 이메일 → 비밀번호. 로그인한 채 들어오면 '계정 추가'
@MainActor
@Observable
final class EmailAuth {
    enum Step: String { case name, email, password }
    let signup: Bool
    /// 지금 계정은 둔 채 새 계정을 더하는 중
    let adding = FTSession.shared.isLoggedIn
    var name = ""
    var email = ""
    var password = ""
    var error: String?
    /// 가입하려는 이메일이 이미 있음 → '이 이메일로 로그인하기'
    var conflict = false
    var busy = false

    init(signup: Bool, email: String = "") { self.signup = signup; self.email = email }

    var flow: [Step] { signup ? [.name, .email, .password] : [.email, .password] }
    var rules: [(title: String, ok: Bool)] {
        [("8자 이상", password.count >= 8), ("영문 포함", password.range(of: "[A-Za-z]", options: .regularExpression) != nil), ("숫자 포함", password.range(of: "\\d", options: .regularExpression) != nil)]
    }

    func ready(_ step: Step) -> Bool {
        switch step {
        case .name: !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .email: !email.trimmingCharacters(in: .whitespaces).isEmpty
        case .password: signup ? rules.allSatisfy(\.ok) : !password.isEmpty
        }
    }
    /// 다음으로 넘어가기 전에 볼 것(없으면 nil)
    func problem(_ step: Step) -> String? {
        switch step {
        case .name:
            let t = name.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return "이름을 입력해 주세요" }
            if t.count > 30 { return "이름은 30자까지 쓸 수 있어요" }
            if t.range(of: "^\\d+$", options: .regularExpression) != nil { return "숫자로만 된 이름은 쓸 수 없어요" }
            if t.range(of: "^(kakao|naver|google|apple)_", options: [.regularExpression, .caseInsensitive]) != nil { return "이 이름은 쓸 수 없어요" }
        case .email:
            email = email.trimmingCharacters(in: .whitespaces)
            if email.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]{2,}$", options: .regularExpression) == nil { return "이메일 주소를 확인해 주세요" }
            if email.range(of: "@(kakao|naver|google|apple)\\.freetiful\\.com$", options: [.regularExpression, .caseInsensitive]) != nil { return "사용할 수 없는 이메일이에요" }
        case .password:
            if signup, !rules.allSatisfy(\.ok) { return "영문과 숫자를 섞어 8자 이상으로 만들어 주세요" }
            if password.isEmpty { return "비밀번호를 입력해 주세요" }
        }
        return nil
    }

    enum Outcome { case ok(FTUser, FTTokens), conflict, failed }
    #if targetEnvironment(macCatalyst)
    private static let platform = "web"
    #else
    private static let platform = "ios"
    #endif

    func submit() async -> Outcome {
        busy = true
        defer { busy = false }
        do {
            var body: [String: Any] = ["email": email, "password": password, "platform": Self.platform]
            if signup { body["name"] = name.trimmingCharacters(in: .whitespaces) }
            let j = try await FTAPI.send("POST", signup ? "/auth/register/email" : "/auth/login/email", body: body, auth: false)
            let box = j.tokens.isObject ? j.tokens : j
            guard let user = FTUser(j.user), let access = box.accessToken.text, let refresh = box.refreshToken.text else {
                error = signup ? "가입하지 못했어요. 입력한 내용을 확인해 주세요" : "로그인하지 못했어요. 잠시 후 다시 시도해 주세요"
                return .failed
            }
            return .ok(user, FTTokens(access: access, refresh: refresh))
        } catch {
            let status = (error as? FTAPI.Failure)?.status ?? 0
            let text = (error as? FTAPI.Failure)?.message ?? ""
            let hangul = text.range(of: "[가-힣]", options: .regularExpression) != nil
            if signup {
                if status == 409 { conflict = true; self.error = "이미 가입된 이메일이에요"; return .conflict }
                self.error = status == 0 ? "연결이 불안정해요. 잠시 후 다시 시도해 주세요" : hangul ? text : "가입하지 못했어요. 입력한 내용을 확인해 주세요"
            } else if text.contains("시도 횟수") { self.error = text }
            else if status == 400 || status == 401 { self.error = "이메일 또는 비밀번호가 맞지 않아요" }
            else { self.error = status == 0 ? "연결이 불안정해요. 잠시 후 다시 시도해 주세요" : "로그인하지 못했어요. 잠시 후 다시 시도해 주세요" }
            return .failed
        }
    }
}

struct EmailAuthScreen: View {
    @State var auth: EmailAuth
    let step: EmailAuth.Step

    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @FocusState private var focused: Bool
    @State private var filled = false
    @State private var showPassword = false

    var body: some View {
        @Bindable var auth = auth
        let at = (auth.flow.firstIndex(of: step) ?? 0) + 1
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                progress(at)
                Text(title).ft(24, .semibold, .ftInk, lh: 1.4, ls: -0.4).padding(.top, 20).myTitleIn().accessibilityAddTraits(.isHeader)
                Text(sub).ft(15, .regular, .ftHint, lh: 1.5).padding(.top, 10).mySubIn()
                VStack(alignment: .leading, spacing: 0) {
                    field($auth)
                    Rectangle().fill(auth.error != nil ? Color.ftRed : focused ? .ftBlue : .ftLine).frame(height: 2).padding(.top, 10).animation(.easeOut(duration: 0.15), value: focused)
                }
                .padding(.top, 36)
                .mySlide(0)
                if let error = auth.error { Text(error).ft(14, .medium, .ftRed, lh: 1.5).padding(.top, 12).transition(.opacity).accessibilityAddTraits(.updatesFrequently) }
                extras
            }
            .frame(maxWidth: 520, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, FTLayout.shared.hasRail ? 24 : 4)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar { FTButton(cta, loading: auth.busy, enabled: auth.ready(step)) { next() } }
        .ftBar(auth.signup ? "이메일로 가입" : "이메일로 로그인", style: FTLayout.shared.hasRail ? .hidden : .clear, onBack: { auth.error = nil; auth.conflict = false; return !auth.busy })
        .onChange(of: screen?.isVisible, initial: true) { _, on in
            guard on == true else { return }
            withAnimation(.mySoft(0.5)) { filled = true }
            focused = true
        }
    }

    // MARK: 글

    private var title: String {
        switch step {
        case .name: auth.adding ? "새 계정의 이름을\n알려주세요" : "이름을\n알려주세요"
        case .email: "이메일을\n입력해주세요"
        case .password: auth.signup ? "비밀번호를\n만들어주세요" : "비밀번호를\n입력해주세요"
        }
    }
    private var sub: String {
        switch step {
        case .name: "사회자와 이야기할 때 보이는 이름이에요."
        case .email: auth.signup ? "로그인할 때 아이디로 써요." : "가입할 때 쓴 이메일을 입력해 주세요."
        case .password: auth.signup ? "영문과 숫자를 섞어 8자 이상으로 만들어 주세요." : auth.email
        }
    }
    private var cta: String { step != .password ? "다음" : auth.signup ? "가입하기" : "로그인" }

    /// 몇 단계째인지 — 막대 + 'N / 전체'
    private func progress(_ at: Int) -> some View {
        let total = auth.flow.count
        return HStack(spacing: 12) {
            GeometryReader { box in
                Capsule().fill(Color.ftFill).overlay(alignment: .leading) {
                    Capsule().fill(Color.ftBlue).frame(width: box.size.width * CGFloat(filled ? at : at - 1) / CGFloat(total))
                }
            }
            .frame(height: 4)
            (Text("\(at)").foregroundStyle(Color.ftBlue).fontWeight(.semibold) + Text(" / \(total)").foregroundStyle(Color.ftHint)).font(.ft(13, .medium)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("전체 \(total)단계 중 \(at)단계")
    }

    // MARK: 입력

    @ViewBuilder private func field(_ auth: Bindable<EmailAuth>) -> some View {
        switch step {
        case .name:
            input(TextField("", text: auth.name, prompt: hint("이름"))).textContentType(.name).submitLabel(.next)
        case .email:
            // .emailAddress 로 두면 한글 자판을 쓰던 사람에게 @ 없는 한글 자판이 뜬다 — .username 은 영문(@ · .)으로 열리고 새 비밀번호 저장과도 짝이 된다
            input(TextField("", text: auth.email, prompt: hint("example@email.com"))).textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.next)
        case .password:
            HStack(spacing: 4) {
                Group {
                    if showPassword { input(TextField("", text: auth.password, prompt: hint(self.auth.signup ? "비밀번호 만들기" : "비밀번호"))) }
                    else { input(SecureField("", text: auth.password, prompt: hint(self.auth.signup ? "비밀번호 만들기" : "비밀번호"))) }
                }
                .textContentType(self.auth.signup ? .newPassword : .password)
                .keyboardType(.asciiCapable)   // '보기'를 켜도 한글 자판으로 바뀌지 않게
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(self.auth.signup ? .done : .go)
                Button {
                    showPassword.toggle()
                    DispatchQueue.main.async { focused = true }
                } label: { FTIcon(showPassword ? "icon-toss-eye" : "icon-toss-eye-off", 24).frame(width: 40, height: 32).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.9))
                    .accessibilityLabel(showPassword ? "비밀번호 숨기기" : "비밀번호 보기")
            }
        }
    }
    private func hint(_ text: String) -> Text { Text(text).foregroundStyle(Color.ftMute) }
    private func input(_ field: some View) -> some View {
        field.font(.ft(22, .semibold)).foregroundStyle(Color.ftInk).tint(.ftBlue).focused($focused).frame(height: 32).onSubmit { next() }
            .onChange(of: typed) { _, _ in
                if auth.error != nil { withAnimation(.easeOut(duration: 0.15)) { auth.error = nil; auth.conflict = false } }
            }
    }
    /// 이 화면에서 쓰는 칸의 값만 본다 — 셋을 다 보면, 뒤에 있던 이메일 화면이 돌아올 때 그사이 바뀐 비밀번호를 '고쳤다'로 읽어 '이미 가입된 이메일' 안내를 지웠다
    private var typed: String {
        (step == .name ? auth.name : step == .email ? auth.email : auth.password).trimmingCharacters(in: .whitespaces)
    }

    @ViewBuilder private var extras: some View {
        if step == .password, auth.signup {
            FTFlow(gap: 8, lineGap: 8) {
                ForEach(auth.rules, id: \.title) { r in
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        Text(r.title).font(.ft(13.5, .semibold))
                    }
                    .foregroundStyle(r.ok ? Color.ftBlue : .ftMute)
                    .padding(.leading, 9).padding(.trailing, 11).frame(height: 30)
                    .background(r.ok ? Color.ftBlueSoft : .ftFill, in: Capsule())
                    .animation(.easeOut(duration: 0.18), value: r.ok)
                }
            }
            .padding(.top, 16)
            .mySlide(1)
        }
        if step == .email {
            if auth.signup, auth.conflict {
                link("이 이메일로 로그인하기") { nav.push("/email/step/password", seed: EmailAuth(signup: false, email: auth.email)) }.padding(.top, 14)
            } else if !auth.signup {
                HStack(spacing: 6) {
                    Text("처음이신가요?").ft(15, .regular, .ftHint)
                    link("이메일로 가입하기") { nav.push("/email/signup") }
                }
                .padding(.top, 22)
                .mySlide(1)
            }
        }
    }
    private func link(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: { Text(title).ft(15, .semibold, .ftBlue).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(FTPress())
    }

    // MARK: 다음

    private func next() {
        guard !auth.busy, auth.ready(step) else { return }
        if let problem = auth.problem(step) {
            FTHaptic.error()
            withAnimation(.easeOut(duration: 0.2)) { auth.error = problem }
            return
        }
        FTHaptic.press()
        if step != .password {
            let i = (auth.flow.firstIndex(of: step) ?? 0) + 1
            nav.push("/email/step/\(auth.flow[i].rawValue)", seed: auth)
            return
        }
        focused = false
        Task {
            switch await auth.submit() {
            case .ok(let user, let tokens): await finish(user, tokens)
            case .conflict: FTHaptic.error(); nav.pop()
            case .failed: FTHaptic.error(); focused = true
            }
        }
    }

    private func finish(_ user: FTUser, _ tokens: FTTokens) async {
        let session = FTSession.shared
        if auth.adding { await session.rememberCurrent() }   // 지금 계정도 전환 목록에
        let same = session.user?.id == user.id
        guard auth.signup else {
            await FTNav.shared.finishLogin(user: user, tokens: tokens)
            if auth.adding { FTToast.show(same ? "이미 이 기기에 저장된 계정이에요" : "\(AccountSwitcher.name(user)) 계정을 추가했어요") }
            return
        }
        // 로그인되면 뒤 화면이 처음으로 돌아가므로, 완료 화면으로 먼저 덮는다
        let adding = auth.adding
        let covered = FTOverlay.present { close in
            EmailDoneView(user: user, email: user.email ?? auth.email, adding: adding) {
                close { if adding { FTNav.shared.selectTab("my") } else { FTNav.shared.resumeAfterLogin() } }
            }
        }
        try? await Task.sleep(for: .milliseconds(covered ? 350 : 0))
        await session.signIn(user: user, tokens: tokens)
        if !covered { FTNav.shared.resumeAfterLogin() }
    }
}

/// 가입 완료 — 뒤에서 화면이 바뀌는 동안 전체를 덮는다
private struct EmailDoneView: View {
    let user: FTUser
    let email: String
    let adding: Bool
    let onClose: () -> Void
    @State private var shown = false
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            MyDoneMark(size: 84)
            Text(adding ? "새 계정을 만들었어요" : "가입이 완료됐어요").ft(21, .semibold, .ftInk, lh: 1.42, ls: -0.4).padding(.top, 26)
            Group {
                if adding { Text("마이 탭을 두 번 누르면\n언제든 계정을 바꿀 수 있어요.") }
                else { Text(user.name).foregroundStyle(Color.ftBlue).fontWeight(.semibold) + Text("님, 환영해요!\n이제 딱 맞는 사회자를 찾아볼까요?") }
            }
            .font(.ft(15)).lineSpacing(6).foregroundStyle(Color.ftSub).multilineTextAlignment(.center).padding(.top, 14)
            VStack(spacing: 0) {
                info("이름", user.name)
                Rectangle().fill(Color.ftFill).frame(height: 1)
                info("이메일", email)
            }
            .padding(.horizontal, 18).padding(.vertical, 6)
            .frame(maxWidth: 330)
            .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 30)
            Spacer(minLength: 24)
            FTButton(adding ? "확인" : "시작하기") {
                withAnimation(.easeOut(duration: 0.22)) { shown = false }
                Task { try? await Task.sleep(for: .milliseconds(230)); onClose() }
            }
            .frame(maxWidth: 520)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { shown = true } }
    }
    private func info(_ label: String, _ value: String) -> some View {
        HStack(spacing: 16) {
            Text(label).ft(14, .regular, .ftHint)
            Spacer(minLength: 0)
            Text(value).ft(14, .semibold, .ftInk2).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
    }
}

/// 이름 · 번호가 빈 채 들어온 회원 — 웹 /onboarding
struct OnboardingScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var name = FTSession.shared.user?.name ?? ""
    @State private var phone = FTPhone.pretty(FTSession.shared.user?.phone ?? "")
    @State private var busy = false
    var body: some View {
        MyPage("마지막 단계예요", "이름과 번호를 알려 주시면 바로 시작할 수 있어요") {
            VStack(spacing: 18) {
                FTField("이름", "이름", text: $name, content: .name, required: true, limit: 30)
                FTField("전화번호", "010-0000-0000", text: $phone, keyboard: .numberPad, content: .telephoneNumber, required: true, limit: 13)
                    .onChange(of: phone) { _, next in
                        let pretty = FTPhone.pretty(next)
                        if pretty != next { phone = pretty }
                    }
            }
            .mySlide(0)
        }
        .ftBottomBar {
            FTButton("시작하기", loading: busy, enabled: name.trimmingCharacters(in: .whitespaces).count >= 2 && FTPhone.digits(phone).count >= 10) { Task { await save() } }
        }
    }
    private func save() async {
        guard !busy else { return }
        ftHideKeyboard()
        busy = true
        defer { busy = false }
        let next = ["name": name.trimmingCharacters(in: .whitespaces), "phone": FTPhone.digits(phone)]
        do {
            try await FTAPI.put("/users/profile", next)
            FTSession.shared.update(next)
            FTHaptic.success()
            nav.popToRoot()
        } catch { if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) } }
    }
}
