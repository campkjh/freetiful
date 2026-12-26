import SwiftUI

/// 회사 판(웹 board/OfficeBoard) 자료 — 서버 board_get 의 칸 그대로
enum ObStatus: String, CaseIterable {
    case requested, inProgress = "in_progress", done, dropped
    var label: String {
        switch self { case .requested: "요청"; case .inProgress: "진행중"; case .done: "완료"; case .dropped: "보류" }
    }
    var tone: Color {
        switch self { case .requested: Color(ft: 0xFF8A3D); case .inProgress: .ftBlue; case .done: Color(ft: 0x22B07D); case .dropped: Color(ft: 0x9AA0A8) }
    }
    /// 줄 앞 동그라미를 누르면 가는 곳
    var next: ObStatus { self == .inProgress || self == .dropped ? .done : .inProgress }
}

struct ObTodo: Identifiable, Equatable {
    struct Proof: Equatable { let day: String; let quote: String }
    let id: String
    var role: String?
    var assignee: String
    var title: String
    var detail: String
    var status: ObStatus
    var area: String?
    var asker: String?
    var first: String?
    var last: String?
    var proofs: [Proof]
    var byHand: Bool
    var created: String
    var doneAt: String?

    init(_ j: J) {
        id = j.id.str
        role = j.exec_role.text
        assignee = j.assignee.text?.trimmingCharacters(in: .whitespaces) ?? ""
        title = j.title.str
        detail = j.detail.str
        status = ObStatus(rawValue: j.status.str) ?? .requested
        area = j.area.text
        asker = j.requested_by.text
        first = j.first_date.text
        last = j.last_date.text
        proofs = j.evidence.arr.map { Proof(day: ObDay.long($0["date"].text), quote: $0.quote.str) }
        byHand = j.source.str == "user"
        created = j.created_at.str
        doneAt = j.done_at.text
    }
    /// 묶음 열쇠 = 직함 · 직함이 없으면 사람 이름(예전 이사 등) · 둘 다 없으면 '기타'
    var key: String { role ?? assignee.ofNil ?? ObBoard.other }
    var sort: String { doneAt ?? last ?? created }
}

struct ObPerson: Identifiable {
    let id: Int
    let name: String
    let role: String?
    let title: String
    let summary: String
    let highlights: [String]
    let periods: [(range: String, text: String)]
    init(_ i: Int, _ j: J) {
        id = i
        name = j.person.str
        role = j.exec_role.text
        title = j.title.str
        summary = j.summary.str
        highlights = j.highlights.strings
        periods = j.periods.arr.map { ($0["range"].str, $0["text"].str) }
    }
    var key: String { role ?? name.ofNil ?? ObBoard.other }
}

struct ObOverview {
    let summary: String
    let asOf: String
    let sections: [(title: String, body: String)]
    let metrics: [(name: String, value: String, note: String)]
    let issues: [String]
    /// 최근 것부터 열둘
    let notes: [String]
    init(_ j: J) {
        summary = j.summary.str
        asOf = j.as_of.str
        sections = j.sections.arr.map { ($0.title.str, $0.body.str) }
        metrics = j.metrics.arr.map { m in (m.name.str, m.value.str, [ObDay.long(m["date"].text), m.note.str].filter { !$0.isEmpty }.joined(separator: " · ")) }
        issues = j.issues.strings
        notes = j.notes.arr.reversed().prefix(12).map { $0["text"].str }
    }
}

struct ObEvent: Identifiable {
    let id: String
    let date: String
    let title: String
    let detail: String
    let tone: Color
    let people: String
    init(_ i: Int, _ j: J) {
        id = "event-\(i)"
        date = j["date"].str
        title = j.title.str
        detail = j.detail.str
        people = j.people.strings.joined(separator: " · ")
        tone = switch j.kind.str {
        case "launch", "milestone", "product": .ftBlue
        case "decision": Color(ft: 0x8B5CF6)
        case "contract", "partnership": Color(ft: 0x22B07D)
        case "hire": Color(ft: 0x14B8A6)
        case "issue": Color(ft: 0xFF5A4E)
        case "finance", "metric": Color(ft: 0xF59E0B)
        case "marketing": Color(ft: 0xEC4899)
        case "meeting": Color(ft: 0x64748B)
        default: Color(ft: 0x9AA0A8)
        }
    }
}

