import SwiftUI

// 로그인 창 — 웹 (main)/layout 의 로그인 모달. 카카오 · 네이버 · 구글 · 애플 SDK 는 앱 쪽(App/SocialLogin.swift)에 있다

enum FTLoginKind: String, CaseIterable, Identifiable {
    case kakao, naver, google, apple
    var id: String { rawValue }
    var title: String { switch self { case .kakao: "카카오로 시작하기"; case .naver: "네이버로 시작하기"; case .google: "Google로 시작하기"; case .apple: "Apple로 시작하기" } }
    /// 바탕 · 글(각 회사가 정한 색)
    var colors: (bg: Color, fg: Color, line: Bool) {
        switch self {
        case .kakao: (Color(ft: 0xFEE500), Color(ft: 0x191919), false)
        case .naver: (Color(ft: 0x03C75A), .white, false)
        case .google: (.white, .ftInk, true)
        case .apple: (.black, .white, false)
        }
    }
}

enum FTLoginResult {
    /// 서버의 어느 길로 무엇을 보낼지
    case token(path: String, body: [String: Any])
    case cancelled
    case failed(String)
}

@MainActor
protocol FTSocialLogin: AnyObject {
    /// `done` 은 안 불릴 수도 있다(다른 앱에 갔다가 그냥 돌아온 때) — 창이 알아서 로딩을 푼다
    func start(_ kind: FTLoginKind, done: @escaping @MainActor (FTLoginResult) -> Void)
}
@MainActor
enum FTSocial {
    /// 앱이 켜질 때 넣는다(AppDelegate)
    static var provider: FTSocialLogin?
}

struct LoginSheet: View {
    let close: ((() -> Void)?) -> Void

    private enum Phase: Equatable { case idle, asking(FTLoginKind), signing(FTLoginKind?) }
    @State private var phase = Phase.idle
    /// 몇 번째 시도인가 — 앞서 누른 것의 늦은 답은 버린다
    @State private var attempt = 0
    @State private var error: String?
    @State private var guest = false
    @State private var phone = ""
    @State private var name = ""

    private var idle: Bool { phase == .idle }

