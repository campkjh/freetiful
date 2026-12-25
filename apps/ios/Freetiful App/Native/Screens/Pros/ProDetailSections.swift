import SwiftUI

// 사회자 상세의 큰 덩어리 — 사진 줄 · 서비스 설명 · 정보 · 리뷰 · 다른 사회자

/// 사진 줄. 폰 = 한 장씩 크게(옆 장은 살짝 작게) · 넓은 화면 = 세 장씩
struct ProPhotoRow: View {
    let id: String
    let images: [String]
    let width: CGFloat
    var wide = false
    @State private var at = 0
    @State private var jump: Int?

    var body: some View {
        if wide { wideRow } else { phoneRow }
    }

    private func zoom(_ i: Int) -> String { "pro-photo-\(id)-\(i)" }
    private func open(_ i: Int) { FTHaptic.tap(); FTPhotoViewer.show(images, at: i, zoom: zoom) }

    private var phoneRow: some View {
        let card = min(width * 0.7, 420)
        return VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(images.enumerated()), id: \.offset) { i, src in
                        picture(i, src, radius: 44, side: 440)
                            .frame(width: card, height: card * 106 / 70)
                            .scaleEffect(i == at ? 1 : 0.9)
                            .animation(.easeOut(duration: 0.3), value: at)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $jump, anchor: .leading)
            .scrollClipDisabled()
            .frame(height: card * 106 / 70)
            .onScrollGeometryChange(for: Int.self) { box in
                max(0, min(images.count - 1, Int(((box.contentOffset.x + box.contentInsets.leading) / (card + 12)).rounded())))
            } action: { _, next in
                guard next != at else { return }
                at = next
                FTHaptic.select()
            }
            if images.count > 1 {
                HStack(spacing: 6) {
                    ForEach(images.indices, id: \.self) { i in
                        Circle().fill(i == at ? Color.ftInk : Color(ft: 0xD5DAE0)).frame(width: 6, height: 6).animation(.easeOut(duration: 0.3), value: at)
                            .contentShape(Rectangle().inset(by: -6))
                            .onTapGesture { withAnimation(.ftOut(0.5)) { jump = i } }
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("사진 \(at + 1) / \(images.count)")
            }
        }
    }

    @ViewBuilder
    private var wideRow: some View {
        if images.count == 1, let src = images.first {
            // 한 장이면 잘리지 않게 통째로 — 바탕은 사진 색, 양옆은 그 색으로 녹는다
            FTToned(src, .portrait) { tone, learn in
                Button { open(0) } label: {
                    tone.bgColor.aspectRatio(16 / 10, contentMode: .fit)
                        .overlay {
                            FTImage(src, side: 700, fit: .fit, placeholder: .clear, onLoad: learn)
                                .mask { LinearGradient(stops: [.init(color: .clear, location: 0.18), .init(color: .black, location: 0.34), .init(color: .black, location: 0.66), .init(color: .clear, location: 0.82)], startPoint: .leading, endPoint: .trailing) }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.99))
            }
            .ftZoomSource(zoom(0), radius: 32)
        } else if images.count == 2 {
            HStack(spacing: 12) {
                ForEach(Array(images.enumerated()), id: \.offset) { i, src in picture(i, src, radius: 32, side: 420).aspectRatio(4 / 5, contentMode: .fit) }
            }
        } else {
            let card = max(80, (width - 24) / 3)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(images.enumerated()), id: \.offset) { i, src in picture(i, src, radius: min(44, card * 0.18), side: 320).frame(width: card, height: card * 106 / 70) }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .frame(height: card * 106 / 70)
            .clipShape(RoundedRectangle(cornerRadius: min(44, card * 0.18), style: .continuous))
        }
    }

    private func picture(_ i: Int, _ src: String, radius: CGFloat, side: CGFloat) -> some View {
        Button { open(i) } label: {
            Color.ftFill.overlay { FTImage(src, side: side, anchor: UnitPoint(x: 0.5, y: 0.3)) }.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.985))
        .ftZoomSource(zoom(i), radius: radius)
        .accessibilityLabel("사진 \(i + 1) 크게 보기")
    }
}

