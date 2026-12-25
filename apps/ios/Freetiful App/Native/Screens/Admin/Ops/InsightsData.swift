import SwiftUI

/// 방문 많은 순으로 더해 매긴 등급
enum OpsTier: String, CaseIterable {
    case main, sub, minor, none
    var name: String { switch self { case .main: "메인"; case .sub: "서브"; case .minor: "마이너"; case .none: "방문 없음" } }
    var tone: AdTone { switch self { case .main: .blue; case .sub: .green; default: .gray } }
}

/// 화면 하나의 방문(GET /admin/landing-analytics/pages) — 순위 · 등급까지
struct OpsPageRow: Identifiable {
    let path: String
    var views = 0, visitors = 0, sessions = 0, entries = 0, bounces = 0, timed = 0
    var avgMs = 0.0, medianMs = 0.0
    var mobile = 0, app = 0
    /// 앞 기간 — 기록이 시작되기 전이라 견줄 수 없으면 nil
    var before: Int?
    var tier = OpsTier.none
    var share = 0.0
    var rank = 0
    var id: String { path }
    var meta: OpsPageMeta { .of(path) }
    var tag: AdTag { AdTag(tier.name, tier.tone) }

    private init(path: String) { self.path = path }
    private init(_ j: J) {
        path = j.path.str; views = j.views.int; visitors = j.visitors.int; sessions = j.sessions.int; entries = j.entries.int; bounces = j.bounces.int; timed = j.timed.int
        avgMs = j.avgMs.d ?? 0; medianMs = j.medianMs.d ?? 0; mobile = j.mobile.int; app = j.app.int; before = j.prevVisitors.i
    }
    /// 절반까지 메인, 85% 까지 서브, 나머지 마이너. 방문이 없던 화면은 맨 뒤에
    static func rank(_ pages: [J]) -> [OpsPageRow] {
        var rows: [OpsPageRow] = pages.map { OpsPageRow($0) }.filter { $0.views > 0 }
        rows.sort { (a: OpsPageRow, b: OpsPageRow) in a.visitors == b.visitors ? a.views > b.views : a.visitors > b.visitors }
        let total = Double(max(1, rows.reduce(0) { $0 + $1.visitors }))
        var sum = 0.0
        for i in rows.indices {
            let ahead = sum / total
            sum += Double(rows[i].visitors)
            rows[i].tier = ahead < 0.5 ? .main : ahead < 0.85 ? .sub : .minor
            rows[i].share = Double(rows[i].visitors) / total
            rows[i].rank = i + 1
        }
        let seen = Set(rows.map(\.path))
        return rows + OpsPageMeta.all.filter { !seen.contains($0.path) }.map { OpsPageRow(path: $0.path) }
    }

    /// 1명이 2.3회
    var perVisitor: String? { visitors > 0 ? "1명이 \(String(format: "%.1f", Double(views) / Double(visitors)))회" : nil }
    var bounceText: String? { entries > 0 ? OpsText.pct(Double(bounces) / Double(entries)) : nil }
    var stay: String? { timed > 0 ? Self.dur(avgMs) : nil }
    static func dur(_ ms: Double) -> String {
        let s = Int((ms / 1000).rounded()), m = s / 60
        return m == 0 ? "\(s)초" : s % 60 > 0 ? "\(m)분 \(s % 60)초" : "\(m)분"
    }
    /// 앞 기간과 견줘 — 견줄 수 없으면 nil
    static func trend(_ now: Double, _ before: Double?) -> String? {
        guard let before, before > 0 || now > 0 else { return nil }
        guard before > 0 else { return "새로 생김" }
        let p = Int(((now - before) / before * 100).rounded())
        return p == 0 ? "그대로" : "\(p > 0 ? "+" : "")\(p)%"
    }
}

/// 막대 하나
struct OpsFlowBar: Identifiable, Equatable { let id: String; let label: String; let tip: String; let value: Int }

/// 방문 흐름 — 이틀까지는 시간마다, 92일까지는 날마다, 더 길면 주마다.
/// 기록이 시작되기 전은 그리지 않는다(0 막대가 '방문 없음' 으로 읽히지 않게)
struct OpsFlow {
    let bars: [OpsFlowBar]
    let every: String

    init(_ d: J, by: String) {
        guard let from = d.range.from.date, let to = d.range.to.date else { bars = []; every = "날마다"; return }
        let at = Dictionary(d.series.arr.map { ($0.t.str, $0[by].int) }, uniquingKeysWith: { a, _ in a })
        let start = max(from, d.since.date ?? .distantPast), last = AdText.ymd(to)
        var days: [String] = [], x = AdText.ymd(start)
        while x <= last { days.append(x); x = OpsText.add(x, 1) }
        if d.range.bucket.str == "hour" {
            every = "시간마다"
            bars = days.flatMap { day in
                (0..<24).compactMap { h in
                    guard let t = AdText.date(day)?.addingTimeInterval(Double(h) * 3600), t <= to, t.addingTimeInterval(3600) > start else { return nil }
                    let key = "\(day)T\(String(format: "%02d", h))"
                    return OpsFlowBar(id: key, label: "\(h)시", tip: "\(OpsText.md(day)) \(h)시", value: at[key] ?? 0)
                }
            }
        } else if days.count <= 92 {
            every = "날마다"
            bars = days.map { OpsFlowBar(id: $0, label: OpsText.dot($0), tip: OpsText.md($0), value: at[$0] ?? 0) }
        } else {
            every = "주마다"
            bars = stride(from: 0, to: days.count, by: 7).map { i in
                let week = days[i..<min(i + 7, days.count)]
                return OpsFlowBar(id: days[i], label: OpsText.dot(days[i]), tip: "\(OpsText.md(days[i]))부터 7일", value: week.reduce(0) { $0 + (at[$1] ?? 0) })
            }
        }
    }
}
