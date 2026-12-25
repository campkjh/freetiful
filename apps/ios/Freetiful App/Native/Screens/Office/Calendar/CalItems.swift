import SwiftUI

// 서버 일정(OfficeEvent) 과 달력 칸에 그릴 것(CalItem) — 웹 office-calendar/items.ts

enum CalKind: String { case manual, meeting, eta, todo, holiday
    var hex: UInt32 { switch self { case .manual: 0x3182F6; case .todo: 0x00B8BE; case .meeting: 0xF0A800; case .eta: 0x8E6CEF; case .holiday: 0xF37368 } }
    var icon: String { switch self { case .manual: "calendarCheck"; case .todo: "checkCircleLine"; case .meeting: "userTwo"; case .eta: "clock"; case .holiday: "star" } }
}

enum CalCategory: String, CaseIterable, Identifiable {
    case meeting, dev, deploy, off, etc
    var id: String { rawValue }
    var label: String { switch self { case .meeting: "미팅"; case .dev: "개발"; case .deploy: "배포"; case .off: "휴무"; case .etc: "기타" } }
    var icon: String { switch self { case .meeting: "userTwo"; case .dev: "pencil"; case .deploy: "paperPlane"; case .off: "moon"; case .etc: "pin" } }
}

/// 제목 앞 색 점
struct CalColor: Identifiable { let hex: UInt32; let name: String; var id: UInt32 { hex }
    static let all = [CalColor(hex: 0x2D93F7, name: "파랑"), CalColor(hex: 0xF0A800, name: "노랑"), CalColor(hex: 0x00BEC4, name: "청록"), CalColor(hex: 0xF37368, name: "빨강"),
                      CalColor(hex: 0x9B7BF5, name: "보라"), CalColor(hex: 0x34C759, name: "초록"), CalColor(hex: 0x8E8E93, name: "회색")]
    static func text(_ hex: UInt32) -> String { String(format: "#%06X", hex) }
    static func parse(_ text: String?) -> UInt32? {
        guard let t = text, t.hasPrefix("#"), t.count == 7 else { return nil }
        return UInt32(t.dropFirst(), radix: 16)
    }
}

struct CalPerson: Identifiable, Hashable { let id: String; let name: String }

struct OfficeEvent: Identifiable, Equatable {
    /// 워크스페이스 구글 시트에서 온 일정이면 그 줄
    struct Row: Equatable { let file: String; let sheet: String; let r: Int; let role: String }
    var id: String
    var title: String
    var note: String
    /// manual · meeting · eta
    var kind: CalKind
    var start: CalDay
    var end: CalDay
    var startTime: String?
    var endTime: String?
    var approximate: Bool
    /// ai · rule · manual · sheet
    var source: String
    var messageId: String?
    var row: Row?
    var createdAt: Date?
    var isTodo: Bool
    var done: Bool
    var doneDays: Set<CalDay>
    var location: String?
    var attendees: [CalPerson]
    var remind: Int?
    var rule: CalRepeat
    var category: CalCategory?
    var color: UInt32?

    init?(_ j: J) {
        guard let id = j.id.text, let start = CalDay(j.start_date.s) else { return nil }
        self.id = id; self.start = start
        title = j.title.str; note = j.note.str
        kind = CalKind(rawValue: j.kind.str).flatMap { [.manual, .meeting, .eta].contains($0) ? $0 : nil } ?? .manual
        end = max(start, CalDay(j.end_date.s) ?? start)
        startTime = j.start_time.text; endTime = j.end_time.text
        approximate = j.approximate.bool; source = j.source.str; messageId = j.source_message_id.text
        row = j.ws.file_id.text.map { Row(file: $0, sheet: j.ws.sheet.str, r: j.ws.r.int, role: j.ws.role.str) }
        createdAt = j.created_at.date
        isTodo = j.item_type.str == "todo"; done = j.done.bool
        doneDays = Set(j.done_dates.arr.compactMap { CalDay($0.s) })
        location = j.location.text
        attendees = j.attendees.arr.compactMap { a in a.id.text.map { CalPerson(id: $0, name: a.name.str) } }
        remind = j.remind_minutes.i
        rule = CalRepeat(rawValue: j["repeat"].str) ?? .none
        category = CalCategory(rawValue: j.category.str)
        color = CalColor.parse(j.color.s)
    }

