import Foundation

/// 시각 · 크기 글자(웹 room-logic · client 와 같은 꼴). 시각은 모두 한국 시각
enum OtFormat {
    /// '2026-12-25T03:04:05.123Z' — 글마다 읽는 값이라 손으로 푼다(다른 꼴이면 공용 읽기로)
    static func date(_ iso: String) -> Date? {
        let u = Array(iso.utf8)
        guard u.count >= 20, u[4] == 45, u[7] == 45, u[10] == 84, u[13] == 58, u[16] == 58, u.last == 90 else { return FTDate.parse(iso) }
        func n(_ from: Int, _ len: Int) -> Int? {
            var v = 0
            for i in from..<(from + len) { let c = Int(u[i]) - 48; guard c >= 0, c < 10 else { return nil }; v = v * 10 + c }
            return v
        }
        guard let y = n(0, 4), let mo = n(5, 2), let d = n(8, 2), let h = n(11, 2), let mi = n(14, 2), let s = n(17, 2) else { return FTDate.parse(iso) }
        var frac = 0.0
        if u[19] == 46 {
            var k = 0.1
            for i in 20..<(u.count - 1) { let c = Int(u[i]) - 48; guard c >= 0, c < 10 else { return FTDate.parse(iso) }; frac += Double(c) * k; k /= 10 }
        }
        // 1970 년부터 며칠째(그레고리력)
        let yy = mo <= 2 ? y - 1 : y, era = yy / 400, yoe = yy - era * 400
        let doy = (153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let days = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
        return Date(timeIntervalSince1970: Double(days * 86400 + h * 3600 + mi * 60 + s) + frac)
    }
    private static let kst: TimeInterval = 9 * 3600
    static func dayIndex(_ d: Date) -> Int { Int(((d.timeIntervalSince1970 + kst) / 86400).rounded(.down)) }
    static func minuteIndex(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 60).rounded(.down)) }
    /// 'YYYY-MM-DD'
    static func dayKey(_ d: Date) -> String { FTDate.text(d, "yyyy-MM-dd") }
    static func dayStart(_ index: Int) -> Date { Date(timeIntervalSince1970: Double(index) * 86400 - kst) }

    /// 오후 1:41
    static func clock(_ d: Date) -> String {
        let m = ((minuteIndex(d) + 540) % 1440 + 1440) % 1440, h = m / 60
        return "\(h < 12 ? "오전" : "오후") \(h % 12 == 0 ? 12 : h % 12):\(m % 60 < 10 ? "0" : "")\(m % 60)"
    }
    /// 2026년 11월 15일 일요일
    static func dayLabel(_ d: Date) -> String { FTDate.text(d, "yyyy년 M월 d일 EEEE") }
    static func dayLabel(_ ymd: String) -> String { FTDate.parse(ymd).map { dayLabel($0) } ?? ymd }
    /// 11월 8일
    static func monthDay(_ d: Date) -> String { FTDate.text(d, "M월 d일") }
    /// 11월 8일 오후 1:41
    static func stamp(_ d: Date) -> String { monthDay(d) + " " + clock(d) }
    /// 2026. 11. 16. 월요일  오전 2:00
    static func schedule(_ d: Date) -> String { FTDate.text(d, "yyyy. M. d. EEEE") + "  " + clock(d) }
    /// 목록 — 오늘은 시각, 어제, 올해는 월일, 그 전은 연월일
    static func listTime(_ d: Date, now: Date = Date()) -> String {
        let day = dayIndex(d), today = dayIndex(now)
        if day == today { return clock(d) }
        if day == today - 1 { return "어제" }
        return FTDate.text(d, "yyyy") == FTDate.text(now, "yyyy") ? monthDay(d) : FTDate.text(d, "yyyy. M. d.")
    }

    /// 말풍선 · 목록의 파일 크기 — B · KB(소수 없음) · MB(한 자리)
    static func fileSize(_ n: Int) -> String {
        if n < 1024 { return "\(n)B" }
        if n < 1024 * 1024 { return "\(Int((Double(n) / 1024).rounded()))KB" }
        return String(format: "%.1fMB", Double(n) / 1024 / 1024)
    }
    /// 방 설정의 데이터 크기 — MB 둘째 자리
    static func bytes(_ n: Int) -> String {
        if n < 1024 { return "\(n)B" }
        if n < 1024 * 1024 { return String(format: "%.1fKB", Double(n) / 1024) }
        return String(format: "%.2fMB", Double(n) / 1024 / 1024)
    }
    /// 0:59 · 12:34 · 1:02:05
    static func duration(_ sec: Double?) -> String {
        guard let sec, sec.isFinite, sec >= 0 else { return "" }
        let s = Int(sec.rounded()), h = s / 3600, m = s % 3600 / 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }
}

