import SwiftUI

/// 홈 '전체' 칸 — 바로가기 → 분류 → 배너 → BEST → 사회자 카드 → 웨딩파트너. 듀오를 펼치면 PC 첫 화면 배치
struct HomeAll: View {
    let store: HomeStore
    let safe: EdgeInsets
    /// 다른 안내가 떠 있는 동안 퀵매칭 말풍선 숨김
    var quietBubble = false
    @Environment(\.ftNav) private var nav
    private var layout: FTLayout { .shared }
    private var side: CGFloat { layout.isWide ? 16 : 10 }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if layout.isWide { HomeHero().padding(.horizontal, side).padding(.top, 6) } else { HomeShortcuts(quiet: quietBubble).padding(.horizontal, side).zIndex(2) }
                HomeCategories().padding(.top, layout.isWide ? 20 : 8)
                if !layout.isWide { HomeBanner(items: HomeBannerItem.all).padding(.horizontal, side).padding(.top, 10) }
                best.padding(.top, layout.isWide ? 32 : 16)
                pros("프리티풀의 더 많은 결혼식 사회자", "고객 만족도가 높은 사회자를 만나보세요", icon: "web-category-icons-wedding-mc-icon", list: store.more, key: "more", path: "/pros")
                    .padding(.top, 48)
                pros("프리티풀의 행사 사회자", "기업행사와 컨퍼런스에 어울리는 사회자를 만나보세요", icon: "web-category-icons-event-mc-icon", list: store.event, key: "event",
                     path: FTRoutes.path("/pros", ["category": "전문행사사회자"]))
                    .padding(.top, 48)
                partners.padding(.top, 48)
            }
        }
        .contentMargins(.top, safe.top + HomeHeader.height, for: .scrollContent)
        .contentMargins(.bottom, safe.bottom + 40, for: .scrollContent)
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, next in store.isTouching = next != .idle }
        .refreshable { await store.load(force: true) }
    }

    // MARK: BEST

    private var best: some View {
        VStack(spacing: 0) {
            HomeSectionHead(icon: "web-trophy", size: 40, title: "BEST 결혼식 사회자", desc: "검증된 인기 사회자") { nav.push("/pros") }
                .padding(.horizontal, side)
            let list = store.best
            if list.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        FTShimmer().aspectRatio(3 / 5, contentMode: .fit).clipShape(Capsule()).padding(.top, i == 1 ? 0 : 20)
                    }
                }
                .padding(.horizontal, side).padding(.vertical, 16)
            } else if layout.isRoomy {
                // 넓으면 1등부터 다섯 명
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(list.prefix(5).enumerated()), id: \.element.id) { i, pro in HomeBestCard(pro: pro, rank: i + 1) }
                }
                .padding(.horizontal, side).padding(.vertical, 16)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach([1, 0, 2].filter { $0 < list.count }, id: \.self) { i in
                        HomeBestCard(pro: list[i], rank: i + 1).padding(.top, i == 0 ? 0 : 20).ftRise(0.05 + Double(i) * 0.07)
                    }
                }
                .padding(.horizontal, side).padding(.vertical, 16)
            }
        }
    }

    // MARK: 사회자 카드

    private func pros(_ title: String, _ desc: String, icon: String, list: [FTPro], key: String, path: String) -> some View {
        let columns = layout.isRoomy ? layout.columns(min: 186, max: 4, gap: 12) : 2
        let count = columns == 2 ? 6 : columns == 3 ? 6 : 8
        return VStack(spacing: 24) {
            HomeSectionHead(icon: icon, size: 48, title: title, desc: desc) { nav.push(path) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
                if list.isEmpty {
                    ForEach(0..<min(count, 4), id: \.self) { _ in FTToneCardSkeleton() }
                } else {
                    ForEach(list.prefix(count)) { FTProToneCard(pro: $0, zoom: "home-\(key)-\($0.id)") }
                }
            }
        }
        .padding(.horizontal, side)
    }

    // MARK: 웨딩파트너

    @ViewBuilder private var partners: some View {
        if let sections = store.partners.value {
            LazyVStack(spacing: 28) {
                ForEach(sections) { section in
                    let path = FTRoutes.path("/businesses", ["category": section.category])
                    VStack(spacing: 16) {
                        HomeSectionHead(icon: FTPartnerKind.image(section.category), size: 48, title: section.category, desc: "프리티풀이 엄선한 \(section.category) 업체를 만나보세요") { nav.push(path) }
                            .padding(.horizontal, side)
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 8) {
                                ForEach(section.items) { item in
                                    FTPartnerToneCard(partner: item, zoom: "home-\(section.category)-\(item.id)").frame(width: partnerWidth)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .contentMargins(.horizontal, side, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned)
                        .scrollClipDisabled()
                    }
                }
            }
        } else if store.partners.showsSkeleton {
            HStack(spacing: 8) { ForEach(0..<2, id: \.self) { _ in FTToneCardSkeleton(ratio: 16 / 9).frame(width: partnerWidth) } }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, side)
        }
    }
    private var partnerWidth: CGFloat {
        let inner = layout.width - side * 2
        return (layout.isWide ? (inner - 16) / 3 : layout.isRoomy ? (inner - 8) / 2 : inner * 0.78).rounded()
    }
}

