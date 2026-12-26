import SwiftUI

/// 어드민 서버 길 — 웹 adminFetch 와 같은 주소(/api/v1/admin/…). 캐시 없이 늘 새로 받는다
enum AdAPI {
    typealias Query = FTAPI.Query
    static func get(_ path: String, _ q: Query = [:]) async throws -> J { try await FTAPI.get("/admin" + path, q, fresh: true) }
    static func post(_ path: String, _ body: Any? = [String: Any]()) async throws -> J { try await FTAPI.post("/admin" + path, body, timeout: 20) }
    static func put(_ path: String, _ body: Any? = [String: Any]()) async throws -> J { try await FTAPI.put("/admin" + path, body, timeout: 20) }
    static func patch(_ path: String, _ body: Any? = [String: Any]()) async throws -> J { try await FTAPI.patch("/admin" + path, body, timeout: 20) }
    static func delete(_ path: String, _ body: Any? = nil) async throws -> J { try await FTAPI.delete("/admin" + path, body) }

    /// 목록 한 쪽 — { data: [], total } 또는 배열 그대로
    static func page<Row>(_ path: String, _ q: Query = [:], _ map: (J) -> Row?) async throws -> AdPart<Row> {
        AdPart(try await get(path, q), map)
    }
}

/// 목록 응답 한 쪽
struct AdPart<Row> {
    var rows: [Row]
    var total: Int
    /// 줄 말고 같이 온 것(요약 숫자 등)
    var extra: J

    init(rows: [Row], total: Int, extra: J = .null) { self.rows = rows; self.total = total; self.extra = extra }
    init(_ j: J, _ map: (J) -> Row?) {
        let list = j.rows
        self.init(rows: list.compactMap(map), total: j.total.i ?? list.count, extra: j)
    }
}

/// 어드민 목록 — 거르기를 바꾸면 있던 줄을 옅게 둔 채 새로 받고, 끝에 닿으면 이어 받는다.
///   .task(id: 거르기열쇠) { await list.reload { p, n in try await AdAPI.page("/payments", ["page": p, "limit": n], Payment.init) } }
@MainActor @Observable
final class AdList<Row: Identifiable> where Row.ID == String {
    typealias Fetch = (_ page: Int, _ limit: Int) async throws -> AdPart<Row>

    private(set) var rows: [Row] = []
    private(set) var total = 0
    private(set) var extra = J.null
    /// 한 번이라도 답을 받았나
    private(set) var loaded = false
    /// 다시 받는 중 — 있던 줄은 옅게
    private(set) var busy = false
    private(set) var adding = false
    private(set) var error: String?
    /// 고른 줄(여럿 처리)
    var picked: Set<String> = []
    /// 줄이 바뀐 횟수 — 여럿 처리를 그만뒀는지(아무것도 안 바뀜) 볼 때
    @ObservationIgnored private(set) var changes = 0

    @ObservationIgnored private let limit: Int
    @ObservationIgnored private var page = 1
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var fetch: Fetch?

    init(limit: Int = 30) { self.limit = limit }

    var hasMore: Bool { loaded && rows.count < total }
    var showsSkeleton: Bool { !loaded && error == nil }
    subscript(_ id: String) -> Row? { rows.first { $0.id == id } }

    func reload(_ next: @escaping Fetch) async {
        fetch = next
        await again()
    }
    /// 같은 거르기로 처음부터 다시(당겨서 새로고침 · 처리한 뒤)
    func again() async {
        guard let fetch else { return }
        turn += 1; changes += 1
        let mine = turn
        busy = true
        do {
            let part = try await fetch(1, limit)
            guard mine == turn else { return }
            rows = part.rows; total = part.total; extra = part.extra
            page = 1; loaded = true; error = nil
            picked.formIntersection(rows.map(\.id))
        } catch {
            guard mine == turn else { return }
            if let text = error.ftMessage { self.error = text; if !loaded { rows = [] } }
        }
        busy = false
    }
    /// 이어 받기 — 마지막 줄이 보일 때
    func more() async {
        guard hasMore, !adding, !busy, let fetch else { return }
        let mine = turn
        adding = true
        defer { adding = false }
        guard let part = try? await fetch(page + 1, limit), mine == turn else { return }
        page += 1
        let known = Set(rows.map(\.id))
        rows += part.rows.filter { !known.contains($0.id) }
        // 서버가 센 수보다 적게 와도 끝없이 부르지 않게
        total = part.rows.isEmpty ? rows.count : part.total
    }
    /// 지금 거르기 그대로 모두(엑셀)
    func all(max: Int = 10_000) async throws -> [Row] {
        guard let fetch else { return rows }
        var out: [Row] = [], p = 1
        while out.count < max {
            let part = try await fetch(p, 100)
            out += part.rows
            if part.rows.isEmpty || out.count >= part.total { break }
            p += 1
        }
        return out
    }
    func patch(_ id: String, _ change: (inout Row) -> Void) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[i]); changes += 1
    }
    func remove(_ id: String) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        rows.remove(at: i); changes += 1
        total = max(0, total - 1)
        picked.remove(id)
    }
    func insert(_ row: Row, at i: Int = 0) { changes += 1; rows.insert(row, at: min(i, rows.count)); total += 1 }
}

/// 어드민 화면이 쓰는 글(웹 adminEvent.ts · bits.tsx 와 같은 모양)
enum AdText {
    static func won(_ n: Int) -> String { n.comma + "원" }
    /// 26.12.25 (금)
    static func day(_ d: Date?) -> String { d == nil ? "—" : FTDate.text(d, AdLook.desk ? desk(d) : "yy.MM.dd (E)") }
    /// 맥은 웹 어드민처럼 — 올해면 12.26 (토), 다른 해면 2027.1.5 (화)
    private static func desk(_ d: Date?) -> String { FTDate.text(d, "yyyy") == FTDate.text(Date(), "yyyy") ? "M.d (E)" : "yyyy.M.d (E)" }
    /// 26.12.25 (금) 14:20
    static func time(_ d: Date?) -> String { d == nil ? "—" : FTDate.text(d, (AdLook.desk ? desk(d) : "yy.MM.dd (E)") + " HH:mm") }
    /// 2026-12-25(한국 날짜)
    static func ymd(_ d: Date = Date()) -> String { FTDate.text(d, "yyyy-MM-dd") }
    static func ymd(daysAgo n: Int) -> String { ymd(Date().addingTimeInterval(-Double(n) * 86400)) }
    static func date(_ ymd: String) -> Date? { ymd.isEmpty ? nil : FTDate.parse(ymd + "T00:00:00+09:00") }
    static func phone(_ s: String?) -> String { s.flatMap { $0.isEmpty ? nil : FTPhone.pretty($0) } ?? "—" }
}