    var calKind: CalKind { isTodo ? .todo : kind }
    var hex: UInt32 { color ?? calKind.hex }
    var icon: String { category?.icon ?? calKind.icon }
    var isSheet: Bool { source == "sheet" }
}

struct CalFilters: Equatable {
    var mine = true, todo = true, meeting = true, eta = true, holiday = true
    func ok(_ k: CalKind) -> Bool { switch k { case .manual: mine; case .todo: todo; case .meeting: meeting; case .eta: eta; case .holiday: holiday } }
}

/// 달력에 그릴 한 조각 — 일정 · 할 일 · 공휴일을 한 꼴로(반복은 날마다 하나씩)
struct CalItem: Identifiable, Equatable {
    let id: String
    let start: CalDay
    let end: CalDay
    /// 공휴일 0 · 일정 1 · 할 일 2
    let order: Int
    let ev: OfficeEvent?
    let title: String
    let time: String?
    let endTime: String?
    let hex: UInt32
    let icon: String?
    let kind: CalKind
    let approximate: Bool
    let done: Bool
    let ai: Bool

    var isHoliday: Bool { kind == .holiday }
    var color: Color { Color(ft: hex) }
    /// 할 일이 끝났으면 채운 체크
    var glyph: String { isHoliday ? "star" : kind == .todo && done ? "checkCircle" : icon ?? "calendarCheck" }

    /// 일정의 s 날짜 회차
    init(_ e: OfficeEvent, on s: CalDay) {
        kind = e.calKind
        id = e.rule != .none ? "\(e.id)@\(s.ymd)" : e.id
        start = s; end = s + max(0, e.end - e.start); order = e.isTodo ? 2 : 1
        ev = e; title = e.title; time = e.startTime; endTime = e.endTime; hex = e.hex; icon = e.icon; approximate = e.approximate
        done = e.isTodo && (e.rule != .none ? e.doneDays.contains(s) : e.done)
        ai = (e.source != "manual" && e.source != "sheet") || e.messageId != nil
    }
    init(holiday: String, on d: CalDay) {
        id = "hol-\(d.n)"; start = d; end = d; order = 0; ev = nil; title = holiday; time = nil; endTime = nil; hex = CalKind.holiday.hex; icon = nil; kind = .holiday
        approximate = false; done = false; ai = false
    }

    /// 줄 아래 작은 글
    var sub: String {
        if isHoliday { return "대한민국 공휴일" }
        var p: [String] = []
        if kind == .todo { p.append(time.map { "알림 \(CalTime.label($0))" } ?? "할 일") }
        else if start != end { p.append(time.map { "\(start.dot) \(CalTime.label($0)) - \(end.dot)\(endTime.map { " " + CalTime.label($0) } ?? "")" } ?? "\(start.dot) - \(end.dot)") }
        else if let time { p.append(endTime.map { "\(CalTime.label(time)) - \(CalTime.label($0))" } ?? CalTime.label(time)) }
        else { p.append("하루 종일") }
        if approximate { p.append("대략") }
        if let l = ev?.location { p.append(l) }
        if let e = ev, e.rule != .none { p.append("반복") }
        return p.joined(separator: " · ")
    }
}

enum CalBuild {
    /// [from, to] 안에 그릴 것
    static func items(_ events: [OfficeEvent], from: CalDay, to: CalDay, _ f: CalFilters) -> [CalItem] {
        var out = events.filter { f.ok($0.calKind) }.flatMap { e in CalDate.starts(e.start, e.end, e.rule, from: from, to: to).map { CalItem(e, on: $0) } }
        if f.holiday { out += CalDate.holidays(from: from, to: to).map { CalItem(holiday: $0.name, on: $0.day) } }
        return out
    }
    /// 할 일 보기 — 달 칸과 달리 범위로 자르지 않는다(밀린 할 일까지). 반복 할 일은 오늘부터 1년 안 첫 회 하나
    static func todos(_ events: [OfficeEvent], today: CalDay, _ f: CalFilters) -> [CalItem] {
        guard f.todo else { return [] }
        var seen = Set<String>()
        return events.compactMap { e -> CalItem? in
            guard e.isTodo, seen.insert(e.id).inserted else { return nil }
            if e.rule == .none { return CalItem(e, on: e.start) }
            return CalDate.starts(e.start, e.end, e.rule, from: today, to: today + 366, cap: 1).first.map { CalItem(e, on: $0) }
        }
        .sorted { ($0.start, $0.time ?? "", $0.title) < ($1.start, $1.time ?? "", $1.title) }
    }
    /// 그 날 것 — 공휴일 → 종일 → 시간순 → 할 일
    static func on(_ items: [CalItem], _ d: CalDay) -> [CalItem] {
        items.filter { $0.start <= d && $0.end >= d }.sorted {
            ($0.order, $0.time == nil ? 0 : 1, $0.time ?? "", $0.title) < ($1.order, $1.time == nil ? 0 : 1, $1.time ?? "", $1.title)
        }
    }
}