// MARK: - 섹션 머리(그림 · 제목 · 설명 · 전체보기)

struct HomeSectionHead: View {
    let icon: String
    var size: CGFloat = 48
    let title: String
    let desc: String
    let action: () -> Void

    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 8) {
                Image(icon).resizable().scaledToFit().frame(width: size, height: size)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).ft(18, .semibold, Color(ft: 0x111827), ls: -0.45).lineLimit(1).minimumScaleFactor(0.85)
                    Text(desc).ft(14, .regular, Color(ft: 0x9CA3AF), ls: -0.2).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    Text("전체보기").ft(13, .medium, Color(ft: 0x9CA3AF), ls: -0.2)
                    Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color(ft: 0x9CA3AF))
                }
                .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
        .accessibilityLabel("\(title) 전체보기")
    }
}

// MARK: - BEST 한 사람(알약 액자 + 메달)

struct HomeBestCard: View {
    let pro: FTPro
    let rank: Int
    @Environment(\.ftNav) private var nav
    private var line: Color { rank == 1 ? Color(ft: 0xFBBF24) : rank == 2 ? Color(ft: 0xD1D5DB) : rank == 3 ? Color(ft: 0xCD7F32) : Color(ft: 0xE5E8EB) }
    private var medal: String? { rank == 1 ? "web-group-1707482189" : rank == 2 ? "web-group-1707482188" : rank == 3 ? "web-group-1707482190" : nil }

    var body: some View {
        let id = "best-\(pro.id)"
        FTToned(pro.photo, .portrait) { tone, learn in
            Button { FTHaptic.tap(); nav.push("/pros/\(pro.id)", zoom: id, seed: pro) } label: {
                Color.clear.aspectRatio(3 / 5, contentMode: .fit)
                    .overlay {
                        GeometryReader { box in
                            FTImage(pro.photo, side: 200, anchor: UnitPoint(x: 0.5, y: 0.18), onLoad: learn)
                                .frame(width: box.size.width, height: box.size.height * 0.7)
                                .mask(FTFade())
                            VStack(spacing: 3) {
                                Text(pro.name).ft(15, .bold, .ftInk, ls: -0.3).lineLimit(1)
                                Text(pro.career > 0 ? "경력 \(pro.career)년" : "경력 확인중").font(.ft(12.5, .medium)).tracking(-0.2).foregroundStyle(tone.subColor).lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .frame(width: box.size.width)
                            .frame(height: box.size.height * 0.9, alignment: .bottom)
                        }
                    }
                    .background(tone.bgColor)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(line, lineWidth: 1.4))
                    .overlay(alignment: .bottom) { if let medal { Image(medal).resizable().scaledToFit().frame(width: 29, height: 18).offset(y: 7) } }
            }
            .buttonStyle(FTPress(scale: 0.97))
            .accessibilityLabel("\(rank)위 \(pro.name) 사회자 · 경력 \(pro.career)년")
        }
        .ftZoomSource(id, radius: 56)
    }
}

