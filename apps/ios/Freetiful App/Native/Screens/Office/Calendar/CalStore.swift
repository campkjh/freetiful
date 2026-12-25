import Observation
import SwiftUI

/// 사내 캘린더의 자료와 보던 자리 — 칩을 옮겨 다니거나 시트 줄에 갔다 와도 달 · 날 · 펼침이 그대로 남는다
@MainActor
@Observable
final class CalStore {
    static let shared = CalStore()

    enum Mode: String, CaseIterable, Identifiable {
        case month, day, week, list, todo
        var id: String { rawValue }
        var label: String { switch self { case .month: "월"; case .day: "일"; case .week: "시간표"; case .list: "목록"; case .todo: "할 일" } }
        var icon: String { switch self { case .month: "calendar31"; case .day: "calendarLine"; case .week: "calendarClock"; case .list: "listLines"; case .todo: "checkCircleLine" } }
    }

    private(set) var today = CalDay.today
    /// 0 = 일요일 · 1 = 월요일
    var weekStart = FTStore.bool("office.cal.monday") ? 1 : 0 { didSet { FTStore.set("office.cal.monday", weekStart == 1) } }
    var lunar = !FTStore.bool("office.cal.noLunar") { didSet { FTStore.set("office.cal.noLunar", !lunar) } }
    var filters = CalStore.savedFilters() { didSet { FTStore.set("office.cal.hide", CalStore.pack(filters)); rebuild() } }
    private(set) var mode = Mode(rawValue: FTStore.string("office.cal.mode") ?? "") ?? .month
    private(set) var month = CalDay.today.month
    var selected = CalDay.today
    /// 달이 접히고 날 시트가 올라와 있는가
    var open = false

    private(set) var events: [OfficeEvent] = []
    private(set) var items: [CalItem] = []
    private(set) var holidays: Set<CalDay> = []
    /// 그릴 것이 바뀔 때마다 하나씩 — 달 판이 이 값으로 다시 그릴지 정한다
    private(set) var version = 0
    private(set) var notReady = false
    /// 줄을 넣을 수 있는 구글 시트(없으면 + 판에 안 보인다)
    private(set) var targets: [WsCalTarget] = []

    @ObservationIgnored private var cache: [CalMonth: [OfficeEvent]] = [:]
    @ObservationIgnored private var user = ""
    /// 쓰기를 시작하고 끝낼 때마다 하나씩 — 그 사이에 떠난 읽기는 옛 내용이라 버린다(체크가 잠깐 풀려 보이지 않게)
    @ObservationIgnored private var writes = 0

    /// 달 보기면 보이는 달, 아니면 고른 날의 달
    var anchor: CalMonth { mode == .month ? month : selected.month }
    /// 보이는 달 앞뒤 한 달 + 이음 주
    static func range(_ m: CalMonth) -> (from: CalDay, to: CalDay) { ((m + -1).first - 7, (m + 2).first + 13) }

    var title: String { anchor.y == today.parts.y ? "\(anchor.m)월" : "\(anchor.y)년 \(anchor.m)월" }
    var dayItems: [CalItem] { CalBuild.on(items, selected) }
    var todos: [CalItem] { CalBuild.todos(events, today: today, filters) }
    func lunarText(_ d: CalDay) -> String? { lunar ? CalDate.lunarLabel(d) : nil }

    // MARK: 자리 옮기기

    func firstOrToday(_ m: CalMonth) -> CalDay { today.month == m ? today : m.first }
    func show(_ m: CalMonth) { guard m != month else { return }; month = m; moved() }
    func pick(_ d: CalDay) { selected = d; show(d.month) }
    /// 옆으로 밀어 넘김 — 접힌 채면 고른 날도 그 달로
    func swipe(_ dir: Int) {
        let next = month + dir
        if open { selected = firstOrToday(next) }
        show(next)
    }
    /// 보기(월 · 일 · 시간표 · 목록 · 할 일)
    func set(_ next: Mode) {
        guard next != mode else { return }
        mode = next
        FTStore.set("office.cal.mode", next.rawValue)
        if next == .month { month = selected.month } else { open = false }
        moved()
    }
    /// 머리의 보기 전환 단추 — 다른 보기면 달력으로, 달력이면 접고 펴기
    func toggle() {
        guard mode == .month else { set(.month); return }
        if !open, selected.month != month { selected = firstOrToday(month) }
        open.toggle()
    }
    /// + 로 새로 만들 때의 날 — 달 전체 보기에서 고른 날이 다른 달이면 그 달 오늘 / 1일
    var newDay: CalDay { mode == .month && !open && selected.month != month ? firstOrToday(month) : selected }

