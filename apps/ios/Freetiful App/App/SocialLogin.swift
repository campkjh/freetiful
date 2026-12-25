import AuthenticationServices
import GoogleSignIn
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
import UIKit

/// 카카오 · 네이버 · 구글 · 애플 로그인 — 토큰만 받아 로그인 창(LoginSheet)에 넘긴다. 서버에 보내는 일은 창이 한다
@MainActor
final class SocialLogin: FTSocialLogin {
    private var naver: NaverNativeLoginCoordinator?
    private var apple: AppleNativeLoginCoordinator?
    private static let sorry = "로그인하지 못했어요. 잠시 뒤 다시 해 주세요"

    func start(_ kind: FTLoginKind, done: @escaping @MainActor (FTLoginResult) -> Void) {
        // SDK 가 어느 줄에서 부르든 화면 줄에서 답한다
        let answer: (FTLoginResult) -> Void = { result in DispatchQueue.main.async { MainActor.assumeIsolated { done(result) } } }
        switch kind {
        case .kakao: kakao(answer)
        case .naver: startNaver(answer)
        case .google: google(answer)
        case .apple: startApple(answer)
        }
    }

    // MARK: 카카오 — 카카오톡이 있으면 앱으로, 없거나 안 되면 카카오계정으로

    private func kakao(_ done: @escaping (FTLoginResult) -> Void) {
        let finish: (OAuthToken?, Error?) -> Void = { token, error in
            if let token { done(.token(path: "/auth/login/kakao/native", body: ["accessToken": token.accessToken])) }
            else { done(Self.isKakaoCancel(error) ? .cancelled : .failed(Self.sorry)) }
        }
        guard UserApi.isKakaoTalkLoginAvailable() else { UserApi.shared.loginWithKakaoAccount(completion: finish); return }
        UserApi.shared.loginWithKakaoTalk { token, error in
            // 카카오톡에서 직접 취소한 것은 취소 — 그 밖(카카오톡에 로그인이 안 돼 있는 등)은 카카오계정으로 한 번 더
            if token != nil || Self.isKakaoCancel(error) { finish(token, error) } else { UserApi.shared.loginWithKakaoAccount(completion: finish) }
        }
    }
    private nonisolated static func isKakaoCancel(_ error: Error?) -> Bool {
        guard let e = error as? SdkError else { return false }
        if e.isClientFailed, case .Cancelled = e.getClientError().reason { return true }
        if e.isAuthFailed, case .AccessDenied = e.getAuthError().reason { return true }
        return false
    }

    // MARK: 네이버

    private func startNaver(_ done: @escaping (FTLoginResult) -> Void) {
        let c = NaverNativeLoginCoordinator { [weak self] result in
            switch result {
            case .success(let token): done(.token(path: "/auth/login/naver/native", body: ["accessToken": token]))
            case .failure(let error): done((error as NSError).code == 2 ? .cancelled : .failed(Self.sorry))   // 2 = CANCELBYUSER
            }
            DispatchQueue.main.async { self?.naver = nil }
        }
        naver = c
        c.signIn()
    }

    // MARK: 구글

    private func google(_ done: @escaping (FTLoginResult) -> Void) {
        guard let top = FTNav.shared.top else { done(.failed(Self.sorry)); return }
        GIDSignIn.sharedInstance.signIn(withPresenting: top) { result, error in
            if let token = result?.user.idToken?.tokenString, error == nil { done(.token(path: "/auth/login/google", body: ["idToken": token])) }
            else { done((error as NSError?)?.code == GIDSignInError.canceled.rawValue ? .cancelled : .failed(Self.sorry)) }
        }
    }

    // MARK: 애플

    private func startApple(_ done: @escaping (FTLoginResult) -> Void) {
        let c = AppleNativeLoginCoordinator { [weak self] result in
            switch result {
            case .success(let (token, name)):
                var body: [String: Any] = ["identityToken": token]
                if let name, !name.isEmpty { body["fullName"] = name }
                done(.token(path: "/auth/login/apple", body: body))
            case .failure(let error):
                done((error as? ASAuthorizationError)?.code == .canceled ? .cancelled : .failed("Apple 로그인을 하지 못했어요. 설정에서 Apple 계정에 로그인돼 있는지 확인해 주세요"))
            }
            DispatchQueue.main.async { self?.apple = nil }
        }
        apple = c
        c.signIn()
    }
}
