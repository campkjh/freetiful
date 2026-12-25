import SwiftUI

/// 업체 상세 랜딩 — 웹 partner-landing/PartnerLanding 의 차례 그대로. 데이터가 없는 칸은 통째로 뺀다
struct PartnerLanding: View {
    let partner: PartnerView
    let spot: PartnerDetailStore.Spot
    /// 이 칸의 폭(펼친 듀오는 왼쪽 칸)
    let width: CGFloat
    /// 오른쪽에 붙박이 칸이 나란히 있나
    var beside = false
    /// 문의 시트를 연다(질문을 눌렀으면 그 질문을 채워서)
    let onAsk: (String?) -> Void
    let onLocate: () -> Void

    var body: some View {
        let f = partner.facts, cards = PartnerHighlight.make(partner)
        VStack(spacing: 0) {
            PartnerIntro(name: f.short, images: partner.images, width: width, open: open)
            if cards.count >= 2 { PartnerHighlights(facts: f, images: partner.images, cards: cards, width: width, open: open).padding(.top, 76) }
            PartnerAISection(facts: f, width: width, onAsk: onAsk).padding(.horizontal, 20).padding(.top, 76)
            PartnerManagerBand(width: width) { onAsk(nil) }.padding(.top, 76)
            PartnerSteps(partner: partner, spot: spot, width: width, open: { open(0) }, onAsk: { onAsk(nil) }, onLocate: onLocate)
            if !f.halls.isEmpty { PartnerHalls(facts: f, images: partner.images, width: width, open: open).padding(.top, 76) }
            if !f.sections.isEmpty { products(f).padding(.horizontal, 20).padding(.top, 76) }
            PartnerGallery(name: f.short, images: partner.images, open: open).padding(.horizontal, 20).padding(.top, f.halls.isEmpty && f.sections.isEmpty ? 64 : 76)
            if f.marquee.count >= 3 { PartnerMarquee(words: f.marquee).padding(.top, 30) }
            if !partner.address.isEmpty { PartnerLocation(partner: partner, spot: spot).padding(.horizontal, 20).padding(.top, 76) }
            PartnerFaqs(name: f.short, faqs: f.faqs).padding(.horizontal, 20).padding(.top, 76).padding(.bottom, 28)
        }
        .frame(width: width)
        // 폰 · 접은 듀오는 색 바탕이 기둥 밑까지 이어지게 두고, 옆 칸이 있을 때만 칸 폭에서 자른다
        .padding(.horizontal, beside ? 0 : 120).clipped().padding(.horizontal, beside ? 0 : -120)
    }

    private func open(_ index: Int) {
        guard partner.images.indices.contains(index) else { return }
        FTPhotoViewer.show(partner.images, at: index)
    }

    private func products(_ f: PartnerFacts) -> some View {
        VStack(spacing: 14) {
            PartnerHead(eyebrow: "Products") { Text("상품 안내") }
            ForEach(f.sections, id: \.title) { PartnerLongText(title: $0.title, text: $0.text) }
        }
    }
}

// MARK: - ① 소개 문장 + 떠 있는 사진

/// 가운데 모여 있던 사진이 스크롤을 따라 네 귀퉁이로 펼쳐지고, 그 뒤에 글이 떠오른다
struct PartnerIntro: View {
    let name: String
    let images: [String]
    let width: CGFloat
    let open: (Int) -> Void
    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    /// 자리(칸 폭 · 높이에 대한 비율) · 스크롤에 밀리는 세기 · 둥실 박자 · 펼침 차례
    private struct Spot { let x, y, w: CGFloat; let ratio: CGFloat; let right, bottom: Bool; let push: CGFloat; let beat, start, order: Double }
    private static let spots = [
        Spot(x: 0.04, y: 0.06, w: 0.34, ratio: 1.25, right: false, bottom: false, push: -14, beat: 6.4, start: 0, order: 0),
        Spot(x: 0.04, y: 0.13, w: 0.38, ratio: 0.75, right: true, bottom: false, push: -9, beat: 7.2, start: 2, order: 0.08),
        Spot(x: 0.07, y: 0.09, w: 0.29, ratio: 1, right: false, bottom: true, push: 9, beat: 5.8, start: 1, order: 0.04),
        Spot(x: 0.05, y: 0.04, w: 0.34, ratio: 1.25, right: true, bottom: true, push: 14, beat: 6.8, start: 3, order: 0.12),
    ]

