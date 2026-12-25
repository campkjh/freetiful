import Foundation

/// 업체 자료 다듬기 — 분류 · 태그 · 사진 거르기. 웹 lib/business-quality · business-tags 와 같은 규칙이다
/// (목록은 서버가 다듬은 /api/app/partners 를 쓰고, 상세만 원본이 와서 여기서 다듬는다)
enum PartnerRules {
    static let categories = ["웨딩홀", "드레스", "피부과", "스튜디오", "헤어", "메이크업", "가전", "스냅", "한복", "성형외과", "보석", "답례품", "자동차", "신혼여행", "가구"]

    struct Input {
        var name = "", type = "", address = ""
        var categories: [String] = []
        /// 등록(없으면 승인) 시각
        var created: Date?
    }

    // MARK: 분류

    private static let reject = ["장례", "상조", "추모", "납골", "화장장", "요양병원", "재활병원", "떡볶이", "분식", "김밥", "치킨", "족발", "피자", "국밥", "순대", "마라탕", "노래방", "pc방", "피씨방", "부동산"]
    private static let words: [String: [String]] = [
        "웨딩홀": ["웨딩홀", "예식장", "컨벤션", "채플", "웨딩", "호텔웨딩", "하우스웨딩", "파크텔", "빌라드", "아모르"],
        "드레스": ["드레스", "브라이덜", "브라이드", "부띠끄", "부티크", "웨딩샵", "예복", "턱시도", "테일러", "맞춤정장"],
        "피부과": ["피부", "피부과", "의원", "클리닉", "에스테틱", "스킨", "뷰티"],
        "스튜디오": ["스튜디오", "사진관", "촬영", "프로필", "포토"],
        "헤어": ["헤어", "살롱", "미용실", "헤메", "스타일링"],
        "메이크업": ["메이크업", "메이크", "헤메", "뷰티", "스타일링"],
        "가전": ["가전", "전자", "하이마트", "삼성스토어", "전자랜드", "테크노", "재활용센터"],
        "스냅": ["스냅", "본식스냅", "필름", "그라피", "포토", "사진", "촬영", "dvd", "영상"],
        "한복": ["한복"],
        "성형외과": ["성형", "성형외과", "쁘띠"],
        "보석": ["보석", "주얼리", "쥬얼리", "예물", "커플링", "웨딩밴드", "다이아", "금은방"],
        "답례품": ["답례", "답례품", "선물", "떡", "과자", "케이크", "캔들", "향수", "공방", "캐러멜", "쿠키"],
        "자동차": ["웨딩카", "자동차", "리무진", "의전", "렌터카", "렌트카", "플라워카"],
        "신혼여행": ["신혼여행", "허니문", "여행", "투어", "리조트"],
        "가구": ["가구", "침대", "소파", "리빙", "한샘", "이케아", "테이블", "매트리스"],
    ]
    private static let rejectIn: [String: [String]] = [
        "웨딩홀": ["장례", "상조", "떡볶이", "분식", "부페", "뷔페"], "드레스": ["웨딩홀", "예식장", "컨벤션"], "스튜디오": ["웨딩홀", "예식장", "컨벤션"],
        "성형외과": ["피부과"], "보석": ["무신사"], "자동차": ["하이마트", "가전"], "신혼여행": ["시티투어버스", "서울시티투어버스", "리무진"],
    ]
    private static let types: [(String, [String])] = [
        ("웨딩홀|예식장|컨벤션|채플", ["웨딩홀"]), ("드레스|브라이덜|브라이드|예복|턱시도|테일러", ["드레스"]), ("피부과|피부|에스테틱", ["피부과"]), ("성형외과|성형", ["성형외과"]),
        ("스튜디오|사진관", ["스튜디오"]), ("헤메샵|헤어.*메이크|메이크.*헤어", ["헤어", "메이크업"]), ("헤어|미용실|살롱", ["헤어"]), ("메이크업|메이크", ["메이크업"]),
        ("가전|전자|하이마트", ["가전"]), ("dvd|스냅|본식스냅|영상", ["스냅"]), ("한복", ["한복"]), ("보석|주얼리|쥬얼리|예물", ["보석"]), ("답례품|답례", ["답례품"]),
        ("자동차|웨딩카|리무진|렌터카|렌트카", ["자동차"]), ("신혼여행|허니문|여행|투어", ["신혼여행"]), ("가구|침대|소파|리빙", ["가구"]),
    ]
    /// 손으로 고른 첫 묶음(2026-04-27 15:00 UTC 앞) — 규칙을 느슨하게 본다
    private static let trustedBefore = Date(timeIntervalSince1970: 1_777_302_000)

