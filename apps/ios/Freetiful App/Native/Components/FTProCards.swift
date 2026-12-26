import SwiftUI

// MARK: - 사회자 한 사람(목록 API 한 줄) — 웹 ProFeedCard mapProFeedItems · 홈 ProData 와 같은 규칙

struct FTPro: Identifiable, Equatable {
    let id: String
    let userId: String
    let name: String
    /// 동그란 프로필(목록 카드) — 프로필 사진 먼저
    let avatar: String
    /// 큰 사진(홈 카드) — 등록 사진 첫 장 먼저
    let photo: String
    let images: [String]
    let intro: String
    /// 대표 경력(검색에서만 쓴다)
    let experience: String
    let categories: [String]
    let regions: [String]
    let languages: [String]
    let tags: [String]
    let rating: Double
    let reviews: Int
    let career: Int
    let gender: String
    let youtube: String
    let isNationwide: Bool
    let isFeatured: Bool
    let isPartner: Bool
    let rankOrder: Int?
    /// 받은 순서(리뷰순 순위) — 1부터
    var rank = 0

    init(_ j: J) {
        id = j.id.str
        userId = j.userId.text ?? j.id.str
        name = j.name.text ?? "사회자"
        images = j.images.arr.compactMap { $0.text ?? $0.imageUrl.text }
        avatar = j.profileImageUrl.text ?? images.first ?? ""
        photo = images.first ?? j.profileImageUrl.text ?? ""
        intro = j.shortIntro.text ?? ""
        experience = j.mainExperience.text ?? ""
        categories = j.categories.arr.compactMap { $0.text ?? $0.name.text ?? $0.category.name.text }
        regions = j.regions.arr.compactMap { $0.text ?? $0.name.text }
        languages = j.languages.arr.compactMap { $0.text ?? $0.name.text }
        isNationwide = j.isNationwide.bool
        isFeatured = j.isFeatured.bool
        tags = j.tags.strings
        rating = j.avgRating.d ?? 0
        reviews = j.reviewCount.int
        career = j.careerYears.int
        gender = j.gender.str
        youtube = j.youtubeUrl.str
        isPartner = j.showPartnersLogo.bool || j.isFeatured.bool
        rankOrder = j.rankOrder.i
    }