    var body: some View {
        let pool = images.count > 1 ? Array(images.enumerated().dropFirst().prefix(4)) : Array(images.enumerated().prefix(1))
        PartnerAlive { alive in
            VStack(spacing: 0) {
                PartnerEyebrow("About")
                PartnerInk.name(name).ft(28, .bold, nil, lh: 1.35, ls: -0.8).padding(.top, 12)
                Text("사진부터 문의까지,\n프리티풀에서 한 번에").ft(24, .bold, .ftInk, lh: 1.5, ls: -0.6).padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .visualEffect { [height, still, copyTop = width * 0.52] content, box in
                let e = still ? 1 : Self.spread(box, top: copyTop, height: height)
                return content.offset(y: (1 - e) * 24).opacity(min(1, max(0, (e - 0.5) / 0.4)))
            }
            .padding(.horizontal, 20).padding(.top, width * 0.52).padding(.bottom, width * 0.51)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .background {
                EllipticalGradient(colors: [Color(ft: 0xF3F6FF), Color(ft: 0xF3F6FF, 0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5).scaleEffect(x: 1.2)
            }
            .overlay(alignment: .topLeading) {
                if height > 0 {
                    ForEach(0..<Self.spots.count, id: \.self) { i in
                        let spot = Self.spots[i], size = CGSize(width: width * spot.w, height: width * spot.w * spot.ratio)
                        let x = spot.right ? width * (1 - spot.x) - size.width : width * spot.x, y = spot.bottom ? height * (1 - spot.y) - size.height : height * spot.y
                        floating(i, pool.indices.contains(i) ? pool[i] : nil, spot, alive)
                            .frame(width: size.width, height: size.height)
                            .visualEffect { [width, height, still, order = spot.order, push = spot.push] content, box in
                                let sp = still ? 1 : Self.spread(box, top: y, height: height)
                                let e = min(1, max(0, (sp - order) / 0.85))
                                let drift = still ? 0 : Self.pass(box, top: y, height: height) * push
                                let away = CGSize(width: (width / 2 - (x + size.width / 2)) * (1 - e), height: (height / 2 - (y + size.height / 2)) * (1 - e) + drift)
                                return content.scaleEffect(0.42 + 0.58 * e).offset(away).opacity(min(1, e * 1.8))
                            }
                            .offset(x: x, y: y)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func floating(_ i: Int, _ photo: (offset: Int, element: String)?, _ spot: Spot, _ alive: Bool) -> some View {
        let frame = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Group {
            if let photo {
                Button { FTHaptic.tap(); open(photo.offset) } label: { FTImage(photo.element, side: 300, placeholder: Color(ft: 0xEEF1F5)).clipShape(frame) }
                    .buttonStyle(FTPress(scale: 0.96))
                    .accessibilityLabel("사진 \(photo.offset + 1) 크게 보기")
            } else {
                frame.fill(PartnerInk.gradient).overlay { PartnerStar().fill(.white).frame(width: 24, height: 24) }.accessibilityHidden(true)
            }
        }
        .shadow(color: Color(ft: 0x1C2860, 0.16), radius: 10, y: 8)
        .modifier(PartnerBob(on: alive, beat: spot.beat, start: spot.start))
    }

    /// 칸 위끝이 화면 85% 높이일 때 0 → 칸 가운데가 화면 42% 높이에 올 때 1(처음 · 끝이 느리게)
    nonisolated private static func spread(_ box: GeometryProxy, top y: CGFloat, height: CGFloat) -> CGFloat {
        let page = box.bounds(of: .scrollView(axis: .vertical))?.height ?? 800, top = box.frame(in: .scrollView(axis: .vertical)).minY - y
        let start = page * 0.85, end = page * 0.42 - height / 2
        let raw = max(0, min(1, (start - top) / max(1, start - end)))
        return raw < 0.5 ? 2 * raw * raw : 1 - pow(-2 * raw + 2, 2) / 2
    }
    /// 칸 가운데가 화면 가운데에 올 때 0, 위로 지나가면 +1 쪽
    nonisolated private static func pass(_ box: GeometryProxy, top y: CGFloat, height: CGFloat) -> CGFloat {
        let page = box.bounds(of: .scrollView(axis: .vertical))?.height ?? 800, top = box.frame(in: .scrollView(axis: .vertical)).minY - y
        return max(-1, min(1, (page / 2 - (top + height / 2)) / (page / 2 + height / 2)))
    }
}

/// 액자째 둥실(위로 7)
private struct PartnerBob: ViewModifier {
    let on: Bool
    let beat, start: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content.offset(y: up ? -7 : 0)
            .onChange(of: on, initial: true) { _, on in
                if on { withAnimation(.easeInOut(duration: beat / 2).repeatForever(autoreverses: true).delay(start * 0.2)) { up = true } }
                else { withAnimation(.easeOut(duration: 0.3)) { up = false } }
            }
    }
}

/// 네 갈래 별(웹 AI_STAR_PATH)
struct PartnerStar: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 100 * r.width, y: r.minY + y / 100 * r.height) }
        var path = Path()
        path.move(to: p(50, 0))
        path.addCurve(to: p(100, 50), control1: p(54.2, 31), control2: p(67.9, 45.3))
        path.addCurve(to: p(50, 100), control1: p(67.9, 54.7), control2: p(54.2, 69))
        path.addCurve(to: p(0, 50), control1: p(45.8, 69), control2: p(32.1, 54.7))
        path.addCurve(to: p(50, 0), control1: p(32.1, 45.3), control2: p(45.8, 31))
        path.closeSubpath()
        return path
    }
}
