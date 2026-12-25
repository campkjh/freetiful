import SwiftUI

/// 하나씩 처리하는 신청(5,000원 · 시크릿 미션) — 상태 · 반려 까닭 · 처리한 때
protocol OpsCase: Identifiable where ID == String {
    var status: String { get set }
    var note: String? { get set }
    var doneAt: Date? { get set }
    /// 찾기에 쓰는 말들
    var words: [String?] { get }
}

/// 신청 목록과 처리 — 목록은 한 번에 다 받아 앱에서 거른다(상태 · 찾는 말)
@MainActor @Observable
final class OpsDesk<Row: OpsCase> {
    let list = AdList<Row>()
    let all = OpsAll<Row>()
    var status: String
    var query: String
    private(set) var busy = false
    /// 상태마다 몇 건(처리하면 바로 옮겨 센다)
    private(set) var counts: [String: Int] = [:]
    @ObservationIgnored private let path: String
    @ObservationIgnored private let field: String
    @ObservationIgnored private let finished: String
    @ObservationIgnored private let make: (J) -> Row?

    init(_ path: String, field: String, finished: String, status: String, query: String, make: @escaping (J) -> Row?) {
        self.path = path; self.field = field; self.finished = finished; self.status = status; self.query = query; self.make = make
    }

    var key: String { "\(status)|\(query)" }
    var loaded: Bool { all.loaded }
    func count(_ status: String) -> Int? { all.loaded ? counts[status] ?? 0 : nil }
    subscript(_ id: String) -> Row? { all[id] }

    func part() async throws -> AdPart<Row> {
        let word = OpsText.flat(query), status = status
        return try await all.part(view: key) {
            let j = try await AdAPI.get(path)
            counts = j.summary.dict.compactMapValues(\.i)
            return (j[field].arr.compactMap(make), j.summary)
        } keep: { row in (status == "all" || row.status == status) && (word.isEmpty || row.words.contains { OpsText.flat($0).contains(word) }) }
    }

    /// 이 줄을 처리하고 나면 이어서 볼 줄
    func neighbor(_ id: String) -> String? {
        guard let i = list.rows.firstIndex(where: { $0.id == id }) else { return nil }
        return list.rows.indices.contains(i + 1) ? list.rows[i + 1].id : i > 0 ? list.rows[i - 1].id : nil
    }

    private func send(_ id: String, _ to: String, _ note: String?) async throws {
        var body: [String: Any] = ["status": to]
        if let note { body["adminNote"] = note }
        _ = try await AdAPI.patch("\(path)/\(FTRoutes.escape(id))", body)
        if let was = all[id]?.status, was != to { counts[was, default: 1] -= 1; counts[to, default: 0] += 1 }
        let change: (inout Row) -> Void = { row in row.status = to; row.note = note ?? row.note; row.doneAt = to == self.finished ? Date() : nil }
        all.patch(id, change)
        withAnimation(.ftSpring) { if status == "all" || status == to { list.patch(id, change) } else { list.remove(id) } }
    }
    func update(_ id: String, _ to: String, note: String? = nil) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do { try await send(id, to, note); return true } catch {
            if let text = OpsText.fail(error, "바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요") { FTToast.show(text, error: true) }
            return false
        }
    }
    /// 여럿을 차례로 — 몇 건이 됐는지
    func updateMany(_ ids: [String], _ to: String, note: String? = nil) async -> Int {
        guard !busy else { return 0 }
        busy = true
        defer { busy = false }
        var done = 0
        for id in ids { if (try? await send(id, to, note)) != nil { done += 1 } }
        if done < ids.count { FTToast.show("\(ids.count - done)건은 바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요", error: true) }
        return done
    }
}

/// 상세에서 한 건을 처리하면 — 거른 목록에서 빠졌을 때 다음 줄을 이어서 연다(없으면 닫는다)
struct OpsMove {
    let at: Binding<String>
    let pane: AdPane?
    let nav: FTNavProxy
    @MainActor func callAsFunction(_ next: String?) {
        if let next { withAnimation(.easeOut(duration: 0.22)) { at.wrappedValue = next } } else if let pane { pane.close() } else { nav.pop() }
    }
}