    /// '수도권(서울/인천/경기)' → '수도권'
    var region: String {
        if isNationwide { return "전국" }
        return (regions.first ?? "").replacingOccurrences(of: "\\(.*?\\)", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    /// 태그가 비면 '인기' · '전국가능'
    var chips: [String] { tags.isEmpty ? (isFeatured ? ["인기"] : isNationwide ? ["전국가능"] : []) : tags }
    /// 소개 영상 첫 주소(여러 개면 줄바꿈으로 이어 붙어 온다)
    var video: String? { youtube.split(whereSeparator: \.isWhitespace).map(String.init).first { $0.lowercased().hasPrefix("http") } }
    func isGender(_ male: Bool) -> Bool {
        let v = gender.trimmingCharacters(in: .whitespaces).lowercased()
        return male ? v == "male" || v.contains("남") : v == "female" || v.contains("여")
    }

    /// 목록 응답 → 카드 값(같은 사람 중복 제거 · 받은 순서 = 순위)
    static func list(_ j: J) -> [FTPro] {
        var seen = Set<String>()
        var out: [FTPro] = []
        for row in j.rows {
            var pro = FTPro(row)
            guard !pro.id.isEmpty, seen.insert(pro.userId).inserted else { continue }
            pro.rank = out.count + 1
            out.append(pro)
        }
        return out
    }

    /// 사회자 목록 전체(리뷰순) — 홈 탭 · /pros · 비즈가 같은 캐시를 쓴다
    @MainActor static let feed = FTResource<[FTPro]>("pros.feed.v1", fetch: {
        try await FTAPI.get("/discovery/pros", ["limit": 500, "sort": "reviews", "withTotal": true], fresh: true)
    }, map: FTPro.list)
}

// MARK: - 사회자 한 줄 카드(목록 · 홈 남성/여성/외국어 탭) — 웹 ProFeedCard

struct FTProFeedCard: View {
    let pro: FTPro
    var index = 0
    var onReviews: ((FTPro) -> Void)?
    @Environment(\.ftNav) private var nav

    private var photos: [String] { Array(pro.images.filter { !$0.isEmpty && $0 != pro.avatar }.prefix(3)) }
    private var chips: [String] {
        let speak = pro.languages.first { $0.range(of: "[가-힣]", options: .regularExpression) != nil && $0 != "한국어" }.map { ["\($0) 진행"] } ?? []
        var seen = Set<String>()
        return Array((Array(pro.tags.prefix(3)) + speak).filter { seen.insert($0).inserted }.prefix(4))
    }
    private func open(_ query: String = "") {
        FTHaptic.tap()
        nav.push("/pros/\(pro.id)\(query)", seed: pro)
    }

    var body: some View {
        Button { open() } label: { card }
            .buttonStyle(FTRowPress())
            .overlay(alignment: .bottom) { Rectangle().fill(Color.ftFill).frame(height: 1) }
            .accessibilityLabel("\(pro.name) 사회자 보기")
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 10) {
            FTAvatar(pro.avatar, seed: pro.id, size: 42)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(pro.name).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1)
                            if (1...10).contains(pro.rank) {
                                Text("TOP \(pro.rank)").ft(13.5, .semibold, Color(ft: 0xD99A00), ls: -0.2)
                                    .padding(.horizontal, 7).frame(height: 24)
                                    .background(Color(ft: 0xFFF6DB), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }
                        info
                    }
                    Spacer(minLength: 0)
                    FTInquiryButton { open("?inquiry=1") }
                }
                Text(pro.intro.isEmpty ? "프리티풀 인증 사회자예요" : pro.intro)
                    .ft(16.5, .regular, .ftInk, lh: 1.65, ls: -0.3)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                if !photos.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(Array(photos.enumerated()), id: \.offset) { _, src in
                            Color.ftFill.aspectRatio(3 / 4, contentMode: .fit).overlay { FTImage(src, side: 160) }.clipped()
                        }
                        // 한두 장뿐이면 칸 크기는 세 칸일 때와 같게
                        ForEach(0..<(3 - photos.count), id: \.self) { _ in Color.clear.aspectRatio(3 / 4, contentMode: .fit) }
                    }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: photos.count == 3 ? 16 : 0, topTrailingRadius: photos.count == 3 ? 16 : 0, style: .continuous))
                    .frame(maxWidth: 420)
                    .padding(.top, 14)
                }
                if !chips.isEmpty {
                    FTFlow(gap: 8, lineGap: 6) {
                        ForEach(chips, id: \.self) { chip in
                            Text(chip).ft(13, .semibold, .ftSub, ls: -0.1).padding(.horizontal, 9).padding(.vertical, 5)
                                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                    .padding(.top, 12)
                }
                HStack(spacing: 20) {
                    action("tm-TossChatBubble", "\(pro.reviews)", label: "리뷰 \(pro.reviews)개 보기") { onReviews?(pro) ?? open("?tab=reviews") }
                    if let video = pro.video { action(nil, "영상", symbol: "play.rectangle", label: "소개 영상 보기") { nav.open(video) } }
                    action("tm-TossShareBox", "공유", label: "공유하기") { nav.share(text: "\(pro.name) 사회자 · 프리티풀", path: "/pros/\(pro.id)") }
                }
                .padding(.top, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var info: some View {
        HStack(spacing: 4) {
            if pro.reviews > 0 {
                Image(systemName: "star.fill").font(.system(size: 11.5)).foregroundStyle(Color.ftStar)
                Text(String(format: "%.1f", pro.rating)).ft(14, .semibold, .ftInk3, ls: -0.2)
                Text("· 리뷰 \(pro.reviews)").ft(14, .regular, .ftHint, ls: -0.2)
            } else {
                Text("새로 온 사회자").ft(14, .semibold, .ftBlue, ls: -0.2)
            }
            Text("· 경력 \(max(1, pro.career))년").ft(14, .regular, .ftHint, ls: -0.2)
            if !pro.region.isEmpty { Text("· \(pro.region)").ft(14, .regular, .ftHint, ls: -0.2) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private func action(_ icon: String?, _ text: String, symbol: String? = nil, label: String, run: @escaping () -> Void) -> some View {
        Button {
            FTHaptic.tap()
            run()
        } label: {
            HStack(spacing: 6) {
                if let icon { FTIcon(icon, 24, .ftSub) } else if let symbol { Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(Color.ftSub).frame(width: 24, height: 24) }
                Text(text).ft(16, .medium, .ftSub, ls: -0.2)
            }
            .padding(.vertical, 5).padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.92))
        .accessibilityLabel(label)
    }
}

/// 목록 카드 오른쪽 '문의'(웨딩숲 팔로우 단추와 같은 톤)
struct FTInquiryButton: View {
    var title = "문의"
    let action: () -> Void
    var body: some View {
        Button {
            FTHaptic.tap()
            action()
        } label: {
            Text(title).ft(15, .semibold, .ftBlue, ls: -0.2).padding(.horizontal, 12).frame(height: 34)
                .ftButtonGlass(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.95))
    }
}

/// 목록 카드 뼈대
struct FTProFeedSkeleton: View {
    var count = 3
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(alignment: .top, spacing: 10) {
                    FTSkeleton(42, 42, radius: 21)
                    VStack(alignment: .leading, spacing: 0) {
                        FTSkeleton(96, 16, radius: 6)
                        FTSkeleton(160, 14, radius: 6).padding(.top, 8)
                        FTSkeleton(nil, 16, radius: 6).padding(.top, 16).padding(.trailing, 30)
                        FTSkeleton(nil, 16, radius: 6).padding(.top, 8).padding(.trailing, 90)
                        FTShimmer().aspectRatio(9 / 4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).frame(maxWidth: 420).padding(.top, 14)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 14)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.ftFill).frame(height: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 사진 색 카드 — 바탕이 그 사진에서 뽑은 색이고 사진 아래쪽이 그 색으로 녹아 이어진다

/// 파트너 체크(이름 옆 파란 도장)
struct FTPartnerCheck: View {
    var size: CGFloat = 15
    var body: some View {
        Image(systemName: "checkmark.seal.fill").font(.system(size: size * 0.92)).foregroundStyle(.white, Color.ftBlue).frame(width: size, height: size)
            .accessibilityLabel("프리티풀 파트너")
    }
}

/// 사진 위 검은 반투명 유리 배지(경력 N년 등)
struct FTPhotoBadge: View {
    let text: String
    var height: CGFloat = 26
    var body: some View {
        Text(text).ft(height * 0.48, .bold, .white, ls: -0.2)
            .padding(.horizontal, height * 0.31).frame(height: height)
            .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.75) }
            .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
    }
}

/// 사진 아래를 녹이는 마스크
struct FTFade: View {
    var solid: CGFloat = 0.58
    var mid: CGFloat = 0.82
    var body: some View {
        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: solid), .init(color: .black.opacity(0.4), location: mid), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// 흰 반투명 칩 한 줄(넘치는 칩은 통째로 안 보인다)
struct FTToneChips: View {
    let chips: [String]
    var height: CGFloat = 26
    var body: some View {
        FTFlow(gap: 4, lineGap: 4, maxLines: 1) {
            ForEach(chips, id: \.self) { chip in
                Text(chip).ft(height * 0.48, .semibold, Color(ft: 0x333D4B), ls: -0.2).lineLimit(1)
                    .padding(.horizontal, 8).frame(height: height)
                    .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .frame(height: height, alignment: .top)
        .clipped()
    }
}

/// 사회자 사진 색 카드(홈 2열) — 웹 ProCard
struct FTProToneCard: View {
    let pro: FTPro
    var zoom: String?
    @Environment(\.ftNav) private var nav

    var body: some View {
        let id = zoom ?? "pro-\(pro.id)"
        FTToned(pro.photo, .portrait) { tone, learn in card(id, tone, learn) }
            .ftZoomSource(id, radius: 20)
    }

    private func card(_ id: String, _ tone: FTTone, _ learn: @escaping (UIImage) -> Void) -> some View {
        Button { FTHaptic.tap(); nav.push("/pros/\(pro.id)", zoom: id, seed: pro) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.aspectRatio(4 / 5, contentMode: .fit)
                    .overlay {
                        FTImage(pro.photo, side: 220, anchor: UnitPoint(x: 0.5, y: 0.2), onLoad: learn)
                    }
                    .clipped()
                    .mask(FTFade())
                    .overlay(alignment: .topLeading) { if pro.career > 0 { FTPhotoBadge(text: "경력 \(pro.career)년").padding(8) } }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(pro.name).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.4).lineLimit(1)
                        if pro.isPartner { FTPartnerCheck() }
                    }
                    HStack(spacing: 6) {
                        if pro.reviews > 0 {
                            HStack(spacing: 3) {
                                Image(systemName: "star.fill").font(.system(size: 10))
                                Text("\(String(format: "%.1f", pro.rating)) (\(pro.reviews))").font(.ft(13)).tracking(-0.2)
                            }
                        } else { Text("새로 온 사회자").font(.ft(13)).tracking(-0.2) }
                        if !pro.region.isEmpty {
                            Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10)
                            Text(pro.region).font(.ft(13)).tracking(-0.2).lineLimit(1)
                        }
                    }
                    .foregroundStyle(tone.subColor)
                    .frame(height: 20)
                    .padding(.top, 4)
                    if !pro.intro.isEmpty { Text(pro.intro.replacingOccurrences(of: "\n", with: " ")).font(.ft(13)).tracking(-0.2).foregroundStyle(tone.subColor).lineLimit(1).frame(height: 21).padding(.top, 2) }
                    if !pro.chips.isEmpty { FTToneChips(chips: Array(pro.chips.prefix(3))).padding(.top, 10) }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
                .padding(.top, -12)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(tone.bgColor)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tone.lineColor, lineWidth: 1))
        }
        .buttonStyle(FTPress(scale: 0.975))
        .accessibilityLabel("\(pro.name) 사회자 · 경력 \(pro.career)년")
    }
}

/// 사진 색 카드 뼈대(4:5 + 글 칸)
struct FTToneCardSkeleton: View {
    var ratio: CGFloat = 4 / 5
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FTShimmer().aspectRatio(ratio, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                FTSkeleton(76, 17, radius: 6)
                FTSkeleton(124, 12, radius: 5).padding(.top, 8)
                FTSkeleton(84, 24).padding(.top, 12)
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 14)
        }
        .background(Color(ft: 0xF7F8FA))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - 웨딩파트너(업체) — 웹 /api/app/partners 가 웹과 똑같이 다듬어 준 값

/// 웨딩파트너 분류 — 순서 · 아이콘 · 타일 색(웹 lib/business-categories.ts)
enum FTPartnerKind {
    static let all = ["웨딩홀", "드레스", "피부과", "스튜디오", "헤어", "메이크업", "가전", "스냅", "한복", "성형외과", "보석", "답례품", "자동차", "신혼여행", "가구"]
    private static let files = ["웨딩홀": "wedding-hall", "드레스": "dress", "피부과": "derma", "스튜디오": "studio", "헤어": "hair", "메이크업": "makeup", "가전": "appliance",
                                "스냅": "snap", "한복": "hanbok", "성형외과": "plastic", "보석": "jewelry", "답례품": "gift", "자동차": "car", "신혼여행": "honeymoon", "가구": "furniture"]
    private static let tiles: [String: UInt32] = ["biz": 0xF8EEE3, "wedding-mc-icon": 0xF2F6E8, "event-mc-icon": 0xFBEBEC, "foreign-mc": 0xEAF3FC, "wedding-hall": 0xFAF3E3, "dress": 0xEBF2FC,
                                                  "derma": 0xEAF5EE, "studio": 0xFEEFE4, "hair": 0xFCEAF2, "makeup": 0xFCEDE8, "snap": 0xEFF6EC]
    /// 분류 이름 → 앱 안 그림 이름
    static func image(_ category: String) -> String { "web-category-icons-" + (files[category] ?? "wedding-hall") }
    /// 그림 이름(biz · wedding-mc-icon · dress …) → 타일 색
    static func tile(_ file: String) -> Color { Color(ft: tiles[file.replacingOccurrences(of: "web-category-icons-", with: "")] ?? 0xF6F6F6) }
}

struct FTPartner: Identifiable, Equatable {
    let id: String
    let name: String
    let categories: [String]
    let location: String
    let images: [String]
    let photoCount: Int
    let tags: [String]
    let discount: Int
    let isPopular: Bool
    init(_ j: J) {
        id = j.id.str
        name = j.name.str
        categories = j.categories.strings
        location = j.location.text ?? "전국"
        images = j.images.strings
        photoCount = j.photoCount.i ?? images.count
        tags = j.tags.strings.filter { $0 != "인기" }
        discount = j.discountPercent.int
        isPopular = j.isPopular.bool
    }
}

/// 업체 사진 색 카드(가로 16:9) — 웹 PartnerToneCard
struct FTPartnerToneCard: View {
    let partner: FTPartner
    var zoom: String?
    @Environment(\.ftNav) private var nav

    var body: some View {
        let id = zoom ?? "partner-\(partner.id)"
        FTToned(partner.images.first, .scene) { tone, learn in card(id, tone, learn) }
            .ftZoomSource(id, radius: 20)
    }

    private func card(_ id: String, _ tone: FTTone, _ learn: @escaping (UIImage) -> Void) -> some View {
        Button { FTHaptic.tap(); nav.push("/businesses/\(partner.id)", zoom: id, seed: partner) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                    .overlay { FTImage(partner.images.first, side: 340, onLoad: learn) }
                    .clipped()
                    .mask(FTFade(solid: 0.5, mid: 0.78))
                    .overlay(alignment: .topLeading) { if partner.discount > 0 { FTPhotoBadge(text: "\(partner.discount)% 할인").padding(10) } }
                VStack(alignment: .leading, spacing: 0) {
                    Text(partner.name).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.4).lineLimit(2).multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            FTIcon("ic-PinLocation", 13, tone.subColor)
                            Text(partner.location).font(.ft(13)).tracking(-0.2)
                        }
                        if partner.photoCount > 1 {
                            Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10)
                            Text("사진 \(partner.photoCount)장").font(.ft(13)).tracking(-0.2)
                        }
                    }
                    .foregroundStyle(tone.subColor)
                    .frame(height: 20)
                    .padding(.top, 4)
                    if !partner.tags.isEmpty { FTToneChips(chips: partner.tags).padding(.top, 10) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .padding(.top, -16)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(tone.bgColor)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tone.lineColor, lineWidth: 1))
        }
        .buttonStyle(FTPress(scale: 0.98))
    }
}