/// 서비스 설명 — 영상 · 엄선 상자 · 본문
struct ProAboutSection: View {
    let pro: ProDetail
    var wide = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProSectionHead(title: "서비스 설명", icon: "document", size: wide ? .wide : .large).proReveal()
            if !pro.videos.isEmpty { videos.proReveal(0.06).padding(.top, 16) }
            if pro.isVerified { verified.proReveal(0.05).padding(.top, 20) }
            if let html = pro.html {
                FTHTML(html, css: ProHTML.css) { list, at in FTHaptic.tap(); FTPhotoViewer.show(list, at: at) }.padding(.top, 20)
                if html.range(of: "<img", options: .caseInsensitive) != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 11, weight: .semibold))
                        Text("이미지를 클릭해서 확대 할 수 있어요").font(.ft(13))
                    }
                    .foregroundStyle(Color.ftHint).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.top, 24)
                }
            }
        }
    }

    @ViewBuilder
    private var videos: some View {
        if wide, pro.videos.count > 1 {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) { ForEach(pro.videos) { clip($0) } }
        } else if pro.videos.count == 1 {
            clip(pro.videos[0])
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) { ForEach(pro.videos) { clip($0).containerRelativeFrame(.horizontal) { w, _ in w * 0.92 } } }.scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }
    private func clip(_ video: ProDetail.Video) -> some View { FTVideo(src: video.src, radius: 20).accessibilityElement(children: .combine).accessibilityLabel(video.title) }

    private var verified: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image("icon-pro-detail-certification").resizable().scaledToFit().frame(width: 22, height: 22)
                (Text("프리티풀 엄선 ") + Text("상위 2%").foregroundStyle(Color(ft: 0x3180F7)) + Text(" 사회자가 제공해요")).font(.ft(15, .bold)).tracking(-0.2).foregroundStyle(Color.ftInk)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(["포트폴리오와 고객 후기로 검증된 퀄리티", "경력·이력 인증 심사를 통과한 서비스", "다양한 고객의 요청에 맞춘 전문성"].enumerated()), id: \.offset) { i, line in
                    HStack(spacing: 6) {
                        Image("icon-pro-detail-check").resizable().scaledToFit().frame(width: 14, height: 14)
                        Text(line).ft(13, .regular, .ftInk3)
                    }
                    .modifier(SlideIn(delay: 0.3 + Double(i) * 0.1))
                }
            }
            .padding(.top, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(ft: 0xEEF0F4)))
    }
    private struct SlideIn: ViewModifier {
        let delay: Double
        @State private var on = false
        func body(content: Content) -> some View {
            content.opacity(on ? 1 : 0).offset(x: on ? 0 : -16)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY < ($0.bounds(of: .scrollView(axis: .vertical))?.height ?? 900) * 0.92 } action: { near in
                    if near, !on { withAnimation(.easeOut(duration: 0.6).delay(delay)) { on = true } }
                }
        }
    }
}

/// 언론 보도 — 하나면 그대로, 여럿이면 옆으로(넓으면 두 칸)
struct ProPressSection: View {
    let articles: [ProDetail.Article]
    var wide = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ProSectionHead(title: "언론 보도", icon: "notice", size: wide ? .wide : .large)
            if articles.count == 1 {
                ProArticleCard(article: articles[0]).frame(maxWidth: 420)
            } else if wide {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 14) { ForEach(articles) { ProArticleCard(article: $0) } }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) { ForEach(articles) { ProArticleCard(article: $0).containerRelativeFrame(.horizontal) { w, _ in w * 0.82 } } }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
            }
        }
    }
}

/// 사회자 정보 — 폰은 줄, 넓으면 타일 셋
struct ProInfoSection: View {
    let pro: ProDetail
    let rating: Double
    var wide = false
    var body: some View {
        let rows = [("clock", "연락 가능 시간", "언제나 가능"), ("chat", "평균 응답 시간", pro.response), ("certification", "파트너 인증", pro.isVerified ? "인증 완료" : "심사 완료")]
        VStack(alignment: .leading, spacing: 0) {
            ProSectionHead(title: "사회자 정보", icon: "mic", size: wide ? .wide : .large)
            HStack(spacing: 14) {
                FTImage(pro.avatar, side: 60, anchor: UnitPoint(x: 0.5, y: 0.2)).frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(pro.title).ft(wide ? 17 : 15, .bold, .ftInk)
                    HStack(spacing: 5) {
                        FTStars(rating: rating, size: 12)
                        Text(String(format: "%.1f", rating)).ft(13, .bold, .ftInk)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 16).padding(.bottom, wide ? 16 : 8)
            if wide {
                HStack(spacing: 12) {
                    ForEach(rows, id: \.1) { icon, label, value in
                        VStack(alignment: .leading, spacing: 0) {
                            Image("icon-pro-detail-\(icon)").resizable().scaledToFit().frame(width: 26, height: 26)
                            Text(label).ft(13, .regular, .ftHint).lineLimit(1).minimumScaleFactor(0.85).padding(.top, 10)
                            Text(value).ft(15, .bold, .ftInk).lineLimit(1).minimumScaleFactor(0.85).padding(.top, 2)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10) {
                        Image("icon-pro-detail-\(row.0)").resizable().scaledToFit().frame(width: 24, height: 24)
                        Text(row.1).ft(13, .regular, .ftHint)
                        Spacer(minLength: 8)
                        Text(row.2).ft(14, .bold, .ftInk)
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Color.ftFill).frame(height: 1) } }
                }
            }
        }
    }
}

