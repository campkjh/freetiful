import SwiftUI
import UIKit
import WebKit

/// 로그인 — 소셜만(261226 사장 "각 소셜계정으로 어드민 허락이 된 계정들만"). 작은 웹 창에서 로그인하면 그 로그인을 가져온다
struct MacLogin: View {
    enum Way: String, Identifiable {
        case kakao, naver
        var id: String { rawValue }
        var title: String { self == .kakao ? "카카오로 로그인" : "네이버로 로그인" }
        var icon: String { self == .kakao ? "login-kakao" : "login-naver" }
        var fill: Color { self == .kakao ? Color(ft: 0xFEE500) : Color(ft: 0x03C75A) }
        var ink: Color { self == .kakao ? Color(ft: 0x191919) : .white }
    }
    @State private var way: Way?
    @State private var looking = !FTSession.migrated && !FTAPI.isMock

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            VStack(spacing: 0) {
                Image(uiImage: UIImage(named: "mac-icon") ?? UIImage()).resizable().frame(width: 84, height: 84)
                Text("프리티풀 어드민").ft(24, .bold, .ftInk, ls: -0.5).padding(.top, 16)
                Text("허락받은 카카오 · 네이버 계정으로 들어와 주세요").ft(14, .regular, .ftSub).padding(.top, 6)
                VStack(spacing: 8) { button(.kakao); button(.naver) }.padding(.top, 28)
                if looking { HStack(spacing: 7) { ProgressView().controlSize(.mini); Text("쓰던 로그인을 찾는 중이에요").ft(12.5, .regular, .ftHint) }.padding(.top, 16) }
            }
            .frame(width: 340)
            Spacer(minLength: 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .task { try? await Task.sleep(for: .seconds(12)); looking = false }
        .sheet(item: $way) { w in MacWebLogin(way: w) { way = nil } }
    }
    private func button(_ w: Way) -> some View {
        Button { way = w } label: {
            HStack(spacing: 8) {
                Image(w.icon).resizable().scaledToFit().frame(width: 18, height: 18)
                Text(w.title).ft(17, .semibold, w.ink, ls: -0.2)
            }
            .frame(maxWidth: .infinity).frame(height: FT.buttonHeight)
            .background(w.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.985))
    }
}

/// 웹 로그인 창 — freetiful.com 의 로그인을 열고, 로그인이 끝나면 그 토큰을 가져온 뒤 웹 쪽 것은 지운다
private struct MacWebLogin: View {
    let way: MacLogin.Way
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(way.title).ft(16, .bold, .ftInk); Spacer(); Button(action: close) { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftInk3).frame(width: 30, height: 30).contentShape(Circle()) }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("닫기") }
                .padding(.horizontal, 18).frame(height: 54)
            MacLoginWeb(way: way, done: close)
        }
        .frame(width: 440, height: 680).background(.white)
    }
}
private struct MacLoginWeb: UIViewRepresentable {
    let way: MacLogin.Way
    let done: () -> Void
    func makeCoordinator() -> Watch { Watch(done) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()   // 가져온 뒤 웹 쪽에는 남기지 않는다
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        let w = WKWebView(frame: .zero, configuration: c)
        w.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        w.uiDelegate = context.coordinator
        w.load(URLRequest(url: URL(string: FTAPI.webBase + "/desk?pane=login&go=\(way.rawValue)")!))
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
