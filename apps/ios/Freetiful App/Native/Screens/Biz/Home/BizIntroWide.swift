import SwiftUI

/// 1920×1080 디자인 판을 화면에 cover 로 맞춘 값(가로 65% 기준) — 웹 useGeo
struct BizGeo: Equatable {
    let vw: CGFloat, vh: CGFloat, s: CGFloat, tx: CGFloat, ty: CGFloat, k: CGFloat
    init(_ box: BizBox) {
        vw = box.w; vh = box.h
        s = max(vh / 1080, vw / 1920)
        tx = (vw - 1920 * s) * 0.65; ty = (vh - 1080 * s) * 0.5
        k = min(4 / 3, max(1, vw / 1440)) * min(1, vh / 800)
    }
}

/// 넓은 화면의 첫 장면 — 영상 무대(카드 → 꽉 찬 화면 → 채팅 → 카드로 줄며 올라감) 뒤에 진행자 무대
struct BizIntroWide: View {
    @State private var track = BizTrack()
    @Environment(\.bizBox) private var box
    var body: some View {
        let g = BizGeo(box), h = box.h
        ZStack(alignment: .top) {
            Color.white.ftUnderRail().frame(height: h * 10.85)
            BizPinned(height: h * 5.375) { HostStage(track: track, g: g) }.padding(.top, h * 5.475)
            BizPinned(height: h * 8.4) { FilmStage(track: track, g: g) }.allowsHitTesting(false)
            Color.clear.frame(height: h * 6.5).bizAnchor("dock-chat").padding(.top, h * 1.9).allowsHitTesting(false)
            Color.clear.frame(height: h * 3.85).bizAnchor("dock-hosts").padding(.top, h * 7).allowsHitTesting(false)
        }
        .bizTrack(track)
        .bizAnchor("dock-intro")
        .bizShade("intro") { rel in let f = FilmWindow.frame(rel, g, 0); return f.rect.minX < 24 && f.rect.maxY - f.lift > h / 2 }
    }
}

/// 스크롤 → 송금(채팅) 장면 진행률. 단위는 웹의 vh
private func progress(_ rel: CGFloat, _ g: BizGeo) -> (y: CGFloat, hero: CGFloat, t: CGFloat) {
    let y = max(0, rel / g.vh * 100)
    return (y, BZ.outQuart(BZ.clamp(y / 200)), (y - 190) / 550)
}

// MARK: - 영상 무대

private struct FilmStage: View {
    let track: BizTrack, g: BizGeo
    @State private var film = BizFilm()
    @State private var live = false
    @State private var step = 0
    @State private var texts = 0
    @State private var gone = false
    @State private var risen = false
    @Environment(\.bizBox) private var box
    @Environment(\.bizAwake) private var awake
    @Environment(\.accessibilityReduceMotion) private var still
    private static let chatAt: [CGFloat] = [0.28, 0.31, 0.34, 0.375, 0.41, 0.445, 0.485, 0.515, 0.55, 0.59]
    private static let textAt: [CGFloat] = [0.35, 0.43, 0.56]

