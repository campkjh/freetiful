import SwiftUI

// 업체 상세 랜딩의 뒤쪽 절 — 홀 카드 · 상품 안내 · 사진 격자 · 흐르는 키워드 · 묻고 답하기

/// ⑧ 홀 카드 — 사진에서 뽑은 색. 지금 온 카드가 살짝 떠오른다
struct PartnerHalls: View {
    let facts: PartnerFacts
    let images: [String]
    let width: CGFloat
    let open: (Int) -> Void
    @State private var active = 0

    var body: some View {
        let one = facts.halls.count == 1
        VStack(spacing: 14) {
            Group {
                if one { PartnerHead(eyebrow: "Hall", lead: "예식 방식 · 수용 인원 · 식대") { Text("\(facts.short) 홀,\n한눈에 살펴보세요") } }
                else { PartnerHead(eyebrow: "Halls", lead: "\(facts.halls.count)개 홀의 예식 방식 · 수용 인원 · 식대") { Text("홀마다 다른 조건,\n골라서 비교해 보세요") } }
            }
            .padding(.horizontal, 20)
            if one, let hall = facts.halls.first { card(hall, false).padding(.horizontal, 20).padding(.top, 14).partnerRise(.right) }
            else { PartnerRail(items: facts.halls, cardWidth: min(340, (width * 0.82).rounded()), top: 14, bottom: 18, active: $active) { i, hall in card(hall, i == active) }.partnerRise(.right) }
        }
    }

    private func card(_ hall: PartnerFacts.Hall, _ on: Bool) -> some View {
        let src = hall.images.first ?? images.first
        return FTToned(src, .scene) { tone, learn in
            let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
            VStack(alignment: .leading, spacing: 0) {
                Button { FTHaptic.tap(); if let src, let at = images.firstIndex(of: src) { open(at) } } label: {
                    Color.clear.aspectRatio(16 / 9, contentMode: .fit).overlay { FTImage(src, side: 340, onLoad: learn) }.clipped().mask(FTFade(solid: 0.5, mid: 0.78)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(hall.name) 사진 크게 보기")
                VStack(alignment: .leading, spacing: 0) {
                    Text(hall.name).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.4)
                    let meta = [hall.floor, hall.images.count > 1 ? "사진 \(hall.images.count)장" : ""].filter { !$0.isEmpty }
                    if !meta.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(Array(meta.enumerated()), id: \.offset) { i, text in
                                if i > 0 { Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10) }
                                Text(text).ft(13, .regular, tone.subColor, ls: -0.2)
                            }
                        }
                        .padding(.top, 4)
                    }
                    if !hall.price.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 6) { Text(hall.priceLabel).ft(13, .regular, tone.subColor, ls: -0.2); Text(hall.price).ft(22, .bold, .ftInk, ls: -0.6) }.padding(.top, 12)
                    }
                    if !hall.rows.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(hall.rows, id: \.label) { row in
                                HStack(alignment: .top, spacing: 7) {
                                    FTIcon("tm-TossCheck", 16, tone.subColor).padding(.top, 2)
                                    (Text(row.label).foregroundStyle(Color.ftInk).font(.ft(13.5, .semibold)) + Text(" \(row.value.partnerWhole)").foregroundStyle(Color.ftInk2)).ft(13.5, .regular, nil, lh: 1.5, ls: -0.2)
                                }
                            }
                        }
                        .padding(.top, 12)
                        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.06)).frame(height: 1) }
                        .padding(.top, 12)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 16).padding(.top, -16)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(tone.bgColor, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(tone.lineColor))
            .background { shape.fill(tone.bgColor).shadow(color: Color(ft: 0x141828, on ? 0.18 : 0), radius: 14, y: 12) }
            .offset(y: on ? -4 : 0)
            .animation(.ftOut(0.35), value: on)
        }
    }
}

/// 상품 안내 — 여덟 줄까지, 넘치면 '더 보기'
struct PartnerLongText: View {
    let title: String
    let text: String
    @State private var open = false
    @State private var cut: CGFloat = 0
    @State private var whole: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).ft(17, .bold, .ftInk, ls: -0.4)
            body(open ? nil : 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !open { cut = $0 } }
                .background(alignment: .top) { body(nil).fixedSize(horizontal: false, vertical: true).hidden().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { whole = $0 } }
                .clipped()
                .padding(.top, 10)
            if open || whole > cut + 2 {
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.4)) { open.toggle() } } label: { Text(open ? "접기" : "더 보기").ft(14, .semibold, .ftBlue).padding(.vertical, 8).contentShape(Rectangle()) }
                    .buttonStyle(FTPress())
                    .padding(.bottom, -8)
            }
        }
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PartnerInk.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .partnerRise()
    }
    private func body(_ lines: Int?) -> some View { Text(text).ft(15, .regular, .ftInk2, lh: 1.65, ls: -0.2).lineLimit(lines).frame(maxWidth: .infinity, alignment: .leading) }
}

/// ⑩ 사진 격자 — 첫 장 크게, 마지막 칸에 +N
struct PartnerGallery: View {
    let name: String
    let images: [String]
    let open: (Int) -> Void