    private func moved() {
        if let hit = cache[anchor] { events = hit }
        rebuild()
    }
    private func rebuild() {
        let r = Self.range(anchor)
        let next = CalBuild.items(events, from: r.from, to: r.to, filters)
        guard next != items else { return }
        items = next
        holidays = Set(next.filter(\.isHoliday).map(\.start))
        version += 1
    }

    // MARK: 읽기

    func begin() {
        let id = FTSession.shared.user?.id ?? ""
        today = .today
        guard id != user else { return }
        // 다른 사람으로 들어왔으면 앞 사람 것을 비운다
        if !user.isEmpty { cache = [:]; events = []; items = []; targets = []; notReady = false; mode = .month; month = today.month; selected = today; open = false }
        user = id
        if let hit = FTCache.shared.read("office.cal.\(anchor.k)", user: true) { events = hit.j.arr.compactMap(OfficeEvent.init) }
        rebuild()
    }

    /// 지금 범위를 읽고, 옆 달이 비어 있으면 미리 받아 둔다(넘길 때 바로 그리게)
    func load() async {
        today = .today
        let m = anchor
        await fetch(m)
        guard !Task.isCancelled, !notReady else { return }
        for next in [m + 1, m + -1] where cache[next] == nil { await fetch(next) }
    }
    private func fetch(_ m: CalMonth) async {
        let r = Self.range(m), who = user, at = writes
        switch await OfficeAPI.call("events", ["from": r.from.ymd, "to": r.to.ymd, "open_todos": true]) {
        case .success(let j):
            guard who == user, at == writes else { return }
            notReady = false
            let list = j.events.arr.compactMap(OfficeEvent.init)
            cache[m] = list
            if m == today.month { FTCache.shared.write("office.cal.\(m.k)", j.events, user: true) }
            if m == anchor, events != list { events = list; rebuild() }
        case .failure(let f):
            if f.code == "NOT_READY" { notReady = true }
        }
    }
    /// 저장 뒤 — 옆 달까지 새로
    func refresh() async { let keep = cache[anchor]; cache = [:]; cache[anchor] = keep; await load() }
    func loadTargets() async {
        if let j = await OfficeAPI.call("ws_cal_targets", timeout: 30).j { targets = j.targets.arr.compactMap(WsCalTarget.init) }
    }
    /// 구글 시트에 넣은 줄은 서버가 1.5초 뒤 캘린더에 맞춘다 — 조금 뒤 두 번 다시 읽는다
    func refreshLater(_ seconds: [Double]) {
        Task { var past = 0.0; for s in seconds { try? await Task.sleep(for: .seconds(s - past)); past = s; await refresh() } }
    }

    // MARK: 쓰기 — 먼저 화면에, 실패하면 되돌린다

    private func patch(_ change: (inout [OfficeEvent]) -> Void) {
        change(&events)
        for key in cache.keys { change(&cache[key]!) }
        rebuild()
    }

    private func write(_ action: String, _ body: [String: Any]) async -> Result<J, OfficeAPI.Fail> {
        writes += 1
        defer { writes += 1 }
        return await OfficeAPI.call(action, body)
    }

    func toggleTodo(_ it: CalItem) async {
        guard let e = it.ev, it.kind == .todo else { return }
        let done = !it.done, rep = e.rule != .none
        func mark(_ on: Bool) {
            patch { list in
                guard let i = list.firstIndex(where: { $0.id == e.id }) else { return }
                if rep { if on { list[i].doneDays.insert(it.start) } else { list[i].doneDays.remove(it.start) } } else { list[i].done = on }
            }
        }
        withAnimation(.ftSnappy) { mark(done) }
        var body: [String: Any] = ["id": e.id, "done": done]
        if rep { body["date"] = it.start.ymd }
        let r = await write("todo_done", body)
        if let f = r.fail {
            withAnimation(.ftSnappy) { mark(!done) }
            guard !r.cancelled else { return }   // 기다리는 사이 다른 분으로 들어왔다 — 말없이 되돌린다
            FTHaptic.error()
            ofToast(f.code == "NOT_READY_370" ? "할 일은 준비 중이에요" : f.say("바꾸지 못했어요"), error: true)
            await load()
        } else if done { FTHaptic.success(); ofToast("할 일을 마쳤어요") }
    }