/// 글에서 찾아내는 것 — 링크 · 이모지만 있는 글 · 워크스페이스 바로가기
enum OtText {
    private static let linkRx = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9_])https?://[^\\s<>\"'`]+[^\\s<>\"'`.,!?)\\]}]", options: .caseInsensitive)
    static func linkRanges(_ text: String) -> [NSRange] {
        guard text.contains("://") else { return [] }
        return linkRx.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
    }
    static func links(_ text: String) -> [String] {
        var out: [String] = []
        for r in linkRanges(text) { let s = (text as NSString).substring(with: r); if !out.contains(s) { out.append(s) } }
        return Array(out.prefix(10))
    }
    /// 카드로 만들 첫 링크 — 사내 이름 · 사설 주소 · 이상한 포트는 가지 않는다(서버가 한 번 더 본다)
    static func previewLink(_ text: String) -> String? {
        links(text).first { raw in
            guard raw.count <= 2000, let u = URLComponents(string: raw), u.user == nil, u.password == nil, u.port == nil || u.port == 80 || u.port == 443,
                  let host = u.host?.lowercased(), host.contains("."), !host.hasSuffix(".") else { return false }
            return host.range(of: "(^|\\.)(localhost|local|internal|intranet|lan|home|corp|localdomain|home\\.arpa)$|^(0|10|127|22[4-9]|2[345]\\d)\\.\\d+\\.|^(192\\.168|169\\.254|172\\.(1[6-9]|2\\d|3[01])|100\\.(6[4-9]|[7-9]\\d|1[01]\\d|12[0-7]))\\.", options: .regularExpression) == nil
        }
    }

    /// 이모지만 1~3개(띄어쓰기는 괜찮음)면 그 수, 아니면 0 — 크게 그린다
    static func emojiOnly(_ text: String) -> Int {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.utf16.count <= 40 else { return 0 }
        var n = 0
        for c in s where !c.isWhitespace {
            guard isEmoji(c) else { return 0 }
            n += 1
        }
        return n <= 3 ? n : 0
    }
    static func isEmoji(_ c: Character) -> Bool {
        let list = c.unicodeScalars
        guard let first = list.first else { return false }
        if first.value < 0x80 { return list.contains { $0.value == 0x20E3 } }
        return first.properties.isEmoji
    }

    /// 워크스페이스 알림 글 — 주소 줄은 숨기고 [바로가기] 단추로 그린다
    struct WsLink: Hashable {
        /// 주소 줄을 뺀 글 · 그 첫 줄 · 나머지(경로) · 앱 안 주소
        var text: String, head: String, rest: String, path: String
    }
    private static let wsRx = try! NSRegularExpression(pattern: "https?://[^\\s/]+/chat\\?office=workspace&[^\\s]+")
    static func workspace(_ body: String) -> WsLink? {
        guard body.contains("/chat?office=workspace&") else { return nil }
        let ns = body as NSString
        guard let hit = wsRx.firstMatch(in: body, range: NSRange(location: 0, length: ns.length)),
              let parts = URLComponents(string: ns.substring(with: hit.range)) else { return nil }
        let path = parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        var text = wsRx.stringByReplacingMatches(in: body, range: NSRange(location: 0, length: ns.length), withTemplate: "")
        text = text.replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        let cut = text.firstIndex(of: "\n")
        return WsLink(text: text, head: cut.map { String(text[..<$0]) } ?? text,
                      rest: cut.map { String(text[text.index(after: $0)...]).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "", path: path)
    }
}

