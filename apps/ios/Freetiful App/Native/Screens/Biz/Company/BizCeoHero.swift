import SwiftUI

/// ① 첫 장면(웹 CeoHero) — 넓은 화면은 붙는 무대(오른쪽 둥근 창이 굴리면 화면 가득), 폰은 제목 아래 둥근 카드
struct BizCeoHero: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if box.wide, !still { BizCeoHeroWide() } else { BizCeoHeroCard() }
    }
    /// 누끼 폭 ÷ 높이
    static let aspect: CGFloat = 2066 / 3288
}

/// 큰 제목 — 낱말마다 흐림이 풀리며 떠오른다
private struct BizCeoHeroTitle: View {
    let size: CGFloat
    let lh: CGFloat
    /// 제목 뒤에 오는 설명이 몇 번째로 떠오를지 — 낱말 수
    static var words: [String] {
        BizCeoCopy.title.map { line in line.now.split(separator: " ").map { "\($0) " } }.enumerated().flatMap { li, words -> [String] in
            guard li < BizCeoCopy.title.count - 1, let last = words.last else { return words }
            return words.dropLast() + [last.trimmingCharacters(in: .whitespaces) + "\n"]
        }
    }
    @State private var t: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let words = Self.words, total = 1.12 + 0.08 * Double(words.count)
        BizCeoSplit.text(words).ft(size, .bold, .ftInk, lh: lh, ls: -0.035 * size)
            .textRenderer(BizCeoWordPen(t: still ? 99 : t) { t, i in
                let v = CX.slide(t - 0.12 - 0.08 * CGFloat(i + 1))
                return BizCeoLook(alpha: v, blur: 12 * (1 - v), y: 26 * (1 - v))
            })
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { withAnimation(.linear(duration: total)) { t = total } }
            .onChange(of: words) { t = 99 }
            .accessibilityLabel(BizCeoCopy.titleFull.now)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct BizCeoQuoteMark: View {
    let size: CGFloat
    /// 글자 칸에서 차지하는 높이(em) — 따옴표는 글자 칸 위쪽에만 있다
    let box: CGFloat
    var body: some View {
        Text(verbatim: "\u{201C}").font(.custom("Georgia-Bold", fixedSize: size)).foregroundStyle(Color(ft: 0x5AA0FF))
            .fixedSize().offset(y: -0.07 * size).frame(height: size * box, alignment: .top).accessibilityHidden(true)
    }
}

private struct BizCeoCaption: View {
    let size: CGFloat
    let gap: CGFloat
    var body: some View {
        HStack(spacing: gap) {
            Rectangle().fill(.white.opacity(0.5)).frame(width: 32, height: 1)
            (Text(BizCeoCopy.role.now + " ").font(.ft(size)) + Text(BizCeoCopy.name.now).font(.ft(size, .bold)).foregroundStyle(.white)).tracking(-0.3).foregroundStyle(.white.opacity(0.72))
        }
    }
}

// MARK: - 넓은 화면(붙는 무대)

private struct BizCeoHeroGeo {
    let w: CGFloat, h: CGFloat, cl: CGFloat, cw: CGFloat
    /// 창이 다 열렸을 때의 폭 — 듀오 기둥 밑까지
    let full: CGFloat
    /// 처음 창의 왼 · 오른 · 위 · 아래
    let sl: CGFloat, sr: CGFloat, st: CGFloat, sb: CGFloat
    @MainActor init(_ box: BizCeoBox) {
        w = box.w; h = box.h; cl = box.side; cw = box.column
        full = box.w + (FTLayout.shared.rail == .right ? FTLayout.shared.railWidth : 0)
        let seen = box.h - box.bottom
        sl = cl + cw * 0.53; sr = cl + cw; st = seen * 0.09; sb = seen * 0.91
    }
    func open(_ p: CGFloat) -> CGFloat { CX.inOut(CX.seg(p, 0.03, 0.4)) }
}

/// 들어올 때(ie) 아래에서 위로 열리고, 굴리면(e) 화면 가득
private struct BizCeoWindow: Shape {
    var ie: CGFloat
    let e: CGFloat
    let g: BizCeoHeroGeo
    var animatableData: CGFloat { get { ie } set { ie = newValue } }
    func path(in r: CGRect) -> Path {
        let top = CX.lerp(CX.lerp(g.sb, g.st, ie), 0, e), left = CX.lerp(g.sl, 0, e)
        let box = CGRect(x: left, y: top, width: CX.lerp(g.sr, g.full, e) - left, height: max(0, CX.lerp(g.sb, g.h, e) - top))
        return Path(roundedRect: box, cornerRadius: min(36 * (1 - e), box.height / 2), style: .continuous)
    }
}
/// 고정이 풀릴 때 둥근 카드로 — 기둥 밑까지 갔던 오른쪽 끝도 본문 폭으로 돌아온다
private struct BizCeoEndCard: Shape {
    var k: CGFloat
    let g: BizCeoHeroGeo
    var animatableData: CGFloat { get { k } set { k = newValue } }
    func path(in r: CGRect) -> Path { Path(roundedRect: CGRect(x: 0, y: 0, width: CX.lerp(g.full, g.w, k), height: r.height), cornerRadius: 40 * k, style: .continuous) }
}
private struct BizCeoWindowClip: ViewModifier {
    let play: BizCeoPlay
    let ie: CGFloat
    let g: BizCeoHeroGeo
    func body(content: Content) -> some View { content.clipShape(BizCeoWindow(ie: ie, e: g.open(play.p), g: g)) }
}

private struct BizCeoPortraitMove: ViewModifier, Animatable {
    var ie: CGFloat
    let play: BizCeoPlay
    let g: BizCeoHeroGeo
    nonisolated var animatableData: CGFloat { get { ie } set { ie = newValue } }
    func body(content: Content) -> some View {
        let e = g.open(play.p)
        let tall = CX.lerp((g.sb - g.st) * 0.97, g.h * 0.95, e) * (1 + 0.1 * (1 - ie)), s = tall / g.h
        let cx = CX.lerp((g.sl + g.sr) / 2, g.cl + g.cw * 0.76, e), foot = CX.lerp(g.sb, g.h, e) + 28 * (1 - ie)
        content.scaleEffect(s, anchor: .topLeading).offset(x: cx - BizCeoHero.aspect * g.h * s / 2, y: foot - g.h * s).opacity(min(1, ie * 1.6))
    }
}

private struct BizCeoHeroWide: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoAwake) private var awake
    @State private var play = BizCeoPlay()
    @State private var intro: CGFloat = 0
    @State private var seen = true
    /// 서명 줄 · 고정이 풀린 끝 카드
    @State private var signed = false
    @State private var ended = false
    /// 밤하늘이 듀오 기둥 밑까지 와 있는가
    @State private var dark = false
    @Environment(\.ceoNight) private var night

    var body: some View {
        let g = BizCeoHeroGeo(box), top = (box.h - box.bottom) / 2
        BizCeoPin(play: play, travel: 2 * (box.h + 56)) {
            ZStack(alignment: .topLeading) {
                Color.white
                copy.frame(width: g.cw * 0.47, alignment: .leading)
                    .position(x: g.cl + g.cw * 0.235, y: top)
                    .ceoScrub(play) { p in let k = CX.out(CX.seg(p, 0.02, 0.24)); return BizCeoPose(alpha: 1 - k, x: -56 * k, blur: 8 * k) }
                BizCeoHint().padding(.leading, g.cl).padding(.bottom, box.bottom + 32)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ceoScrub(play) { BizCeoPose(alpha: 1 - CX.seg($0, 0, 0.06)) }
                window(g, top)
                    .modifier(BizCeoWindowClip(play: play, ie: intro, g: g))
                    .clipShape(BizCeoEndCard(k: ended ? 1 : 0, g: g))
                    .scaleEffect(ended ? 0.92 : 1, anchor: UnitPoint(x: g.w / 2 / g.full, y: 0.5))
                    .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.6), value: ended)
                    .frame(width: g.w, height: g.h, alignment: .topLeading)
                    .allowsHitTesting(false)
            }
        }
        .ceoCue(play, $signed) { $0 >= 0.8 }
        .ceoCue(play, $ended) { $0 >= 0.9995 }
        .ceoCue(play, $dark) { $0 >= 0.34 && $0 < 0.9995 }
        .onChange(of: dark) { night(dark) }
        .onDisappear { night(false) }
        .onScrollVisibilityChange(threshold: 0.001) { seen = $0 }
        .onAppear { withAnimation(.timingCurve(0.25, 1, 0.5, 1, duration: 1.5).delay(0.26)) { intro = 1 } }
    }

    private var copy: some View {
        let size = min(72, max(44, 14 + box.w * 0.034)), count = BizCeoHeroTitle.words.count
        return VStack(alignment: .leading, spacing: 0) {
            BizCeoEyebrow(BizCeoCopy.eyebrow.now).ceoRise(0)
            BizCeoHeroTitle(size: BizLanguage.shared.now == .en ? size * 0.92 : size, lh: 1.24).padding(.top, 18)
            Text(BizCeoCopy.sub.now).ft(min(21, max(17, 10 + box.w * 0.0075)), .regular, .ftInk3, lh: 1.6).ceoRise(count + 1).padding(.top, 26)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func window(_ g: BizCeoHeroGeo, _ top: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            BizSpace(kind: .stage, play: play, span: g.w / g.full, active: awake && seen)
            FTImage(BizCeoCopy.portrait, side: 620, fit: .fit, placeholder: .clear)
                .frame(width: BizCeoHero.aspect * g.h, height: g.h)
                .modifier(BizCeoPortraitMove(ie: intro, play: play, g: g))
                .accessibilityLabel(BizCeoCopy.alt.now)
            // 누끼 아래 끝이 지구 땅빛에 스미게
            LinearGradient(colors: [Color(ft: 0x0A102A, 0), Color(ft: 0x0A102A, 0.22)], startPoint: .top, endPoint: .bottom)
                .frame(height: g.h * 0.14).frame(maxHeight: .infinity, alignment: .bottom)
            LinearGradient(stops: [.init(color: Color(ft: 0x030610, 0.42), location: 0), .init(color: Color(ft: 0x030610, 0.22), location: 0.34), .init(color: Color(ft: 0x030610, 0), location: 0.58)], startPoint: .leading, endPoint: .trailing)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 0.8)], startPoint: .top, endPoint: .bottom) }
                .ceoScrub(play) { BizCeoPose(alpha: CX.seg($0, 0.28, 0.46)) }
            motto.frame(width: g.cw * 0.5, alignment: .leading)
                .position(x: g.cl + g.cw * 0.25, y: top)
                .ceoScrub(play) { BizCeoPose(alpha: CX.seg($0, 0.36, 0.44)) }
        }
        .frame(width: g.full, height: g.h, alignment: .topLeading)
    }

    private var motto: some View {
        let words = BizCeoSplit.phrases(BizCeoCopy.motto.now, BizLanguage.shared.now), d = 0.34 / CGFloat(max(1, words.count))
        let size = min(60, max(38, 10 + box.w * 0.029))
        return VStack(alignment: .leading, spacing: 0) {
            BizCeoQuoteMark(size: 120, box: 0.5)
            BizCeoBalance { BizCeoSplit.text(words).ft(size, .bold, .white, lh: 1.3, ls: -0.03 * size) }
                .modifier(BizCeoGlow(read: { play.p }) { p, i in
                    let q = CX.smooth(CX.seg(p, 0.44 + CGFloat(i) * d, 0.44 + (CGFloat(i) + 1.6) * d))
                    return BizCeoLook(alpha: 0.14 + 0.86 * q, blur: 6 * (1 - q))
                })
                .accessibilityLabel(BizCeoCopy.motto.now)
                .padding(.top, 14)
            BizCeoCaption(size: 17, gap: 14)
                .opacity(signed ? 1 : 0).offset(y: signed ? 0 : 12).animation(.ftSlide(0.7), value: signed)
                .padding(.top, 36)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// '아래로 내려 인사말 보기' — 가는 선 위로 파란 물방울이 떨어진다
private struct BizCeoHint: View {
    @State private var drip = false
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.ftLine).frame(width: 1, height: 36)
                .overlay(alignment: .top) { Rectangle().fill(Color.ftBlue).frame(width: 1, height: 14).offset(y: drip ? 36 : -14) }
                .clipped()
            Text(BizCeoCopy.scrollHint.now).ft(14, .medium, .ftHint)
        }
        .ceoRise(0, extra: 0.98)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: 1.8).repeatForever(autoreverses: false)) { drip = true } }
    }
}