struct ObMonth: Identifiable {
    /// "2026-12"
    let id: String
    let events: [ObEvent]
    var title: String { "\(id.prefix(4))년 \(Int(id.suffix(2)) ?? 0)월" }
}

struct ObBoard {
    static let other = "기타"
    static let baseRoles = ["CEO", "COO", "CSO", "CTO", "CMO", "CPO", "CFO", "본부장"]
    let roles: [String]
    var todos: [ObTodo]
    let members: [(name: String, role: String?)]
    let pending: Int
    let overview: ObOverview
    let people: [ObPerson]
    let months: [ObMonth]
    let contrib: ObContrib?
    /// 'YY.MM.DD' — 여기까지 AI 가 읽었다
    let readTo: String

    init(_ j: J) {
        roles = j.roles.isArray ? j.roles.strings : Self.baseRoles
        todos = j.todos.arr.map(ObTodo.init)
        members = j.members.arr.map { ($0.name.str, $0.exec_role.text) }
        pending = j.pending.int
        let brief = j.brief
        overview = ObOverview(brief.overview)
        people = brief.people.arr.enumerated().map { ObPerson($0.offset, $0.element) }
        let events = brief.timeline.arr.enumerated().map { ObEvent($0.offset, $0.element) }.filter { $0.date.count >= 7 }.sorted { $0.date > $1.date }
        months = Dictionary(grouping: events) { String($0.date.prefix(7)) }.sorted { $0.key > $1.key }.map { ObMonth(id: $0.key, events: $0.value) }
        contrib = ObContrib(brief.overview.contrib)
        readTo = brief.analyzed_at.exists ? ObDay.long(brief.analyzed_until.text) : ""
    }
}

/// 날짜 글자 — 서버가 'YYYY-MM-DD' 와 시각(ISO)을 섞어 준다. 시각이면 한국 날짜로
enum ObDay {
    static func ymd(_ raw: String?) -> [Int]? {
        guard let raw, raw.count >= 10 else { return nil }
        let day = raw.count > 10 ? FTDate.parse(raw).map { FTDate.text($0, "yyyy-MM-dd") } ?? raw : raw
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? p : nil
    }
    /// '12.3'
    static func short(_ raw: String?) -> String { ymd(raw).map { "\($0[1]).\($0[2])" } ?? "" }
    /// '26.12.03'
    static func long(_ raw: String?) -> String { ymd(raw).map { String(format: "%02d.%02d.%02d", $0[0] % 100, $0[1], $0[2]) } ?? "" }
}

@MainActor
@Observable
final class ObStore {
    enum Page: String, CaseIterable, Identifiable {
        case todo = "할 일", status = "회사 현황", timeline = "타임라인", contrib = "기여도"
        var id: String { rawValue }
    }
    let roomId: String
    private(set) var board: ObBoard?
    private(set) var failed = false
    /// AI 가 새 대화를 읽는 중
    private(set) var busy = false
    var page = Page.todo
    private(set) var role = "all"
    var openDone = false
    // 줄이 많아 그릴 때마다 세지 않고, 자료 · 고른 이사가 바뀔 때만 다시 센다
    private(set) var roles: [String] = []
    private(set) var openCount: [String: Int] = [:]
    private(set) var groups: [ObStatus: [ObTodo]] = [:]
    /// 화면이 떠 있는가 — 떠난 뒤 끝난 일은 알리지 않는다
    @ObservationIgnored var shown = false
    @ObservationIgnored private var loading = false

