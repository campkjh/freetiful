import SwiftUI

/// ⑤ 조직도(웹 CeoOrg) — 가운데 대표 카드 → 가는 선 → 부대표 · 부문 카드. ⋯ 를 누르면 산하 팀 말풍선
struct BizCeoOrg: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var arrived = false
    @State private var opened: String?
    private let people = BizCeoCopy.chart

    var body: some View {
        let look = BizCeoOrgLook(box), on = arrived || still
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                BizCeoEyebrow("ORGANIZATION")
                BizCeoTitle(BizCeoCopy.orgTitle.now)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .bizSubRise()

            BizCeoChart(look: look) {
                ForEach(Array(people.enumerated()), id: \.element.id) { i, p in
                    BizCeoOrgCard(p: p, look: look, ceo: i == 0, open: opened == p.id, box: box, toggle: { toggle(p.id, $0) })
                        .offset(y: on ? 0 : 22).animation(.ftSlide(0.9).delay(i == 0 ? 0 : 0.52 + 0.08 * Double(i - 1)), value: arrived)
                        .opacity(on ? 1 : 0).animation(.ftSlide(0.7).delay(i == 0 ? 0 : 0.52 + 0.08 * Double(i - 1)), value: arrived)
                        .zIndex(opened == p.id ? 4 : 0)
                }
                rule(on)
                // 바깥을 누르면 말풍선이 닫힌다
                Color.clear.contentShape(Rectangle().inset(by: -400)).onTapGesture { opened = nil }.allowsHitTesting(opened != nil).zIndex(3)
            }
            .padding(.top, (box.wide ? 64 : 44) + look.face / 2)
            .zIndex(1)
            .onScrollVisibilityChange(threshold: 0.22) { if $0 { arrived = true } }
            .onScrollVisibilityChange(threshold: 0.01) { if !$0 { opened = nil } }

            Text(BizCeoCopy.caption.map(\.now).joined(separator: box.wide ? " " : "\n")).ft(box.wide ? 16 : 15, .regular, .ftSub, lh: 1.7)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .bizSubRise(36, 0.12).padding(.top, box.wide ? 64 : 56)
        }
        .frame(width: box.column)
        .padding(.vertical, box.wide ? 160 : box.roomy ? 150 : 120)
        .frame(maxWidth: .infinity)
        .background(Color.white)
        .onChange(of: box) { opened = nil }
    }

    /// 말풍선이 아래 탭에 가리면 모자란 만큼 화면을 올린다
    private func toggle(_ id: String, _ lack: CGFloat) {
        FTHaptic.select()
        withAnimation(opened == id ? .easeOut(duration: 0.16) : .ftSlide(0.34)) { opened = opened == id ? nil : id }
        if opened == id, lack > 0 { scroll(lack, 0.6) }
    }

    private func rule(_ on: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            Rectangle().fill(Color.ftLine).frame(height: 1).scaleEffect(x: on ? 1 : 0, anchor: .trailing).animation(.ftSlide(1).delay(0.26), value: arrived)
            Path { p in p.move(to: CGPoint(x: 0, y: 7.5)); p.addLine(to: CGPoint(x: 8, y: 0.9)); p.addLine(to: CGPoint(x: 16, y: 7.5)) }
                .stroke(Color(ft: 0xD9DEE4), style: StrokeStyle(lineWidth: 1, lineJoin: .round)).frame(width: 16, height: 8)
                .scaleEffect(on ? 1 : 0.4, anchor: .bottom).opacity(on ? 1 : 0).animation(.ftSlide(0.5).delay(0.18), value: arrived)
            Rectangle().fill(Color.ftLine).frame(height: 1).scaleEffect(x: on ? 1 : 0, anchor: .leading).animation(.ftSlide(1).delay(0.26), value: arrived)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// 폭에 따른 칸 수 · 크기(웹 orgStyles)
struct BizCeoOrgLook: Equatable {
    let cols: Int, gx: CGFloat, gy: CGFloat, face: CGFloat, pad: CGFloat, name: CGFloat, title: CGFloat
    let topFace: CGFloat, topName: CGFloat, ruleGap: CGFloat
    init(_ box: BizCeoBox) {
        if box.w >= 1200 {
            (cols, gx, gy, face, pad, name, title, topFace, topName, ruleGap) = (4, 24, 66, 68, 22, 19, 13.5, 76, 21, 44)
        } else if box.wide {
            (cols, gx, gy, face, pad, name, title, topFace, topName, ruleGap) = (3, 20, 62, 64, 20, 18, 14, 72, 20, 44)
        } else if box.roomy {
            (cols, gx, gy, face, pad, name, title, topFace, topName, ruleGap) = (2, 16, 58, 60, 18, 17, 13.5, 66, 18, 36)
        } else {
            (cols, gx, gy, face, pad, name, title, topFace, topName, ruleGap) = (2, 12, 50, 54, box.w < 380 ? 12 : 14, 16, box.w < 380 ? 12.5 : 13, 60, 18, 36)
        }
    }
}

/// 대표 → 선 → 사람 격자(마지막 줄은 가운데). 모두 한 겹에 놓여야 열린 말풍선이 다른 카드 위로 온다
private struct BizCeoChart: Layout {
    let look: BizCeoOrgLook
    private func plan(_ width: CGFloat, _ views: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let people = views.count - 2, cw = (width - CGFloat(look.cols - 1) * look.gx) / CGFloat(look.cols), top = min(width, max(cw, 236))
        func tall(_ i: Int, _ w: CGFloat) -> CGFloat { views[i].sizeThatFits(ProposedViewSize(width: w, height: nil)).height }
        let head = tall(0, top)
        var frames = [CGRect(x: (width - top) / 2, y: 0, width: top, height: head)], y = head + look.ruleGap
        let rule = CGRect(x: 0, y: y, width: width, height: 8)
        y += 8 + look.face / 2 + 30
        for start in stride(from: 1, to: people, by: look.cols) {
            let row = start..<min(people, start + look.cols), high = row.map { tall($0, cw) }.max() ?? 0
            let used = CGFloat(row.count) * cw + CGFloat(row.count - 1) * look.gx
            for (k, _) in row.enumerated() { frames.append(CGRect(x: (width - used) / 2 + CGFloat(k) * (cw + look.gx), y: y, width: cw, height: high)) }
            y += high + look.gy
        }
        y -= look.gy
        return (frames + [rule, CGRect(x: 0, y: 0, width: width, height: y)], y)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 345
        return CGSize(width: width, height: plan(width, subviews).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, plan(b.width, subviews).frames) { view.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(f.size)) }
    }
}