// MARK: - 폰(제목 + 둥근 카드)

/// 아래에서 위로 열리는 둥근 칸
private struct BizCeoCurtain: Shape {
    var x: CGFloat
    var animatableData: CGFloat { get { x } set { x = newValue } }
    func path(in r: CGRect) -> Path {
        let box = CGRect(x: 0, y: r.height * (1 - x), width: r.width, height: r.height * x)
        return Path(roundedRect: box, cornerRadius: min(28, box.height / 2), style: .continuous)
    }
}

private struct BizCeoHeroCard: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoAwake) private var awake
    @Environment(\.accessibilityReduceMotion) private var still
    /// 카드가 화면을 지나는 몫(아래에서 들어옴 0 → 위로 나감 1)
    @State private var play = BizCeoPlay(0.5)
    @State private var open: CGFloat = 0
    @State private var stood = false
    @State private var read = false
    @State private var t: CGFloat = 0
    @State private var seen = true

    var body: some View {
        let big = box.wide, small = box.w < 375
        let width = big ? min(960, box.w - 80) : box.w - (small ? 32 : 40)
        let height = big ? width * 10 / 16 : min(640, width * 4 / 3)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                BizCeoEyebrow(BizCeoCopy.eyebrow.now).ceoRise(0)
                BizCeoHeroTitle(size: big ? 48 : small ? 30 : 34, lh: big ? 1.25 : 1.3).padding(.top, 14)
                Text(BizCeoCopy.sub.now).ft(big ? 19 : 16, .regular, .ftInk3, lh: 1.6).ceoRise(BizCeoHeroTitle.words.count + 1).padding(.top, 16)
            }
            .padding(.horizontal, big ? 40 : 24).padding(.top, big ? 64 : 36)
            card(width, height, big)
                .frame(maxWidth: .infinity).padding(.top, big ? 48 : 32)
        }
        .padding(.bottom, 8)
        .background(Color.white)
    }

    private func card(_ w: CGFloat, _ h: CGFloat, _ big: Bool) -> some View {
        let on = stood || still, tall = h * (big ? 0.96 : 0.94), view = box.h
        return ZStack(alignment: .topLeading) {
            BizSpace(kind: big ? .stage : .card, play: play, active: awake && seen)
            FTImage(BizCeoCopy.portrait, side: 600, fit: .fit, placeholder: .clear, onLoad: { _ in stand() })
                .frame(width: BizCeoHero.aspect * tall, height: tall)
                .scaleEffect(on ? 1 : 1.1, anchor: .bottom).offset(y: on ? 0 : tall * 0.06).opacity(on ? 1 : 0)
                .frame(width: w, height: h, alignment: .bottom)
                .offset(x: big ? w * 0.2 : 0)
                .visualEffect { [still] c, g in
                    guard !still else { return c.offset(y: 0) }
                    let f = g.frame(in: .scrollView(axis: .vertical))
                    return c.offset(y: (CX.clamp((view - f.minY) / (view + f.height)) - 0.5) * -32)
                }
                .accessibilityLabel(BizCeoCopy.alt.now)
            shade(w, h, big)
            quote(big).padding(.leading, big ? 44 : 24).padding(.trailing, big ? 0 : 24).padding(.bottom, big ? 0 : 26)
                .frame(width: big ? 44 + (w - 44) * 0.46 : w, height: h, alignment: big ? .leading : .bottomLeading)
        }
        .frame(width: w, height: h)
        .background(Color(ft: 0x08111F))
        .clipShape(BizCeoCurtain(x: still ? 1 : open))
        .onGeometryChange(for: CGFloat.self) { g in
            let f = g.frame(in: .scrollView(axis: .vertical))
            return CX.clamp((view - f.minY) / (view + f.height))
        } action: { if !still { play.set($0) } }
        .onScrollVisibilityChange(threshold: 0.01) { seen = $0 }
        .onScrollVisibilityChange(threshold: 0.5) { if $0 { light() } }
        .onAppear { withAnimation(.ftSlide(1.3).delay(0.3)) { open = 1 } }
    }

    private func stand() {
        guard !stood else { return }
        withAnimation(.ftSlide(1.6).delay(0.3)) { stood = true }
    }
    /// 반 넘게 보이면 한마디가 낱말마다 밝아진다(한 번)
    private func light() {
        guard !read else { return }
        read = true
        let total = 1.2 + 0.09 * Double(BizCeoSplit.phrases(BizCeoCopy.motto.now, BizLanguage.shared.now).count)
        withAnimation(.linear(duration: total)) { t = total }
    }

    @ViewBuilder private func shade(_ w: CGFloat, _ h: CGFloat, _ big: Bool) -> some View {
        if big {
            LinearGradient(stops: [.init(color: Color(ft: 0x030610, 0.55), location: 0), .init(color: Color(ft: 0x030610, 0.3), location: 0.4), .init(color: Color(ft: 0x030610, 0), location: 0.62)], startPoint: .leading, endPoint: .trailing)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.68), .init(color: .clear, location: 0.84)], startPoint: .top, endPoint: .bottom) }
        } else {
            LinearGradient(stops: [.init(color: Color(ft: 0x050916, 0), location: 0), .init(color: Color(ft: 0x050916, 0.38), location: 0.42), .init(color: Color(ft: 0x050916, 0.74), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: h * 0.52).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func quote(_ big: Bool) -> some View {
        let words = BizCeoSplit.phrases(BizCeoCopy.motto.now, BizLanguage.shared.now), size: CGFloat = big ? 34 : box.w < 375 ? 22 : 25
        let on = read || still
        return VStack(alignment: .leading, spacing: 0) {
            BizCeoQuoteMark(size: big ? 96 : 72, box: 0.42)
            BizCeoBalance { BizCeoSplit.text(words).ft(size, .bold, .white, lh: 1.38, ls: -0.03 * size) }
                .textRenderer(BizCeoWordPen(t: still ? 99 : t) { t, i in
                    let v = CX.ease((t - 0.25 - 0.09 * CGFloat(i)) / 0.7)
                    return BizCeoLook(alpha: 0.14 + 0.86 * v, blur: 6 * (1 - v))
                })
                .accessibilityLabel(BizCeoCopy.motto.now)
                .padding(.top, 10)
            BizCeoCaption(size: 14, gap: 12)
                .opacity(on ? 1 : 0).offset(y: on ? 0 : 10).animation(.ftSlide(0.6).delay(0.45 + 0.09 * Double(words.count)), value: on)
                .padding(.top, 18)
        }
        .onChange(of: words) { if read { t = 99 } }
    }
}