/// 태그(@이름 · @전체) — 웹 mentions.ts 와 같은 규칙
enum OtMention {
    static let all = "전체"
    /// '전체'는 나까지 세 명부터
    static let allMinimum = 3

    private static let tailRx = try! NSRegularExpression(pattern: "^(?:여러분|님들|분들|에게|한테|님|께|은|는|이|가|을|를|도|만|에|의|요){0,2}(?:$|[^\\p{L}\\p{N}_])")
    /// 그 자리의 '@전체'가 태그인가 — '@전체에게'는 맞고 '@전체회의'는 아니다
    static func isAll(_ s: NSString, at i: Int) -> Bool {
        let tag = "@" + all as NSString
        guard i + tag.length <= s.length, s.substring(with: NSRange(location: i, length: tag.length)) == tag as String else { return false }
        if i > 0, !"  \n\t([{（「『\"'“‘".contains(s.substring(with: NSRange(location: i - 1, length: 1))) { return false }
        let from = i + tag.length
        let rest = s.substring(with: NSRange(location: from, length: min(8, s.length - from)))
        return tailRx.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) != nil
    }
    private static func eachAt(_ s: NSString, _ work: (Int) -> Void) {
        var from = 0
        while from < s.length {
            let r = s.range(of: "@", range: NSRange(location: from, length: s.length - from))
            guard r.location != NSNotFound else { return }
            work(r.location)
            from = r.location + 1
        }
    }
    static func hasAll(_ text: String) -> Bool {
        var hit = false
        let s = text as NSString
        eachAt(s) { if isAll(s, at: $0) { hit = true } }
        return hit
    }
    /// 글에서 태그로 칠할 자리 — 그 자리에서 가장 긴 이름 하나
    static func ranges(_ text: String, names: [String]) -> [NSRange] {
        guard !names.isEmpty, text.contains("@") else { return [] }
        let s = text as NSString, list = names.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.sorted { $0.utf16.count > $1.utf16.count }
        var out: [NSRange] = []
        eachAt(s) { i in
            for n in list {
                let r = NSRange(location: i + 1, length: (n as NSString).length)
                guard NSMaxRange(r) <= s.length, s.substring(with: r) == n, n != all || isAll(s, at: i) else { continue }
                out.append(NSRange(location: i, length: r.length + 1))
                return
            }
        }
        return out
    }
    /// 보낼 때 같이 싣는 칸 — 펼치기(@전체)는 서버가 한다. 1:1 에는 태그가 없다
    static func fields(_ text: String, others: [OtMember], memberCount: Int?, isDm: Bool) -> [String: Any] {
        guard !isDm else { return ["mentions": [String]()] }
        let s = text as NSString, list = others.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }.sorted { $0.name.utf16.count > $1.name.utf16.count }
        var ids: [String] = []
        eachAt(s) { i in
            for m in list {
                let r = NSRange(location: i + 1, length: (m.name as NSString).length)
                guard NSMaxRange(r) <= s.length, s.substring(with: r) == m.name else { continue }
                if !ids.contains(m.id) { ids.append(m.id) }
                return
            }
        }
        var out: [String: Any] = ["mentions": ids]
        if (memberCount ?? allMinimum) >= allMinimum, hasAll(text) { out["mention_all"] = true }
        return out
    }

    private static let queryRx = try! NSRegularExpression(pattern: "(^|\\s)@([^\\s@]{0,20})$")
    /// 글 끝에 치고 있는 '@글자' — 없으면 nil
    static func query(_ text: String) -> String? {
        let tail = String(text.suffix(24)), ns = tail as NSString
        guard let m = queryRx.firstMatch(in: tail, range: NSRange(location: 0, length: ns.length)) else { return nil }
        // 잘라 본 앞이 빈칸이 아니면 글 처음으로 잘못 볼 수 있다
        if m.range(at: 1).length == 0, m.range.location == 0, tail.count < text.count { return nil }
        return ns.substring(with: m.range(at: 2))
    }
    enum Pick: Identifiable, Hashable {
        case everyone(Int), member(OtMember)
        var id: String { switch self { case .everyone: "all"; case .member(let m): m.id } }
        var name: String { switch self { case .everyone: OtMention.all; case .member(let m): m.name } }
    }
    static func candidates(_ others: [OtMember], query: String, memberCount: Int) -> [Pick] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var out: [Pick] = []
        if memberCount >= allMinimum, !others.isEmpty, q.isEmpty || [all, "all", "모두"].contains(where: { $0.hasPrefix(q) }) { out.append(.everyone(others.count)) }
        for m in others where out.count < 6 && (q.isEmpty || m.name.lowercased().contains(q) || m.login.lowercased().contains(q)) { out.append(.member(m)) }
        return out
    }
    /// 고른 이름 넣기 — 치던 '@글자'를 바꾸거나 글 끝에 덧붙이고 빈칸 하나
    static func insert(_ text: String, name: String, replacing: Bool) -> String {
        let base = replacing ? text.replacingOccurrences(of: "@([^\\s@]{0,20})$", with: "", options: .regularExpression)
            : text.isEmpty ? "" : text.replacingOccurrences(of: "\\s*$", with: "", options: .regularExpression) + " "
        return base + "@\(name) "
    }
    /// 나를 부른 글인가(@전체 포함 — 서버가 펼쳐 준다)
    static func calls(_ m: OtMessage, me: String) -> Bool { !m.deleted && m.senderId != me && m.mentions.contains(me) }
}

