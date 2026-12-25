import Foundation

/// 업체 상세 랜딩에 쓰는 글자 — 업체 데이터로만 만든다(없는 말은 지어내지 않는다). 웹 partner-landing/partner-facts
struct PartnerFacts: Equatable {
    struct Fact: Identifiable, Hashable { let id: String; let label: String; let value: String }
    struct Hall: Identifiable, Hashable {
        let id: Int
        let name: String
        /// 자리표시 이름('홀 2')이 아닌 진짜 이름인가
        let named: Bool
        let floor: String, price: String, priceLabel: String
        let rows: [PartnerHallInfo.Row]
        let images: [String]
    }
    struct Faq: Identifiable, Hashable { var id: String { q }; let q: String; let a: String }

    let name: String
    let category: String
    /// 문장에 넣는 업체 명사(드레스 → 드레스샵)
    let kind: String
    let isHall: Bool
    let region: String
    let photoCount: Int
    var facts: [Fact] = []
    var halls: [Hall] = []
    var sections: [PartnerHallInfo.Section] = []
    /// 'AI 분석' 동그라미 칩(앞 넷 = 체크, 다음 넷 = 회색)
    var keywords: [String] = []
    var summary = ""
    var marquee: [String] = []
    var faqs: [Faq] = []

    /// 괄호 설명을 뺀 이름 — 제목처럼 좁은 자리에 쓴다
    var short: String {
        let s = PartnerHallInfo.tidy(name.ftSwap("\\s*[(\\[][^)\\]]*[)\\]]\\s*", " ", all: true))
        return s.isEmpty ? name.trimmingCharacters(in: .whitespaces) : s
    }

    private static let subjective: Set<String> = ["접근성좋은", "프리미엄홀", "경건한예식", "프리미엄케어", "대형예식", "인기"]
    private static let hallTags: Set<String> = ["호텔웨딩", "컨벤션홀", "채플웨딩", "야외예식", "하우스웨딩"]
    private static let kinds = ["웨딩홀": "웨딩홀", "스튜디오": "스튜디오", "드레스": "드레스샵", "피부과": "피부과", "헤어": "헤어샵", "메이크업": "메이크업샵", "가전": "가전 매장", "스냅": "스냅 업체",
                                "DVD": "영상 업체", "한복": "한복집", "성형외과": "성형외과", "보석": "예물샵", "답례품": "답례품 업체", "자동차": "웨딩카 업체", "신혼여행": "여행사", "가구": "가구점"]

