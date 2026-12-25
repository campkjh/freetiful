import SwiftUI

/// 앱이 앞에 떠 있는가 — UIKit 위에 올린 SwiftUI 화면에는 scenePhase 가 늘 background 로 들어온다.
/// 그래서 앱 신호를 받아 화면 뿌리(FTScreenController)에서 scenePhase 를 바로 넣어 준다 → 화면들은 평소처럼 @Environment(\.scenePhase) 를 읽으면 된다
@MainActor
@Observable
final class FTActive {
    static let shared = FTActive()
    private(set) var phase: ScenePhase = UIApplication.shared.applicationState == .background ? .background : .active
    private init() {
        let center = NotificationCenter.default
        for (name, next) in [(UIApplication.didBecomeActiveNotification, ScenePhase.active), (UIApplication.willResignActiveNotification, .inactive), (UIApplication.didEnterBackgroundNotification, .background)] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { FTActive.shared.phase = next } }
        }
    }
}

struct FTActivePhase: ViewModifier {
    func body(content: Content) -> some View { content.environment(\.scenePhase, FTActive.shared.phase) }
}