/// 목록 한 줄 — 날짜 알약 또는 글
enum OtRow: Hashable {
    case day(Int)
    case message(OtMessage, head: Bool, tail: Bool)
    var key: String {
        switch self {
        case .day(let d): "d-\(d)"
        case .message(let m, _, _): m.key
        }
    }
    /// 카톡 묶음 — head(얼굴 · 이름) = 사람이나 분이 바뀐 줄, tail(시각) = 다음 줄과 다른 줄. 이슈 카드가 달린 글에서 끊는다
    static func group(_ list: [OtMessage], breakAfter: (OtMessage) -> Bool) -> [OtRow] {
        var out: [OtRow] = []
        out.reserveCapacity(list.count + 8)
        var lastDay: Int?
        for (i, m) in list.enumerated() {
            let day = OtFormat.dayIndex(m.at), minute = OtFormat.minuteIndex(m.at)
            if day != lastDay { out.append(.day(day)); lastDay = day }
            let prev = i > 0 ? list[i - 1] : nil, next = i + 1 < list.count ? list[i + 1] : nil
            let head = prev.map { breakAfter($0) || $0.senderId != m.senderId || OtFormat.minuteIndex($0.at) != minute } ?? true
            let tail = next.map { breakAfter(m) || $0.senderId != m.senderId || OtFormat.minuteIndex($0.at) != minute } ?? true
            out.append(.message(m, head: head, tail: tail))
        }
        return out
    }
}

/// 공감 넣고 빼기 — 한 사람은 글마다 하나(같은 것을 다시 누르면 빠지고, 다른 것을 누르면 바뀐다)
enum OtReact {
    static func toggle(_ cur: [OtReaction], _ emoji: String, _ me: String) -> [OtReaction] {
        let had = cur.contains { $0.emoji == emoji && $0.ids.contains(me) }
        var out = cur.compactMap { r -> OtReaction? in
            let rest = r.ids.filter { $0 != me }
            return rest.isEmpty ? nil : OtReaction(emoji: r.emoji, ids: rest)
        }
        if !had {
            if let i = out.firstIndex(where: { $0.emoji == emoji }) { out[i].ids.append(me) } else { out.append(OtReaction(emoji: emoji, ids: [me])) }
        }
        return out.enumerated().sorted { $0.element.ids.count != $1.element.ids.count ? $0.element.ids.count > $1.element.ids.count : $0.offset < $1.offset }.map(\.element)
    }
}
