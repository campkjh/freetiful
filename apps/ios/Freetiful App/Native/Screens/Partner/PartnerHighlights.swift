import SwiftUI

/// '고를 때 보는 것' 카드 한 장 — 식대 · 보증 인원은 그림 카드, 나머지는 업체 사진 카드
struct PartnerHighlight: Identifiable {
    let id: String
    var label = ""
    var value = ""
    /// 업체 사진 차례(그림 카드면 nil)
    var photo: Int?
    var tags: [String] = []
    /// 그림을 자르는 자리
    var anchor = UnitPoint.center

    static func make(_ partner: PartnerView) -> [PartnerHighlight] {
        var out: [PartnerHighlight] = [], used = 0
        let count = partner.images.count
        func next() -> Int { defer { used += 1 }; return count > 0 ? used % count : 0 }
        for f in partner.facts.facts where f.id != "category" {
            if f.id == "meal" || f.id == "guarantee" { out.append(.init(id: f.id, label: f.label, value: f.value, anchor: UnitPoint(x: 0.5, y: f.id == "meal" ? 0.58 : 1))) }
            else { out.append(.init(id: f.id, label: f.label, value: f.value, photo: next())) }
        }
        if partner.tags.count >= 2 { out.append(.init(id: "tags", label: "이런 키워드로 찾아요", photo: next(), tags: Array(partner.tags.prefix(6)))) }
        // 정보가 적은 업체는 아직 안 쓴 사진으로 채운다
        while out.count < 4, used < count { let at = next(); out.append(.init(id: "ph-\(at)", photo: at)) }
        return Array(out.prefix(8))
    }
}

/// ③ 넘겨 보는 카드 — 왼쪽에 온 카드만 또렷하다(손가락을 따라 이어서)
struct PartnerHighlights: View {
    let facts: PartnerFacts
    let images: [String]
    let cards: [PartnerHighlight]
    let width: CGFloat
    let open: (Int) -> Void
    @State private var active = 0

    var body: some View {
        let w = min(300, (width * 0.68).rounded())
        VStack(spacing: 28) {
            PartnerHead(eyebrow: "Highlights") { Text("\(facts.kind) 고를 때 보는 것,\n") + PartnerInk.name(facts.short) + Text("\(PartnerFacts.particle(facts.short, .은는)) 이래요") }
                .padding(.horizontal, 20)
            PartnerRail(items: cards, cardWidth: w, active: $active) { i, card in
                face(card, w)
                    .visualEffect { [width, last = i == cards.count - 1] content, box in
                        let f = box.frame(in: .scrollView(axis: .horizontal))
                        let left = abs(f.minX - 20), far = last ? min(left, abs(f.maxX - (width - 20))) : left
                        let p = min(1, far / (w + 12))
                        return content.scaleEffect(1 - 0.045 * p).opacity(1 - 0.28 * p)
                    }
            }
            .partnerRise(.right)
        }
    }

    private func face(_ card: PartnerHighlight, _ w: CGFloat) -> some View {
        Group {
            if let photo = card.photo {
                Button { FTHaptic.tap(); open(photo) } label: { photoFace(card, photo) }
                    .buttonStyle(FTPress(scale: 0.98))
                    .accessibilityLabel(card.label.isEmpty ? "사진 \(photo + 1) 크게 보기" : "\(card.label) \(card.value) \(card.tags.joined(separator: ", ")) — 사진 크게 보기")
            } else { artFace(card).accessibilityElement(children: .combine) }
        }
        .frame(width: w, height: w * 1.25)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func photoFace(_ card: PartnerHighlight, _ photo: Int) -> some View {
        FTImage(images.indices.contains(photo) ? images[photo] : nil, side: 380, placeholder: PartnerInk.card, fallback: "web-default-profile")
            .overlay {
                if !card.label.isEmpty { LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.38), .init(color: .black.opacity(0.62), location: 1)], startPoint: .top, endPoint: .bottom) }
            }
            .overlay(alignment: .bottomLeading) {
                if !card.label.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(card.label).ft(13, .semibold, .white.opacity(0.82), ls: -0.1)
                        if !card.value.isEmpty { Text(card.value).ft(22, .bold, .white, lh: 1.36, ls: -0.5).multilineTextAlignment(.leading).padding(.top, 4) }
                        if !card.tags.isEmpty {
                            FTFlow(gap: 6, lineGap: 6) {
                                ForEach(card.tags, id: \.self) { tag in
                                    Text("#\(tag)").ft(13.5, .semibold, .white, ls: -0.2).padding(.horizontal, 11).frame(height: 30)
                                        .background(.white.opacity(0.2), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.32)))
                                }
                            }
                            .padding(.top, 10)
                        }
                    }
                    .padding(20)
                }
            }
    }

    private func artFace(_ card: PartnerHighlight) -> some View {
        FTImage("/images/partner/hall-guests.webp", side: 380, anchor: card.anchor, placeholder: Color(ft: 0xEEEDFD))
            .overlay(alignment: .top) {
                let tint = Color(ft: 0xF0EFFE)
                GeometryReader { box in
                    LinearGradient(stops: [.init(color: tint.opacity(0.94), location: 0), .init(color: tint.opacity(0.7), location: 0.55), .init(color: tint.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: box.size.height * 0.46)
                }
            }
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.label).ft(13, .semibold, .ftSub, ls: -0.1)
                    Text(card.value).ft(22, .bold, .ftInk, lh: 1.36, ls: -0.5)
                }
                .padding(20)
            }
    }
}

/// ⑤ 매니저 띠 — 그림 위 왼쪽에 제목과 '문의 남기기'
struct PartnerManagerBand: View {
    let width: CGFloat
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let h = max(250, width * 2 / 3)
        Color.clear.frame(width: width, height: h)
            .background {
                Color(ft: 0xF4F5FE)
                    .overlay {
                        FTImage("/images/partner/manager-band.webp", side: 520, anchor: UnitPoint(x: 0.78, y: 0.5), placeholder: .clear)
                            .visualEffect { [still] content, box in
                                let page = box.bounds(of: .scrollView(axis: .vertical))?.height ?? 800, f = box.frame(in: .scrollView(axis: .vertical))
                                let p = still ? 0 : max(-1, min(1, (page / 2 - f.midY) / (page / 2 + f.height / 2)))
                                return content.scaleEffect(1.06).offset(y: -10 * p)
                            }
                    }
                    .clipped()
                    .partnerUnderRail()
            }
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: 0) {
                    PartnerEyebrow("Freetiful Manager", size: max(11, width * 0.03), color: Color(ft: 0x7C86A8))
                    Text("문의부터 연락까지\n매니저가 함께해요").ft(max(18, width * 0.056), .bold, .ftInk, lh: 1.4, ls: -0.5).padding(.top, 7)
                    Button { FTHaptic.tap(); action() } label: {
                        HStack(spacing: 1) { Text("문의 남기기").ft(14, .bold, Color(ft: 0x3B5BF0), ls: -0.2); FTIcon("tm-TossChevronRight", 16, Color(ft: 0x3B5BF0)) }
                            .padding(.leading, 14).padding(.trailing, 10).frame(height: 38)
                            .background(.white, in: Capsule())
                            .shadow(color: Color(ft: 0x3C50C8, 0.16), radius: 7, y: 5)
                    }
                    .buttonStyle(FTPress(scale: 0.96))
                    .padding(.top, max(12, width * 0.036))
                }
                .partnerRise()
                .padding(.leading, width * 0.07)
            }
    }
}
