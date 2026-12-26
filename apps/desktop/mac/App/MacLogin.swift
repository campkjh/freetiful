import SwiftUI
import UIKit
import WebKit

/// 로그인 — 이메일 · 비밀번호, 또는 카카오 · 네이버(작은 웹 창에서 로그인하면 그 로그인을 가져온다)
struct MacLogin: View {
    @State private var auth = EmailAuth(signup: false)
    @State private var web = false
    @State private var looking = !FTSession.migrated && !FTAPI.isMock
    @FocusState private var field: EmailAuth.Step?

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            VStack(spacing: 0) {
                Image(uiImage: UIImage(named: "mac-icon") ?? UIImage()).resizable().frame(width: 84, height: 84)
                Text("프리티풀 어드민").ft(24, .bold, .ftInk, ls: -0.5).padding(.top, 16)
                Text("사내 톡방 · 캘린더 · 워크스페이스 · 어드민").ft(14, .regular, .ftSub).padding(.top, 6)
                VStack(spacing: 10) {
                    box { TextField("", text: $auth.email, prompt: Text("이메일").foregroundStyle(Color.ftHint)).textContentType(.username).focused($field, equals: .email).onSubmit { field = .password } }
                    box { SecureField("", text: $auth.password, prompt: Text("비밀번호").foregroundStyle(Color.ftHint)).textContentType(.password).focused($field, equals: .password).onSubmit(go) }
                    if let e = auth.error { Text(e).ft(13, .medium, .ftRed, lh: 1.4).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4) }
                    FTButton("로그인", loading: auth.busy, enabled: !auth.email.isEmpty && !auth.password.isEmpty, action: go).padding(.top, 4)
                    FTButton("카카오 · 네이버로 로그인", .secondary) { web = true }
                }
                .padding(.top, 28)
                if looking { HStack(spacing: 7) { ProgressView().controlSize(.mini); Text("쓰던 로그인을 찾는 중이에요").ft(12.5, .regular, .ftHint) }.padding(.top, 16) }
            }
            .frame(width: 340)
            Spacer(minLength: 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .onAppear { field = .email }
        .task { try? await Task.sleep(for: .seconds(12)); looking = false }
        .sheet(isPresented: $web) { MacWebLogin { web = false } }
    }
    private func box(@ViewBuilder _ content: () -> some View) -> some View {
        content().textFieldStyle(.plain).font(.ft(15, .medium)).foregroundStyle(Color.ftInk).autocorrectionDisabled().textInputAutocapitalization(.never)
            .padding(.horizontal, 14).frame(height: 48).background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine))
    }
    private func go() {
        guard !auth.busy else { return }
        auth.error = auth.problem(.email) ?? auth.problem(.password)
        guard auth.error == nil else { return }
        Task { if case .ok(let user, let tokens) = await auth.submit() { await FTSession.shared.signIn(user: user, tokens: tokens); await FTSession.shared.refreshProfile() } }
    }
}

/// 웹 로그인 창 — freetiful.com 의 로그인 화면을 열고, 로그인이 끝나면 그 토큰을 가져온 뒤 웹 쪽 것은 지운다
private struct MacWebLogin: View {
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("소셜 로그인").ft(16, .bold, .ftInk); Spacer(); Button(action: close) { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftInk3).frame(width: 30, height: 30).ftButtonGlass(.white.opacity(0.6), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("닫기").keyboardShortcut(.cancelAction) }
                .padding(.horizontal, 18).frame(height: 54)
            MacLoginWeb(done: close)
        }
        .frame(width: 440, height: 680).background(.white)
    }
}
private struct MacLoginWeb: UIViewRepresentable {
    let done: () -> Void
    func makeCoordinator() -> Watch { Watch(done) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()   // 가져온 뒤 웹 쪽에는 남기지 않는다
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        let w = WKWebView(frame: .zero, configuration: c)
        w.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        w.uiDelegate = context.coordinator
        w.load(URLRequest(url: URL(string: FTAPI.webBase + "/desk?pane=login")!))
        context.coordinator.watch(w)
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
    static func dismantleUIView(_ w: WKWebView, coordinator: Watch) { coordinator.timer?.invalidate() }

    @MainActor final class Watch: NSObject, WKUIDelegate {
        let done: () -> Void
        var timer: Timer?
        private var taken = false
        init(_ done: @escaping () -> Void) { self.done = done }
        func watch(_ w: WKWebView) {
            timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self, weak w] _ in MainActor.assumeIsolated { if let self, let w { self.look(w) } } }
        }
        private func look(_ w: WKWebView) {
            guard !taken, w.url?.scheme == "https", w.url?.host == URL(string: FTAPI.webBase)?.host else { return }
            w.evaluateJavaScript("(function(){try{return localStorage.getItem('prettyful-auth')||''}catch(e){return ''}})()") { [weak self] v, _ in
                guard let self, !self.taken, let text = v as? String, !text.isEmpty else { return }
                let s = J.parse(text).state
                guard let user = FTUser(s.user), let access = s.accessToken.text, let refresh = s.refreshToken.text else { return }
                self.taken = true
                self.timer?.invalidate()
                w.evaluateJavaScript("localStorage.removeItem('prettyful-auth')") { _, _ in }
                self.done()
                Task { await FTSession.shared.signIn(user: user, tokens: FTTokens(access: access, refresh: refresh)); await FTSession.shared.refreshProfile() }
            }
        }
        func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if a.targetFrame == nil { w.load(a.request) }   // 새 창으로 여는 로그인도 이 창에서
            return nil
        }
    }
}

/// 로그인은 됐는데 사내 톡방도 어드민도 못 보는 계정
struct MacNoPlace: View {
    @State private var checking = true
    var body: some View {
        VStack(spacing: 0) {
            if checking { ProgressView() } else {
                Text("볼 수 있는 화면이 없어요").ft(20, .bold, .ftInk, ls: -0.4)
                Text("사내 톡방이나 어드민 권한이 있는 계정인지 확인해 주세요.").ft(14, .regular, .ftSub).padding(.top, 8)
                HStack(spacing: FT.buttonGap) {
                    FTButton("다시 확인", .secondary) { checking = true }
                    FTButton("다른 계정으로 로그인") { MacSession.signOut() }
                }
                .frame(width: 380).padding(.top, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .task(id: checking) {
            guard checking else { return }
            await FTSession.shared.refreshProfile()
            await ChatOffice.shared.refresh()
            checking = false
        }
    }
}