    var body: some View {
        let g = g, media = BizHeroMedia(box)
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Color(ft: 0x1F232B).ftUnderRail()
                BizFilmBox(film: film, poster: media.poster, ratio: media.ratio, anchor: media.anchor, side: box.w * 1.2, load: true).ftUnderRail()
                    .bizScrub(track) { rel in
                        let p = progress(rel, g)
                        return BizPose(scale: (1.2 - 0.2 * p.hero) * (1 + 0.14 * BZ.inOut(BZ.seg(p.t, 0, 0.6))), blur: 14 * BZ.out(BZ.seg(p.t, 0, 0.3)))
                    }
                LinearGradient(colors: [Color(ft: 0x384452, 0), Color(ft: 0x384452)], startPoint: .top, endPoint: .bottom).opacity(0.5).frame(height: 270).ftUnderRail()
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .bizScrub(track) { rel in BizPose(y: -24 * (1 - progress(rel, g).hero)) }
                // 흰 글 뒤가 충분히 어두워야 읽힌다
                Color(ft: 0x090C12).ftUnderRail().bizScrub(track) { rel in BizPose(opacity: 0.55 * BZ.out(BZ.seg(progress(rel, g).t, 0, 0.3))) }
                words
                BizTiltPhone { BizChatScreen(step: step) } pop: { EmptyView() }
                    .frame(width: 1920, height: 1080, alignment: .topLeading)
                    .bizScrub(track) { rel in
                        let r = BZ.seg(progress(rel, g).t, 0.03, 0.3), e = 1 - BZ.out(r)
                        return BizPose(y: e * 820, opacity: BZ.clamp(r * 5), rotation: e * -7, anchor: UnitPoint(x: 1300 / 1920, y: 560 / 1080))
                    }
                    .scaleEffect(g.s, anchor: .topLeading).offset(x: g.tx, y: g.ty)
                    .frame(width: g.vw, height: g.vh, alignment: .topLeading)
                    .accessibilityHidden(true)
            }
            .frame(width: g.vw, height: g.vh)
            .modifier(FilmWindow(track: track, g: g, rail: box.rail))
            headline
        }
        .frame(width: g.vw, height: g.vh)
        .background {
            BizCue(track: track, value: { rel in Self.chatAt.filter { progress(rel, g).t >= $0 }.count }) { step = $0 }
            BizCue(track: track, value: { rel in Self.textAt.filter { progress(rel, g).t >= $0 }.count }) { texts = $0 }
            BizCue(track: track, value: { progress($0, g).t >= 0 }) { gone = $0 }
            BizCue(track: track, value: { $0 > -g.vh && progress($0, g).y < 740 }) { live = $0 }
        }
        .onAppear { risen = true; film.load(media.film) }
        .onChange(of: live && awake && !still, initial: true) { _, on in film.play(on) }
    }

    private var words: some View {
        let title = BizCopy.Intro.chatTitle.map(\.now), width = (1110 - 553.2 - 40) * g.s
        let size = BZ.fit(title, base: 40 * g.k, ls: -0.8 * g.k, width: width)
        return VStack(alignment: .leading, spacing: 24 * g.k) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(title.enumerated()), id: \.offset) { i, l in
                    Text(l).ft(size, .bold, .white, lh: 1.4, ls: -0.02 * size).fixedSize().opacity(texts > i ? 1 : 0)
                }
            }
            VStack(alignment: .leading, spacing: 0) { ForEach(Array(BizCopy.Intro.chatDesc.enumerated()), id: \.offset) { Text($1.now).ft(max(14, 16 * g.k), .regular, .white, lh: 1.6, ls: -0.3) } }
                .opacity(texts > 2 ? 1 : 0)
        }
        .frame(width: width, alignment: .leading).frame(maxHeight: .infinity)
        .offset(x: 553.2 * g.s + g.tx)
        .animation(.bizEase(0.8), value: texts)
    }

    /// 첫 화면 큰 제목 — 양 끝 맞춤 한 줄
    private var headline: some View {
        let list = BizCopy.Intro.heroWords.map(\.now), size = BZ.fit(list, base: 80 * g.k, width: g.vw - 144, row: 1.2)
        return HStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, w in
                if i > 0 { Spacer(minLength: 0) }
                Text(w).ft(size, .bold, .white, lh: 1.2, ls: 0).fixedSize()
                    .offset(y: gone ? -40 : risen ? 0 : 40).opacity(risen && !gone ? 1 : 0)
                    .animation(.ftOut(0.8).delay(gone ? Double(2 - i) * 0.1 : Double(i) * 0.1), value: gone)
                    .animation(.ftOut(0.8).delay(0.2 + Double(i) * 0.1), value: risen)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 60)
        .padding(.horizontal, 72).padding(.bottom, 56)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement().accessibilityLabel(list.joined(separator: " ")).accessibilityAddTraits(.isHeader)
    }
}

