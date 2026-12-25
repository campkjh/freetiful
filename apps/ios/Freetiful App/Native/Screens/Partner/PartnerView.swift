import Foundation

/// 업체 상세 화면이 쓰는 값 — 서버 원본(GET /business/:id)을 웹 상세와 같은 규칙으로 다듬는다
struct PartnerView: Identifiable, Equatable {
    let id: String
    let name: String
    let type: String
    /// 시 · 구까지만 적힌 것도 있는 원래 주소
    let rawAddress: String
    /// 상세 주소까지
    let address: String
    let images: [String]
    let category: String
    let categoryNames: [String]
    let tags: [String]
    /// 한 줄 소개(자동 등록 문구는 숨긴다)
    let intro: String
    var lat: Double?
    var lng: Double?
    let instagram: String?
    let website: String?
    /// 카카오맵 장소 화면
    let kakaoPlace: String?
    /// 지도로 찾을 수 있는 주소인가(좌표가 있거나 번지까지 적힌 주소)
    let hasPlace: Bool
    let facts: PartnerFacts

    /// 웨딩과 관련 없거나 보여 줄 사진이 없는 업체는 nil(웹도 '업체를 찾을 수 없어요')
    init?(_ j: J) {
        id = j.id.str
        name = j.businessName.str
        type = j.businessType.str
        rawAddress = j.address.str
        let album = PartnerPhotos.album(name), html = j.descriptionHtml.str
        let own = PartnerRules.relevant(.init(name: name, type: type, address: rawAddress, categories: j.categories.arr.map { $0.category["name"].text ?? $0["name"].str }, created: (j.createdAt.text ?? j.approvedAt.text).flatMap(FTDate.parse)))
        images = PartnerRules.photos((album?.images ?? []) + j["images"].arr.compactMap(\.imageUrl.text))
        guard !own.isEmpty, !images.isEmpty else { return nil }
        // 고른 사진 묶음의 분류도 함께(헤어 · 메이크업은 둘 다)
        var names = own
        if let album { for n in [album.category] + (album.folder == "hair-makeup" ? ["헤어", "메이크업"] : []) where !names.contains(n) { names.append(n) } }
        categoryNames = names
        category = names.first ?? "웨딩파트너"
        let given = j["tags"].strings, marked = PartnerRules.marked(html)
        tags = PartnerRules.tidyTags(!given.isEmpty ? given : !marked.isEmpty ? marked : PartnerRules.suggest(name: name, type: type, address: rawAddress, categories: names), max: 6).filter { $0 != "인기" }
        intro = Self.intro(html)
        address = [rawAddress, j.addressDetail.str].filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        // 대한민국 밖 · 0,0 · 빈 값이면 주소로 다시 찾는다
        if let a = j.lat.d, let b = j.lng.d, Self.inKorea(a, b) { lat = a; lng = b }
        let site = j.websiteUrl.text
        kakaoPlace = site?.ftHit("place\\.map\\.kakao\\.com") == nil ? nil : site?.ftSwap("^http://", "https://")
        website = kakaoPlace == nil ? site : nil
        instagram = j.instagramUrl.text
        hasPlace = !address.isEmpty && (lat != nil || !Self.geocodeQuery(rawAddress).isEmpty)
        facts = PartnerFacts(name: name, category: category, categoryNames: names, type: type, address: address, hasPlace: hasPlace, tags: tags, extraTags: PartnerRules.suggest(name: name), images: images, info: PartnerHallInfo(html: html))
    }

    static func inKorea(_ lat: Double, _ lng: Double) -> Bool { (32.5...39.5).contains(lat) && (123.5...132.5).contains(lng) }
    /// 좌표로 바꿔 볼 주소 — 번지 숫자가 없는 지역만 적힌 곳은 묻지 않는다
    static func geocodeQuery(_ address: String) -> String {
        let s = PartnerHallInfo.tidy(address.ftSwap("[\\u0000-\\u001f\\u007f]+", " ", all: true))
        guard s.utf16.count >= 5, s.contains(where: { $0.isASCII && $0.isNumber }) else { return "" }
        return String(s.prefix(80)).trimmingCharacters(in: .whitespaces)
    }
    /// 네이버 장소 검색어 — 이름 앞에 시 · 군 · 구를 붙이면 그 근처가 먼저 나온다
    var searchName: String {
        let region = rawAddress.split(whereSeparator: \.isWhitespace).dropFirst().first { $0.hasSuffix("시") || $0.hasSuffix("군") || $0.hasSuffix("구") }
        return [region.map(String.init) ?? "", name].filter { !$0.isEmpty }.joined(separator: " ")
    }
    /// 이름 칸의 짧은 지역(주소 앞 두 낱말)
    var place: String { address.split(whereSeparator: \.isWhitespace).prefix(2).joined(separator: " ") }

    /// 카카오 자동 등록 소개는 손님에게 의미가 없어 숨긴다
    private static func intro(_ html: String) -> String {
        let text = html.ftSwap("<!--freetiful-business-tags:[A-Za-z0-9+/=]+-->", "").trimmingCharacters(in: .whitespacesAndNewlines)
            .ftSwap("(?i)<br\\s*/?>", "\n", all: true).ftSwap("<[^>]+>", " ", all: true).ftSwap("&nbsp;", " ", all: true).ftSwap("[ \\t]+", " ", all: true)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("카카오맵 지역검색 기준으로 등록된") { return "" }
        return text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
    }
}
