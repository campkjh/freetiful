import SwiftUI

/// 웨딩파트너 상세 — 웹 (main)/businesses/[id].
/// 사진 → 사진 색 이름 칸 → 바로가기 → 랜딩(소개 · 카드 · AI · 이용 순서 · 홀 · 사진 · 위치 · 질문) + 아래 고정 문의하기.
/// 넓으면(듀오 펼침) 왼쪽 내용 | 오른쪽 붙박이 칸(이름 · 바로가기 · 문의)
struct PartnerDetailScreen: View {
    let id: String
    private let seed: FTPartner?
    private let asks: Bool
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var store: PartnerDetailStore
    @State private var draft = PartnerDraft()
    @State private var asking = false
    @State private var size: CGSize = .zero
    @State private var top: CGFloat = 0
    @State private var photo: Int? = 0
    /// 사진을 지나 흰 머리줄이 됐나
    @State private var solid = false
    /// 열리는 움직임이 끝났나 — 그 뒤에 랜딩을 놓아 첫 장면이 끊기지 않게 한다
    @State private var settled = false

    init(_ c: FTRoutes.Context) {
        id = c["id"]
        seed = c.seed as? FTPartner
        asks = c["inquiry"] == "1"
        _store = State(initialValue: PartnerDetailStore(c["id"]))
    }

