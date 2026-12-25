import SwiftUI

/// 기사 한 편 — 웹 BizNewsFeed 의 본문 시트. 카드에서 커지며 열리고, 연혁 기사끼리는 그 자리에서 갈아탄다
struct BizNewsArticle: View {
    @State private var id: String
    /// 큰 제목이 위로 지나갔는가 — 그때부터 머리줄이 제목을 이어받는다
    @State private var passed = false
    @State private var position = ScrollPosition(edge: .top)
    @Environment(\.ftNav) private var nav

    init(_ id: String) { _id = State(initialValue: id) }

    var body: some View {
        let item = BizNews.item(id)
        let rail = FTLayout.shared.hasRail
        ScrollView {
            if let item {
                article(item)
                    .id(id)
                    .transition(.opacity)
                    .frame(maxWidth: 740)
                    .padding(.horizontal, 24)
                    .padding(.top, rail ? 36 : 8)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
            } else {
                FTEmpty(bt("기사를 찾을 수 없어요", "Article not found", "記事が見つかりません", "找不到该文章")).padding(.top, 120)
            }
        }
        .scrollPosition($position)
        .overlay(alignment: .top) { if rail, let item { topTitle(item.title.now) } }
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar {
            HStack(spacing: FT.buttonGap) {
                FTButton(BizNewsCopy.close.now, .secondary) { nav.pop() }
                if let cta = item?.cta { FTButton(cta.label.now) { nav.push(cta.href) } }
            }
        }
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(passed ? item?.title.now ?? "" : "", style: rail ? .hidden : .clear, items: [.bizLanguage])
    }

    /// 듀오(머리줄 없음) — 옅은 흰 막 위로 제목이 또렷해진다
    private func topTitle(_ title: String) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(stops: [.init(color: .white.opacity(0.98), location: 0), .init(color: .white.opacity(0.9), location: 0.58), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 104).ignoresSafeArea()
            Text(title).ft(16, .semibold, .ftInk, lh: 1.5).lineLimit(2)
                .frame(maxWidth: 740, alignment: .leading).padding(.horizontal, 24).padding(.top, 14)
                .blur(radius: passed ? 0 : 7).offset(y: passed ? 0 : 8)
        }
        .opacity(passed ? 1 : 0)
        .animation(.ftSlide(passed ? 0.44 : 0.2), value: passed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func article(_ n: BizNews.Item) -> some View {
        let wide = BizWidth.wide
        return VStack(alignment: .leading, spacing: 0) {
            Text(n.title.now).ft(wide ? 40 : 28, .bold, .ftInk, lh: 1.4, ls: -0.2).accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 4 } action: { passed = $0 }
            HStack(spacing: 16) {
                Text(n.date).ft(wide ? 14 : 13, .regular, .ftSub, lh: 1.6).monospacedDigit()
                Color.ftLine.frame(width: 1, height: 14)
                Text(n.tagName).ft(wide ? 14 : 13, .regular, .ftSub, lh: 1.6)
            }
            .padding(.top, wide ? 20 : 16)
            hero(n).padding(.top, wide ? 36 : 28)
            if let points = n.points {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text("•").ft(wide ? 16 : 15, .regular, .ftHint, lh: 1.8).frame(width: 22, alignment: .leading).accessibilityHidden(true)
                            Text(p.now).ft(wide ? 16 : 15, .regular, .ftInk3, lh: 1.8, ls: 0)
                        }
                    }
                }
                .padding(.top, wide ? 36 : 28)
            }
            paragraph(n.lead).padding(.top, 28)
            if let body = n.body { paragraph(body).padding(.top, 20) }
            if n.photos != nil || n.videos != nil { BizNewsMedia(photos: n.photos ?? [], videos: n.videos ?? []).padding(.top, wide ? 36 : 28) }
            sources(n)
            if n.milestone != nil { journey }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func paragraph(_ text: BizText) -> some View { Text(text.now).ft(16, .regular, .ftInk2, lh: 1.85, ls: 0).fixedSize(horizontal: false, vertical: true) }

    private func hero(_ n: BizNews.Item) -> some View {
        let ratio = n.image.ratio ?? 1.6
        return VStack(alignment: .leading, spacing: 0) {
            if let video = n.video {
                FTVideo(src: video, poster: n.image.src, radius: 8, ratio: ratio)
            } else {
                Color(ft: n.image.bg).aspectRatio(ratio, contentMode: .fit)
                    .overlay { FTImage(n.image.src, side: 740, anchor: n.anchor, placeholder: Color(ft: n.image.bg)) }
                    .clipShape(.rect(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel(n.image.caption?.now ?? "")
            }
            if let caption = n.image.caption { Text(caption.now).ft(12, .regular, .ftHint, lh: 1.5, ls: 0).padding(.top, 6) }
            if let text = n.image.description { paragraph(text).padding(.top, 18) }
        }
    }

    @ViewBuilder private func sources(_ n: BizNews.Item) -> some View {
        if n.sourceNote != nil || n.sources != nil {
            VStack(alignment: .leading, spacing: 12) {
                if let note = n.sourceNote { Text(note.now).ft(12, .regular, .ftHint, lh: 1.7, ls: 0) }
                ForEach(n.sources ?? []) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        Button { nav.open(s.href) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(s.title.now).ft(13, .medium, .ftPrimary, lh: 1.6, ls: 0).multilineTextAlignment(.leading)
                                FTIcon("lu-ExternalLink", 13, .ftPrimary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(FTPress(scale: 0.99))
                        .accessibilityAddTraits(.isLink)
                        if let note = s.note { Text(note.now).ft(12, .regular, .ftHint, lh: 1.7, ls: 0) }
                    }
                }
            }
            .padding(.top, 40)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(BizNewsCopy.sources.now)
        }
    }

    /// 프리티풀이 걸어온 길 — 누르면 이 자리에서 그 기사로
    private var journey: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(BizNewsCopy.journey.now).ft(15, .bold, .ftInk, ls: -0.3).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(BizNews.milestones) { m in
                    let on = m.id == id
                    Button { select(m.id) } label: {
                        HStack(spacing: 12) {
                            Circle().fill(on ? Color.ftBlue : .white).overlay(Circle().strokeBorder(on ? Color.ftBlue : .ftDash, lineWidth: 2))
                                .frame(width: 11, height: 11)
                                .background { if on { Circle().fill(Color.ftBlueSoft).padding(-4) } }
                            Text(m.date).ft(13, on ? .semibold : .medium, on ? .ftBlue : .ftHint).monospacedDigit().frame(width: 62, alignment: .leading)
                            Text(m.milestone?.now ?? "").ft(15, on ? .bold : .medium, on ? .ftInk : .ftSub, lh: 1.45).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 9)
                        .contentShape(.rect)
                    }
                    .buttonStyle(FTPress(scale: 0.99))
                    .disabled(on)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .background(alignment: .leading) { Color.ftLine.frame(width: 1).padding(.vertical, 22).padding(.leading, 5) }
        }
        .padding(.top, 32)
    }

    private func select(_ next: String) {
        FTHaptic.select()
        withAnimation(.easeOut(duration: 0.22)) { id = next; position.scrollTo(edge: .top) }
    }
}

