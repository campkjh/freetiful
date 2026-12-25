import Foundation

/// 제휴 업체 상세 정보 — 소개 글 안의 숨은 표시(<!--freetiful-hall-info:…-->)로 들어온다. 웹 lib/business-hall-info
struct PartnerHallInfo {
    struct Hall { var name = "", floor = "", style = "", capacity = "", meal = "", rental = "", flower = "", drink = ""; var images: [String] = [] }
    struct Row: Hashable { var label: String; var value: String }
    struct Section: Hashable { var title: String; var text: String }
    var rows: [Row] = []
    /// 긴 글 칸(상품 안내 등)
    var sections: [Section] = []
    var hallType = "", menu = "", mealPrice = "", guarantee = "", parking = ""
    var halls: [Hall] = []

    init() {}
    init?(html: String) {
        guard let code = html.ftHit("<!--freetiful-hall-info:([A-Za-z0-9+/=]+)-->")?[1], let data = Data(base64Encoded: code) else { return nil }
        let j = J.parse(data)
        guard j.isObject else { return nil }
        func s(_ v: J) -> String { v.str }
        rows = j["rows"].arr.map { Row(label: Self.tidy(s($0["label"])), value: Self.tidy(s($0["value"]))) }.filter { !$0.label.isEmpty && !$0.value.isEmpty }
        sections = j["sections"].arr.map { Section(title: Self.tidy(s($0["title"])), text: s($0["text"]).trimmingCharacters(in: .whitespacesAndNewlines)) }.filter { !$0.title.isEmpty && !$0.text.isEmpty }
        hallType = Self.tidy(s(j["hallType"])); menu = Self.tidy(s(j["menu"])); mealPrice = Self.tidy(s(j["mealPrice"]))
        guarantee = Self.tidy(s(j["guarantee"])); parking = Self.tidy(s(j["parking"]))
        halls = j["halls"].arr.map { h in
            Hall(name: Self.tidy(s(h["name"])), floor: Self.tidy(s(h["floor"])), style: Self.tidy(s(h["style"])), capacity: Self.tidy(s(h["capacity"])), meal: Self.tidy(s(h["meal"])),
                 rental: Self.tidy(s(h["rental"])), flower: Self.tidy(s(h["flower"])), drink: Self.tidy(s(h["drink"])), images: h["images"].strings)
        }
        .filter { !($0.name.isEmpty && $0.meal.isEmpty && $0.capacity.isEmpty) }
    }