// MARK: - 분류 열 칸(펼치면 한 줄)

struct HomeCategories: View {
    @Environment(\.ftNav) private var nav
    private struct Cell: Identifiable { let title: String; let image: String; let path: String; var id: String { title } }
    private var cells: [Cell] {
        let mc = [Cell(title: "결혼식사회자", image: "web-category-icons-wedding-mc-icon", path: FTRoutes.path("/pros", ["category": "결혼식사회자"])),
                  Cell(title: "행사사회자", image: "web-category-icons-event-mc-icon", path: FTRoutes.path("/pros", ["category": "전문행사사회자"])),
                  Cell(title: "외국어사회자", image: "web-category-icons-foreign-mc", path: FTRoutes.path("/pros", ["category": "외국어사회자"]))]
        let partner = ["웨딩홀", "드레스", "피부과", "스튜디오", "헤어", "메이크업", "스냅"].map { Cell(title: $0, image: FTPartnerKind.image($0), path: FTRoutes.path("/businesses", ["category": $0])) }
        return (FTLayout.shared.isWide ? [Cell(title: "비즈", image: "web-category-icons-biz", path: "/biz")] : []) + mc + partner
    }

    var body: some View {
        let wide = FTLayout.shared.isWide
        let list = cells
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: wide ? list.count : 5), spacing: 12) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, cell in
                Button { FTHaptic.tap(); nav.push(cell.path) } label: {
                    VStack(spacing: 6) {
                        Image(cell.image).resizable().scaledToFit().frame(width: 44, height: 44)
                            .frame(width: 60, height: 60)
                            .background(FTPartnerKind.tile(cell.image), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        Text(cell.title).ft(12, .medium, Color(ft: 0x51535C), ls: -0.3).lineLimit(1).fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.94))
                .ftRise(0.12 + Double(i) * 0.03)
            }
        }
        .padding(.horizontal, wide ? 12 : 10)
        .padding(.vertical, 8)
    }
}

// MARK: - 바로가기 두 장(+ 퀵매칭 말풍선)

private struct HomeCTAKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

struct HomeShortcuts: View {
    var quiet = false
    @Environment(\.ftNav) private var nav

    var body: some View {
        let two = FTLayout.shared.isRoomy
        let layout = two ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        layout {
            card("결혼식사회자", "퀵매칭", "빠른찾기", image: "web-home-shortcut-quick-match-blue", anchor: true) { nav.push("/quick-match") }.ftRise(0.05)
            card("예비부부 커뮤니티", "웨딩숲", "구경하기", image: "web-home-shortcut-wedding-forest") { nav.push("/community") }.ftRise(0.15)
        }
        .overlayPreferenceValue(HomeCTAKey.self) { anchor in
            GeometryReader { box in
                if let anchor {
                    let r = box[anchor]
                    HomeQuickBubble(tailX: r.midX) { nav.push("/quick-match") }
                        .frame(width: two ? (box.size.width - 10) / 2 : box.size.width)
                        .offset(y: r.maxY + 5)
                        .opacity(quiet ? 0 : 1).allowsHitTesting(!quiet).animation(.easeOut(duration: 0.25), value: quiet)
                }
            }
        }
    }

    private func card(_ small: String, _ title: String, _ cta: String, image: String, anchor: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Color.ftFill.aspectRatio(8 / 3, contentMode: .fit)
                .overlay { Image(image).resizable().scaledToFill() }
                .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .black.opacity(0.14), location: 0.42), .init(color: .clear, location: 0.68)], startPoint: .leading, endPoint: .trailing) }
                .overlay(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(small).ft(13.5, .medium, .white.opacity(0.9), ls: -0.2)
                        Text(title).ft(21, .bold, .white, lh: 1.35, ls: -0.4)
                        HStack(spacing: 3) {
                            Text(cta).ft(13, .semibold, .white, ls: -0.2)
                            Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                        }
                        .padding(.leading, 12).padding(.trailing, 10).frame(height: 28)
                        .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.35) }
                        .background(Color.white.opacity(0.2), in: Capsule())
                        .anchorPreference(key: HomeCTAKey.self, value: .bounds) { anchor ? $0 : nil }
                        .padding(.top, 10)
                    }
                    .padding(.leading, 20)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityLabel("\(small) \(title), \(cta)")
    }
}