    /// 저장 — 실패하면 화면을 되돌리고 false(부른 쪽이 쓰던 폼을 다시 연다)
    func save(_ e: OfficeEvent) async -> Bool {
        let new = e.id.isEmpty, temp = "new-\(UUID().uuidString)", before = events.first { $0.id == e.id }
        var shown = e
        if new { shown.id = temp }
        withAnimation(.ftSnappy) { patch { list in if let i = list.firstIndex(where: { $0.id == shown.id }) { list[i] = shown } else { list.append(shown) } } }
        switch await write("event_save", ["event": e.payload]) {
        case .success(let j):
            if let real = OfficeEvent(j.event) { patch { list in if let i = list.firstIndex(where: { $0.id == shown.id }) { list[i] = real } } }
            FTHaptic.success()
            ofToast((e.isTodo ? "할 일을 " : "일정을 ") + (new ? "추가했어요" : "고쳤어요"))
            Task { await refresh() }
            return true
        case .failure(let f):
            withAnimation(.ftSnappy) { patch { list in
                guard let i = list.firstIndex(where: { $0.id == shown.id }) else { return }
                if let before { list[i] = before } else { list.remove(at: i) }
            } }
            // 기다리는 사이 다른 분으로 들어왔다 — 앞 분이 쓰던 폼을 다시 열지 않는다
            guard f.code != "CANCELLED" else { return true }
            FTHaptic.error()
            ofToast(f.code == "NOT_READY_370" ? "할 일·반복·장소는 준비 중이에요(00370)" : f.say("저장하지 못했어요"), error: true)
            return false
        }
    }

    func delete(_ e: OfficeEvent) async {
        withAnimation(.ftSnappy) { patch { $0.removeAll { $0.id == e.id } } }
        if let f = await write("event_delete", ["id": e.id]).fail {
            guard f.code != "CANCELLED" else { return }   // 다른 분으로 들어왔다 — 앞 분의 일정을 되살려 넣지 않는다
            withAnimation(.ftSnappy) { patch { if !$0.contains(where: { $0.id == e.id }) { $0.append(e) } } }
            FTHaptic.error()
            ofToast(f.say("지우지 못했어요"), error: true)
        } else {
            FTHaptic.success()
            ofToast(e.isTodo ? "할 일을 지웠어요" : "일정을 지웠어요")
            Task { await refresh() }
        }
    }

    // MARK: 거르기 저장

    private static let keys: [(String, WritableKeyPath<CalFilters, Bool>)] = [("mine", \.mine), ("todo", \.todo), ("meeting", \.meeting), ("eta", \.eta), ("holiday", \.holiday)]
    private static func savedFilters() -> CalFilters {
        var f = CalFilters()
        let off = FTStore.list("office.cal.hide")
        for (k, path) in keys where off.contains(k) { f[keyPath: path] = false }
        return f
    }
    private static func pack(_ f: CalFilters) -> [String] { keys.filter { !f[keyPath: $0.1] }.map(\.0) }
}

extension OfficeEvent {
    /// 새로 만들 때의 빈 것
    init(todo: Bool, day: CalDay) {
        id = ""; title = ""; note = ""; kind = .manual; start = day; end = day; startTime = nil; endTime = nil; approximate = false; source = "manual"; messageId = nil; row = nil
        createdAt = nil; isTodo = todo; done = false; doneDays = []; location = nil; attendees = []; remind = nil; rule = .none; category = nil; color = nil
        guard !todo else { return }
        // 다음 정각부터 한 시간
        let hour = min(23, CalTime.min(CalTime.of(Date())) / 60 + 1) * 60
        startTime = CalTime.hm(hour); endTime = CalTime.hm(min(hour + 60, 23 * 60 + 55))
    }
    /// 서버에 보낼 칸(event_save)
    var payload: [String: Any] {
        let none = NSNull()
        var p: [String: Any] = ["item_type": isTodo ? "todo" : "event", "title": title, "start_date": start.ymd, "end_date": (isTodo ? start : end).ymd,
                                "start_time": startTime ?? none as Any, "repeat": rule.rawValue, "note": note, "remind_minutes": remind ?? none as Any]
        if !id.isEmpty { p["id"] = id }
        if isTodo { p["done"] = done } else {
            p["kind"] = kind.rawValue; p["end_time"] = endTime ?? none as Any; p["approximate"] = approximate; p["location"] = location ?? none as Any
            p["attendees"] = attendees.map { ["id": $0.id, "name": $0.name] }; p["category"] = category?.rawValue ?? none as Any
            p["color"] = color.map(CalColor.text) ?? none as Any
        }
        return p
    }
}