    var body: some View {
        FTSheet {
            ZStack(alignment: .top) {
                if guest { guestForm.transition(.move(edge: .trailing).combined(with: .opacity)) }
                else { social.transition(.move(edge: .leading).combined(with: .opacity)) }
            }
            .frame(maxWidth: .infinity)
        } footer: {
            if guest {
                HStack(spacing: FT.buttonGap) {
                    FTButton("뒤로", .secondary, enabled: idle) { turn(false) }
                    FTButton("로그인", loading: !idle, enabled: !FTPhone.digits(phone).isEmpty && !name.trimmingCharacters(in: .whitespaces).isEmpty) { guestLogin() }
                }
            } else {
                FTButton("취소", .secondary) { close(nil) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in comeBack() }
    }

    // MARK: 시작하기

    private var social: some View {
        VStack(spacing: 0) {
            Image("logo-wordmark").resizable().scaledToFit().frame(height: 34).accessibilityLabel("프리티풀")
            Text("나의 특별한 행사를 완성하는 사회자").ft(16, .regular, .ftSub, lh: 1.55).padding(.top, 8)
            SavedAccountsList { FTNav.shared.resumeAfterLogin() }.padding(.top, 16)
            VStack(spacing: FT.buttonGap) {
                ForEach(Array(FTLoginKind.allCases.enumerated()), id: \.element.id) { i, kind in
                    LoginButton(title: kind.title, icon: "login-" + kind.rawValue, bg: kind.colors.bg, fg: kind.colors.fg, line: kind.colors.line,
                                loading: phase == .asking(kind) || phase == .signing(kind)) { start(kind) }
                        .mySlide(i, from: 0.08, step: 0.045)
                }
                LoginButton(title: "이메일로 로그인", symbol: "envelope", bg: .white, fg: .ftInk, line: true, loading: false) { FTNav.shared.openEmailLogin() }
                    .mySlide(4, from: 0.08, step: 0.045)
            }
            .allowsHitTesting(idle)
            .padding(.top, 22)
            if let error { note(error).multilineTextAlignment(.center).padding(.top, 12) }
            Button { FTHaptic.tap(); turn(true) } label: {
                Text("비회원 로그인 (견적 신청하신 분)").ft(14, .semibold, .ftSub).underline().padding(.vertical, 12).padding(.horizontal, 16).contentShape(Rectangle())
            }
            .buttonStyle(FTPress())
            .disabled(!idle)
            .padding(.top, 6)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).ft(14, .medium, .ftRed, lh: 1.5).fixedSize(horizontal: false, vertical: true).transition(.opacity)
    }

    // MARK: 비회원

    private var guestForm: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("비회원 로그인").ft(21, .bold, .ftInk, lh: 1.42, ls: -0.4)
            Text("견적 신청 때 입력하신 전화번호와 이름을 그대로 입력하면 도착한 견적을 볼 수 있어요.").ft(16, .regular, .ftSub, lh: 1.55).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            VStack(alignment: .leading, spacing: 16) {
                FTField("전화번호", "010-0000-0000", text: $phone, keyboard: .numberPad, content: .telephoneNumber, limit: 13)
                    .onChange(of: phone) { _, next in
                        error = nil
                        let pretty = FTPhone.pretty(next)
                        if pretty != next { phone = pretty }
                    }
                FTField("이름", "신청할 때 쓴 이름", text: $name, content: .name, limit: 30, submit: .go, onSubmit: guestLogin)
                    .onChange(of: name) { _, _ in error = nil }
            }
            .padding(.top, 20)
            if let error { note(error).padding(.top, 12) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func turn(_ on: Bool) {
        ftHideKeyboard()
        withAnimation(.ftOut(0.35)) { guest = on; error = nil }
    }

    private func guestLogin() {
        guard idle else { return }
        let digits = FTPhone.digits(phone), who = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !digits.isEmpty, !who.isEmpty else { show("전화번호와 이름을 모두 입력해 주세요"); return }
        ftHideKeyboard()
        attempt += 1
        sign("/auth/login/guest", ["phone": digits, "name": who, "platform": "ios"], kind: nil)
    }

    // MARK: 소셜

    private func start(_ kind: FTLoginKind) {
        guard idle else { return }
        FTHaptic.tap()
        withAnimation(.ftOut(0.2)) { error = nil }
        attempt += 1
        let mine = attempt
        guard let provider = FTSocial.provider else {
            #if DEBUG
            if FTAPI.isMock { sign("/auth/login/email", ["email": "\(kind.rawValue)@example.com", "password": "mock1234"], kind: kind) }
            #endif
            return
        }
        phase = .asking(kind)
        provider.start(kind) { result in
            guard mine == attempt else { return }
            switch result {
            case .token(let path, let body): sign(path, body, kind: kind)
            case .cancelled: phase = .idle
            case .failed(let text): phase = .idle; show(text)
            }
        }
    }

    /// 카카오톡 · 네이버 앱에 갔다가 아무 답 없이 돌아온 때 — 잠깐 기다려 보고 다시 누를 수 있게(늦게 온 답은 그대로 받는다)
    private func comeBack() {
        guard case .asking(let kind) = phase, kind == .kakao || kind == .naver else { return }
        let mine = attempt
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if mine == attempt, phase == .asking(kind) { phase = .idle }
        }
    }

    private func sign(_ path: String, _ body: [String: Any], kind: FTLoginKind?) {
        phase = .signing(kind)
        Task {
            do {
                let j = try await FTAPI.send("POST", path, body: body, auth: false)
                let box = j.tokens.isObject ? j.tokens : j
                guard let access = box.accessToken.text, let refresh = box.refreshToken.text, let user = FTUser(j.user) else {
                    phase = .idle
                    show("로그인하지 못했어요. 잠시 뒤 다시 해 주세요")
                    return
                }
                await FTNav.shared.finishLogin(user: user, tokens: FTTokens(access: access, refresh: refresh))
            } catch {
                phase = .idle
                let status = (error as? FTAPI.Failure)?.status ?? 0
                // 서버가 적어 준 까닭(정지 · 탈퇴 · 번호가 안 맞음)은 그대로, 나머지는 우리말로
                let text = (400..<500).contains(status) ? error.ftMessage : nil
                show(text.flatMap { $0.range(of: "[가-힣]", options: .regularExpression) != nil ? $0 : nil } ?? (guest ? "전화번호 또는 이름이 맞지 않아요" : "로그인하지 못했어요. 잠시 뒤 다시 해 주세요"))
            }
        }
    }

    private func show(_ text: String) {
        FTHaptic.error()
        withAnimation(.ftOut(0.25)) { error = text }
    }
}

private struct LoginButton: View {
    /// 카카오 · 네이버 · 구글 · 애플은 회사가 정한 색 그대로, 우리 버튼(이메일)만 유리
    private struct Plate: ViewModifier {
        let brand: Bool, bg: Color, line: Bool
        private let shape = RoundedRectangle(cornerRadius: FT.buttonRadius, style: .continuous)
        func body(content: Content) -> some View {
            if brand { content.background(bg, in: shape).overlay { if line { shape.strokeBorder(Color.ftLine) } } }
            else { content.ftButtonGlass(.ftFill, in: shape) }
        }
    }
    let title: String
    var icon: String?
    var symbol: String?
    let bg: Color
    let fg: Color
    let line: Bool
    let loading: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: 8) {
                    if let icon { Image(icon).resizable().scaledToFit().frame(width: 20, height: 20) }
                    if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(fg) }
                    Text(title).ft(17, .semibold, fg, ls: -0.2).lineLimit(1).minimumScaleFactor(0.8)
                }
                .opacity(loading ? 0 : 1)
                if loading { ProgressView().tint(fg) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: FT.buttonHeight)
            .modifier(Plate(brand: icon != nil, bg: bg, line: line))
        }
        .buttonStyle(FTPress(scale: 0.975))
        .animation(.easeOut(duration: 0.18), value: loading)
    }
}