    var body: some View {
        let shown = Array(images.prefix(6)), more = images.count - shown.count
        VStack(spacing: 0) {
            PartnerHead(eyebrow: "Gallery", center: false) { Text("사진으로 보는\n\(name)") }
            PartnerMosaic {
                ForEach(Array(shown.enumerated()), id: \.offset) { i, src in
                    Button { FTHaptic.tap(); open(i) } label: {
                        FTImage(src, side: 300)
                            .overlay { if i == shown.count - 1, more > 0 { Color.black.opacity(0.45).overlay { Text("+\(more)").ft(18, .bold, .white) } } }
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.97))
                    .accessibilityLabel("사진 \(i + 1) 크게 보기")
                }
            }
            .partnerRise()
            .padding(.top, 26)
            if images.count > 1 {
                Button { FTHaptic.tap(); open(0) } label: {
                    HStack(spacing: 2) { Text("사진 전체보기").ft(15, .semibold, .ftInk2, ls: -0.2); FTIcon("tm-TossChevronRight", 18, .ftInk2) }
                        .padding(.leading, 20).padding(.trailing, 16).frame(height: 46).background(.white, in: Capsule()).overlay(Capsule().strokeBorder(Color.ftLine))
                }
                .buttonStyle(FTPress())
                .padding(.top, 22)
            }
        }
    }
}

/// 세 칸 격자(첫 장 2×2) · 한 장이면 4:3 · 두 장이면 나란히
private struct PartnerMosaic: Layout {
    var gap: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        return CGSize(width: w, height: frames(subviews.count, w).map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, frames(subviews.count, b.width)) { view.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(f.size)) }
    }
    private func frames(_ count: Int, _ w: CGFloat) -> [CGRect] {
        if count <= 1 { return [CGRect(x: 0, y: 0, width: w, height: w * 0.75)] }
        if count == 2 { let c = (w - gap) / 2; return [CGRect(x: 0, y: 0, width: c, height: c), CGRect(x: c + gap, y: 0, width: c, height: c)] }
        let c = (w - gap * 2) / 3, step = c + gap
        let cells: [(CGFloat, CGFloat)] = [(2, 0), (2, 1), (0, 2), (1, 2), (2, 2)]
        return [CGRect(x: 0, y: 0, width: c * 2 + gap, height: c * 2 + gap)] + cells.prefix(count - 1).map { CGRect(x: $0.0 * step, y: $0.1 * step, width: c, height: c) }
    }
}

/// ⑪ 흐르는 키워드 — 두 줄이 서로 반대로
struct PartnerMarquee: View {
    let words: [String]
    var body: some View {
        let half = (words.count + 1) / 2, many = words.count >= 6
        PartnerAlive { alive in
            VStack(spacing: 10) {
                Row(words: Self.fill(many ? Array(words.prefix(half)) : words), seconds: 26, back: false, playing: alive)
                Row(words: Self.fill(many ? Array(words.dropFirst(half)) : words.reversed()), seconds: 32, back: true, playing: alive)
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        .accessibilityElement()
        .accessibilityLabel("키워드: \(words.joined(separator: ", "))")
    }
    private static func fill(_ list: [String]) -> [String] { var out = list; while out.count < 8 { out += list }; return out }

    private struct Row: View {
        let words: [String]
        let seconds: Double
        let back: Bool
        let playing: Bool
        @State private var half: CGFloat = 0
        @State private var moved = false
        var body: some View {
            // 같은 줄을 두 벌 이어 붙여 끊김 없이 돈다
            Color.clear.frame(height: 42).overlay(alignment: .leading) {
                HStack(spacing: 0) { strip.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { half = $0 }; strip }
                    .fixedSize()
                    .offset(x: moved != back ? -half : 0)
            }
            .onChange(of: playing && half > 0, initial: true) { _, on in
                if on { withAnimation(.linear(duration: seconds).repeatForever(autoreverses: false)) { moved = true } }
                else { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { moved = false } }
            }
        }
        private var strip: some View {
            HStack(spacing: 8) {
                ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                    (Text("#").foregroundStyle(PartnerInk.gradient).font(.ft(15, .bold)) + Text(word).foregroundStyle(Color.ftInk3)).ft(15, .semibold, nil, ls: -0.2).fixedSize()
                        .padding(.horizontal, 17).frame(height: 42)
                        .background(PartnerInk.card, in: Capsule()).overlay(Capsule().strokeBorder(PartnerInk.line))
                }
            }
            .padding(.trailing, 8)
        }
    }
}

/// ⑫ 묻고 답하기 — 첫 질문은 펼친 채, 한 번에 하나만 열린다
struct PartnerFaqs: View {
    let name: String
    let faqs: [PartnerFacts.Faq]
    @State private var open: Int? = 0

    var body: some View {
        VStack(spacing: 26) {
            PartnerHead(eyebrow: "FAQ") { Text("\(name),\n이것부터 확인하세요") }
            VStack(spacing: 0) {
                Rectangle().fill(PartnerInk.line).frame(height: 1)
                ForEach(Array(faqs.enumerated()), id: \.element.id) { i, faq in item(i, faq) }
            }
            .partnerRise()
        }
    }

    private func item(_ i: Int, _ faq: PartnerFacts.Faq) -> some View {
        let on = open == i
        return VStack(alignment: .leading, spacing: 0) {
            Button { FTHaptic.select(); withAnimation(.ftOut(0.4)) { open = on ? nil : i } } label: {
                HStack(alignment: .top, spacing: 10) {
                    Text("Q").foregroundStyle(PartnerInk.gradient).ft(16, .bold, nil, lh: 1.5, ls: -0.3)
                    Text(faq.q).ft(16, .semibold, .ftInk, lh: 1.5, ls: -0.3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ftHint).frame(width: 22, height: 22).rotationEffect(.degrees(on ? 45 : 0)).padding(.top, 1)
                }
                .padding(.vertical, 19).padding(.horizontal, 2).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(on ? "펼쳐짐" : "접힘")
            if on {
                Text(faq.a.partnerWhole).ft(15, .regular, .ftInk3, lh: 1.68, ls: -0.2).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 26).padding(.trailing, 34).padding(.bottom, 20)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
            Rectangle().fill(PartnerInk.line).frame(height: 1)
        }
        .clipped()
    }
}
