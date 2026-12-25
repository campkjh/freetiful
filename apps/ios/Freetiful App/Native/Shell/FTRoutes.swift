import SwiftUI
import UIKit

/// 주소 → 네이티브 화면. 웹과 같은 주소를 쓴다(푸시 · 링크 · 앱 안 이동이 모두 한 길로).
///   FTRoutes.register("/pros/:id") { c in ProDetailScreen(id: c["id"], seed: c.seed as? J) }
/// 등록하지 않은 주소는 저절로 웹 화면(FTWebController)으로 열린다.
@MainActor
enum FTRoutes {
    struct Context {
        let path: String
        let params: [String: String]
        let query: [String: String]
        /// 목록에서 이미 알고 있던 값(첫 그림을 바로 보여 주려고 넘긴 것)
        let seed: Any?
        /// 주소 속 값 → 없으면 물음표 뒤 값 → 없으면 ""
        subscript(_ key: String) -> String { params[key] ?? query[key] ?? "" }
        func has(_ key: String) -> Bool { !(self[key]).isEmpty }
    }

    struct Route {
        let pattern: String
        let parts: [String]
        /// 로그인해야 열리는 화면
        let login: Bool
        /// 두 칸 배치(듀오 펼침)에서도 화면 전체로 여는 화면(가입 단계 · 결제 등)
        let full: Bool
        /// 이 화면이 속한 탭(home · community · match · chat · my) — 링크로 열 때 두 칸 배치면 그 탭의 오른쪽 칸에
        let tab: String?
        let make: (Context) -> AnyView
        var fixed: Int { parts.filter { !$0.hasPrefix(":") }.count }
    }

    private(set) static var routes: [Route] = []

    static func register<Content: View>(_ pattern: String, login: Bool = false, full: Bool = false, tab: String? = nil,
                                        @ViewBuilder _ make: @escaping (Context) -> Content) {
        let parts = split(pattern)
        routes.removeAll { $0.pattern == pattern }
        routes.append(Route(pattern: pattern, parts: parts, login: login, full: full, tab: tab) { AnyView(make($0)) })
    }

    static func match(_ path: String, seed: Any? = nil) -> (route: Route, context: Context)? {
        let (clean, query) = parse(path)
        let parts = split(clean)
        var best: (Route, [String: String])?
        for route in routes where route.parts.count == parts.count {
            var params: [String: String] = [:]
            var ok = true
            for (want, got) in zip(route.parts, parts) {
                if want.hasPrefix(":") { params[String(want.dropFirst())] = got.removingPercentEncoding ?? got }
                else if want != got { ok = false; break }
            }
            guard ok else { continue }
            if best == nil || route.fixed > best!.0.fixed { best = (route, params) }
        }
        guard let best else { return nil }
        return (best.0, Context(path: path, params: best.1, query: query, seed: seed))
    }

    static func split(_ path: String) -> [String] { path.split(separator: "/").map(String.init) }

    /// "/pros?category=%EA…" → ("/pros", ["category": "…"])
    static func parse(_ path: String) -> (String, [String: String]) {
        let noHash = path.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? path
        let bits = noHash.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        var query: [String: String] = [:]
        if bits.count > 1 {
            for pair in bits[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                let clean = { (s: String) in s.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? s }
                query[clean(kv[0])] = kv.count > 1 ? clean(kv[1]) : ""
            }
        }
        return (bits[0].isEmpty ? "/" : bits[0], query)
    }

    /// 주소 한 칸에 넣을 값(한글 · 빈칸 · 물음표가 있어도 안전하게)
    nonisolated static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) ?? text
    }
    /// 주소 만들기 — FTRoutes.path("/pros", ["category": "결혼식사회자"])
    nonisolated static func path(_ base: String, _ query: [String: String?]) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.~"))
        let items = query.compactMap { key, value in value.flatMap { $0.isEmpty ? nil : "\(key)=\($0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0)" } }.sorted()
        return items.isEmpty ? base : base + "?" + items.joined(separator: "&")
    }
}

/// 바깥에서 온 주소(푸시 · 유니버설 링크 · freetiful://) 다듬기
enum FTLink {
    static let hosts: Set<String> = ["freetiful.com", "www.freetiful.com"]

    /// 우리 주소면 앱 안 경로("/chat/123?x=1"), 남의 주소면 nil
    static func internalPath(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.hasPrefix("/") { return raw }
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased() else { return "/" + raw }
        var path: String
        switch scheme {
        case "http", "https":
            guard let host = url.host?.lowercased(), hosts.contains(host) else { return nil }
            path = url.path(percentEncoded: true)
            if path.isEmpty { path = "/" }
        case "freetiful":
            path = (url.host.map { $0.isEmpty ? "" : "/" + $0 } ?? "") + url.path(percentEncoded: true)
            if path.isEmpty { path = "/notifications" }
        default: return nil
        }
        if let query = url.query(percentEncoded: true), !query.isEmpty { path += "?" + query }
        return path
    }

    /// 웹 (main)/layout 의 AUTH_REQUIRED 와 같은 곳 — 네이티브로 안 옮긴 주소를 열 때 쓴다
    static func needsLogin(_ path: String) -> Bool {
        let p = FTRoutesPath(path)
        return ["/chat", "/my", "/inquiries"].contains { p == $0 || p.hasPrefix($0 + "/") } || p.hasPrefix("/pro-") || p == "/planner"
    }
    private static func FTRoutesPath(_ path: String) -> String { path.split(whereSeparator: { $0 == "?" || $0 == "#" }).first.map(String.init) ?? "/" }
}
