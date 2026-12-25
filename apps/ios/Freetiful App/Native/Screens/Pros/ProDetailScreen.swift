import SwiftUI

/// 사회자 상세 — 웹 (main)/pros/[id]. 폰은 한 줄 배치 + 아래 고정 문의 단추,
/// 넓으면(듀오 펼침) PC 처럼 왼쪽 내용 | 오른쪽 붙박이 칸(이름 · 별점 · 문의)
struct ProDetailScreen: View {
    private enum Part: String, CaseIterable { case desc, info, reviews }
    let id: String
    let seed: FTPro?
    private let start: String
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var store: ProDetailStore
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 700
    @State private var passed: Set<String> = []
    @State private var pinned = false
    @State private var asking = false
    @State private var began = false
    @Namespace private var pill

    init(_ c: FTRoutes.Context) {
        id = c["id"]
        seed = c.seed as? FTPro ?? FTPro.feed.value?.first { $0.id == c["id"] }
        start = c["inquiry"] == "1" ? "inquiry" : c["tab"] == "reviews" ? "reviews" : ""
        _store = State(initialValue: ProDetailStore(c["id"]))
    }

    private var pro: ProDetail? { store.detail.value }
    private var wide: Bool { width >= 760 }
    private var title: String { pro?.title ?? seed.map { "\($0.categories.first ?? "사회자") \($0.name)" } ?? "" }
    private var rating: Double { store.rating(seed) }
    private var total: Int { store.total(seed) }

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            if pro == nil, seed == nil, store.detail.error != nil { failure } else { page }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { width = $0.width; height = $0.height }
        .ftSheet(isPresented: $asking) { if let pro { ProInquirySheet(pro: pro) { room in sent(room) } } }
        .ftBar(title, style: FTLayout.shared.hasRail ? .hidden : .clear, items: wide || title.isEmpty ? [] : [.share(share)])
        .task {
            ProDetailStore.remember(id)
            await store.load()
        }
    }

    private var page: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if width > 0 { if wide { wideBody(proxy) } else { phoneBody(proxy) } }
            }
            // 당겨서 새로고침은 두지 않는다 — 카드에서 커지며 열린 화면은 아래로 끌면 카드로 돌아간다
            .overlay(alignment: .top) { if pinned, pro != nil { pinnedTabs(proxy) } }
            .overlay(alignment: .topTrailing) { if wide { panel(proxy).padding(.top, 24).padding(.trailing, 24) } }
            .modifier(Bottom(shown: !wide) { inquiryButton })
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
            .onChange(of: pro != nil, initial: true) { _, ready in if ready { begin(proxy) } }
        }
    }

    /// 주소가 ?inquiry=1 이면 문의 창을, ?tab=reviews 면 리뷰로 — 자료가 뜬 뒤 한 번만
    private func begin(_ proxy: ScrollViewProxy) {
        guard !began else { return }
        began = true
        guard !start.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if start == "inquiry" { inquire() } else { go(.reviews, proxy) }
        }
    }

    // MARK: 폰 · 접은 듀오

    private func phoneBody(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).id("top")
            ProPhotoRow(id: id, images: images, width: width).padding(.top, FTLayout.shared.hasRail ? 14 : 8)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    Text(title).ft(18, .bold, .ftInk, lh: 1.4)
                    if isVerified { ProVerifiedBadges() }
                    Spacer(minLength: 8)
                    if isVerified { ProVerifiedChip().fixedSize() }
                }
                if !tags.isEmpty { ProTags(tags: tags).padding(.top, 8) }
                HStack(spacing: 8) {
                    ProTwinkleStars(rating: rating)
                    Text(String(format: "%.1f", rating)).ft(18, .bold, .ftInk)
                    Text("(\(total))").ft(13, .regular, .ftHint)
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, 20).padding(.top, 24)
            if let pro {
                if store.list.contains(where: { !$0.text.isEmpty }) { ProFloatingReviews(reviews: store.list) { go(.reviews, proxy) }.padding(.top, 8).transition(.opacity) }
                VStack(alignment: .leading, spacing: 0) {
                    if !pro.career.isEmpty {
                        ProSectionHead(title: "주요 경력", icon: "trophy", size: .small).padding(.top, 28).padding(.bottom, 6)
                        ProCareerList(lines: pro.career)
                    }
                    tabs(proxy).padding(.top, 24).padding(.horizontal, -4)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY < 4 } action: { pinned = $0 }
                    if hasAbout {
                        anchor(.desc)
                        ProAboutSection(pro: pro).padding(.top, 28)
                    }
                    if !pro.articles.isEmpty { ProPressSection(articles: pro.articles).proReveal().padding(.top, 44) }
                    if !store.otherPros().isEmpty { ProOthersSection(pros: store.otherPros()).proReveal().padding(.top, 48) }
                    anchor(.info)
                    ProInfoSection(pro: pro, rating: rating).proReveal().padding(.top, 48)
                    anchor(.reviews)
                    ProReviewsSection(pro: pro, store: store, rating: rating, total: total).padding(.top, 48)
                    ProSectionHead(title: "사회자 FAQ", icon: "bulb").padding(.top, 48).padding(.bottom, 4)
                    ProFaqList(items: ProFaqList.items(pro))
                    ProRefundBox().padding(.top, 28).padding(.bottom, 28)
                }
                .padding(.horizontal, 20)
            } else { waiting.padding(.horizontal, 20).padding(.top, 28) }
        }
        .ftReadable(680)
    }

    // MARK: 펼친 듀오(PC 배치)

    private var panelWidth: CGFloat { min(340, max(272, width * 0.33)) }

    private func wideBody(_ proxy: ScrollViewProxy) -> some View {
        let left = width - 24 - 24 - 28 - panelWidth
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).id("top")
            HStack(spacing: 6) {
                Button { FTHaptic.tap(); nav.push("/pros") } label: { Text("사회자 찾기").ft(14, .regular, .ftHint) }.buttonStyle(FTPress())
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.ftMute)
                Text(pro?.name ?? seed?.name ?? "").ft(14, .semibold, .ftInk3)
            }
            .padding(.top, 24).padding(.bottom, 16)
            ProPhotoRow(id: id, images: images, width: left, wide: true)
            if let pro {
                let texts = store.list.filter { !$0.text.isEmpty }
                if !texts.isEmpty {
                    HStack {
                        Text("최근 받은 리뷰").ft(18, .bold, .ftInk)
                        Spacer()
                        Button { go(.reviews, proxy) } label: {
                            HStack(spacing: 1) { Text("전체보기").ft(14, .medium, .ftSub); Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ftHint) }
                        }
                        .buttonStyle(FTPress())
                    }
                    .padding(.top, 32)
                    ProFloatingReviews(reviews: texts, columns: min(2, texts.count)) { go(.reviews, proxy) }
                }
                if !pro.career.isEmpty {
                    ProSectionHead(title: "주요 경력", icon: "trophy").padding(.top, 28).padding(.bottom, 6)
                    ProCareerList(lines: pro.career, size: 15)
                }
                tabs(proxy).frame(maxWidth: 480).padding(.top, 28)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY < 4 } action: { pinned = $0 }
                if hasAbout {
                    anchor(.desc)
                    ProAboutSection(pro: pro, wide: true).padding(.top, 36)
                }
                if !pro.articles.isEmpty { ProPressSection(articles: pro.articles, wide: true).proReveal().padding(.top, 56) }
                anchor(.info)
                ProInfoSection(pro: pro, rating: rating, wide: true).proReveal().padding(.top, 56)
                anchor(.reviews)
                ProReviewsSection(pro: pro, store: store, rating: rating, total: total, wide: true).padding(.top, 56)
                ProSectionHead(title: "사회자 FAQ", icon: "bulb", size: .wide).padding(.top, 56).padding(.bottom, 4)
                ProFaqList(items: ProFaqList.items(pro), size: 16)
                ProRefundBox().padding(.top, 36)
                if !store.otherPros().isEmpty { ProOthersSection(pros: store.otherPros(), wide: true).proReveal().padding(.top, 56) }
            } else { waiting.padding(.top, 28) }
        }
        .frame(width: max(0, left), alignment: .leading)
        .padding(.leading, 24).padding(.bottom, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func panel(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                FTImage(images.first, side: 60, anchor: UnitPoint(x: 0.5, y: 0.2)).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).ft(21, .bold, .ftInk, lh: 1.25).lineLimit(2)
                    if isVerified { HStack(spacing: 6) { ProVerifiedBadges(size: 18); ProVerifiedChip() } }
                }
            }
            if !tags.isEmpty { ProTags(tags: tags).padding(.top, 16) }
            HStack(spacing: 8) {
                ProTwinkleStars(rating: rating, size: 17)
                Text(String(format: "%.1f", rating)).ft(20, .bold, .ftInk)
                Button { FTHaptic.tap(); go(.reviews, proxy) } label: { Text("리뷰 \(total)개").ft(14, .regular, .ftHint).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(FTPress())
            }
            .padding(.top, 16)
            HStack(spacing: 8) {
                inquiryButton
                Button { FTHaptic.tap(); share() } label: {
                    FTIcon("lu-Share2", 20, .ftInk3).frame(width: 48, height: 48).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress())
                .accessibilityLabel("공유하기")
            }
            .padding(.top, 18)
            HStack(spacing: 5) {
                Image("icon-pro-detail-clock").resizable().scaledToFit().frame(width: 16, height: 16)
                Text("평균 응답 \(pro?.response ?? "1시간 이내")").ft(13, .regular, .ftHint).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.top, 14)
        }
        .padding(20)
        .frame(width: panelWidth)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3)))
    }

    // MARK: 같이 쓰는 것

    private var images: [String] { pro?.images ?? seed.map { $0.images.isEmpty ? [$0.photo].filter { !$0.isEmpty } : $0.images } ?? [] }
    private var tags: [String] { pro?.tags ?? Array((seed?.tags ?? []).prefix(5)) }
    private var isVerified: Bool { pro?.isVerified ?? seed?.isPartner ?? false }
    private var hasAbout: Bool { pro.map { $0.html != nil || !$0.videos.isEmpty } ?? false }
    private var parts: [Part] { hasAbout ? Part.allCases : [.info, .reviews] }
    private var current: Part { parts.last { passed.contains($0.rawValue) } ?? parts[0] }

    private var inquiryButton: some View { FTButton("이 사회자에게 문의하기", enabled: pro != nil, action: inquire) }

    private func tabs(_ proxy: ScrollViewProxy, _ spot: String = "inline") -> some View {
        HStack(spacing: 0) {
            ForEach(parts, id: \.self) { part in
                let on = current == part
                Button { FTHaptic.select(); go(part, proxy) } label: {
                    Text(part == .desc ? "서비스 설명" : part == .info ? "사회자 정보" : "리뷰 (\(total))")
                        .ft(wide ? 14 : 13, on ? .bold : .semibold, on ? Color(ft: 0x2B313D) : Color(ft: 0xA4ABBA))
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background { if on { RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.white).shadow(color: .black.opacity(0.06), radius: 3, y: 1).matchedGeometryEffect(id: spot, in: pill) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(ft: 0xF2F3F5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.ftSlide(0.5), value: current)
    }

    /// 스크롤하면 위에 붙는 같은 탭
    private func pinnedTabs(_ proxy: ScrollViewProxy) -> some View {
        PinnedBar(content: tabs(proxy, "pinned").frame(maxWidth: wide ? 480 : 680).padding(.horizontal, wide ? 0 : 16))
            .padding(.leading, wide ? 24 : 0).padding(.trailing, wide ? panelWidth + 52 : 0)
    }
    private struct PinnedBar<Content: View>: View {
        let content: Content
        var body: some View { content.padding(.top, 6).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.padding(.horizontal, -24).ignoresSafeArea(edges: .top)) }
    }

    /// 섹션 시작점 — 탭을 누르면 여기로, 지나가면 그 탭이 켜진다
    private func anchor(_ part: Part) -> some View {
        Color.clear.frame(height: 0).id(part.rawValue)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY < 90 } action: { on in
                if on { passed.insert(part.rawValue) } else { passed.remove(part.rawValue) }
            }
    }
    private func go(_ part: Part, _ proxy: ScrollViewProxy) {
        withAnimation(.ftOut(0.6)) { proxy.scrollTo(part.rawValue, anchor: UnitPoint(x: 0.5, y: 34 / max(300, height))) }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 0) {
            FTSkeleton(120, 18)
            ForEach(0..<3, id: \.self) { _ in FTSkeleton(nil, 16).padding(.top, 14) }
            FTSkeleton(nil, 44, radius: 16).padding(.top, 28)
            FTShimmer().aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).padding(.top, 24)
            if store.detail.error != nil {
                FTEmpty("내용을 불러오지 못했어요", "잠시 후 다시 시도해 주세요", button: "다시 시도") { Task { await store.load(force: true) } }.padding(.top, 32)
            }
        }
    }

    private var failure: some View {
        FTEmpty("사회자를 찾을 수 없습니다", "요청하신 사회자 정보를 불러올 수 없습니다.\n다시 시도해 주세요.", icon: "ic-HeaderSearch", button: "다시 시도") { Task { await store.load(force: true) } }
    }

    // MARK: 하는 일

    private func share() { nav.share(text: "\(title) · 프리티풀", path: "/pros/\(id)") }

    private func inquire() {
        guard let pro else { return }
        guard let me = FTSession.shared.user, FTSession.shared.isLoggedIn else {
            // 로그인하면 화면이 처음으로 돌아가므로 이 사회자를 다시 열어 문의를 이어 간다
            nav.login { FTNav.shared.push("/pros/\(id)?inquiry=1", seed: seed) }
            return
        }
        if me.id == pro.userId { nav.toast("본인 프로필에는 문의할 수 없어요"); return }
        asking = true
    }

    private func sent(_ room: String?) {
        Task {
            try? await Task.sleep(for: .milliseconds(320))   // 시트가 내려간 뒤에
            if let room { nav.push("/chat/\(room)") } else { nav.toast("문의요청이 완료되었습니다.") }
        }
    }

    private struct Bottom<Bar: View>: ViewModifier {
        let shown: Bool
        @ViewBuilder let bar: () -> Bar
        func body(content: Content) -> some View { if shown { content.ftBottomBar(bar) } else { content } }
    }
}