/// 한 주(7일)에 걸친 막대 자리 — 웹 layoutWeek 그대로.
/// 공휴일 → 긴 것 → 빠른 것 순으로 앉히고, 보이는 줄에 통째로 못 앉으면 날마다 조각으로 나눈다(빈 줄을 두고 숨기지 않게). 그래도 못 앉은 날만 마지막 줄이 '+N'
enum CalWeek {
    struct Seg { let item: CalItem; let c0: Int; let c1: Int; let lane: Int; let contL: Bool; let contR: Bool }

    static func layout(_ w0: CalDay, _ items: [CalItem], lanes: Int) -> (segs: [Seg], more: [Int]) {
        struct Piece { let it: CalItem; let c0: Int; var c1: Int; let lane: Int; let o0: Int; let o1: Int }
        let w6 = w0 + 6, vis = max(0, lanes)
        let inWeek = items.enumerated().filter { $0.element.start <= w6 && $0.element.end >= w0 }
            .map { (i: $0.offset, it: $0.element, c0: max(0, $0.element.start - w0), c1: min(6, $0.element.end - w0)) }
            .sorted { ($0.it.order, $1.c1 - $1.c0, $0.c0, $0.i) < ($1.it.order, $0.c1 - $0.c0, $1.c0, $1.i) }
        var used: [[Bool]] = [], pieces: [Piece] = [], count = [Int](repeating: 0, count: 7)
        func free(_ lane: Int, _ a: Int, _ b: Int) -> Bool {
            while used.count <= lane { used.append([Bool](repeating: false, count: 7)) }
            return !used[lane][a...b].contains(true)
        }
        func take(_ lane: Int, _ a: Int, _ b: Int) { for c in a...b { used[lane][c] = true } }
        for x in inWeek {
            for c in x.c0...x.c1 { count[c] += 1 }
            var lane = 0
            while !free(lane, x.c0, x.c1) { lane += 1 }
            if lane < vis || x.c0 == x.c1 {
                take(lane, x.c0, x.c1)
                pieces.append(Piece(it: x.it, c0: x.c0, c1: x.c1, lane: lane, o0: x.c0, o1: x.c1))
                continue
            }
            for c in x.c0...x.c1 {
                var l = 0
                while !free(l, c, c) { l += 1 }
                take(l, c, c)
                if let last = pieces.last, last.it.id == x.it.id, last.lane == l, last.c1 == c - 1 { pieces[pieces.count - 1].c1 = c }
                else { pieces.append(Piece(it: x.it, c0: c, c1: c, lane: l, o0: x.c0, o1: x.c1)) }
            }
        }
        var hidden = [Bool](repeating: false, count: 7), shown = [Int](repeating: 0, count: 7), segs: [Seg] = []
        for p in pieces where p.lane >= vis { for c in p.c0...p.c1 { hidden[c] = true } }
        func cap(_ c: Int) -> Int { hidden[c] ? max(0, vis - 1) : vis }
        for p in pieces {
            var c = p.c0
            while c <= p.c1 {
                if p.lane >= cap(c) { c += 1; continue }
                var e = c
                while e + 1 <= p.c1, p.lane < cap(e + 1) { e += 1 }
                segs.append(Seg(item: p.it, c0: c, c1: e, lane: p.lane, contL: c > p.o0 || p.it.start < w0 + c, contR: e < p.o1 || p.it.end > w0 + e))
                for k in c...e { shown[k] += 1 }
                c = e + 1
            }
        }
        return (segs, (0..<7).map { max(0, count[$0] - shown[$0]) })
    }
}
