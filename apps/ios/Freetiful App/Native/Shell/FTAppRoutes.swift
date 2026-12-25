import SwiftUI

/// 네이티브로 옮긴 화면 묶음들 — 묶음마다 `Native/Screens/<묶음>/<묶음>Routes.swift` 의 register() 하나.
/// 새 화면은 자기 묶음 파일에만 등록하면 된다(여기는 묶음이 늘 때만 고친다).
@MainActor
enum FTAppRoutes {
    static func register() {
        HomeRoutes.register()
        ProsRoutes.register()
        PartnerRoutes.register()
        CommunityRoutes.register()
        MatchRoutes.register()
        ChatRoutes.register()
        PayRoutes.register()
        MyRoutes.register()
        AccountRoutes.register()
        RegisterRoutes.register()
        OfficeRoutes.register()
        BizRoutes.register()
        AdminRoutes.register()
    }
}
