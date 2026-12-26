import SwiftUI

/// TM 상담 화면의 문 — 토큰이 없으면 연결 카드(구글), 임시 비밀번호면 새 비밀번호 카드, 자리가 없으면 안내.
/// 통과하면 내용을 그리고, 보이는 동안 자료를 새로 받고 '지금 접속'에 올린다
struct TmPage<Content: View>: View {
    let title: String
    let feed: TmFeed
    var every: Double
    /// 상담원도 볼 수 있는 화면(채팅)
    var chat: Bool
    let content: Content
    @Environment(\.ftNav) private var nav

    init(_ title: String, _ feed: TmFeed, every: Double = 6, chat: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title; self.feed = feed; self.every = every; self.chat = chat; self.content = content()
    }

    var body: some View {
        let store = TmStore.shared, me = store.me
        Group {
            if store.token.isEmpty {
                if store.switching { card("다른 TM 계정으로", "이 기기에서만 그 계정으로 봐요.") { TmLoginForm(share: false) } }
                else { card("TM 상담 연결하기", store.why.isEmpty ? "TM 관리자의 구글 계정으로 한 번만 연결해 주세요. 그다음부터는 프리티풀 관리자 모두 TM 로그인 없이 열려요." : store.why) { TmLinkForm() } }
            } else if let me, me.must {
                card("새 비밀번호를 정해 주세요", "임시 비밀번호로 로그인하셨어요. 본인만 아는 비밀번호로 바꿔야 시작할 수 있어요.") { TmPasswordForm { store.passed() } }
            } else if let me, me.seat.isEmpty {
                card("연결된 직원 자리가 없어요", "\(me.email) 계정에 연결된 자리가 없어요. 관리자에게 TM 상담 › 직원 화면에서 이 이메일을 등록해 달라고 요청해 주세요.") { other }
            } else if let me, !me.admin, !chat {
                card("상담 채팅만 볼 수 있어요", "\(me.label)은 상담원 자리예요. 결제 · 정산 · 설정은 TM 관리자 계정에서 봐요.") {
                    HStack(spacing: FT.buttonGap) { other; FTButton("상담 채팅 열기") { nav.push("/admin/tm/chat") } }
                }
            } else {
                content.overlay(alignment: .bottom) { TmUndoBar() }
            }
        }
        .tmLive(feed, every: every)
        .tmPresence()
    }
    private var other: some View { FTButton("다른 TM 계정으로", .secondary) { TmStore.shared.signOut() } }

    private func card<Inner: View>(_ head: String, _ desc: String, @ViewBuilder _ inner: () -> Inner) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(head).ft(22, .bold, .ftInk, lh: 1.4)
                    Text(desc).ft(15, .medium, .ftSub, lh: 1.55)
                }
                inner()
            }
            .padding(24)
            .frame(maxWidth: 440, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, FT.gutter).padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .adBar(title)
    }
}

/// 구글 로그인은 앱 안 웹 창에서 막혀 있어(구글 규칙) 브라우저의 우리 어드민에서 한 번 잇는다. 이으면 서버가 갖고 있어 앱 · 맥도 바로 열린다
private struct TmLinkForm: View {
    @State private var mail = false
    var body: some View {
        if mail { TmLoginForm(share: true) } else {
            VStack(spacing: 14) {
                HStack(spacing: FT.buttonGap) {
                    FTButton("다시 확인", .secondary) { TmStore.shared.join() }
                    FTButton("구글로 연결하기") { FTNav.shared.openExternal("https://freetiful.com/admin/tm") }
                }
                Button { mail = true } label: { Text("이메일로 연결").ft(14, .medium, .ftSub).frame(height: 32).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
    }
}

private struct TmLoginForm: View {
    let share: Bool
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var bad = ""
    @FocusState private var second: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FTField("이메일", "name@gmail.com", text: $email, keyboard: .emailAddress, content: .username, submit: .next) { second = true }
            FTField("비밀번호", "비밀번호", text: $password, content: .password, secure: true, submit: .go, onSubmit: submit).focused($second)
            TmBad(bad)
            HStack(spacing: FT.buttonGap) {
                if !share { FTButton("돌아가기", .secondary, enabled: !busy) { TmStore.shared.join() } }
                FTButton(share ? "연결하기" : "로그인", loading: busy, action: submit)
            }
        }
    }
    private func submit() {
        guard !busy else { return }
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mail.isEmpty, !password.isEmpty else { bad = "이메일과 비밀번호를 입력해 주세요"; return }
        busy = true
        bad = ""
        Task {
            do {
                try await TmStore.shared.login(mail, password, share: share)
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            } catch { if !(error is CancellationError) { bad = TmStore.fail(error, "로그인하지 못했어요. 잠시 뒤 다시 시도해 주세요") } }
            busy = false
        }
    }
}

/// 새 비밀번호 두 번 — 임시 비밀번호로 들어온 첫날 · 메뉴의 [비밀번호 바꾸기]
struct TmPasswordForm: View {
    var cancel: (() -> Void)?
    let done: () -> Void
    @State private var a = ""
    @State private var b = ""
    @State private var busy = false
    @State private var bad = ""
    @FocusState private var second: Bool

    init(cancel: (() -> Void)? = nil, done: @escaping () -> Void) { self.cancel = cancel; self.done = done }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FTField("새 비밀번호", "8자 이상", text: $a, content: .newPassword, secure: true, submit: .next) { second = true }
            FTField("한 번 더", "같은 비밀번호", text: $b, content: .newPassword, secure: true, submit: .done, onSubmit: submit).focused($second)
            TmBad(bad)
            HStack(spacing: FT.buttonGap) {
                if let cancel { FTButton("취소", .secondary, enabled: !busy, action: cancel) }
                FTButton("바꾸기", loading: busy, action: submit)
            }
        }
    }
    private func submit() {
        guard !busy else { return }
        guard a.count >= 8 else { bad = "8자 이상으로 정해 주세요"; return }
        guard a == b else { bad = "두 비밀번호가 달라요"; return }
        busy = true
        bad = ""
        Task {
            do {
                _ = try await TmStore.shared.send(["action": "password", "password": a])
                FTToast.show("비밀번호를 바꿨어요")
                done()
            } catch { if !(error is CancellationError) { bad = TmStore.fail(error, "저장하지 못했어요. 다시 시도해 주세요") } }
            busy = false
        }
    }
    @MainActor static func open() {
        // 함께 쓰는 계정의 비밀번호를 바꾸면 모두가 끊긴다(서버도 막는다)
        if TmStore.shared.isCommon { FTToast.show("함께 쓰는 연결이에요. 내 TM 계정으로 로그인한 뒤 바꿀 수 있어요"); return }
        FTDialog.present { close in
            FTSheet("TM 비밀번호 바꾸기", desc: "새 비밀번호를 두 번 입력해 주세요") {
                TmPasswordForm(cancel: { close(nil) }) { close(nil) }
            }
        }
    }
}

private struct TmBad: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        if !text.isEmpty { Text(text).ft(14, .medium, .ftRed, lh: 1.5).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isStaticText) }
    }
}
