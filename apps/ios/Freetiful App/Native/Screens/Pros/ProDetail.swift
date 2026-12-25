import Foundation
import Observation
import SwiftUI

/// 사회자 상세 한 사람 — GET /discovery/pros/:id. 웹 pros/[id]/page.tsx 의 mapApiProDetail 과 같은 규칙
struct ProDetail: Equatable {
    struct Video: Equatable, Identifiable { let src: String; let title: String; var id: String { src } }
    struct QA: Equatable { let question: String; let answer: String }
    struct Article: Equatable, Identifiable {
        let url: String, title: String, desc: String?, image: String?, site: String?, host: String
        var id: String { url }
        var source: String { site.map { $0 == host ? host : "\($0) · \(host)" } ?? host }
    }

    let id: String
    let userId: String
    let name: String
    let avatar: String
    let images: [String]
    /// 분류(없으면 '사회자')
    let kind: String
    let tags: [String]
    let career: [String]
    /// 다듬은 본문(보일 것이 없으면 nil)
    let html: String?
    let videos: [Video]
    let faqs: [QA]
    let articles: [Article]
    let response: String
    let rating: Double
    let reviewCount: Int
    let isVerified: Bool
    let reviews: [FTReview]

    var title: String { "\(kind) \(name)" }
    /// 문의 시트의 한 줄 소개
    var line: String { career.first ?? kind }

