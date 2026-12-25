import Foundation
import JavaScriptCore

// 사내 캘린더의 날짜 계산 — 웹 lib/office-chat/calendar.ts 를 그대로 옮긴 것. 날짜는 전부 한국 날짜 하나(시각 · 기기 시간대와 무관)

/// 1970-01-01 부터 며칠째인지로 쥐는 날짜
struct CalDay: Hashable, Comparable, Identifiable {
    let n: Int
    var id: Int { n }
    init(_ n: Int) { self.n = n }
    init(_ y: Int, _ m: Int, _ d: Int) {
        // 3월을 해의 처음으로 두면 윤날이 맨 끝이라 식이 하나로 떨어진다
        let yy = m <= 2 ? y - 1 : y, era = (yy >= 0 ? yy : yy - 399) / 400, yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        n = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
    }
    /// 'YYYY-MM-DD'(뒤에 시각이 붙어 있어도 앞만)
    init?(_ text: String?) {
        guard let p = text?.prefix(10).split(separator: "-"), p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]),
              (1...12).contains(m), d >= 1, d <= CalMonth(y, m).count else { return nil }
        self.init(y, m, d)
    }
    /// 한국 시각의 그 날
    init(_ date: Date) { n = Int(((date.timeIntervalSince1970 + 9 * 3600) / 86400).rounded(.down)) }

    static var today: CalDay { CalDay(Date()) }
    static func < (a: CalDay, b: CalDay) -> Bool { a.n < b.n }
    static func + (a: CalDay, b: Int) -> CalDay { CalDay(a.n + b) }
    static func - (a: CalDay, b: Int) -> CalDay { CalDay(a.n - b) }
    static func - (a: CalDay, b: CalDay) -> Int { a.n - b.n }

    var parts: (y: Int, m: Int, d: Int) {
        let z = n + 719468, era = (z >= 0 ? z : z - 146096) / 146097, doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }
    var d: Int { parts.d }
    var month: CalMonth { let p = parts; return CalMonth(p.y, p.m) }
    /// 0 = 일요일
    var dow: Int { ((n % 7) + 11) % 7 }
    var ymd: String { let p = parts; return String(format: "%04d-%02d-%02d", p.y, p.m, p.d) }
    /// 한국 시각 정오 — 시스템 날짜 바퀴에 넣는 값
    var date: Date { Date(timeIntervalSince1970: Double(n) * 86400 + 3 * 3600) }
    func at(_ time: String) -> Date { Date(timeIntervalSince1970: Double(n) * 86400 - 9 * 3600 + Double(CalTime.min(time)) * 60) }
    /// 주 시작(0 = 일 · 1 = 월)에 맞춘 그 주 첫날
    func weekStart(_ start: Int) -> CalDay { self - ((dow - start + 7) % 7) }

    /// 11월 26일 목요일
    var title: String { let p = parts; return "\(p.m)월 \(p.d)일 \(CalDate.dowLong[dow])" }
    /// 2026. 11. 26. 목요일
    var full: String { let p = parts; return "\(p.y). \(p.m). \(p.d). \(CalDate.dowLong[dow])" }
    /// 11.26 (목)
    var short: String { let p = parts; return "\(p.m).\(p.d) (\(CalDate.dow[dow]))" }
    /// 11.26
    var dot: String { let p = parts; return "\(p.m).\(p.d)" }
}

struct CalMonth: Hashable, Comparable, Identifiable {
    /// 해 × 12 + (달 − 1)
    let k: Int
    var id: Int { k }
    init(_ y: Int, _ m: Int) { k = y * 12 + m - 1 }
    init(k: Int) { self.k = k }
    var y: Int { k >= 0 ? k / 12 : (k - 11) / 12 }
    var m: Int { k - y * 12 + 1 }
    static func < (a: CalMonth, b: CalMonth) -> Bool { a.k < b.k }
    static func + (a: CalMonth, b: Int) -> CalMonth { CalMonth(k: a.k + b) }
    var count: Int { m == 2 ? (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) ? 29 : 28) : [4, 6, 9, 11].contains(m) ? 30 : 31 }
    var first: CalDay { CalDay(y, m, 1) }
    var last: CalDay { CalDay(y, m, count) }
    /// 달력 칸 — 1일이 든 주부터 말일이 든 주까지, 주마다 첫날(4~6주)
    func weeks(_ start: Int) -> [CalDay] {
        var out: [CalDay] = [], s = first.weekStart(start)
        while s <= last { out.append(s); s = s + 7 }
        return out
    }
}

