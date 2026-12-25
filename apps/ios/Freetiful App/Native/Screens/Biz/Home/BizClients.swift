import SwiftUI

/// ⑧ 함께한 기업(웹 SceneClients) — 소개 영상 두 편(폰은 카드 쌓기, 넓은 화면은 젖혀진 브라우저가 펴지는 무대) + 로고 벽 세 줄
struct BizClientsScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    static let paper = Color(ft: 0xF3F3F3), ink = Color(ft: 0x1C1F25), soft = Color(ft: 0x4E535C)
    var body: some View {
        VStack(spacing: 0) {
            // 움직임 줄이기에서는 붙는 무대가 제목을 덮는다 — 넓어도 목록으로
            if box.wide, !still { BizClientsWide() } else { BizClientsPhone() }
            BizLogoWall()
            if box.wide { LinearGradient(colors: [Self.paper, .white], startPoint: .top, endPoint: .bottom).ftUnderRail().frame(height: box.h * 0.2) }
        }
        .background { Self.paper.ftUnderRail() }
        .bizAnchor("dock-clients")
    }
}

/// 브라우저 틀(점 셋 + 주소칸) — u = 넓은 화면 카드의 비율(폰은 작은 고정 크기)
private struct BrowserBar: View {
    var u: CGFloat?
    var body: some View {
        let dot = u.map { $0 * 12 } ?? 8, h = u.map { $0 * 48 } ?? 32, size = u.map { max(9, $0 * 13) } ?? 10
        HStack(spacing: u.map { $0 * 8 } ?? 5) {
            ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.ftLine).frame(width: dot, height: dot) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, u.map { $0 * 20 } ?? 12)
        .frame(height: h)
        .overlay {
            HStack(spacing: u.map { $0 * 6 } ?? 4) {
                Canvas { c, s in
                    c.scaleBy(x: s.width / 12, y: s.height / 12)
                    c.stroke(Path(roundedRect: CGRect(x: 2.2, y: 5.2, width: 7.6, height: 5.6), cornerRadius: 1.4), with: .color(.ftHint), lineWidth: 1.4)
                    c.stroke(BizSVG.parsed("M4 5.2V3.8a2 2 0 0 1 4 0v1.4"), with: .color(.ftHint), lineWidth: 1.4)
                }
                .frame(width: size * 0.9, height: size * 0.9)
                Text("freetiful.com").ft(size, .regular, .ftHint, ls: 0)
            }
            .frame(width: u.map { $0 * 300 } ?? 150, height: u.map { $0 * 28 } ?? 20)
            .background(Color.ftFill, in: .rect(cornerRadius: u.map { $0 * 8 } ?? 6, style: .continuous))
        }
        .background(.white)
    }
}

// MARK: - 폰 배치

private struct BizClientsPhone: View {
    private typealias C = BizCopy.Clients
    @State private var head = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let wide = box.wide, size: CGFloat = wide ? 44 : 36, row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(spacing: 60))
        VStack(alignment: .leading, spacing: 0) {
            Text(BizCopy.dock[9].label.now).ft(14, .regular, BizClientsScene.soft, lh: 1.6, ls: -0.28)
            BizWords(lines: C.title.map(\.now), on: head || still, size: size, ls: -0.02 * size, step: 0.067, gap: 0.067).bizSeen(0, whole: true) { head = true }.padding(.top, 20)
            BizInView(0.18, shift: 24) { on in Text(BZ.keep(C.desc.now)).ft(16, .regular, BizClientsScene.soft, lh: 1.6, ls: -0.32).bizRise(on, delay: 0.3) }.frame(maxWidth: 520, alignment: .leading).padding(.top, 16)
            row {
                BizClientCard(index: 0, path: C.video)
                BizClientCard(index: 1, path: C.video2)
            }
            .padding(.top, 64)
        }
        .frame(maxWidth: 880, alignment: .leading)
        .padding(.horizontal, wide ? 48 : 20).padding(.top, 160)
    }
}

