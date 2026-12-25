import SwiftUI

/// ① 첫 장면(웹 SceneIntro) — 영상 → 일정 주고받기(채팅) → 진행자 고르기
struct BizIntroScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    // 움직임 줄이기면 넓은 화면도 쌓는 배치로(웹과 같다)
    var body: some View { if box.wide, !still { BizIntroWide() } else { BizIntroStack() } }
}

/// 폰 화면에 맞는 영상 · 포스터 · 구도 — 세로로 긴 화면은 진행자를 따라 잘라 둔 세로 편집본
struct BizHeroMedia {
    let film: String, poster: String, ratio: CGFloat, anchor: UnitPoint
    init(_ box: BizBox) {
        let tall = !box.wide && box.w * 3 <= (box.h + BizHeader.height) * 2
        film = tall ? "/images/biz-v2/hero-cmc-loop-tall.mp4" : "/images/biz-v2/hero-cmc-loop.mp4"
        poster = tall ? "biz-hero-poster-tall" : "biz-hero-poster"
        ratio = tall ? 404 / 720 : 16 / 9
        anchor = tall ? .center : box.wide ? UnitPoint(x: 0.6, y: 0.42) : UnitPoint(x: 0.62, y: 0.5)
    }
}

extension BZ {
    /// 여러 줄(또는 한 줄에 놓을 낱말들)이 칸을 넘으면 글자를 줄인다 — 웹 fitFont
    static func fit(_ parts: [String], base: CGFloat, weight: FTWeight = .bold, ls: CGFloat = 0, width: CGFloat, row gapEm: CGFloat? = nil) -> CGFloat {
        let font = UIFont.ft(base, weight), each = parts.map { ($0 as NSString).size(withAttributes: [.font: font, .kern: ls]).width }
        let f: CGFloat
        if let gapEm { f = min(base, width / (each.reduce(0, +) / base + gapEm)) } else { f = min(base, base * width / max(1, each.max() ?? 1)) }
        return (f * 10).rounded(.down) / 10
    }
}

/// 네모난 창(안쪽 여백 · 둥글기) — t 1 = 카드, 0 = 꽉 찬 화면. 기둥이 있으면 꽉 찼을 때 그 밑까지
struct BizWindow: Shape {
    var t: CGFloat
    var side: CGFloat = 20, bottom: CGFloat, radius: CGFloat = 40, left: CGFloat = 0, right: CGFloat = 0
    var animatableData: CGFloat { get { t } set { t = newValue } }
    func path(in r: CGRect) -> Path {
        let l = r.minX + side * t - left * (1 - t), e = r.maxX - side * t + right * (1 - t)
        return Path(roundedRect: CGRect(x: l, y: r.minY, width: e - l, height: r.height - bottom * t), cornerRadius: radius * t, style: .continuous)
    }
}

// MARK: - 폰 배치

private struct BizIntroStack: View {
    @State private var track = BizTrack()
    @State private var film = BizFilm()
    /// 18px 넘게 내리면 꽉 찬 화면으로(시간으로 움직이고, 돌아오면 되돌린다)
    @State private var open = false
    /// 영상을 쥔 칸 — 0 첫 화면 · 1 채팅 카드(더 많이 보이는 쪽)
    @State private var owner = 0
    @State private var live = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still

    private var heroH: CGFloat { max(540, box.h) }
    private var chat: (top: CGFloat, height: CGFloat) { box.wide ? (64, BizChatCard.tall) : (42, BizChatCard.short) }

    var body: some View {
        let media = BizHeroMedia(box)
        VStack(spacing: 0) {
            hero(media)
            BizChatCard(film: film, media: media, own: owner == 1).frame(maxWidth: 672).padding(.horizontal, 20).padding(.top, chat.top).bizAnchor("dock-chat")
            BizHostList().frame(maxWidth: 672).padding(.horizontal, 20).padding(.top, 160).bizAnchor("dock-hosts")
        }
        .background(alignment: .top) {
            BizCue(track: track, value: { $0 >= 18 }) { on in if !still { open = on } }
            BizCue(track: track, value: holder) { v in if v >= 0 { owner = v } }
        }
        .bizTrack(track)
        .bizAnchor("dock-intro")
        .bizShade("intro") { [half = box.h / 2, heroH] rel in rel + half < heroH }
        .onChange(of: media.film, initial: true) { film.load(media.film) }
        .onChange(of: live && !still, initial: true) { _, on in film.play(on) }
    }
    /// 어느 칸이 더 보이나(-1 = 비슷 — 그대로 둔다)
    private func holder(_ rel: CGFloat) -> Int {
        let hero = BZ.clamp(heroH - rel, 0, box.h), top = heroH + chat.top
        let card = max(0, min(top + chat.height, rel + box.h) - max(top, rel))
        return hero > card * 1.15 ? 0 : card > hero * 1.15 ? 1 : -1
    }