/// 영상 창 — 카드(여백 16 · r40) → 꽉 참 → 둥근 카드로 줄며 위로 올라간다. 안쪽은 반대로 밀어 제자리
private struct FilmWindow: ViewModifier {
    let track: BizTrack, g: BizGeo, rail: CGFloat
    func body(content: Content) -> some View {
        let f = Self.frame(track.rel, g, rail)
        content.offset(y: f.lift).clipShape(BizRect(rect: f.rect, radius: f.radius)).offset(y: -f.lift)
    }
    static func frame(_ rel: CGFloat, _ g: BizGeo, _ rail: CGFloat) -> (rect: CGRect, radius: CGFloat, lift: CGFloat) {
        let p = progress(rel, g), k = 1 - p.hero
        let small = BZ.outQuart(BZ.seg(p.t, 0.65, 0.78)), q = BZ.seg(p.t, 0.78, 1), top = g.vh * 148 / 900
        let ix = 16 * k + g.vw * 160 / 1440 * small, iy = top * small
        let wide = rail * p.hero * (1 - small), left = FTLayout.shared.rail == .left ? wide : 0
        return (CGRect(x: ix - left, y: iy, width: g.vw - ix * 2 + wide, height: g.vh - iy * 2 - 24 * k), 40 * k + 80 * g.vh / 900 * small, (g.vh - top) * q * q * q * q)
    }
}
/// 자리를 바로 받는 둥근 네모(칸 밖으로 나가도 된다)
struct BizRect: Shape {
    let rect: CGRect, radius: CGFloat
    func path(in r: CGRect) -> Path { Path(roundedRect: rect.offsetBy(dx: r.minX, dy: r.minY), cornerRadius: min(radius, min(rect.width, rect.height) / 2), style: .continuous) }
}

// MARK: - 진행자 무대

private struct HostStage: View {
    let track: BizTrack, g: BizGeo
    /// 열린 칸(-1 = 아직)
    @State private var open = -1
    @State private var shown = false
    @State private var near = false
    /// 몇 겹까지 붙였나 — 폰 화면 네 장을 한꺼번에 붙이면 그 순간 스크롤이 멈칫한다
    @State private var layers = 0
    @State private var live = false
    @Environment(\.bizScroll) private var scroll
    @Environment(\.bizAwake) private var awake
    @Environment(\.ftNav) private var nav
    private static let first: CGFloat = 779.9, band: CGFloat = 51.2

