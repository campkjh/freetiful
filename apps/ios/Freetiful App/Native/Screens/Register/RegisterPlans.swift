import Foundation

/// 예식 상품 묶음 — 웹 lib/wedding-plans.ts 와 같은 규칙.
/// 가격 칸은 화면에 없지만, 웹처럼 저장할 때마다 services 를 같이 보내야 서버가 옛 값을 지킨다
enum RegisterPlans {
    struct Option: Equatable { var name: String, price: Int }
    /// 서버에서 읽어 둔 상품 — 그대로 다시 보낸다
    struct Picked: Equatable {
        var keys = ["wedding_part1"]
        var prices: [String: Int] = [:]
        var options: [String: [Option]] = [:]
    }
    private static let plans: [(key: String, label: String, desc: String)] = [
        ("wedding_part1", "1부 예식", "본식 1부 진행"), ("wedding_part12", "1+2부 예식", "본식 1부 + 2부 진행"),
    ]

    /// 상품 이름 → 묶음 이름(옛 이름도 알아본다)
    private static func key(_ value: String) -> String {
        let k = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["wedding_part12", "wedding-part12", "part12", "superior", "enterprise"].contains(k) || ["1+2", "1＋2", "2부", "피로연"].contains(where: k.contains) { return "wedding_part12" }
        if ["wedding_part1", "wedding-part1", "part1", "premium"].contains(k) || ["1부", "본식"].contains(where: k.contains) { return "wedding_part1" }
        return k
    }

    static func read(_ rows: [J]) -> Picked {
        var out = Picked()
        var keys: [String] = []
        for row in rows {
            guard let title = row.title.text else { continue }
            let k = key(title)
            guard plans.contains(where: { $0.key == k }) else { continue }
            if !keys.contains(k) { keys.append(k) }
            if let price = row.basePrice.raw as? NSNumber, price.doubleValue >= 0 { out.prices[k] = Int(price.doubleValue) }
            let options = options(row.description.str)
            if !options.isEmpty { out.options[k] = options }
        }
        if !keys.isEmpty { out.keys = keys }
        return out
    }

    /// '추가옵션: 이름(+100,000원), 이름2' → 옵션들. 가격 속 쉼표에서는 나누지 않는다
    private static func options(_ text: String) -> [Option] {
        guard let mark = text.range(of: "추가옵션:") else { return [] }
        let rest = String(text[mark.upperBound...]).replacingOccurrences(of: ",(?![0-9]{3})", with: "\u{1}", options: .regularExpression)
        return rest.components(separatedBy: "\u{1}").compactMap { part in
            let name = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            guard let tail = name.range(of: "\\(\\+[0-9,]+원\\)$", options: .regularExpression), tail.lowerBound > name.startIndex else { return Option(name: name, price: 0) }
            return Option(name: name[..<tail.lowerBound].trimmingCharacters(in: .whitespaces), price: Int(name[tail].filter(\.isNumber)) ?? 0)
        }
    }

    static func payload(_ picked: Picked = Picked()) -> [[String: Any]] {
        picked.keys.compactMap { k in
            guard let plan = plans.first(where: { $0.key == k }) else { return nil }
            let options = (picked.options[k] ?? []).map { $0.price > 0 ? "\($0.name)(+\($0.price.comma)원)" : $0.name }.joined(separator: ", ")
            return ["title": plan.label, "description": options.isEmpty ? plan.desc : "\(plan.desc) · 추가옵션: \(options)", "basePrice": picked.prices[k] ?? 0]
        }
    }
}
