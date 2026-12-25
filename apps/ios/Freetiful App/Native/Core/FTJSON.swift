import Foundation

/// 서버 응답을 느슨하게 읽는 값 — 웹처럼 필드가 없거나 타입이 조금 달라도 앱이 죽지 않게.
///   let j = try await FTAPI.get("/discovery/pros")
///   j.data.arr.map { $0.name.str }   ·   j["total"].i   ·   j.user.profileImageUrl.s
@dynamicMemberLookup
struct J: @unchecked Sendable {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }
    static let null = J(nil)

    static func parse(_ data: Data) -> J {
        guard !data.isEmpty else { return .null }
        if let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) { return J(value) }
        return .null
    }
    static func parse(_ text: String) -> J { parse(Data(text.utf8)) }

    subscript(dynamicMember key: String) -> J { self[key] }
    subscript(key: String) -> J { J((raw as? [String: Any])?[key]) }
    subscript(index: Int) -> J {
        guard let list = raw as? [Any], index >= 0, index < list.count else { return .null }
        return J(list[index])
    }

    var exists: Bool { raw != nil }
    /// 글자 — 숫자도 글자로. 빈 글자는 그대로 빈 글자
    var s: String? {
        switch raw {
        case let v as String: return v
        case let v as NSNumber: return CFGetTypeID(v) == CFBooleanGetTypeID() ? (v.boolValue ? "true" : "false") : v.stringValue
        default: return nil
        }
    }
    var str: String { s ?? "" }
    /// 빈 글자 · 공백뿐이면 nil
    var text: String? { s.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
    var d: Double? {
        switch raw {
        case let v as NSNumber: return v.doubleValue
        case let v as String: return Double(v.replacingOccurrences(of: ",", with: ""))
        default: return nil
        }
    }
    var i: Int? { d.flatMap { $0.isFinite && abs($0) < 9e15 ? Int($0) : nil } }
    var int: Int { i ?? 0 }
    var b: Bool? {
        switch raw {
        case let v as Bool: return v
        case let v as NSNumber: return v.boolValue
        case let v as String: return ["true", "1", "y", "yes"].contains(v.lowercased())
        default: return nil
        }
    }
    var bool: Bool { b ?? false }
    var arr: [J] { (raw as? [Any])?.map(J.init) ?? [] }
    var isArray: Bool { raw is [Any] }
    var isObject: Bool { raw is [String: Any] }
    var dict: [String: J] { (raw as? [String: Any])?.mapValues(J.init) ?? [:] }
    /// 글자 배열(빈 것은 뺌)
    var strings: [String] { arr.compactMap(\.text) }
    /// ISO8601 시각(밀리초 있든 없든) · 숫자면 밀리초
    var date: Date? {
        if let text = raw as? String { return FTDate.parse(text) }
        if let n = raw as? NSNumber { return Date(timeIntervalSince1970: n.doubleValue / 1000) }
        return nil
    }
    /// 목록 응답 — 배열 그대로 오거나 { data: [] } · { items: [] } 로 오거나
    var rows: [J] {
        if isArray { return arr }
        for key in ["data", "items", "rows", "results", "list"] where self[key].isArray { return self[key].arr }
        return []
    }

    /// 저장용 JSON 바이트(응답 속 "data" 칸은 그냥 j.data)
    var jsonData: Data? {
        guard let raw, JSONSerialization.isValidJSONObject(raw) else { return nil }
        return try? JSONSerialization.data(withJSONObject: raw)
    }
}

enum FTDate {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let lock = NSLock()
    private static var formatters: [String: DateFormatter] = [:]
    static let seoul = TimeZone(identifier: "Asia/Seoul") ?? .current
    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = seoul; c.locale = Locale(identifier: "ko_KR"); c.firstWeekday = 1; return c
    }()

    static func parse(_ text: String) -> Date? {
        lock.lock(); defer { lock.unlock() }
        if let d = iso.date(from: text) ?? isoPlain.date(from: text) { return d }
        if text.count == 10 { return formatter("yyyy-MM-dd").date(from: text) }
        return formatter("yyyy-MM-dd'T'HH:mm:ss").date(from: String(text.prefix(19)))
    }

    /// 한국 시각 · 한국어 표기. 예: "M월 d일 (E)" · "a h:mm"
    static func text(_ date: Date?, _ format: String) -> String {
        guard let date else { return "" }
        lock.lock(); defer { lock.unlock() }
        return formatter(format).string(from: date)
    }

    static func isoString(_ date: Date) -> String {
        lock.lock(); defer { lock.unlock() }
        return iso.string(from: date)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        if let f = formatters[format] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR"); f.timeZone = seoul; f.calendar = calendar; f.dateFormat = format
        formatters[format] = f
        return f
    }

    /// 방금 전 · n분 전 · n시간 전 · n일 전 · M월 d일 · yyyy년 M월 d일
    static func relative(_ date: Date?) -> String {
        guard let date else { return "" }
        let diff = max(0, Date().timeIntervalSince(date))
        if diff < 60 { return "방금 전" }
        if diff < 3600 { return "\(Int(diff / 60))분 전" }
        if diff < 86400 { return "\(Int(diff / 3600))시간 전" }
        if diff < 86400 * 7 { return "\(Int(diff / 86400))일 전" }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
        return text(date, sameYear ? "M월 d일" : "yyyy년 M월 d일")
    }
}

extension Int {
    /// 1,234,000
    var comma: String {
        let digits = String(magnitude)
        var out = ""
        for (offset, ch) in digits.reversed().enumerated() {
            if offset > 0 && offset % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return (self < 0 ? "-" : "") + String(out.reversed())
    }
    var won: String { comma + "원" }
}
