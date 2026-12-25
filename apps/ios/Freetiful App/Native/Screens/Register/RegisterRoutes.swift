import SwiftUI

/// 파트너스 신청 · 사회자 프로필 수정 — 주소 등록.
/// 옛 단계 /pro-register/pricing · handover 는 들어가는 길이 없어 웹 화면 그대로 둔다
@MainActor
enum RegisterRoutes {
    static func register() {
        RegisterDraft.watch()
        for path in ["/pro-register", "/pro-register/terms"] { step(path) { RegisterTermsScreen() } }
        // 옛 프로모션 코드 단계는 웹에서도 개인정보로 돌려보낸다
        for path in ["/pro-register/personal-info", "/pro-register/promo-code"] { step(path) { RegisterInfoScreen() } }
        step("/pro-register/regions") { RegisterRegionScreen() }
        step("/pro-register/photos") { RegisterPhotosScreen() }
        step("/pro-register/profile") { RegisterIntroScreen() }
        FTRoutes.register("/my/pro-edit", login: true, tab: "my") { c in ProEditScreen(c.path) }
    }
    private static func step<V: View>(_ path: String, @ViewBuilder _ view: @escaping () -> V) {
        FTRoutes.register(path, login: true, full: true) { _ in RegisterGate { view() } }
    }

    /// 사회자 정보가 바뀌었다 — 홈 · 목록 · 상세 · 마이가 새 값을 받게 한다. 돌려받는 일이 끝나면 상세가 새 값으로 준비된 것
    @discardableResult
    static func refreshPros(_ id: String?) -> Task<Void, Never> {
        FTCache.shared.remove("pros.top9")
        if let id { ProDetailStore.edited[id] = Int(Date().timeIntervalSince1970) }
        Task { await FTPro.feed.load(force: true) }
        Task { await FTSession.shared.refreshProfile() }
        return Task {
            guard let id else { return }
            // 서버 앞단이 방금 본 상세를 잠깐 들고 있다 — 새 값을 따로 받아 기억해 두고, 원래 주소도 한 번 불러 갈아 끼우게 한다
            if let j = try? await FTAPI.get("/discovery/pros/\(id)", ["nocache": 1], fresh: true) { FTCache.shared.write("pro.detail.\(id)", j) }
            else { FTCache.shared.remove("pro.detail.\(id)") }
            _ = try? await FTAPI.get("/discovery/pros/\(id)", fresh: true)
        }
    }
}
