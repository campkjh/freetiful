import SwiftUI

/// 마이와 하위 화면 — 주소 등록
@MainActor
enum MyRoutes {
    static func register() {
        FTRoutes.register("/my", login: true, tab: "my") { _ in MyScreen() }
        FTRoutes.register("/my/purchase-history", login: true, tab: "my") { _ in MyPurchasesScreen() }
        FTRoutes.register("/my/payment-history", login: true, tab: "my") { _ in MyPaymentsScreen() }
        FTRoutes.register("/my/settings", login: true, tab: "my") { _ in MySettingsScreen() }
        FTRoutes.register("/my/notifications", login: true, tab: "my") { _ in MyNotifySettingsScreen() }
        FTRoutes.register("/my/support", login: true, tab: "my") { _ in MySupportScreen() }
        FTRoutes.register("/my/terms", login: false, tab: "my") { _ in MyTermsScreen() }
        FTRoutes.register("/terms/:slug", login: false) { MyPolicyScreen($0) }
        FTRoutes.register("/my/faq", login: false, tab: "my") { _ in MyFaqScreen() }
        FTRoutes.register("/my/announcements", login: false, tab: "my") { _ in MyNoticesScreen() }
        FTRoutes.register("/my/invite", login: true, tab: "my") { _ in MyInviteScreen() }
        FTRoutes.register("/my/mission", login: true, tab: "my") { MyMissionScreen($0) }
        FTRoutes.register("/my/mission/secret", login: true, tab: "my") { _ in MySecretScreen() }
        FTRoutes.register("/my/mission/secret/done", login: true, tab: "my") { _ in MySecretDoneScreen() }
        FTRoutes.register("/my/settlement", login: true, tab: "my") { _ in MySettlementScreen() }
        FTRoutes.register("/my/settlement/:id", login: true, tab: "my") { MyBillScreen($0) }
        FTRoutes.register("/my/reviews", login: true, tab: "my") { _ in MyReviewsScreen() }
        FTRoutes.register("/my/article-request", login: true, tab: "my") { _ in MyArticleScreen() }
    }
}
