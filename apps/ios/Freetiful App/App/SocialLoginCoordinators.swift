import AuthenticationServices
import NaverThirdPartyLogin
import UIKit

// MARK: - Naver Sign In Coordinator (access token만 반환 — 백엔드가 user info fetch)
class NaverNativeLoginCoordinator: NSObject, NaverThirdPartyLoginConnectionDelegate {
    private let completion: (Result<String, Error>) -> Void
    private let naver = NaverThirdPartyLoginConnection.getSharedInstance()

    init(completion: @escaping (Result<String, Error>) -> Void) {
        self.completion = completion
        super.init()
    }

    func signIn() {
        naver?.delegate = self
        naver?.requestThirdPartyLogin()
    }

    func oauth20ConnectionDidFinishRequestACTokenWithAuthCode() {
        if let token = naver?.accessToken {
            completion(.success(token))
        } else {
            completion(.failure(NSError(domain: "Naver", code: -2)))
        }
    }
    func oauth20ConnectionDidFinishRequestACTokenWithRefreshToken() {
        if let token = naver?.accessToken {
            completion(.success(token))
        }
    }
    func oauth20ConnectionDidFinishDeleteToken() {}
    func oauth20Connection(_ oauthConnection: NaverThirdPartyLoginConnection?, didFailWithError error: Error?) {
        completion(.failure(error ?? NSError(domain: "Naver", code: -1)))
    }
    // 사용자가 네이버 인증화면에서 뒤로가기/취소(CANCELBYUSER=2 등) → didFailWithError 가 아니라 이 옵셔널 콜백으로 옴.
    // 미구현 시 completion 이 안 불려 무한로딩이 됐음.
    func oauth20Connection(_ oauthConnection: NaverThirdPartyLoginConnection?, didFailAuthorizationWithReceive receiveType: THIRDPARTYLOGIN_RECEIVE_TYPE) {
        completion(.failure(NSError(domain: "Naver", code: Int(receiveType.rawValue),
                                    userInfo: [NSLocalizedDescriptionKey: "네이버 로그인 취소/실패 (type \(receiveType.rawValue))"])))
    }
}

// MARK: - Apple Sign In Coordinator
class AppleNativeLoginCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    /// .success((identityToken, fullName?)) — identityToken은 JWT, fullName은 첫 로그인 시에만 받을 수 있음
    private let completion: (Result<(String, String?), Error>) -> Void

    init(completion: @escaping (Result<(String, String?), Error>) -> Void) {
        self.completion = completion
    }

    private var activeController: ASAuthorizationController?   // 진행 중 강참조 — 중도 해제로 간헐 실패하던 문제 방지
    func signIn() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        activeController = controller
        controller.performRequests()
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken,
              let identityToken = String(data: tokenData, encoding: .utf8) else {
            completion(.failure(NSError(domain: "Apple", code: -1, userInfo: [NSLocalizedDescriptionKey: "identityToken 누락"])))
            return
        }
        let fn = cred.fullName?.givenName ?? ""
        let ln = cred.fullName?.familyName ?? ""
        let fullName = [fn, ln].filter { !$0.isEmpty }.joined(separator: " ")
        activeController = nil
        completion(.success((identityToken, fullName.isEmpty ? nil : fullName)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        activeController = nil
        completion(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // 시트 전환 중 isKeyWindow 가 잠시 false 일 수 있음 — 분리된 UIWindow() 반환이 간헐 실패(에러 1000) 원인
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.compactMap { $0.keyWindow }.first
            ?? scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
            ?? scenes.flatMap { $0.windows }.first
            ?? ASPresentationAnchor()
    }
}
