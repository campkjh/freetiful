import Foundation

/// 거래 카드 · 의뢰 정보에 쓰는 값 — 매칭 요청과 최근 견적에서 뽑는다
struct ChatDeal {
    let match: J, quote: J, raw: J

    init(match: J, quote: J) {
        self.match = match
        self.quote = quote
        raw = match.rawUserInput.isObject ? match.rawUserInput : .null
    }

    var exists: Bool { match.isObject || quote.isObject }
    var stage: String { ChatStage.title(quote: quote.status.text, matched: match.isObject) }
    var eventName: String { quote.title.text ?? raw.eventName.text ?? match.eventCategory["name"].text ?? "행사 사회" }
    var plan: String? { raw.planLabel.text ?? (raw.planKey.str == "wedding_part12" ? "1부 + 2부" : raw.planKey.str == "wedding_part1" ? "1부" : nil) }
    var amount: Int? { quote.amount.i }
    var time: String { Self.time(match.eventTime.text ?? quote.eventTime.text ?? raw.timeStart.text) }
    var place: String { match.eventLocation.text ?? quote.eventLocation.text ?? raw.location.text ?? "" }
    var phone: String { match.customerPhone.str.filter(\.isNumber) }

    /// 행사일 — UTC 자정으로 적힌 날짜라 UTC 로 읽는다
    var day: DateComponents? { Self.day(match.eventDate.text ?? quote.eventDate.text ?? raw["date"].text) }
    /// '26년 5월 12일 13:00'
    var schedule: String {
        guard let d = day, let y = d.year, let m = d.month, let n = d.day else { return "" }
        return "\(String(format: "%02d", y % 100))년 \(m)월 \(n)일\(time.isEmpty ? "" : " \(time)")"
    }

    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static func day(_ value: String?) -> DateComponents? {
        guard let value, let date = FTDate.parse(value) else { return nil }
        // 'YYYY-MM-DD' 만 온 값은 그대로 읽는다
        if value.count == 10 { let p = value.split(separator: "-").compactMap { Int($0) }; if p.count == 3 { return DateComponents(year: p[0], month: p[1], day: p[2]) } }
        return utc.dateComponents([.year, .month, .day, .weekday], from: date)
    }
    static func iso(_ value: String?) -> String? { day(value).flatMap { d in d.year.map { String(format: "%04d-%02d-%02d", $0, d.month ?? 1, d.day ?? 1) } } }

    /// 행사 시각은 적은 그대로의 벽시계 값이다(시간대로 옮기지 않는다)
    static func time(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "" }
        if value.range(of: #"^\d{1,2}:\d{2}"#, options: .regularExpression) != nil {
            let p = value.split(separator: ":")
            return "\(p[0].count < 2 ? "0" : "")\(p[0]):\(p[1].prefix(2))"
        }
        if let r = value.range(of: #"T\d{2}:\d{2}"#, options: .regularExpression) { return String(value[r].dropFirst()) }
        return ""
    }
}