/// 현장 사진 · 영상 — 영상은 한 번에 하나만 돈다
private struct BizNewsMedia: View {
    let photos: [BizNews.Media]
    let videos: [BizNews.Media]
    /// 다른 영상을 틀면 1씩 늘어 그 영상은 표지로 돌아간다
    @State private var stops: [String: Int] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: BizWidth.pick(32, 40)) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { i, p in
                block(p) {
                    Button { FTPhotoViewer.show(photos.map(\.src), at: i) { "biz-photo-\(photos[$0].src)" } } label: {
                        Color.ftFill.aspectRatio(p.ratio, contentMode: .fit)
                            .overlay { FTImage(p.src, side: 740) }
                            .clipShape(.rect(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.99))
                    .ftZoomSource("biz-photo-\(p.src)", radius: 8)
                    .accessibilityLabel(p.caption.now)
                }
            }
            ForEach(videos) { v in
                block(v) {
                    FTVideo(src: v.src, poster: v.poster, radius: 8, ratio: v.ratio)
                        .id("\(v.src)|\(stops[v.src] ?? 0)")
                        .simultaneousGesture(TapGesture().onEnded { for other in videos where other.src != v.src { stops[other.src, default: 0] += 1 } })
                        .accessibilityLabel(v.caption.now)
                }
            }
        }
    }

    private func block<V: View>(_ m: BizNews.Media, @ViewBuilder _ media: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            media()
            Text(m.caption.now).ft(12, .regular, .ftHint, lh: 1.6, ls: 0).padding(.top, 6)
            if let text = m.description { Text(text.now).ft(16, .regular, .ftInk2, lh: 1.85, ls: 0).padding(.top, 14) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