    private static func norm(_ s: String) -> String { s.precomposedStringWithCanonicalMapping.lowercased().replacing(#/\s+/#, with: "") }
    private static func has(_ text: String, _ list: [String]) -> Bool { list.contains { text.contains(norm($0)) } }

    private static func fits(_ b: Input, _ category: String) -> Bool {
        let text = norm([b.name, b.type, b.address].joined(separator: " ")), nameType = norm("\(b.name) \(b.type)")
        guard !text.isEmpty, !has(text, reject), !has(text, rejectIn[category] ?? []) else { return false }
        let trusted = b.created.map { $0 < trustedBefore } ?? false
        let strong = has(nameType, words[category] ?? [category])
        let kinds = typeCategories(b.type)
        if !kinds.isEmpty {
            if kinds.contains(category) { return trusted || strong }
            let where_ = trusted ? text : nameType
            if ["헤어", "메이크업"].contains(category), kinds.contains(where: { $0 == "헤어" || $0 == "메이크업" }) { return true }
            return ["한복", "스냅"].contains(category) && has(where_, words[category] ?? [])
        }
        return strong || (trusted && has(norm(b.address), words[category] ?? [category]))
    }
    private static func typeCategories(_ type: String) -> [String] {
        let t = norm(type)
        return t.isEmpty ? [] : types.first { t.ftHit($0.0) != nil }?.1 ?? []
    }
    /// 이 업체에 맞는 분류들. 비어 있으면 웨딩과 관련 없는 업체라 보여 주지 않는다
    static func relevant(_ b: Input) -> [String] {
        let own = b.categories.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { categories.contains($0) && fits(b, $0) }
        return own.isEmpty ? typeCategories(b.type).filter { fits(b, $0) } : own
    }

    // MARK: 태그

    private static let byCategory: [String: [String]] = [
        "웨딩홀": ["웨딩홀", "홀투어", "예식장", "호텔웨딩", "컨벤션홀", "채플웨딩"], "드레스": ["웨딩드레스", "드레스투어", "본식드레스", "드레스피팅"], "피부과": ["웨딩케어", "피부관리", "예신관리", "프리미엄케어"],
        "스튜디오": ["웨딩촬영", "스튜디오", "리마인드촬영", "감성촬영"], "헤어": ["웨딩헤어", "헤어스타일링", "혼주헤어", "신부스타일링"], "메이크업": ["웨딩메이크업", "메이크업샵", "혼주메이크업", "신부스타일링"],
        "가전": ["혼수가전", "신혼가전", "입주준비"], "스냅": ["웨딩스냅", "본식스냅", "사진촬영", "본식기록"], "DVD": ["본식DVD", "영상촬영", "웨딩영상"], "한복": ["혼주한복", "신랑신부한복", "한복대여"],
        "성형외과": ["웨딩성형", "쁘띠시술", "예신관리"], "보석": ["예물", "웨딩밴드", "주얼리"], "답례품": ["결혼답례품", "하객선물", "커스텀답례"], "자동차": ["웨딩카", "리무진", "의전차량"],
        "신혼여행": ["허니문", "신혼여행", "여행상담"], "가구": ["신혼가구", "입주가구", "혼수준비"],
    ]
    private static let byName: [(String, [String])] = [
        ("호텔|라마다|오토그래프|파크|그랜드", ["호텔웨딩", "프리미엄홀"]), ("컨벤션|센터|스퀘어|플라자", ["컨벤션홀", "대형예식"]), ("채플|성당|교회", ["채플웨딩", "경건한예식"]),
        ("가든|야외|하우스", ["야외예식", "하우스웨딩"]), ("청담|논현|강남", ["강남권", "접근성좋은"]), ("데이뷰|피부|의원|클리닉|에스테틱", ["프리미엄케어", "피부관리"]),
        ("필름|스냅|포토|사진", ["감성촬영", "본식기록"]), ("드레스|브라이드", ["드레스피팅", "본식드레스"]), ("헤어|메이크|메이크업|살롱", ["신부스타일링", "혼주스타일링"]),
    ]
    static func tidyTags(_ list: [String], max: Int) -> [String] {
        var out: [String] = []
        for raw in list {
            let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacing(#/^#+/#, with: "")
            if !tag.isEmpty, !out.contains(tag) { out.append(tag) }
            if out.count >= max { break }
        }
        return out
    }
    static func suggest(name: String, type: String = "", address: String = "", categories: [String] = []) -> [String] {
        var tags = categories.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && $0 != "전체" && $0 != "인기" }.flatMap { byCategory[$0] ?? [$0] }
        if tags.isEmpty, !type.isEmpty { tags.append(type) }
        let text = "\(name) \(type) \(address)"
        return tidyTags(tags + byName.filter { text.ftHit($0.0) != nil }.flatMap(\.1), max: 8)
    }
    /// 소개 안의 숨은 표시로 들어온 태그
    static func marked(_ html: String) -> [String] {
        guard let code = html.ftHit("<!--freetiful-business-tags:([A-Za-z0-9+/=]+)-->")?[1], let data = Data(base64Encoded: code),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return tidyTags(list.compactMap { $0 as? String }, max: 6)
    }

    // MARK: 사진

    private static let badHosts = ["inven.co.kr", "ruliweb.com", "viva100.com", "uf.daum.net", "newsis.com", "yna.co.kr", "mt.co.kr", "mk.co.kr", "joongang.co.kr", "chosun.com"]
    private static let goodHosts = ["postfiles.pstatic.net", "blogfiles.pstatic.net", "mblogthumb-phinf.pstatic.net", "dthumb-phinf.pstatic.net", "ldb-phinf.pstatic.net", "search.pstatic.net",
                                    "naverbooking-phinf.pstatic.net", "shop-phinf.pstatic.net", "blog.kakaocdn.net", "cdn.imweb.me", "storage.googleapis.com", "marryviliaprestige.com", "eltower.co.kr", "bridevalley.co.kr"]
    static func photos(_ list: [String]) -> [String] {
        var out: [String] = []
        for raw in list {
            // 우리 주소는 짧게 — 같은 사진이 두 번 나오지 않게
            let src = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacing(#/^https?:\/\/(www\.)?freetiful\.com(?=\/)/#, with: "")
            if allowed(src), !out.contains(src) { out.append(src) }
        }
        return out
    }
    private static func allowed(_ src: String) -> Bool {
        if src.isEmpty { return false }
        if src.hasPrefix("/") { return true }
        guard let url = URLComponents(string: src), let host = url.host?.lowercased(), !host.isEmpty else { return false }
        func on(_ list: [String]) -> Bool { list.contains { host == $0 || host.hasSuffix(".\($0)") } }
        if on(badHosts) { return false }
        return on(goodHosts) || url.path.ftHit("\\.(jpg|jpeg|png|webp|avif|gif)$") != nil
    }
}

extension String {
    /// 첫 일치의 묶음들(0 = 전체). 대소문자를 가리지 않는다
    func ftHit(_ pattern: String) -> [String]? {
        guard let re = PartnerPattern.get(pattern), let m = re.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } ?? "" }
    }
}
private enum PartnerPattern {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var made: [String: NSRegularExpression] = [:]
    static func get(_ p: String) -> NSRegularExpression? {
        lock.lock(); defer { lock.unlock() }
        if let hit = made[p] { return hit }
        let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive)
        made[p] = re
        return re
    }
}
