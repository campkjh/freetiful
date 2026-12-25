import SwiftUI

/// 고치는 값 그대로의 앱 화면 — 상세와 목록 카드 모두 앱이 실제로 쓰는 부품으로 그린다
struct MbProPreview: View {
    let edit: MbProEdit
    let list: Bool
    /// 지금 고치는 곳(photos · name · tags · career · videos)
    let part: String
    @State private var width: CGFloat = 0

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let note = edit.unseen { AdNote(note, .orange).padding(.horizontal, 20).padding(.vertical, 10).transition(.opacity) }
                    if let form = edit.form {
                        if list { FTProFeedCard(pro: card(form)).allowsHitTesting(false).padding(.top, 4) } else if width > 0 { detail(ProDetail(json(form))) }
                    }
                }
                .frame(maxWidth: 480).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .frame(maxWidth: .infinity).padding(.bottom, 24)
                .animation(.ftSpring, value: edit.unseen)
            }
            .onChange(of: part) { _, to in if !to.isEmpty { withAnimation(.ftSlide(0.5)) { reader.scrollTo(to, anchor: UnitPoint(x: 0.5, y: 0.2)) } } }
        }
    }

    /// 대표 사진이 맨 앞
    private func photos(_ f: MbProForm) -> [String] {
        guard f.photos.indices.contains(f.main) else { return f.photos }
        return [f.photos[f.main]] + f.photos.enumerated().filter { $0.offset != f.main }.map(\.element)
    }
    private func json(_ f: MbProForm) -> J {
        J(["id": edit.id, "user": ["name": f.name.mbTrim.isEmpty ? "이름 없음" : f.name.mbTrim], "images": photos(f).map { ["imageUrl": $0] },
           "categoryNames": f.category.isEmpty ? [] : [f.category], "regionNames": f.regions, "tagList": f.tags, "mainExperience": f.career, "detailHtml": edit.html,
           "youtubeUrl": f.videos.joined(separator: "\n"), "avgRating": edit.data?.avgRating.d ?? 0, "reviewCount": edit.data?.reviewCount.int ?? 0,
           "isFeatured": f.featured, "showPartnersLogo": f.logo] as [String: Any])
    }
    private func card(_ f: MbProForm) -> FTPro {
        FTPro(J(["id": edit.id, "name": f.name.mbTrim.isEmpty ? "이름 없음" : f.name.mbTrim, "profileImageUrl": photos(f).first ?? "", "images": Array(photos(f).prefix(4)),
                 "shortIntro": f.intro, "categories": f.category.isEmpty ? [] : [f.category], "regions": f.regions, "languages": f.languages, "isNationwide": f.regions.contains { $0.hasPrefix("전국") },
                 "tags": f.tags, "avgRating": edit.data?.avgRating.d ?? 0, "reviewCount": edit.data?.reviewCount.int ?? 0, "careerYears": f.years, "gender": f.gender,
                 "youtubeUrl": f.videos.joined(separator: "\n")] as [String: Any]))
    }

    private func detail(_ pro: ProDetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if pro.images.isEmpty {
                    VStack(spacing: 8) { Image(systemName: "photo").font(.system(size: 28)); Text("사진을 넣어 주세요").font(.ft(14)) }.foregroundStyle(Color.ftMute)
                        .frame(maxWidth: .infinity).frame(height: 300).background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 44, style: .continuous)).padding(.horizontal, 18)
                } else { ProPhotoRow(id: "mb-\(pro.id)", images: pro.images, width: width).id(pro.images) }
            }
            .padding(.top, 8).id("photos")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(pro.title).ft(18, .bold, .ftInk, lh: 1.4)
                    if pro.isVerified { ProVerifiedBadges() }
                    Spacer(minLength: 8)
                    if pro.isVerified { ProVerifiedChip().fixedSize().transition(.scale.combined(with: .opacity)) }
                }
                .id("name")
                if !pro.tags.isEmpty { ProTags(tags: pro.tags).padding(.top, 8).id("tags") }
                HStack(spacing: 8) {
                    ProTwinkleStars(rating: pro.rating)
                    Text(String(format: "%.1f", pro.rating)).ft(18, .bold, .ftInk)
                    Text("(\(pro.reviewCount))").ft(13, .regular, .ftHint)
                }
                .padding(.top, 14)
                if !pro.career.isEmpty {
                    VStack(alignment: .leading, spacing: 6) { ProSectionHead(title: "주요 경력", icon: "trophy", size: .small); ProCareerList(lines: pro.career) }.padding(.top, 28).id("career")
                }
                if pro.html != nil || !pro.videos.isEmpty || pro.isVerified { ProAboutSection(pro: pro).id("videos").padding(.top, 36) }
                ProInfoSection(pro: pro, rating: pro.rating).padding(.top, 44)
                FTButton("이 사회자에게 문의하기") {}.allowsHitTesting(false).accessibilityHidden(true).padding(.top, 28)
            }
            .padding(.horizontal, 20).padding(.top, 24)
            .animation(.ftSpring, value: pro.isVerified)
        }
    }
}
