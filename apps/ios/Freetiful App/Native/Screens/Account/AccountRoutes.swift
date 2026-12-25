import SwiftUI

/// 로그인 · 이메일 · 계정 전환 · 알림 — 주소 등록
@MainActor
enum AccountRoutes {
    static func register() {
        FTRoutes.register("/notifications", full: true) { _ in NotificationsScreen() }
        FTRoutes.register("/email/login", full: true) { _ in EmailAuthScreen(auth: EmailAuth(signup: false), step: .email) }
        FTRoutes.register("/email/signup", full: true) { _ in EmailAuthScreen(auth: EmailAuth(signup: true), step: .name) }
        FTRoutes.register("/email/step/:step", full: true) { c in
            EmailAuthScreen(auth: c.seed as? EmailAuth ?? EmailAuth(signup: false), step: c.seed is EmailAuth ? EmailAuth.Step(rawValue: c["step"]) ?? .email : .email)
        }
        FTRoutes.register("/onboarding", login: true, full: true) { _ in OnboardingScreen() }
        GuestMerge.start()
    }
}