    init(_ j: J) {
        id = j.id.str
        userId = j.userId.text ?? j.user.id.str
        let who = j.user.name.text ?? "사회자"
        name = who
        let photos = j.images.arr.compactMap { $0.imageUrl.text ?? $0.text }
        avatar = photos.first ?? j.user.profileImageUrl.text ?? ""
        images = photos.isEmpty ? [j.user.profileImageUrl.text].compactMap { $0 } : photos
        let categories = j.categoryNames.strings
        let sort = categories.first ?? "사회자"
        kind = sort
        let own = j.tagList.isArray ? j.tagList.strings : j.tags.strings
        tags = Array((own.isEmpty ? categories + j.regionNames.strings : own).prefix(5))
        career = Array(j.mainExperience.str.split(whereSeparator: { $0.isNewline || $0 == "/" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(6))
        html = ProHTML.clean(j.detailHtml.str)
        videos = Self.videos(j.youtubeUrl.str, prefix: "\(who) \(sort) 진행 영상")
        faqs = j.faqs.arr.compactMap { f in
            guard let q = f.question.text, let a = f.answer.text else { return nil }
            return QA(question: q.trimmingCharacters(in: .whitespacesAndNewlines), answer: a.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        articles = j.articleLinks.arr.compactMap { a in
            guard let url = a.url.text, url.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil, let title = a.title.text else { return nil }
            return Article(url: url, title: title, desc: a.description.text, image: a.image.text, site: a.site.text, host: a.host.text ?? URL(string: url)?.host ?? "")
        }
        response = j.responseRate.text.map { "\($0)시간 이내" } ?? "1시간 이내"
        rating = j.avgRating.d ?? 0
        reviewCount = j.reviewCount.int
        isVerified = j.isFeatured.bool || j.showPartnersLogo.bool
        reviews = j.reviews.arr.map(FTReview.init)
    }

    /// 여러 영상은 줄바꿈으로 이어져 온다 — 올린 영상 먼저, 그다음 유튜브
    private static func videos(_ raw: String, prefix: String) -> [Video] {
        let urls = raw.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        func unique(_ list: [String]) -> [String] { var seen = Set<String>(); return list.filter { seen.insert($0).inserted } }
        let uploaded = unique(urls.filter { FTVideo.youtube($0) == nil && ($0.hasPrefix("/uploads/") || $0.range(of: #"\.(mp4|mov|webm|m4v)(\?.*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil) })
        let tube = unique(urls.compactMap(FTVideo.youtube)).map { "https://youtu.be/\($0)" }
        func named(_ list: [String]) -> [Video] { list.enumerated().map { Video(src: $0.element, title: list.count > 1 ? "\(prefix) \($0.offset + 1)" : prefix) } }
        return named(uploaded) + named(tube)
    }
}

/// 사회자가 쓴 상세 본문(HTML) 다듬기 — 웹 stripUnsafeHtml · hasRichTextContent.
/// 스크립트는 여기서 한 번 걷어 내고, 보여 줄 때 FTHTML 이 한 번 더 막는다(CSP)
enum ProHTML {
    static func clean(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.range(of: "&lt;/?[a-zA-Z][\\s\\S]*?&gt;", options: .regularExpression) != nil { s = decode(s) }
        for tag in ["script", "style", "iframe", "object"] { s = s.replacingOccurrences(of: "<\(tag)\\b[\\s\\S]*?</\(tag)\\s*>", with: "", options: [.regularExpression, .caseInsensitive]) }
        s = s.replacingOccurrences(of: "</?(script|style|iframe|object|embed|link|meta|base)\\b[^>]*>", with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "\\son\\w+\\s*=\\s*(\"[^\"]*\"|'[^']*'|[^\\s>]+)", with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "\\s(href|src)\\s*=\\s*([\"']?)\\s*javascript:[^\"'>]*\\2", with: "", options: [.regularExpression, .caseInsensitive])
        // 그림 · 영상 · 선이 있거나 글이 있어야 '서비스 설명' 칸이 생긴다
        let visual = s.range(of: "<(img|video|picture|svg|figure|hr)\\b", options: [.regularExpression, .caseInsensitive]) != nil
        let words = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "\u{200B}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return visual || !words.isEmpty ? s : nil
    }
    private static func decode(_ s: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&amp;", "&")].reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
    /// 웹 상세 본문과 같은 글자 크기 · 간격
    static let css = """
    body{font-size:15px;line-height:1.8;color:#333D4B}p{margin:0 0 16px}
    h1{font-size:22px;margin:28px 0 14px}h2{font-size:19px;margin:28px 0 12px}h3{font-size:17px;margin:24px 0 10px}#ft>:first-child{margin-top:0}#ft>:last-child{margin-bottom:0}
    img{margin:16px auto;border-radius:12px}ul,ol{margin:0 0 16px}
    blockquote{margin:16px 0;padding:4px 0 4px 16px;border-left:4px solid rgba(49,128,247,.3);color:#6B7684}
    """
}

/// 리뷰 본문에서 자주 나온 칭찬 낱말 — 웹 lib/review-display.ts 와 같은 규칙
enum ProKeywords {
    private static let rules: [(String, String)] = [
        ("편안함", "편안|편하|긴장|부드럽|안심"), ("매끄러운 진행", "매끄|자연스|막힘|물 흐르|무리 없"), ("유쾌한 위트", "위트|유머|웃음|재밌|재미|유쾌"),
        ("안정적인 목소리", "목소리|발성|성량|음성|딕션|톤"), ("꼼꼼한 준비", "꼼꼼|세심|준비|대본|미팅|리허설"), ("빠른 응답", "응답|빠르|바로|즉시|연락"),
        ("친절한 소통", "친절|상담|소통|배려|편하게 말"), ("분위기 리드", "분위기|센스|리드|조율|이끌"), ("시간 준수", "시간|정확|지연|딜레이|약속"),
        ("감동적인 순간", "감동|눈물|뭉클|울컥|따뜻"), ("하객 호응", "하객|손님|호응|박수|반응"), ("노련한 전문성", "프로|전문|노련|능숙|경력|베테랑"),
        ("깔끔한 진행", "깔끔|정돈|군더더기|담백"), ("또 부르고 싶은", "추천|또 |재의뢰|다시|강추"),
    ]
    private static let basics = ["편안함", "매끄러운 진행", "친절한 소통", "꼼꼼한 준비", "분위기 리드"]

    /// 많이 나온 순(같으면 규칙 순서) · 다섯 개가 안 되면 기본 낱말로 채운다
    static func pick(_ texts: [String]) -> [String] {
        let counted = rules.enumerated().map { i, rule in
            (rule.0, texts.filter { $0.range(of: rule.1, options: .regularExpression) != nil }.count, i)
        }
        var out = counted.filter { $0.1 > 0 }.sorted { ($1.1, $0.2) < ($0.1, $1.2) }.map(\.0)
        if out.count < 5 { for word in basics where out.count < 5 && !out.contains(word) { out.append(word) } }
        return out
    }
}

/// 상세 화면이 쥐는 값 — 상세 · 리뷰 · 다른 사회자
@MainActor
@Observable
final class ProDetailStore {
    /// 이 기기에서 방금 고친 사회자 → 고친 때. 서버 앞단이 들고 있는 옛 상세를 피한다(웹 cacheBust 와 같은 값)
    @MainActor static var edited: [String: Int] = [:]
    let id: String
    let detail: FTResource<ProDetail>
    let reviews: FTReviewStore
    /// 상세 아래 '다른 검증된 사회자'(평점순 9명에서 자기를 뺀 6명) — 사회자마다 따로 받을 필요가 없다
    static let others = FTResource<[FTPro]>("pros.top9", fetch: { try await FTAPI.get("/discovery/pros", ["limit": 9, "sort": "rating", "withTotal": false]) }, map: FTPro.list)

    init(_ id: String) {
        self.id = id
        detail = FTResource("pro.detail.\(id)", fetch: { try await FTAPI.get("/discovery/pros/\(id)", Self.edited[id].map { ["_v": $0] } ?? [:]) }, map: ProDetail.init)
        reviews = .of(id)
    }

    /// 상세에 딸려 온 최근 리뷰와 따로 받은 리뷰를 합친 것(새것 먼저)
    var list: [FTReview] {
        var seen = Set<String>()
        return ((reviews.reviews.value?.items ?? []) + (detail.value?.reviews ?? [])).filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
    func total(_ seed: FTPro?) -> Int { max(reviews.reviews.value?.total ?? 0, list.count, detail.value?.reviewCount ?? seed?.reviews ?? 0) }
    /// 리뷰가 하나도 없으면 별점도 0
    func rating(_ seed: FTPro?) -> Double { total(seed) == 0 ? 0 : detail.value?.rating ?? seed?.rating ?? 0 }
    func otherPros() -> [FTPro] { Array((Self.others.value ?? []).filter { $0.id != id }.prefix(6)) }

    func load(force: Bool = false) async {
        async let a: Void = detail.load(force: force, fresh: 60)
        async let b: Void = reviews.reviews.load(force: force, fresh: 120)
        async let c: Void = Self.others.load(fresh: 600)
        _ = await (a, b, c)
        if total(nil) >= 2 { await reviews.style.load(fresh: 600) }
    }

    /// 최근 본 사회자(최대 20) — 마이의 '최근 본' 이 읽는다
    static func remember(_ id: String) { FTStore.set("viewed-pros", Array(([id] + FTStore.list("viewed-pros").filter { $0 != id }).prefix(20))) }
}
