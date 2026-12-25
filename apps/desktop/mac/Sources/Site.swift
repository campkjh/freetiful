import Foundation
import WebKit

/// 우리 사이트 — 이 프로그램이 믿는 곳은 https://freetiful.com 하나뿐이다(하위 도메인·http·다른 포트는 아님).
enum Site {
    static let base: URL = {
        #if DEBUG
        // 개발용: --url http://localhost:3350 — 배포 빌드에는 이 길이 아예 없다
        if let v = Debug.value("--url"), let u = URL(string: v), ["localhost", "127.0.0.1"].contains(u.host ?? "") { return u }
        #endif
        return URL(string: "https://freetiful.com")!
    }()

    /// 웹의 location.origin 과 같은 글자
    static let origin: String = {
        var s = "\(base.scheme!)://\(base.host!)"
        if let p = base.port { s += ":\(p)" }
        return s
    }()

    static func url(_ path: String) -> URL { URL(string: path, relativeTo: base)?.absoluteURL ?? base }

    static func isOurs(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == base.scheme, url.host?.lowercased() == base.host else { return false }
        return (url.port ?? Site.standardPort) == (base.port ?? Site.standardPort)
    }

    static func isOurs(_ o: WKSecurityOrigin) -> Bool {
        guard o.`protocol`.lowercased() == base.scheme, o.host.lowercased() == base.host else { return false }
        return (o.port == 0 ? Site.standardPort : o.port) == (base.port ?? Site.standardPort)
    }

    private static let standardPort = base.scheme == "http" ? 80 : 443

    /// 로그인할 때만 창 안에서 여는 바깥 화면(카카오·네이버 로그인)
    static func isLogin(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.port == nil, let h = url.host?.lowercased() else { return false }
        return h.hasSuffix(".kakao.com") || ["logins.daum.net", "nid.naver.com"].contains(h) // 다음 계정을 합친 카카오계정은 logins.daum.net 을 거친다
    }
}

/// 왼쪽 메뉴
enum Section: String, CaseIterable, Identifiable {
    case talk, calendar, workspace, admin
    var id: String { rawValue }

    var title: String {
        switch self {
        case .talk: return "톡방"
        case .calendar: return "캘린더"
        case .workspace: return "워크스페이스"
        case .admin: return "어드민"
        }
    }
    var symbol: String {
        switch self {
        case .talk: return "message.fill"
        case .calendar: return "calendar"
        case .workspace: return "tablecells.fill"
        case .admin: return "chart.bar.fill"
        }
    }
    var path: String {
        switch self {
        case .talk: return "/desk?pane=list"
        case .calendar: return "/desk/calendar"
        case .workspace: return "/desk/workspace"
        case .admin: return "/admin"
        }
    }
}

enum App {
    static let name = "프리티풀 어드민"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
}