    var body: some View {
        let g = g
        ZStack(alignment: .topLeading) {
            if layers > 0 { art.transition(.opacity) }
            column.frame(width: g.vw / 2, alignment: .trailing).frame(maxHeight: .infinity)
        }
        .frame(width: g.vw, height: g.vh, alignment: .topLeading)
        .background {
            BizCue(track: track, value: { rel -> Int in let y = rel / g.vh * 100; return y >= 740 ? 1 : y < 738 ? 0 : -1 }) { v in if v >= 0 { shown = v == 1 } }
            BizCue(track: track, value: { rel -> Int in let y = rel / g.vh * 100; return y < Self.first ? -1 : min(3, Int((y - Self.first) / Self.band)) }) { open = $0 }
            BizCue(track: track, value: { $0 / g.vh * 100 > 400 }) { near = $0 }
            BizCue(track: track, value: { (540...1085).contains($0 / g.vh * 100) }) { live = $0 }
        }
        .task(id: near) {
            while near, layers < 3, !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.25)) { layers += 1 }
                try? await Task.sleep(for: .milliseconds(90))
            }
        }
    }

    private var column: some View {
        let k = g.k
        return VStack(alignment: .leading, spacing: 56 * k) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(BizCopy.Intro.listTitle.enumerated()), id: \.offset) { i, l in
                    Text(l.now).ft(48 * k, .bold, Color(ft: 0x1C1F25), lh: 1.28, ls: -0.96 * k).lineLimit(1).minimumScaleFactor(0.6)
                        .bizRise(shown, blur: 16, .timingCurve(0.37, 0.31, 0, 1, duration: 1), delay: Double(i) * 0.1)
                }
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(BizCopy.Intro.listItems.enumerated()), id: \.offset) { i, it in
                    row(i, it.title.now, it.desc.now, it.cta.now, it.href)
                        .bizRise(shown, y: 60, .timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.5), delay: 0.5 + Double(i) * 0.1)
                }
            }
        }
        .frame(width: min(g.vw * 0.44, max(384 * k, 320)))
    }
    private func row(_ i: Int, _ title: String, _ desc: String, _ cta: String, _ href: String) -> some View {
        let k = g.k, on = open == i
        return VStack(alignment: .leading, spacing: 0) {
            Button { FTHaptic.tap(); scroll.go("dock-intro", plus: (Self.first + Self.band * (CGFloat(i) + 0.5)) / 100 * g.vh) } label: {
                Text(title).ft(max(16, 20 * k), .bold, on ? Color(ft: 0x333840) : Color(ft: 0x333840, 0.2), lh: 1.48, ls: -0.4 * k)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 20 * k).padding(.bottom, (on ? 4 : 20) * k).contentShape(.rect)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 0) {
                Text(desc).ft(max(14, 16 * k), .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.3)
                BizPill(cta, size: max(14, 16 * k)) { nav.push(href) }.padding(.top, 24 * k).padding(.bottom, 20 * k)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: on ? nil : 0, alignment: .top).clipped().opacity(on ? 1 : 0)
            .accessibilityHidden(!on)
        }
        .overlay(alignment: .top) { Color(ft: 0xE8EBF0).frame(height: 1) }
        .overlay(alignment: .bottom) { if i == 3 { Color(ft: 0xE8EBF0).frame(height: 1) } }
        .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.5), value: on)
    }

    private var art: some View {
        let g = g
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ZStack {
                    BizGlow(center: UnitPoint(x: 0.72, y: 0.42), rx: 0.34, ry: 0.34, stops: [.init(color: Color(ft: 0xE4E7F2, 0.9), location: 0), .init(color: Color(ft: 0xE4E7F2, 0), location: 1)])
                    BizGlow(center: UnitPoint(x: 0.45, y: 0.44), rx: 0.42, ry: 0.37, stops: [.init(color: Color(ft: 0xDBE1EC), location: 0), .init(color: Color(ft: 0xE0E5EE, 0.96), location: 0.3), .init(color: Color(ft: 0xE7EAF2, 0.84), location: 0.55), .init(color: Color(ft: 0xF3F5F9, 0.48), location: 0.78), .init(color: Color(ft: 0xFFFFFF, 0), location: 1)])
                }
                .frame(width: 1489.4, height: 687.4).offset(x: 495.8, y: 511.4)
            }
            .frame(width: 1920, height: 1080, alignment: .topLeading).scaleEffect(g.s, anchor: .topLeading)
            BizDust().frame(width: 1489.4 * g.s, height: 687.4 * g.s).offset(x: 495.8 * g.s, y: 511.4 * g.s)
            ZStack(alignment: .topLeading) {
                Canvas { c, _ in
                    c.addFilter(.blur(radius: 12))
                    c.fill(BizSVG.parsed("M96 124 C 220 112, 400 98, 512 101 C 590 110, 640 132, 650 146 C 560 158, 450 162, 362 160 C 250 150, 140 138, 96 124 Z"), with: .color(Color(ft: 0xD7D2D7)))
                }
                .frame(width: 760, height: 260).opacity(0.5).blendMode(.multiply).offset(x: 893, y: 862)
                BizTiltPhone(paper: .ftFill) { if layers > 1 { BizHostScreens(active: open).transition(.opacity) } } pop: { if layers > 2 { BizHostPops(active: open).transition(.opacity) } }
                if layers > 1 { ForEach(Array(BizCopy.Intro.chips.enumerated()), id: \.offset) { i, c in chip(i, c.now) } }
            }
            .frame(width: 1920, height: 1080, alignment: .topLeading).scaleEffect(g.s, anchor: .topLeading)
        }
        .offset(x: g.tx, y: g.ty)
        .frame(width: g.vw, height: g.vh, alignment: .topLeading)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func chip(_ i: Int, _ text: String) -> some View {
        let at = [CGPoint(x: 1586, y: 270), CGPoint(x: 1560, y: 548), CGPoint(x: 1462, y: 832)][i], on = open >= 0 && [0, 0, 1, 2][open] == i
        // 화면 오른쪽 밖으로 나가면 안쪽으로 당긴다
        let w = 74 + (text as NSString).size(withAttributes: [.font: UIFont.ft(19, .semibold), .kern: -0.3]).width
        let over = max(0, ((at.x + w) * g.s + g.tx - (g.vw - 20)) / g.s)
        return HStack(spacing: 10) {
            BizChipIcon(index: i, color: on ? .white : .ftBlue).frame(width: 34, height: 34).background(on ? Color.ftBlue : Color(ft: 0xE8F1FE), in: .circle).scaleEffect(on ? 1.06 : 1)
            Text(text).ft(19, .semibold, on ? .ftInk : .ftInk3, ls: -0.3).fixedSize()
        }
        .padding(.leading, 10).padding(.trailing, 20).frame(height: 54)
        .background { Capsule().fill(.white.opacity(on ? 0.94 : 0.8)).shadow(color: Color(ft: 0x022047, on ? 0.16 : 0.1), radius: on ? 18 : 12, y: on ? 14 : 9) }
        .overlay { Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1) }
        .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.5), value: on)
        .modifier(BizFloat(on: live && awake, delay: Double(i) * 1.05))
        .scaleEffect(shown ? 1 : 0.96).bizRise(shown, .timingCurve(0.25, 1, 0.5, 1, duration: 0.9), delay: shown ? 0.9 + Double(i) * 0.12 : 0)
        .offset(x: at.x - over, y: at.y)
    }
}