    init(name: String, category: String, categoryNames: [String], type: String, address: String, hasPlace place: Bool, tags rawTags: [String], extraTags rawExtra: [String], images: [String], info given: PartnerHallInfo?) {
        typealias H = PartnerHallInfo
        let info = given ?? H()
        self.name = name; self.category = category
        let region = Self.region(address), hasPlace = place && !address.isEmpty
        self.region = region
        photoCount = images.count
        isHall = categoryNames.contains("웨딩홀") || !info.halls.isEmpty
        let suit = type.ftHit("예복|턱시도|테일러|양복") != nil
        kind = suit ? "예복샵" : categoryNames.contains("헤어") && categoryNames.contains("메이크업") ? "헤어·메이크업샵" : Self.kinds[category] ?? "웨딩 파트너"

        let meal = H.price(info.mealPrice)
        let mealPrice = !meal.price.isEmpty ? (meal.label.isEmpty ? meal.price : "\(meal.label) \(meal.price)") : info.mealPrice.contains(where: \.isNumber) ? "" : info.mealPrice
        let guarantee = H.guarantee(info.guarantee), parking = H.parking(info.parking)
        func objective(_ list: [String]) -> [String] {
            // 식대 값이 있으면 '식대 10만원이상' 같은 태그는 서로 어긋나므로 뺀다
            list.map { H.tidy($0).ftSwap("^#+", "") }.filter { !$0.isEmpty && !Self.subjective.contains($0) && !(!mealPrice.isEmpty && $0.hasPrefix("식대")) }
        }
        let tags = objective(rawTags), hall = isHall
        let extra = objective(rawExtra).filter { hall || !Self.hallTags.contains($0) }

        halls = info.halls.enumerated().map { i, h in
            let p = H.price(h.meal)
            let rows = [("예식", H.style(h.style)), ("수용 인원", H.capacity(h.capacity)), ("대관료", H.rental(h.rental)), ("꽃장식", H.flower(h.flower)), ("주류", h.drink)]
                // '대관료 대관료 13,000,000원' — 값이 이름으로 시작하면 이름을 뗀다
                .map { H.Row(label: $0.0, value: $0.1.hasPrefix($0.0) ? $0.1.dropFirst($0.0.count).trimmingCharacters(in: .whitespaces) : $0.1) }.filter { !$0.value.isEmpty }
            return Hall(id: i, name: h.name.isEmpty ? "홀 \(i + 1)" : h.name, named: !h.name.isEmpty && h.name.ftHit("^홀\\s*\\d+$") == nil, floor: h.floor,
                        price: p.price.isEmpty ? (h.meal.contains(where: \.isNumber) ? "" : h.meal) : p.price, priceLabel: p.price.isEmpty || p.label.isEmpty ? "식대" : p.label,
                        rows: rows, images: h.images.filter(images.contains))
        }
        sections = info.sections

        func add(_ id: String, _ label: String, _ value: String) { if !value.isEmpty { facts.append(Fact(id: id, label: label, value: value)) } }
        add("category", "분야", suit ? "예복" : categoryNames.isEmpty ? category : categoryNames.joined(separator: " · "))
        add("region", hasPlace ? "지역" : "활동 지역", region)
        add("meal", "식대", mealPrice)
        add("menu", "메뉴", info.menu)
        add("hallType", "홀 타입", info.hallType)
        add("guarantee", "보증 인원", guarantee)
        add("halls", "홀", halls.isEmpty ? "" : "\(halls.count)개 홀")
        add("parking", "주차", parking)
        for (i, r) in info.rows.enumerated() { add("row-\(i)", r.label, r.value) }

        // 칩 — 숫자로 말하는 것(식대 · 인원 · 홀 · 예식 방식) 먼저, 그다음 태그 · 지역. 12자 넘는 말은 뺀다
        let least = info.guarantee.ftHit("최소[^\\d]*(\\d[\\d,]*)\\s*명").map { H.number($0[1]) } ?? 0
        let most = info.guarantee.ftHit("최대[^\\d]*(\\d[\\d,]*)\\s*명").map { H.number($0[1]) } ?? 0
        let won = H.shortWon(meal.price)
        let style = info.halls.lazy.compactMap { $0.style.ftHit("((?:동시|분리)(?:,\\s*(?:동시|분리))?)/(\\d+)분") }.first.map { "\($0[1].ftSwap(",\\s*", "·"))예식 · \($0[2])분" } ?? ""
        let regionWord = region.split(separator: " ").last.map(String.init) ?? ""
        let pool = [won.isEmpty ? "" : "식대 \(won)", most > 0 ? "최대 \(most.comma)명" : least > 0 ? "보증 \(least.comma)명" : "", halls.count > 1 ? "홀 \(halls.count)개" : "", style, info.menu.utf16.count <= 8 ? info.menu : ""]
            + tags + extra + [suit ? "예복" : category, hasPlace && regionWord != category ? regionWord : "", images.count >= 5 ? "사진 \(images.count)장" : ""]
        for raw in pool {
            let t = H.tidy(raw).ftSwap("^#+", "")
            // '분리예식' 과 '분리예식 · 90분' 처럼 한쪽이 다른 쪽을 품으면 앞의 것만
            if t.isEmpty || t.utf16.count > 12 || keywords.contains(where: { $0.contains(t) || t.contains($0) }) { continue }
            keywords.append(t)
            if keywords.count >= 8 { break }
        }

        // 요약 — 데이터에서 나온 사실 문장만
        let named = halls.filter(\.named)
        var parts = ["\(Self.josa(name, .은는)) \(region.isEmpty ? "" : region + (hasPlace ? "에 있는 " : "에서 활동하는 "))\(Self.josa(kind, .이에요예요))."]
        if !mealPrice.isEmpty || !guarantee.isEmpty {
            let bits = [mealPrice.isEmpty ? "" : "식대는 \(info.menu.isEmpty ? "" : info.menu + " ")\(mealPrice)", guarantee.isEmpty ? "" : "보증 인원은 \(guarantee)"].filter { !$0.isEmpty }
            parts.append(Self.josa(bits.joined(separator: ", "), .이에요예요) + ".")
        }
        if halls.count == 1, let h = halls.first {
            parts.append(h.named ? (h.name.contains("단독") ? "단독홀로 예식해요." : "홀은 \(h.name)\(h.floor.isEmpty ? "" : "(\(h.floor))") 한 곳이에요.") : "홀은 한 곳이에요.")
        } else if halls.count > 1 {
            let shown = named.prefix(3).map(\.name), rest = halls.count - shown.count
            parts.append(shown.isEmpty ? "홀 \(halls.count)곳 중에서 고를 수 있어요." : "홀은 \(shown.joined(separator: " · "))\(rest > 0 ? " 외 \(rest)곳" : "") 중에서 고를 수 있어요.")
        }
        if parts.count < 3, images.count > 1 { parts.append("사진 \(images.count)장으로 먼저 둘러볼 수 있어요.") }
        summary = parts.joined(separator: " ")

        for t in (tags + extra + keywords).map({ H.tidy($0).ftSwap("^#+", "") }) where !t.isEmpty && t.utf16.count <= 14 && !marquee.contains(t) { marquee.append(t) }

        let note = !halls.isEmpty || !mealPrice.isEmpty ? "웨딩홀 사정에 따라 메뉴와 가격이 바뀔 수 있어요" : "업체 사정에 따라 상품 구성과 가격이 바뀔 수 있어요"
        func ask(_ q: String, _ a: String) { faqs.append(Faq(q: q, a: a)) }
        if !mealPrice.isEmpty { ask("식대는 얼마인가요?", "\(!info.menu.isEmpty && !mealPrice.contains(info.menu) ? info.menu + " " : "")\(mealPrice) 기준이에요. \(note).") }
        if !guarantee.isEmpty { ask("보증 인원은 몇 명인가요?", "\(Self.josa(guarantee, .이에요예요)).\(halls.count > 1 ? " 홀마다 수용 인원이 달라 홀 안내에서 홀별로 확인할 수 있어요." : "")") }
        if halls.count > 1 {
            let list = named.map { $0.floor.isEmpty ? $0.name : "\($0.name)(\($0.floor))" }.joined(separator: ", ")
            ask("홀은 몇 개인가요?", "\(halls.count)개 홀이 있어요\(named.isEmpty ? "" : " — \(list)\(halls.count > named.count ? " 외 \(halls.count - named.count)곳" : "")").")
        }
        if !parking.isEmpty { ask("주차할 수 있나요?", "주차는 \(parking) 기준으로 안내돼 있어요.") }
        if hasPlace { ask("어디에 있나요?", "\(address)에 있어요. 위쪽 바로가기의 길찾기나 오시는 길의 네이버 지도로 찾아갈 수 있어요.") }
        else if !region.isEmpty { ask("활동 지역은 어디인가요?", "\(region)에서 활동해요. 정확한 위치나 방문 가능 여부는 문의하기로 물어봐 주세요.") }
        ask("문의하면 어떻게 진행되나요?", "문의하기에서 이름·연락처와 궁금한 점을 남겨 주시면, 프리티풀 매니저가 업체와 함께 확인하고 남겨 주신 연락처로 안내드려요.")
        ask("방문 상담도 할 수 있나요?", "문의하기에서 ‘방문 상담’을 고르고 희망 시기를 남겨 주세요. 프리티풀 매니저가 업체와 일정을 확인해 연락드려요.")
        ask("남긴 정보는 누가 보나요?", "문의 안내를 위해 이름·연락처를 프리티풀과 해당 업체가 확인해요.")
    }

