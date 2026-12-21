import UIKit
import WebKit

// 프리티풀 ↔ 원라인 네이티브 유리 이식 조각(261208 사장 "ios 같은 경우는 버튼들 전부 네이티브 글래스로" — 채팅 탭 사내 채팅·스케줄).
//  · 원라인 파일(NativeGlassChrome · NativeGlassModel · NativeGlassViews · NativeInlineGlass · NativeInlineGlassModel · NativeInlineGlassViews)은
//    원라인 OnelineApp-iOS 빌드 67 을 거의 그대로 옮겼다 — 원라인에만 있던 것(탭바 · 화면 보안 그릇 · 시험대 · 도메인)을 여기서 메운다.
//  · 다리 두 개: onelineGlass(머리줄·입력창·떠 있는 단추 — 채팅방·서랍 하위 판·일정 폼처럼 화면 맨 위부터 덮는 판)
//               onelineInlineGlass(웹 단추 제자리에 네이티브 유리 — 칩 줄 아래 끼워진 사내 목록·스케줄 머리와 떠 있는 단추).
//  · 웹이 보낼 때만 그린다 — 프리티풀 일반 화면(웹 apps/web/src 의 office 밖)은 이 다리를 안 부른다. 문서가 바뀌면 ViewController 가 둘 다 거둔다.

/// 떠 있는 유리 단추·입력창이 비켜 설 탭바(원라인 NativeGlassTabBar 자리) — 프리티풀은 LiquidGlassNavigationBar.
protocol GlassTabBarHost: UIView {
    /// 지금 보이는 중인가(숨는 애니메이션 시작 순간부터 false)
    var isShown: Bool { get }
    /// 아이폰 듀오 옆 기둥에 세로로 서 있나(261221) — 그땐 화면 아래를 안 덮으니 비켜 서지 않는다
    var isSideRail: Bool { get }
    /// 보임이 바뀔 때 — 유리 크롬이 자리를 다시 잡는다
    var onVisibilityChange: (() -> Void)? { get set }
}

extension LiquidGlassNavigationBar: GlassTabBarHost {
    var isSideRail: Bool { isRail }
}

/// 유리 다리를 받아 줄 문서 — 프리티풀 본 화면(https://freetiful.com · www)만. DEBUG 빌드는 로컬 개발 서버도.
enum FreetifulGlassTrust {
    static let hosts: Set<String> = ["freetiful.com", "www.freetiful.com"]

    static func isTrusted(_ url: URL?) -> Bool {
        guard let url, let host = url.host?.lowercased() else { return false }
        if url.scheme == "https", hosts.contains(host) { return true }
        #if DEBUG
        if ["localhost", "127.0.0.1"].contains(host), ["http", "https"].contains(url.scheme ?? "") { return true }
        #endif
        return false
    }
}

/// 유리 입력창(채팅방)에 쓰는 중이면 WebKit 이 웹 누름마다 first responder 를 가져가 키보드를 내리지 못하게(원라인 OnelineWebView 와 같다).
/// 입력창이 쉬면 웹 입력칸은 평소대로.
final class FreetifulWebView: WKWebView {
    var holdsNativeFocus: (() -> Bool)?

    override func becomeFirstResponder() -> Bool {
        if holdsNativeFocus?() == true { return false }
        return super.becomeFirstResponder()
    }
}

extension UIView {
    /// root 바로 밑에 있는 내 조상(나 자신 포함) — 원라인은 웹뷰가 화면 보안 그릇 안에 있어 그 그릇 위에 깐다. 프리티풀은 웹뷰 자신.
    func ancestorDirectlyUnder(_ root: UIView) -> UIView {
        var v: UIView = self
        while let s = v.superview {
            if s === root { return v }
            v = s
        }
        return self
    }
}

#if DEBUG
/// 원라인 유리 시험대(NativeGlassTestHarness.swift)는 옮기지 않았다 — 시험대 갈래는 늘 꺼짐.
enum NativeGlassTestHarness {
    static let isEnabled = false
}
#endif