/// 리뷰 — 별점 · AI 스타일 · 키워드 원 · 줄
struct ProReviewsSection: View {
    let pro: ProDetail
    let store: ProDetailStore
    let rating: Double
    let total: Int
    var wide = false
    @Environment(\.ftNav) private var nav
    @State private var hidden = ProReviewGuard.hidden

    var body: some View {
        let list = store.list.filter { !hidden.contains($0.authorId) }
        VStack(alignment: .leading, spacing: 0) {
            ProSectionHead(title: "리뷰", icon: "eyes", size: wide ? .wide : .large)
            HStack(spacing: 8) {
                FTStars(rating: rating, size: wide ? 22 : 20)
                Text(String(format: "%.1f", rating)).ft(wide ? 28 : 24, .bold, .ftInk)
                Text("(\(total))").ft(wide ? 15 : 14, .regular, .ftHint)
            }
            .padding(.top, 14).padding(.bottom, 16)
            FTStyleCard(style: store.reviews.style.value ?? nil, loading: store.reviews.style.isLoading)
            ProKeywordOrb(name: pro.name, keywords: ProKeywords.pick(list.map(\.text)), count: total).padding(.top, 20).padding(.bottom, 24)
            Text("전체 리뷰 \(total)건").ft(wide ? 18 : 16, .bold, .ftInk).padding(.bottom, 4)
            if list.isEmpty { empty.padding(.top, 8) } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(list.prefix(wide ? 6 : 10).enumerated()), id: \.element.id) { i, review in
                        FTReviewRow(review: review, proName: pro.name, proImage: pro.avatar, proId: pro.id, first: i == 0) {
                            ProReviewMenu(review: review, pro: pro.name) { withAnimation(.ftOut(0.35)) { hidden = ProReviewGuard.hidden } }
                        }
                    }
                }
            }
            if total > 0 {
                Button { FTHaptic.tap(); nav.push("/pros/\(pro.id)/reviews", seed: pro) } label: {
                    Text("리뷰 전체보기").ft(wide ? 15 : 14, .semibold, .ftInk3).frame(maxWidth: .infinity).frame(height: 50)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftLine))
                        .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.985))
                .padding(.top, 16)
            }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if store.reviews.reviews.isLoading, total > 0 {
            FTReviewSkeleton(count: 3)
        } else if total > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    FTStars(rating: rating, size: 13)
                    Text(String(format: "%.1f", rating)).ft(13, .bold, .ftInk)
                    Text("(\(total))").ft(12, .regular, .ftHint)
                }
                Text("상세 후기 본문은 아직 등록되지 않았습니다. 등록된 평점과 리뷰 수를 기준으로 표시합니다.").ft(14, .regular, .ftInk3, lh: 1.7)
            }
            .padding(.horizontal, 16).padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            VStack(spacing: 4) {
                Text("아직 표시할 리뷰가 없습니다").ft(14, .semibold, .ftInk)
                Text("리뷰가 등록되면 이곳에 바로 보여집니다").ft(12, .regular, .ftHint)
            }
            .padding(.vertical, 30).frame(maxWidth: .infinity)
            .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// 프리티풀의 다른 검증된 사회자
struct ProOthersSection: View {
    let pros: [FTPro]
    var wide = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(wide ? "프리티풀의 다른 검증된 사회자를 살펴보세요" : "프리티풀의 다른\n검증된 사회자를 살펴보세요").ft(wide ? 22 : 20, .bold, .ftInk, lh: 1.35)
            if wide {
                let shown = Array(pros.prefix(pros.count >= 3 ? pros.count - pros.count % 3 : pros.count))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3), spacing: 20) { ForEach(shown) { ProOtherCard(pro: $0) } }
            } else {
                ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: 12) { ForEach(pros) { ProOtherCard(pro: $0).frame(width: 150) } } }.scrollClipDisabled()
            }
        }
    }
}