/// 둥둥 떠 있기(6.5초에 9px) — 보이는 동안만
private struct BizFloat: ViewModifier {
    let on: Bool, delay: Double
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.offset(y: up ? -9 : 0)
            .onChange(of: on && !still, initial: true) { _, go in
                withAnimation(go ? .easeInOut(duration: 3.25).repeatForever(autoreverses: true).delay(delay) : .easeOut(duration: 0.3)) { up = go }
            }
    }
}

private struct BizChipIcon: View {
    let index: Int, color: Color
    var body: some View {
        Canvas { c, _ in
            let s = StrokeStyle(lineWidth: index == 0 ? 2 : 1.6, lineCap: .round, lineJoin: .round)
            switch index {
            case 0: c.stroke(BizSVG.parsed("M5 9.3 7.7 12 13 6.4"), with: .color(color), style: s)
            case 1: c.stroke(BizSVG.parsed("M3 4.6c0-.9.7-1.6 1.6-1.6h8.8c.9 0 1.6.7 1.6 1.6v6c0 .9-.7 1.6-1.6 1.6H8.2L5 14.8v-2.6h-.4c-.9 0-1.6-.7-1.6-1.6ZM6.2 6.6h5.6M6.2 9h3.4"), with: .color(color), style: s)
            default:
                c.stroke(Path(roundedRect: CGRect(x: 2.8, y: 3.8, width: 12.4, height: 11.4), cornerRadius: 2.4), with: .color(color), style: s)
                c.stroke(BizSVG.parsed("M3.2 7.4h11.6M6.2 2.2v2.8M11.8 2.2v2.8m-5.2 6.1 1.7 1.6 3.2-3.2"), with: .color(color), style: s)
            }
        }
        .frame(width: 18, height: 18)
    }
}