    init(_ roomId: String) { self.roomId = roomId }

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let r = await OfficeAPI.call("board_get", ["room_id": roomId])
        if let j = r.j { board = ObBoard(j); failed = false; count() } else if !r.cancelled, board == nil { failed = true }
    }
    func retry() { failed = false; Task { await load() } }

    func pick(_ next: String) { role = next; openDone = false; count() }

    private func count() {
        guard let board else { return }
        var open: [String: Int] = [:], extra: [String: Int] = [:], groups: [ObStatus: [ObTodo]] = [:]
        for t in board.todos {
            if t.status == .requested || t.status == .inProgress { open[t.key, default: 0] += 1 }
            if !board.roles.contains(t.key), t.key != ObBoard.other { extra[t.key, default: 0] += 1 }
            if role == "all" || t.key == role { groups[t.status, default: []].append(t) }
        }
        openCount = open
        self.groups = groups.mapValues { $0.sorted { $0.sort > $1.sort } }
        // 직함 없는 사람은 할 일 많은 순
        roles = board.roles + extra.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key) + (board.todos.contains { $0.key == ObBoard.other } ? [ObBoard.other] : [])
    }

    func name(of role: String) -> String {
        guard let board else { return "" }
        return board.members.first { $0.role == role }?.name ?? board.people.first { $0.role == role }?.name ?? (board.roles.contains(role) ? "" : role)
    }
    func person(of role: String) -> ObPerson? { board?.people.first { $0.key == role } }
    func todo(_ id: String) -> ObTodo? { board?.todos.first { $0.id == id } }

    // MARK: 고치기

    private func patch(_ t: ObTodo) {
        if let i = board?.todos.firstIndex(where: { $0.id == t.id }) { board?.todos[i] = t } else { board?.todos.insert(t, at: 0) }
        withAnimation(.ftOut(0.35)) { count() }
    }
    func set(_ t: ObTodo, _ status: ObStatus) {
        var next = t
        next.status = status
        next.doneAt = status == .done ? t.doneAt ?? FTDate.isoString(Date()) : nil
        patch(next)
        Task {
            let r = await OfficeAPI.call("todo_set", ["id": t.id, "status": status.rawValue])
            if let j = r.j, j.todo.isObject { patch(ObTodo(j.todo)) } else { patch(t); say(r.fail?.say("바꾸지 못했어요") ?? "바꾸지 못했어요", error: true) }
        }
    }
    func remove(_ t: ObTodo) {
        board?.todos.removeAll { $0.id == t.id }
        withAnimation(.ftOut(0.35)) { count() }
        Task {
            let r = await OfficeAPI.call("todo_delete", ["id": t.id])
            if let f = r.fail { patch(t); say(f.say("지우지 못했어요"), error: true) } else { say("지웠어요") }
        }
    }
    /// 돌려주는 글 = 실패한 까닭
    func save(id: String?, title: String, detail: String, role: String?, status: ObStatus) async -> String? {
        var body: [String: Any] = ["room_id": roomId, "title": title, "detail": detail, "exec_role": role ?? NSNull(), "status": status.rawValue]
        if let id { body["id"] = id }
        let r = await OfficeAPI.call("todo_save", body)
        guard let j = r.j, j.todo.isObject else { return r.fail?.say("저장하지 못했어요") ?? "저장하지 못했어요" }
        patch(ObTodo(j.todo))
        return nil
    }

    /// AI로 정리 — 읽을 글이 남아 있는 동안 이어서(최대 여섯 번)
    func analyze() {
        guard !busy else { return }
        busy = true
        Task {
            var added = 0, updated = 0, stopped = false
            for _ in 0..<6 {
                let r = await OfficeAPI.call("board_analyze", ["room_id": roomId], timeout: 70)
                guard let j = r.j else { say(r.fail?.say("푸리링 정리를 못 했어요") ?? "푸리링 정리를 못 했어요", error: true); stopped = true; break }
                added += j.added.int
                updated += j.updated.int
                if !j.more.bool { break }
            }
            busy = false
            await load()
            if added > 0 || updated > 0 { say("새 할 일 \(added)개 · 상태 바뀜 \(updated)개") } else if !stopped { say("새로 정리할 게 없어요") }
        }
    }
    private func say(_ text: String, error: Bool = false) { if shown { ofToast(text, error: error) } }
}
