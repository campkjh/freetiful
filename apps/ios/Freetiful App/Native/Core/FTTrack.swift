import UIKit

/// 화면별 방문 기록(웹 page-view-track 과 같은 길 · 같은 값) — 화면을 열 때 1건, 떠날 때 보이던 시간.
/// 개인 정보는 보내지 않는다(기기마다 만든 무작위 값만). 개발 빌드 · 관리자 화면은 세지 않는다.
@MainActor
enum FTTrack {
    private struct View { let id: String, path: String; var ms = 0.0, since: Date?, sent = 0 }
    private static var now: View?
    private static var entered = false
    private static let session = UUID().uuidString.lowercased()
    private static var visitor: String {
        if let v = FTStore.string("track.visitor") { return v }
        let v = UUID().uuidString.lowercased()
        FTStore.set("track.visitor", v)
        return v
    }

    static func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { pause(); flush() } }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if now != nil, now?.since == nil { now?.since = Date() } }
        }
    }

    static func open(_ raw: String) {
        #if targetEnvironment(macCatalyst)
        return   // 직원용 맥 프로그램은 방문으로 세지 않는다
        #endif
        let path = FTRoutes.parse(raw).0
        if path == "/main" || path == "/" { home() }
        guard now?.path != path else { return }
        pause(); flush(); now = nil
        guard path != "/", !["/admin", "/auth", "/api"].contains(where: { path == $0 || path.hasPrefix($0 + "/") }) else { return }
        let v = View(id: UUID().uuidString.lowercased(), path: path, since: Date())
        now = v
        send("/landing/pageview", ["id": v.id, "path": path, "visitorId": visitor, "sessionKey": session, "platform": "ios-app", "device": "mobile", "entry": !entered])
        entered = true
    }

    /// 홈 방문 1건 — 어드민의 '오늘 방문 · 앱' 과 전환 퍼널 첫 단계(웹 trackLandingVisit('home') 과 같은 값). 앱을 켜고 사람마다 한 번
    private static var homes: Set<String> = []
    private static func home() {
        guard homes.insert(FTSession.shared.user?.id ?? "anonymous").inserted else { return }
        let body: [String: Any] = ["page": "home", "sessionKey": session, "landingPath": "/main", "platform": "ios-app"]
        #if !DEBUG
        Task { _ = try? await FTAPI.send("POST", "/landing/visit", body: body, auth: FTSession.shared.isLoggedIn) }
        #endif
    }

    private static func pause() {
        guard let since = now?.since else { return }
        now?.ms += Date().timeIntervalSince(since) * 1000
        now?.since = nil
    }
    private static func flush() {
        guard let v = now, Int(v.ms) - v.sent >= 300 else { return }
        now?.sent = Int(v.ms)
        send("/landing/pageview/duration", ["id": v.id, "ms": Int(v.ms)])
    }
    private static func send(_ path: String, _ body: [String: Any]) {
        #if !DEBUG
        Task { _ = try? await FTAPI.send("POST", path, body: body, auth: false) }
        #endif
    }
}