/// '맞춤 사회자, 1분 만에 찾아요' — 빠른찾기 단추에서 톡 튀어나오는 말풍선. × 를 누르면 30분 숨김
private struct HomeQuickBubble: View {
    let tailX: CGFloat
    let action: () -> Void
    @State private var phase = 0   // 0 숨음 · 1 보임 · 2 나감
    private static let key = "home.qmBubble.hideUntil"

    var body: some View {
        ZStack(alignment: .top) {   // Group 이면 비었을 때 .task 가 돌지 않는다
            Color.clear.frame(height: 0)
            if phase == 1 {
                FTBubble(tail: .top(tailX), onClose: close, action: action) {
                    FTFlame().frame(width: 28, height: 28)
                } title: {
                    FTBubbleTitle("맞춤 사회자, 1분 만에 찾아요.", colors: FTBubbleTitle.blue)
                } sub: {
                    Text("빠른찾기로 딱 맞는 사회자 추천받기").ft(15, .medium, .ftSub, ls: -0.2)
                }
                .transition(.ftBubble(UnitPoint(x: 0.18, y: 0)))
            }
        }
        .task {
            guard phase == 0, FTStore.double(Self.key) < Date().timeIntervalSince1970 else { return }
            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { phase = 1 }
        }
        .accessibilityElement(children: .contain)
    }
    private func close() {
        FTStore.set(Self.key, Date().timeIntervalSince1970 + 1800)
        withAnimation(.easeIn(duration: 0.18)) { phase = 2 }
    }
}

// MARK: - 듀오를 펼쳤을 때 첫머리(PC 첫 화면) — 큰 배너 + 세로 카드 둘

struct HomeHero: View {
    @Environment(\.ftNav) private var nav
    var body: some View {
        // 높이가 다 같게: 4:3 배너 · 907:1735 세로 카드 둘 · 사이 16
        GeometryReader { box in
            let h = (box.size.width - 32) / (4 / 3 + 2 * 907 / 1735)
            HStack(spacing: 16) {
                HomeBanner(items: HomeBannerItem.wide, ratio: 4 / 3, big: true).frame(width: h * 4 / 3, height: h)
                tall("web-home-pc-quick-match-tall", "결혼식사회자", "퀵매칭", "빠른찾기") { nav.push("/quick-match") }.frame(height: h)
                tall("web-home-pc-wedding-forest-tall", "예비부부 커뮤니티", "웨딩숲", "구경하기") { nav.push("/community") }.frame(height: h)
            }
        }
        .aspectRatio(heroRatio, contentMode: .fit)
    }
    private var heroRatio: CGFloat {
        let w = FTLayout.shared.width - 32
        return w / ((w - 32) / (4 / 3 + 2 * 907 / 1735))
    }
    private func tall(_ image: String, _ small: String, _ title: String, _ cta: String, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Color.ftFill
                .overlay { Image(image).resizable().scaledToFill() }
                .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0.08), location: 0.4), .init(color: .clear, location: 0.6)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(small).ft(13.5, .medium, .white.opacity(0.9), ls: -0.2)
                        Text(title).ft(23, .bold, .white, lh: 1.35, ls: -0.4)
                    }
                    .padding(18)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 3) {
                        Text(cta).ft(13.5, .semibold, .white, ls: -0.2)
                        Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                    }
                    .padding(.leading, 13).padding(.trailing, 11).frame(height: 32)
                    .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.6) }
                    .padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityLabel("\(small) \(title), \(cta)")
    }
}