    static func tidy(_ s: String) -> String { s.replacing(#/\s+/#, with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
    static func number(_ s: String) -> Int { Int(s.filter(\.isNumber)) ?? 0 }

    // MARK: 읽기 좋게

    /// '최소 보증 인원 250명, 최대 수용 인원 700명' → '최소 250명 · 최대 700명'
    static func guarantee(_ s: String) -> String { tidy(s).ftSwap("최소\\s*보증\\s*인원\\s*", "최소 ").ftSwap(",\\s*최대\\s*수용\\s*인원\\s*", " · 최대 ") }
    /// '웨딩홀 컨벤션 분리/70분' → '웨딩홀 컨벤션 · 분리예식 · 70분 간격'
    static func style(_ s: String) -> String {
        let t = tidy(s)
        guard let m = t.ftHit("\\s*((?:동시|분리)(?:,\\s*(?:동시|분리))?)/(\\d+)분$") else { return t }
        return t.replacingOccurrences(of: m[0], with: " · \(m[1].ftSwap(",\\s*", "·"))예식 · \(m[2])분 간격")
    }
    /// '최소 250명 착석 170명 최대 700명' → '최소 250명 · 착석 170명 · 최대 700명'
    static func capacity(_ s: String) -> String { tidy(s).ftSwap("명\\s+(?=\\S)", "명 · ", all: true) }
    /// '대관료 있음 7,500,000원 연출료 (필수)' → '대관료 7,500,000원 · 연출료 필수'
    static func rental(_ s: String) -> String {
        tidy(s).ftSwap("대관료\\s*있음\\s*", "대관료 ").ftSwap("연출료\\s*있음\\s*", "연출료 ").ftSwap("\\s+연출료", " · 연출료").ftSwap("\\s*\\(필수\\)", " 필수", all: true)
    }
    static func flower(_ s: String) -> String { tidy(s).ftSwap("\\s*\\(필수\\)\\s*", " 필수 · ", all: true).ftSwap(" · $", "") }
    /// 숫자만이면 '대'를 붙이고, 깨진 '(0원 / 분)' 은 버리고, 0대는 빈 값. '2500대 / 무료3시간' → '2,500대 · 무료 3시간'
    static func parking(_ s: String) -> String {
        let v = tidy(s).ftSwap("\\(\\s*0원\\s*/\\s*분\\s*\\)", "", all: true).trimmingCharacters(in: .whitespaces)
        if v.ftHit("^\\d[\\d,]*\\s*대?$") != nil { let n = number(v); return n > 0 ? "\(n.comma)대" : "" }
        var out = v
        if let m = v.ftHit("(\\d{4,})대") { out = out.ftSwap("(\\d{4,})대", "\(number(m[1]).comma)대") }
        return out.ftSwap("\\s*/\\s*", " · ", all: true).ftSwap("(무료|유료)(\\d)", "$1 $2")
    }
    /// 식대 글 → 값 · 이름. '양식 코스 A 150,000원 ~ 185,000원' 은 범위째로, '0원 ~ 250,000원' 은 '~250,000원', '0원'뿐이면 없음
    static func price(_ s: String) -> (price: String, label: String) {
        let t = tidy(s)
        var price = "", rest = t
        if let m = t.ftHit("([\\d,]+)\\s*원?\\s*~\\s*([\\d,]+)\\s*원") {
            let lo = number(m[1]), hi = number(m[2])
            price = hi > 0 ? (lo > 0 ? "\(m[1])~\(m[2])원" : "~\(m[2])원") : ""
            rest = t.ftCut(m[0])
        } else if let m = t.ftHit("([\\d,]+)\\s*원") {
            price = number(m[1]) > 0 ? "\(m[1])원" : ""
            rest = t.ftCut(m[0])
        }
        return (price, tidy(rest.ftSwap("\\s*[/※].*$", "")))
    }
    /// '130,000원' → '13만원' · '77,000~132,000원' → '7.7~13.2만원'
    static func shortWon(_ price: String) -> String {
        let t = price.replacing(#/\s+/#, with: "")
        let nums = t.matches(of: #/\d[\d,]*/#).map { number(String($0.output)) }
        func man(_ n: Int) -> String { let v = n / 1000; return v % 10 == 0 ? "\(v / 10)" : "\(v / 10).\(v % 10)" }
        if nums.count >= 2, nums[1] > 0 {
            if nums[0] <= 0 { return nums[1] >= 10000 ? "~\(man(nums[1]))만원" : "" }
            return nums[0] >= 10000 ? "\(man(nums[0]))~\(man(nums[1]))만원" : ""
        }
        guard let n = nums.first, n > 0 else { return "" }
        if t.hasPrefix("~") { return n >= 10000 ? "~\(man(n))만원" : "" }
        return n >= 10000 ? "\(man(n))만원" : "\(n.comma)원"
    }
}

extension String {
    /// 정규식 바꾸기(첫 번째만 · all 이면 모두)
    func ftSwap(_ pattern: String, _ to: String, all: Bool = false) -> String {
        if all { return replacingOccurrences(of: pattern, with: to, options: .regularExpression) }
        guard let r = range(of: pattern, options: .regularExpression) else { return self }
        return replacingOccurrences(of: pattern, with: to, options: .regularExpression, range: r)
    }
    /// 처음 나온 이 글자를 빈칸 하나로
    fileprivate func ftCut(_ part: String) -> String { range(of: part).map { replacingCharacters(in: $0, with: " ") } ?? self }
}