    private var view: PartnerView? { store.view }
    private var wide: Bool { size.width >= 760 }
    private var rail: Bool { FTLayout.shared.hasRail }
    private var name: String { view?.name ?? seed?.name ?? "" }
    private var images: [String] { view?.images ?? seed?.images ?? [] }

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            if store.missing { gone }
            else if images.isEmpty, let error = store.error { FTErrorView(message: error) { Task { await store.load(force: true) } } }
            else if size.width > 0 { page }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { top = $0 }
        .ftSheet(isPresented: $asking) { if let view { PartnerInquirySheet(partner: view, draft: draft) } }
        .ftBar(name, style: store.missing ? .title : rail ? .hidden : .clear, items: name.isEmpty || store.missing ? [] : [.share(share)],
               lightStatusBar: !wide && !solid && !images.isEmpty && !store.missing)
        .task { await store.load() }
        .task {
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.easeOut(duration: 0.3)) { settled = true }
        }
        .onChange(of: view != nil && settled, initial: true) { was, ready in
            // 목록의 '문의'로 들어오면 시트를 바로 연다
            if ready, !was, asks { ask() }
        }
    }

    private var page: some View {
        ScrollViewReader { proxy in
            ScrollView { if wide { wideBody(proxy) } else { phoneBody(proxy) } }
                .ignoresSafeArea(edges: wide ? [] : .top)
                .overlay(alignment: .topTrailing) { if wide { panel.padding(.vertical, 24).padding(.trailing, 24) } }
                .modifier(PartnerBottomBar(shown: !wide) { FTButton("문의하기", enabled: view != nil) { ask() } })
                .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
        }
    }

    // MARK: 폰 · 접은 듀오

    private func phoneBody(_ proxy: ScrollViewProxy) -> some View {
        FTToned(images.first, .scene) { tone, learn in
            VStack(spacing: 0) {
                Color.clear.frame(height: 0).id("top")
                if images.isEmpty { waiting } else {
                    PartnerHero(id: id, name: name, images: images, at: $photo, fade: tone.bgColor, badgeTop: rail ? 16 : top + 10, learn: learn)
                        .onGeometryChange(for: Bool.self) { [line = rail ? 140 : top + 8] in $0.frame(in: .scrollView(axis: .vertical)).maxY < line } action: { solid = $0 }
                    PartnerNameBlock(partner: view, seed: seed, tone: tone)
                        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(tone.bgColor)
                    PartnerQuickRow(items: quick).padding(.horizontal, 12).padding(.top, 20).padding(.bottom, 8)
                    if let view, settled { landing(view, proxy, size.width).transition(.opacity) } else { failed }
                }
            }
        }
    }

    // MARK: 펼친 듀오

    private var panelWidth: CGFloat { min(340, max(280, size.width * 0.34)) }

    private func wideBody(_ proxy: ScrollViewProxy) -> some View {
        let left = size.width - 24 - 24 - 28 - panelWidth
        return VStack(spacing: 0) {
            Color.clear.frame(height: 0).id("top")
            if images.isEmpty { FTShimmer().aspectRatio(4 / 3, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) } else {
                PartnerHero(id: id, name: name, images: images, at: $photo, badgeTop: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                if let view, settled { landing(view, proxy, left).transition(.opacity) } else { failed }
            }
        }
        .frame(width: max(0, left))
        .padding(.leading, 24).padding(.top, 24).padding(.bottom, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var panel: some View {
        FTToned(images.first, .scene) { tone, learn in
            let inside = VStack(alignment: .leading, spacing: 0) {
                PartnerNameBlock(partner: view, seed: seed, tone: tone)
                PartnerQuickRow(items: Array(quick.dropFirst()), fill: .white.opacity(0.7)).padding(.top, 20)
                FTButton("문의하기", enabled: view != nil) { ask() }.padding(.top, 18)
            }
            .padding(20)
            // 내용만큼만 — 소개가 길어 화면을 넘으면 칸 안에서 굴린다
            ViewThatFits(in: .vertical) {
                inside
                ScrollView { inside }.scrollIndicators(.hidden)
            }
            .frame(width: panelWidth)
            .background(tone.bgColor, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(tone.lineColor))
            .background { FTImage(images.first, side: 340, placeholder: .clear, onLoad: learn).frame(width: 1, height: 1).opacity(0.01) }
        }
    }

    // MARK: 같이 쓰는 것

    /// 목록에서 알던 사진 · 이름만 있고 나머지를 못 받았을 때
    @ViewBuilder private var failed: some View {
        if view == nil, let error = store.error { FTErrorView(message: error) { Task { await store.load(force: true) } }.frame(minHeight: 300) }
    }

    private func landing(_ view: PartnerView, _ proxy: ScrollViewProxy, _ width: CGFloat) -> some View {
        PartnerLanding(partner: view, spot: store.spot, width: width, beside: wide) { ask($0) } onLocate: {
            withAnimation(.ftOut(0.7)) { proxy.scrollTo("location", anchor: UnitPoint(x: 0.5, y: wide ? 0 : min(0.3, (top + 4) / max(400, size.height)))) }
        }
    }

    private var quick: [PartnerQuick] {
        var list = [PartnerQuick(id: "문의하기", icon: "tm-TossChatBubble") { ask() }, PartnerQuick(id: "길찾기", icon: "tm-TossDirection") { route() }]
        if let link = view?.instagram { list.append(PartnerQuick(id: "인스타그램", icon: "tm-TossCamera") { nav.open(link) }) }
        else if let link = view?.website { list.append(PartnerQuick(id: "웹사이트", icon: "tm-TossEarth") { nav.open(link) }) }
        return list + [PartnerQuick(id: "공유", icon: "tm-TossShareBox", run: share)]
    }

    private func ask(_ question: String? = nil) {
        guard view != nil else { return }
        draft.open(question)
        asking = true
    }
    private func route() { if let view { nav.open(PartnerPlace(view, store.spot).route) } }
    private func share() { nav.share(text: "\(name) · 프리티풀", path: "/businesses/\(id)") }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 12) {
            FTShimmer().aspectRatio(4 / 3, contentMode: .fit)
            Group { FTSkeleton(80, 16); FTSkeleton(192, 28); FTSkeleton(256, 16) }.padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var gone: some View { FTEmpty("업체를 찾을 수 없어요", button: "돌아가기") { nav.pop() } }
}

/// 폰에서만 붙는 아래 고정 단추
private struct PartnerBottomBar<Bar: View>: ViewModifier {
    let shown: Bool
    @ViewBuilder let bar: () -> Bar
    func body(content: Content) -> some View { if shown { content.ftBottomBar { bar().background { strip } } } else { content } }

    /// 듀오: 색 바탕이 기둥 밑까지 이어지니 단추 뒤 흰 바탕도 기둥 밑까지 잇는다(이음새가 보이지 않게)
    @ViewBuilder private var strip: some View {
        let l = FTLayout.shared
        if l.hasRail {
            GeometryReader { box in
                VStack(spacing: 0) { LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 14); Color.white }
                    .frame(width: l.railWidth, height: box.size.height + 110)
                    .offset(x: l.rail == .left ? -FT.gutter - l.railWidth : box.size.width + FT.gutter, y: -14)
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - 사진

/// 옆으로 넘기는 대표 사진 — 누르면 크게, 아래로 당기면 늘어난다. 아래쪽은 이름 칸 색으로 녹는다
struct PartnerHero: View {
    let id: String
    let name: String
    let images: [String]
    @Binding var at: Int?
    var fade: Color?
    let badgeTop: CGFloat
    var learn: ((UIImage) -> Void)?

    var body: some View {
        Color.clear.aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(images.enumerated()), id: \.offset) { i, src in
                            Button { FTPhotoViewer.show(images, at: i) { "partner-hero-\(id)-\($0)" } } label: { photo(src, i) }
                                .buttonStyle(.plain)
                                .containerRelativeFrame(.horizontal)
                                .accessibilityLabel(i == 0 ? "\(name) 사진 1 크게 보기" : "사진 \(i + 1) 크게 보기")
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $at)
                .scrollIndicators(.hidden)
                .overlay {
                    if let fade { LinearGradient(stops: [.init(color: fade.opacity(0), location: 0.55), .init(color: fade, location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false) }
                }
                .overlay(alignment: .top) {
                    // 사진 위 흰 단추 · 시계가 밝은 사진에서도 보이게
                    if fade != nil { LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom).frame(height: 128).allowsHitTesting(false) }
                }
                .ignoresSafeArea(.container, edges: fade == nil ? [] : .horizontal)   // 듀오 기둥 밑까지 한 장으로
                .visualEffect { [stretches = fade != nil] content, box in
                    let pull = stretches ? max(0, box.frame(in: .scrollView(axis: .vertical)).minY) : 0
                    return content.scaleEffect(1 + pull / max(1, box.size.height), anchor: .bottom)
                }
            }
            .overlay(alignment: .topTrailing) {
                if images.count > 1 {
                    Text("\((at ?? 0) + 1) / \(images.count)").ft(12.5, .semibold, .white, ls: -0.2).monospacedDigit().contentTransition(.numericText())
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(.black.opacity(0.36), in: Capsule())
                        .animation(.ftSnappy, value: at)
                        .padding(.trailing, 16).padding(.top, badgeTop)
                        .allowsHitTesting(false)
                }
            }
    }

    private func photo(_ src: String, _ i: Int) -> some View {
        ZStack {
            // 목록 카드가 이미 받아 둔 크기를 먼저 깔아 열릴 때 비지 않게
            if i == 0 { FTImage(src, side: 340, onLoad: learn) }
            FTImage(src, side: 420, placeholder: i == 0 ? .clear : .ftFill)
        }
        .clipped()
        .ftZoomSource("partner-hero-\(id)-\(i)", radius: 0)
    }
}

// MARK: - 이름 칸 · 바로가기

struct PartnerNameBlock: View {
    let partner: PartnerView?
    let seed: FTPartner?
    let tone: FTTone
    var body: some View {
        let place = partner?.place ?? seed?.location ?? "", count = partner?.images.count ?? seed?.photoCount ?? 0, tags = partner?.tags ?? seed?.tags ?? []
        VStack(alignment: .leading, spacing: 0) {
            Text(partner?.category ?? seed?.categories.first ?? "").ft(14, .semibold, tone.subColor, ls: -0.2)
            Text(partner?.name ?? seed?.name ?? "").ft(24, .bold, .ftInk, lh: 1.35, ls: -0.5).padding(.top, 4).accessibilityAddTraits(.isHeader)
            if let intro = partner?.intro, !intro.isEmpty { Text(intro).ft(16, .regular, .ftInk2, lh: 1.6, ls: -0.3).padding(.top, 8).transition(.opacity) }
            HStack(spacing: 6) {
                if !place.isEmpty {
                    HStack(spacing: 3) { FTIcon("tm-TossPin", 15, tone.subColor); Text(place).ft(14, .regular, tone.subColor, ls: -0.2).lineLimit(1) }
                    Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10)
                }
                HStack(spacing: 3) { FTIcon("tm-TossPicture", 15, tone.subColor); Text("사진 \(count)장").ft(14, .regular, tone.subColor, ls: -0.2) }
            }
            .frame(minHeight: 21)
            .padding(.top, 8)
            if !tags.isEmpty {
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag).ft(13, .semibold, .ftInk2, ls: -0.2).padding(.horizontal, 10).frame(height: 28)
                            .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PartnerQuick: Identifiable {
    /// 단추 이름
    let id: String
    let icon: String
    let run: () -> Void
    init(id: String, icon: String, run: @escaping () -> Void) { self.id = id; self.icon = icon; self.run = run }
}

/// 바로가기 — 칸 수만큼 고르게
struct PartnerQuickRow: View {
    let items: [PartnerQuick]
    var fill: Color = .ftFill
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button { FTHaptic.tap(); item.run() } label: {
                    VStack(spacing: 6) {
                        FTIcon(item.icon, 24, .ftInk3).frame(width: 52, height: 52).ftButtonGlass(fill, in: Circle())
                        Text(item.id).ft(13, .medium, .ftInk3, ls: -0.2)
                    }
                    .padding(.vertical, 4).frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.94))
            }
        }
    }
}