    private func hero(_ media: BizHeroMedia) -> some View {
        let words = BizCopy.Intro.heroWords.map(\.now), size = BZ.fit(words, base: box.wide ? 56 : 40, ls: -0.16, width: box.w - 64)
        let bottom = box.rail > 0 ? max(20, box.bottom + 8) : box.bottom + 20, l = FTLayout.shared
        return ZStack(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                BizFilmBox(film: film, poster: media.poster, ratio: media.ratio, anchor: media.anchor, own: owner == 0, side: heroH * 1.2, load: true).scaleEffect(open ? 1 : 1.2)
                LinearGradient(colors: [Color(ft: 0x384452, 0), Color(ft: 0x384452)], startPoint: .top, endPoint: .bottom).frame(height: heroH / 2)
            }
            .ftUnderRail()
            VStack(spacing: 0) {
                ForEach(Array(words.enumerated()), id: \.offset) { i, w in
                    Text(w).ft(size, .bold, .white, lh: 1.28, ls: -0.16).fixedSize()
                        .offset(y: open ? -40 : 0).opacity(open ? 0 : 1)
                        .animation(.bizLift(open ? 0.45 : 0.9).delay(Double(i) * 0.075), value: open)
                }
            }
            .padding(.bottom, bottom + 20)
            .accessibilityElement().accessibilityLabel(words.joined(separator: " ")).accessibilityAddTraits(.isHeader)
        }
        .frame(height: heroH)
        .background { Color(ft: 0x2B3038).ftUnderRail() }
        .clipShape(BizWindow(t: open ? 0 : 1, bottom: bottom, left: l.rail == .left ? l.railWidth : 0, right: l.rail == .right ? l.railWidth : 0))
        .animation(.bizLift(open ? 0.8 : 1), value: open)
        .bizLive($live, margin: 0.6)
    }
}

/// 일정 주고받기 카드 — 흐린 영상 위 살짝 기운 폰에서 대화가 한 줄씩(화면에 들어오면 한 번)
private struct BizChatCard: View {
    static let short: CGFloat = 460, tall: CGFloat = 560
    let film: BizFilm, media: BizHeroMedia, own: Bool
    @State private var step = 0
    @State private var on = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let wide = box.wide, scale: CGFloat = wide ? 0.86 : box.w <= 340 ? 0.68 : 0.74
        ZStack(alignment: .top) {
            BizFilmBox(film: film, poster: media.poster, ratio: media.ratio, anchor: media.anchor, own: own, side: 560)
                .scaleEffect(1.15).blur(radius: 10).overlay(Color.black.opacity(0.38))
            ZStack {
                BizPhoneSide(u: 8, v: 11, layers: 16).shadow(color: .black.opacity(0.5), radius: 36, y: 36)
                BizPhoneFace { BizChatScreen(step: step, listMax: 230) }
            }
            .frame(width: 352, height: 775)
            .scaleEffect(scale, anchor: .top).rotationEffect(.degrees(-6), anchor: .top)
            // 원래 크기(352)로 두면 좁은 화면에서 온 장면이 그만큼 넓어진다
            .frame(width: 352 * scale)
            .padding(.top, wide ? 40 : 30)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity).frame(height: wide ? Self.tall : Self.short, alignment: .top)
        .overlay(alignment: .bottom) { LinearGradient(colors: [Color(ft: 0x1A1F29, 0), Color(ft: 0x000C1E, 0.8)], startPoint: .top, endPoint: .bottom).frame(height: wide ? 300 : 253).allowsHitTesting(false) }
        .overlay(alignment: .bottom) {
            BizInView(0.24) { on in
                VStack(spacing: 8) {
                    VStack(spacing: 0) { ForEach(Array(BizCopy.Intro.chatTitle.enumerated()), id: \.offset) { Text($1.now).ft(wide ? 28 : 24, .bold, .white, lh: 1.4, ls: -0.48) } }
                    VStack(spacing: 0) { ForEach(Array(BizCopy.Intro.chatDesc.enumerated()), id: \.offset) { Text($1.now).ft(wide ? 16 : 14, .medium, .white.opacity(0.8), lh: 1.6, ls: -0.28) } }
                }
                .multilineTextAlignment(.center).padding(.horizontal, 24)
                .bizRise(on, y: 80, .timingCurve(0.25, 1, 0.5, 1, duration: 0.7))
            }
            .padding(.bottom, wide ? 36 : 23)
        }
        .background(Color(ft: 0x1A1E26))
        .clipShape(.rect(cornerRadius: 32, style: .continuous))
        .bizSeen(161 / (box.h + BizHeader.height)) { on = true }
        .task(id: on) { await play() }
    }
    private func play() async {
        let steps = BizThread.steps
        if still { step = steps.count; return }
        guard on, step < steps.count else { return }
        var wait = 450
        while step < steps.count {
            try? await Task.sleep(for: .milliseconds(wait))
            if Task.isCancelled { return }
            step += 1
            guard step < steps.count else { return }
            wait = steps[step - 1].typing ? 1150 : steps[step].typing ? 650 : 950
        }
    }
}