enum CalTime {
    static func ok(_ t: String?) -> Bool { t?.wholeMatch(of: /([01]\d|2[0-3]):[0-5]\d/) != nil }
    static func min(_ t: String) -> Int { let p = t.split(separator: ":").compactMap { Int($0) }; return p.count >= 2 ? p[0] * 60 + p[1] : 0 }
    static func hm(_ n: Int) -> String { let v = ((n % 1440) + 1440) % 1440; return String(format: "%02d:%02d", v / 60, v % 60) }
    static func of(_ date: Date) -> String { hm(Int(((date.timeIntervalSince1970 + 9 * 3600) / 60).rounded(.down)) % 1440) }
    /// 'HH:MM' → 오전 2:00 · 없으면 하루 종일
    static func label(_ t: String?) -> String {
        guard let t, !t.isEmpty else { return "하루 종일" }
        let n = min(t), h = n / 60, h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h < 12 ? "오전" : "오후") \(h12):\(String(format: "%02d", n % 60))"
    }
}

enum CalDate {
    static let dow = ["일", "월", "화", "수", "목", "금", "토"]
    static let dowLong = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]

    // MARK: 음력

    struct Lunar: Equatable { let month: Int; let day: Int; let leap: Bool }
    private static let lock = NSLock()
    private static var lunarYears: [Int: [Lunar?]] = [:]
    private static var holidayYears: [Int: [CalDay: String]] = [:]

    /// 한국 음력(단기력)은 iOS 26 전의 Calendar 에 없고 중국 음력과 하루 어긋나는 해가 있다(2027 설날) — 웹과 같은 계산기(ICU)를 그대로 쓴다
    private static let engine: JSContext? = {
        let c = JSContext()
        c?.evaluateScript("""
        var F = null;
        ['dangi', 'chinese'].forEach(function (k) { if (F) return; try {
          var f = new Intl.DateTimeFormat('ko-KR-u-ca-' + k, { month: 'numeric', day: 'numeric', timeZone: 'UTC' });
          if (f.resolvedOptions().calendar === k) F = f; } catch (e) {} });
        function year(from, count) { if (!F) return '';
          var out = [];
          for (var i = 0; i < count; i++) { var m = '', d = '';
            F.formatToParts(new Date((from + i) * 86400000 + 43200000)).forEach(function (p) { if (p.type === 'month') m = p.value; if (p.type === 'day') d = p.value; });
            out.push((/윤|bis|leap/i.test(m) ? '-' : '') + m.replace(/\\D/g, '') + '.' + d.replace(/\\D/g, '')); }
          return out.join(','); }
        """)
        return c
    }()

    private static func lunarYear(_ y: Int) -> [Lunar?] {
        if let hit = lunarYears[y] { return hit }
        let first = CalDay(y, 1, 1), count = CalDay(y + 1, 1, 1) - first
        let text = engine?.objectForKeyedSubscript("year")?.call(withArguments: [first.n, count])?.toString() ?? ""
        let list: [Lunar?] = text.split(separator: ",").map { x in
            let leap = x.hasPrefix("-"), p = (leap ? x.dropFirst() : x).split(separator: ".").compactMap { Int($0) }
            guard p.count == 2, (1...12).contains(p[0]), (1...30).contains(p[1]) else { return nil }
            return Lunar(month: p[0], day: p[1], leap: leap)
        }
        let out = list.count == count ? list : Array(repeating: nil, count: count)
        lunarYears[y] = out
        return out
    }
    static func lunar(_ d: CalDay) -> Lunar? {
        lock.lock(); defer { lock.unlock() }
        let y = d.parts.y
        return lunarYear(y)[safe: d - CalDay(y, 1, 1)] ?? nil
    }
    /// '10.18' · 윤달은 '윤6.2'
    static func lunarLabel(_ d: CalDay) -> String? { lunar(d).map { "\($0.leap ? "윤" : "")\($0.month).\($0.day)" } }

    // MARK: 공휴일

    /// 대한민국 공휴일(그 해) — 고정 공휴일 + 음력 공휴일 + 대체공휴일. 임시공휴일 · 선거일은 넣지 않는다(지어내지 않음)
    static func holidays(_ y: Int) -> [CalDay: String] {
        lock.lock(); defer { lock.unlock() }
        if let hit = holidayYears[y] { return hit }
        struct H { let name: String; let sub: Bool; let sunOnly: Bool }
        var by: [CalDay: [H]] = [:]
        func add(_ d: CalDay?, _ name: String, _ sub: Bool, _ sunOnly: Bool = false) { if let d { by[d, default: []].append(H(name: name, sub: sub, sunOnly: sunOnly)) } }
        let year = lunarYear(y), jan1 = CalDay(y, 1, 1)
        func solar(_ m: Int, _ d: Int) -> CalDay? { year.firstIndex { $0 == Lunar(month: m, day: d, leap: false) }.map { jan1 + $0 } }
        add(CalDay(y, 1, 1), "신정", false)
        add(CalDay(y, 3, 1), "삼일절", y >= 2021)
        if y >= 2026 { add(CalDay(y, 5, 1), "노동절", true) }
        add(CalDay(y, 5, 5), "어린이날", y >= 2014)
        add(CalDay(y, 6, 6), "현충일", false)
        if y <= 2007 || y >= 2026 { add(CalDay(y, 7, 17), "제헌절", y >= 2026) }
        add(CalDay(y, 8, 15), "광복절", y >= 2021)
        add(CalDay(y, 10, 3), "개천절", y >= 2021)
        if y <= 1990 || y >= 2013 { add(CalDay(y, 10, 9), "한글날", y >= 2021) }
        add(CalDay(y, 12, 25), "성탄절", y >= 2023)
        if let s = solar(1, 1) { add(s - 1, "설날 연휴", y >= 2014, true); add(s, "설날", y >= 2014, true); add(s + 1, "설날 연휴", y >= 2014, true) }
        add(solar(4, 8), "부처님오신날", y >= 2023)
        if let c = solar(8, 15) { add(c - 1, "추석 연휴", y >= 2014, true); add(c, "추석", y >= 2014, true); add(c + 1, "추석 연휴", y >= 2014, true) }

        var out = by.mapValues { $0.map(\.name).joined(separator: " · ") }
        // 대체공휴일 — 토 · 일(설 · 추석은 일요일만)이나 다른 공휴일과 겹치면 그 다음 첫 평일로
        var subs: [CalDay] = []
        for d in by.keys.sorted() {
            let g = by[d]!, able = g.filter(\.sub)
            guard !able.isEmpty else { continue }
            let w = d.dow
            guard able.contains(where: { $0.sunOnly ? w == 0 : w == 0 || w == 6 }) || g.count >= 2 else { continue }
            var next = d + 1
            while next.dow == 0 || next.dow == 6 || out[next] != nil || subs.contains(next) { next = next + 1 }
            subs.append(next)
        }
        for s in subs { out[s] = "대체공휴일" }
        holidayYears[y] = out
        return out
    }
    static func holidays(from: CalDay, to: CalDay) -> [(day: CalDay, name: String)] {
        guard from <= to else { return [] }
        return (from.parts.y...to.parts.y).flatMap { holidays($0).filter { $0.key >= from && $0.key <= to }.map { (day: $0.key, name: $0.value) } }.sorted { $0.day < $1.day }
    }

    // MARK: 반복

    /// 반복 일정의 [from, to] 안 시작일들(여러 날 일정이면 앞으로 당겨 겹치는 것까지). 반복 없으면 원래 시작일 하나
    static func starts(_ start: CalDay, _ end: CalDay, _ rule: CalRepeat, from: CalDay, to: CalDay, cap: Int = 400) -> [CalDay] {
        let span = max(0, end - start)
        if rule == .none { return start <= to && end >= from ? [start] : [] }
        let lo = from - span, s = start.parts
        var out: [CalDay] = []
        for i in 0..<5000 where out.count < cap {
            let d: CalDay
            switch rule {
            case .none: return out
            case .daily: d = start + i
            case .weekly: d = start + i * 7
            case .monthly:
                let mo = CalMonth(s.y, s.m) + i
                if s.d > mo.count { if mo.first > to { return out }; continue }   // 31일 반복 → 없는 달은 건너뜀
                d = CalDay(mo.y, mo.m, s.d)
            case .yearly:
                if s.m == 2, s.d == 29, CalMonth(s.y + i, 2).count < 29 { continue }
                d = CalDay(s.y + i, s.m, s.d)
            }
            if d > to { break }
            if d >= lo { out.append(d) }
        }
        return out
    }
}

enum CalRepeat: String, CaseIterable, Identifiable {
    case none, daily, weekly, monthly, yearly
    var id: String { rawValue }
    var label: String { switch self { case .none: "반복 안 함"; case .daily: "매일"; case .weekly: "매주"; case .monthly: "매월"; case .yearly: "매년" } }
}