private struct BizClientCard: View {
    let index: Int, path: String
    @State private var film = BizFilm()
    @State private var live = false
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let b = BizCopy.Clients.blocks[index]
        BizInView(0.32, shift: 120) { on in
            VStack(alignment: .leading, spacing: 0) {
                Color(ft: 0xF5F5F5).aspectRatio(350 / 300, contentMode: .fit)
                    .overlay {
                        GeometryReader { g in
                            VStack(spacing: 0) {
                                BrowserBar()
                                BizFilmView(film: film).background(Color(ft: 0x0B0D10)).aspectRatio(16 / 9, contentMode: .fit)
                            }
                            .frame(width: g.size.width + 8)
                            .clipShape(.rect(cornerRadius: 18, style: .continuous))
                            .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white).stroke(Color(ft: 0x001B37, 0.05), lineWidth: 2).shadow(color: Color(ft: 0x001B37, 0.16), radius: 18, y: 16) }
                            .offset(x: 24, y: 40)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 32, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Color(ft: 0x07194C, 0.05), lineWidth: 1) }
                    .bizLive($live)
                    .bizNear(0.5) { if $0 { film.load(path) } }
                    .onChange(of: live) { _, on in film.play(on && !still) }
                    .accessibilityElement().accessibilityLabel(b.title.now).accessibilityAddTraits(.isImage)
                Text(b.title.now).ft(22, .bold, .black, lh: 1.4, ls: -0.44).padding(.top, 24)
                Text(BZ.keep(b.desc.now)).ft(16, .regular, .ftSub, lh: 1.6, ls: -0.32).padding(.top, 12)
                if index == 1 { BizPill(BizCopy.Clients.more.now) { nav.tab("home") }.padding(.top, 28) }
            }
            .bizRise(on, y: 120, .bizEase(0.8))
        }
    }
}

// MARK: - 넓은 화면

private struct BizClientsWide: View {
    @State private var track = BizTrack()
    /// 0 들어오기 전 · 1 젖힘 풀림 · 2 설명 1 · 3 설명 2
    @State private var state = 0
    @State private var on = false
    @State private var head = false
    @State private var films = (BizFilm(), BizFilm())
    @State private var tall: [CGFloat] = [122, 180]
    @Environment(\.bizBox) private var box
    @Environment(\.bizAwake) private var awake
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Clients

    /// 브라우저 카드 자리 — 화면 높이를 따르고, 16:9 보다 넓으면 폭을 따른다
    private struct Geo {
        let h, cw, cl, ct, k: CGFloat
        init(_ box: BizBox) {
            let flat = box.w / box.h >= 16 / 9
            h = box.h
            cw = flat ? 0.625 * box.w : 1.11111 * box.h; cl = flat ? 0.375 * box.w : box.w / 2 - 0.22222 * box.h; ct = flat ? box.h / 2 - 0.1875 * box.w : 0.16667 * box.h
            k = cw / 1000
        }
    }

    var body: some View {
        let g = Geo(box), h = box.h, pad: CGFloat = 48, runway = 1.48 * h - tall[0] / 2, lane = 0.42 * h + tall[0], whole = 2.8 * h + tall[0] / 2
        let second = runway + lane + tall[1] / 2 - 0.8 * h
        ZStack(alignment: .topLeading) {
            BizPinned(track: track, height: whole) { card(g).frame(width: box.w, height: h, alignment: .topLeading) }.allowsHitTesting(false)
            explain(0, g, pad).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall[0] = $0 }.offset(x: pad, y: runway)
            explain(1, g, pad).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall[1] = $0 }.offset(x: pad, y: runway + lane)
            VStack(alignment: .leading, spacing: 0) {
                Text(BizCopy.dock[9].label.now).ft(16, .regular, BizClientsScene.soft, lh: 1.6, ls: -0.32).padding(.bottom, 20)
                BizWords(lines: C.title.map(\.now), on: head || still, size: 48, ls: -0.96, step: 0.1).bizSeen(0, whole: true) { head = true }
                BizInView(0, whole: true) { on in Text(BZ.keep(C.desc.now)).ft(16, .regular, BizClientsScene.soft, lh: 1.6, ls: -0.32).bizRise(on, delay: 0.5) }
                    .frame(width: max(240, min(520, g.cl - pad - 24)), alignment: .leading).padding(.top, 24)
            }
            .padding(.leading, pad).padding(.top, min(200, h * 0.2222))
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            BizCue(track: track, value: { [still] rel in rel < -0.4 * h ? 0 : !still && rel < 0.68 * h ? 1 : rel < second ? 2 : 3 }) { turn($0) }
            BizCue(track: track, value: { $0 > -h && $0 < whole }) { on = $0; play() }
            BizCue(track: track, value: { $0 > -h * 1.6 + 1 }) { if $0 { films.0.load(C.video); films.1.load(C.video2) } }
        }
        .onChange(of: awake) { play() }
    }

    /// 영상은 딱 끊어 바꾸고, 들어갈 때 처음부터
    private func turn(_ next: Int) {
        guard next != state else { return }
        let was = state
        state = next
        if next == 3 { films.1.play(false, restart: true) } else if was == 3 { films.0.play(false, restart: true) }
        play()
    }
    private func play() {
        let run = on && awake && !still && state >= 1
        films.0.play(run && state != 3); films.1.play(run && state == 3)
    }

    private func card(_ g: Geo) -> some View {
        let u = g.k
        return VStack(spacing: 0) {
            BrowserBar(u: u)
            ZStack {
                Color(ft: 0x0B0D10)
                BizFilmView(film: films.0).opacity(state == 3 ? 0 : 1)
                BizFilmView(film: films.1).opacity(state == 3 ? 1 : 0)
            }
            .aspectRatio(16 / 9, contentMode: .fit)
        }
        .frame(width: g.cw)
        .clipShape(.rect(cornerRadius: 32 * u, style: .continuous))
        .background { RoundedRectangle(cornerRadius: 32 * u, style: .continuous).fill(.white).stroke(Color(ft: 0x001B37, 0.05), lineWidth: 2).shadow(color: Color(ft: 0x001B37, 0.1), radius: 26 * u, y: 18 * u) }
        .modifier(Tilt(track: track, h: g.h, k: g.k, size: CGSize(width: g.cw, height: 48 * u + g.cw * 9 / 16), at: CGPoint(x: g.cl, y: g.ct + 20 * u), eye: CGPoint(x: g.cl + 118 * g.k, y: 120 * g.k), still: still))
        .offset(x: g.cl, y: g.ct + 20 * u)
        .accessibilityHidden(true)
    }

    private func explain(_ i: Int, _ g: Geo, _ pad: CGFloat) -> some View {
        let b = C.blocks[i], lit = state == i + 2
        return VStack(alignment: .leading, spacing: 12) {
            Text(b.title.now).ft(20, .bold, .black, lh: 1.48, ls: -0.4)
            Text(BZ.keep(b.desc.now)).ft(16, .regular, .ftSub, lh: 1.6, ls: -0.32)
            if i == 1 { BizPill(C.more.now, size: 16) { nav.tab("home") }.padding(.top, 16) }
        }
        .frame(width: max(200, min(571, g.cl - pad - 20)), alignment: .leading).fixedSize(horizontal: false, vertical: true)
        .opacity(lit ? 1 : 0.3).animation(.bizEase(0.5), value: lit)
    }
}