/// 진행자 고르기 — 회색 카드 속 앱 화면 조각 + 제목 · 설명 · 알약(하나씩 떠오름)
private struct BizHostList: View {
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    var body: some View {
        let wide = box.wide, row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 60))
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) { ForEach(Array(BizCopy.Intro.listTitle.enumerated()), id: \.offset) { Text($1.now).ft(wide ? 44 : 36, .bold, Color(ft: 0x020913, 0.91), lh: 1.28, ls: -0.72) } }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 60) { ForEach(0..<2, id: \.self) { r in row { item(r * 2); item(r * 2 + 1) } } }
                .padding(.top, 32)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func item(_ i: Int) -> some View {
        let it = BizCopy.Intro.listItems[i]
        return BizInView(0.26) { on in
            VStack(alignment: .leading, spacing: 0) {
                BizHostShot(index: i)
                Text(it.title.now).ft(18, .bold, Color(ft: 0x333D4B), lh: 1.48, ls: -0.36).padding(.top, 24)
                Text(BZ.keep(it.desc.now)).ft(14, .regular, .ftSub, lh: 1.6, ls: -0.28).padding(.top, 8)
                BizPill(it.cta.now) { nav.push(it.href) }.padding(.top, 27)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .bizRise(on, y: 80, .timingCurve(0.25, 1, 0.5, 1, duration: 0.7))
        }
    }
}

/// 회색 카드 속 화면 조각(폭 300). 넘치는 조각만 아래를 흐리게 덮는다
private struct BizHostShot: View {
    let index: Int
    var body: some View {
        let h: CGFloat = switch index { case 0: 226; case 1: 110; case 2: 172; default: BizBoardCard.height(true) }
        let top = max(26, ((272 - h) / 2).rounded())
        piece
            .frame(width: 300, height: h)
            .background(Color(ft: 0xFBFBFC, 0.9))
            .clipShape(.rect(cornerRadius: 19, style: .circular))
            .overlay { RoundedRectangle(cornerRadius: 19, style: .circular).strokeBorder(.white.opacity(0.6), lineWidth: 1) }
            .shadow(color: Color(ft: 0x636D83, 0.05), radius: 15, y: 31).shadow(color: Color(ft: 0x636D83, 0.09), radius: 21, y: 50)
            .padding(.top, top)
            .frame(maxWidth: .infinity).frame(height: 272, alignment: .top)
            .overlay(alignment: .bottom) { if top + h > 272 - 26 { LinearGradient(colors: [Color(ft: 0xF2F4F7, 0), Color(ft: 0xF2F4F7)], startPoint: .top, endPoint: .bottom).frame(height: 75) } }
            .background(Color.ftFill)
            .clipShape(.rect(cornerRadius: 32, style: .continuous))
            .accessibilityHidden(true)
    }
    @ViewBuilder private var piece: some View {
        switch index {
        case 0: BizPicture(name: "biz-screen-pros-tall", side: 300, crop: CGRect(x: 0, y: 226, width: 780, height: 588), anchor: .top)
        case 1: BizPicture(name: "biz-screen-profile-tall", side: 300, crop: CGRect(x: 0, y: 1050, width: 780, height: 286), anchor: .top)
        case 2: BizPicture(name: "biz-screen-ai-review", side: 300, anchor: .top)
        default: BizBoardCard(compact: true)
        }
    }
}