private struct BizCeoOrgCard: View {
    let p: (id: String, name: BizText, title: BizText, src: String, cut: Bool, face: [Double], teams: [BizText])
    let look: BizCeoOrgLook
    let ceo: Bool
    let open: Bool
    let box: BizCeoBox
    /// 말풍선이 아래로 모자란 길이를 준다
    let toggle: (CGFloat) -> Void
    @State private var spot = Spot()
    @State private var pop = CGSize(width: 180, height: 120)
    @State private var up = false
    @State private var shift: CGFloat = 0
    /// ⋯ 의 화면 자리 — 누를 때만 읽는다(스크롤마다 다시 그려지지 않게)
    private final class Spot { var rect = CGRect.zero }

    var body: some View {
        let av = ceo ? look.topFace : look.face, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: box.wide ? 4 : 3) {
            Text(p.name.now).ft(ceo ? look.topName : look.name, .bold, .ftInk, lh: 1.4, ls: -0.02 * look.name)
            BizCeoBalance { Text(Self.soft(p.title.now)).ft(look.title, .medium, .ftSub, lh: 1.45) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: av / 2 + 16, leading: look.pad, bottom: look.pad + 2, trailing: look.pad))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            shape.fill(.black).padding(20).shadow(color: Color(ft: 0x022047, 0.18), radius: 15, y: 14)
            shape.fill(.white).shadow(color: Color(ft: 0x022047, 0.03), radius: 1, y: 1)
            shape.strokeBorder(Color.ftLine, lineWidth: 1)
        }
        .overlay(alignment: .topLeading) { face(av).offset(x: look.pad - 2, y: -av / 2) }
        .accessibilityElement(children: .combine)
        .overlay(alignment: .topTrailing) { if ceo || !p.teams.isEmpty { more.padding(8) } }
    }

    private func face(_ av: CGFloat) -> some View {
        let w = av / p.face[2], h = w * 4 / 3
        return FTImage(p.src, side: 200, placeholder: .clear).frame(width: w, height: h)
            .offset(x: av / 2 - p.face[0] * w, y: av / 2 - p.face[1] * h)
            .frame(width: av, height: av, alignment: .topLeading)
            .background {
                if p.cut { RadialGradient(stops: [.init(color: Color(ft: 0xEEF2F6), location: 0), .init(color: Color(ft: 0xE2E7ED), location: 0.65), .init(color: Color(ft: 0xD8DEE5), location: 1)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: av * 0.86) } else { Color(ft: 0xD7DBE0) }
            }
            .clipShape(Circle())
            .background { Circle().fill(.white).padding(-4).shadow(color: Color(ft: 0x022047, 0.12), radius: 4, y: 3) }
            .accessibilityHidden(true)
    }

    private var more: some View {
        Button(action: tap) {
            HStack(spacing: 2.1) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3.4, height: 3.4) } }
                .foregroundStyle(open ? Color.ftInk : .ftInk3)
                .frame(width: 34, height: 34)
                .background(open ? Color.ftFill : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle().inset(by: -5))
        }
        .buttonStyle(FTPress(scale: 0.9))
        .accessibilityLabel("\((ceo ? BizCeoCopy.ceoMore : BizCeoCopy.more).now) (\(p.name.now))")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView(axis: .vertical)) } action: { spot.rect = $0 }
        .overlay(alignment: up ? .bottomTrailing : .topTrailing) {
            bubble
                .fixedSize()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { pop = $0 }
                .scaleEffect(open ? 1 : 0.9, anchor: UnitPoint(x: 1 - (17 - shift) / max(1, pop.width), y: up ? 1.02 : -0.02))
                .opacity(open ? 1 : 0)
                .offset(x: shift, y: up ? -40 : 40)
                .allowsHitTesting(open).accessibilityHidden(!open)
        }
    }

    private func tap() {
        let r = spot.rect, floor = box.h - box.bottom - 8, below = r.maxY + 6 + pop.height - floor
        if !open {
            // 폰 왼쪽 칸은 화면 밖으로 나가지 않게 오른쪽으로 당긴다
            shift = max(0, 16 - (r.maxX - pop.width))
            up = below > 0 && r.minY - 6 - pop.height >= 8
        }
        toggle(up || below <= 0 ? 0 : min(below, max(0, r.minY - 8)))
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text(p.name.now).font(.ft(12.5, .bold)).foregroundStyle(Color.ftInk3) + Text(" · \((ceo ? BizCeoCopy.divisions : BizCeoCopy.teams).now)")).ft(12.5, .semibold, .ftSub, lh: 1.4)
                .padding(.horizontal, 12).padding(.bottom, 6)
            if ceo {
                ForEach(BizCeoCopy.chart.dropFirst(), id: \.id) { u in
                    HStack(alignment: .top, spacing: 4) {
                        Text(u.id).font(.ft(12, .bold)).tracking(0.5).foregroundStyle(Color.ftBlue).frame(width: 44, height: 22, alignment: .leading)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(u.name.now).ft(15, .semibold, .ftInk).frame(height: 22)
                            if !u.teams.isEmpty { Text(u.teams.map(\.now).joined(separator: " · ")).ft(13, .regular, .ftSub, lh: 1.45).frame(maxWidth: 216, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                }
            } else {
                ForEach(p.teams, id: \.self) { team in Text(team.now).ft(15, .semibold, .ftInk).lineLimit(1).padding(.horizontal, 12).frame(height: 40) }
            }
        }
        .padding(EdgeInsets(top: 12, leading: 6, bottom: 6, trailing: 6))
        .frame(minWidth: 168, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1) }
        .shadow(color: Color(ft: 0x022047, 0.16), radius: 16, y: 12)
    }

    /// 일본어 직함은 가타카나 ↔ 한자 사이에서만 줄이 바뀐다('最高マーケティング / 責任者')
    private static func soft(_ s: String) -> String {
        guard BizLanguage.shared.now == .ja else { return s }
        func kata(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x30A1...0x30FC).contains($0.value) } }
        func han(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) } }
        var out = "", before: Character?
        for c in s {
            if let b = before, b != " ", c != " " { out += (kata(b) && han(c)) || (han(b) && kata(c)) ? "\u{200B}" : "\u{2060}" }
            out.append(c); before = c
        }
        return out
    }
}