/// 뒤로 젖혀진 브라우저가 펴지며 제자리로 — CSS perspective + rotateX/rotateY/scale 을 한 행렬로
private struct Tilt: ViewModifier {
    let track: BizTrack, h: CGFloat, k: CGFloat, size: CGSize, at: CGPoint, eye: CGPoint, still: Bool
    func body(content: Content) -> some View {
        let q = still ? 0 : 1 - BZ.clamp((track.rel + 0.4 * h) / (1.08 * h))
        content.projectionEffect(ProjectionTransform(q <= 0 ? CATransform3DIdentity : matrix(q)))
    }
    private func matrix(_ q: CGFloat) -> CATransform3D {
        let mid = CGPoint(x: size.width / 2, y: size.height / 2), s = 1 + 0.5 * q
        var lens = CATransform3DIdentity
        lens.m34 = -1 / (3200 * k)
        // 앞에 적은 것부터 차례로 적용된다: 가운데로 → 크기 → Y → X → 밀기 → 눈 자리에서 원근 → 되돌리기
        return [CATransform3DMakeTranslation(-mid.x, -mid.y, 0), CATransform3DMakeScale(s, s, s), CATransform3DMakeRotation(5 * q * .pi / 180, 0, 1, 0), CATransform3DMakeRotation(45 * q * .pi / 180, 1, 0, 0),
                CATransform3DMakeTranslation(-160 * k * q + mid.x + at.x - eye.x, 548 * k * q + mid.y + at.y - eye.y, 0), lens, CATransform3DMakeTranslation(eye.x - at.x, eye.y - at.y, 0)]
            .reduce(CATransform3DIdentity, CATransform3DConcat)
    }
}

// MARK: - 로고 벽

/// 세 줄이 번갈아 반대 방향으로 천천히 흐른다 — 한 줄 = 회색을 입혀 이어 붙인 그림 한 장
private struct BizLogoWall: View {
    @State private var live = false
    @State private var near = false
    @Environment(\.bizBox) private var box
    private static let counts = [18, 17, 17]
    var body: some View {
        let wide = box.wide, cell = wide ? CGSize(width: 200, height: 72) : CGSize(width: 136, height: 48)
        BizInView(0.1, shift: 24) { on in
            VStack(spacing: wide ? 16 : 8) {
                ForEach(0..<3, id: \.self) { i in
                    let loop = CGFloat(Self.counts[i]) * cell.width
                    BizStrip(loop: loop, time: Double(Self.counts[i]) * (wide ? 5 : 3.4), live: live, reverse: i == 1) {
                        BizPicture(name: "biz-logos-\(i)", side: CGFloat(Self.counts[i]) * 136, load: near).frame(width: loop, height: cell.height)
                    }
                    .frame(height: cell.height)
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
                    .bizRise(on, delay: Double(i) * 0.1)
                }
            }
        }
        .padding(.top, wide ? 120 : 96).padding(.bottom, wide ? 160 : 120)
        .bizLive($live).bizNear(1.2) { near = $0 }
        .accessibilityHidden(true)
    }
}