    // MARK: 말 다듬기

    private static let sido = ["서울특별시": "서울", "부산광역시": "부산", "대구광역시": "대구", "인천광역시": "인천", "광주광역시": "광주", "대전광역시": "대전", "울산광역시": "울산", "세종특별자치시": "세종", "경기도": "경기",
                               "강원도": "강원", "강원특별자치도": "강원", "충청북도": "충북", "충청남도": "충남", "전라북도": "전북", "전북특별자치도": "전북", "전라남도": "전남", "경상북도": "경북", "경상남도": "경남", "제주특별자치도": "제주"]
    /// '서울특별시 송파구 …' → '서울 송파구'
    static func region(_ address: String) -> String {
        let parts = address.split(whereSeparator: \.isWhitespace).map(String.init)
        guard var first = parts.first else { return "" }
        first = sido[first] ?? first
        if parts.count > 1, parts[1] != first, parts[1].ftHit("[시군구]$") != nil, parts[1].ftHit("(광역시|특별시)$") == nil { return "\(first) \(parts[1])" }
        return first
    }

    enum Pair { case 은는, 이에요예요 }
    static func josa(_ word: String, _ pair: Pair) -> String { word + particle(word, pair) }
    static func particle(_ word: String, _ pair: Pair) -> String {
        let b = batchim(word)
        return pair == .은는 ? (b ? "은" : "는") : (b ? "이에요" : "예요")
    }
    /// 마지막 글자에 받침이 있나 — 끝의 괄호 설명은 떼고, 숫자는 읽는 소리로 본다
    private static func batchim(_ word: String) -> Bool {
        var s = word.trimmingCharacters(in: .whitespacesAndNewlines)
        for _ in 0..<3 where s.hasSuffix(")") || s.hasSuffix("]") {
            let t = s.ftSwap("\\s*[(\\[][^()\\[\\]]*[)\\]]$", "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty || t == s { break }
            s = t
        }
        s = s.ftSwap("[\\s」』\"'.,!?·…]+$", "")
        guard let last = s.unicodeScalars.last else { return false }
        if (0xAC00...0xD7A3).contains(last.value) { return (last.value - 0xAC00) % 28 != 0 }
        return "013678lmnLMN".unicodeScalars.contains(last) || s.lowercased().hasSuffix("ng")
    }
}
