import SwiftUI

// 함께한 순간 — 넓은 화면. 길이는 웹처럼 1440×900 판의 px(g)로 적고 화면에 맞춰 줄인다

private enum Cut {
    static let slow = BZ.bezier(0.6, 0, 0, 0.6)
    static let pitch: CGFloat = 253, tall: CGFloat = 325
    /// 계단 사진의 처음 높낮이(1~4열)
    static let steps: [CGFloat] = [187, 104, 21, -62]
    /// 유리 칸 · 빈 칸 [열, 행, 문구(-1 = 빈 칸)] — 적힌 차례로 피어난다
    static let cards: [(c: Int, r: Int, label: Int)] = [(3, 0, 1), (0, 2, -1), (5, 0, -1), (1, 2, 3), (4, 0, 2), (0, 0, -1), (2, 2, 4), (5, 2, -1), (1, 0, -1), (3, 2, 5), (0, 1, -1), (4, 2, -1), (2, 0, 0), (5, 1, -1)]
    /// 줌 장면이 이어받는 곳 · 고정이 끝나는 곳
    static let zoom: CGFloat = 3780, end: CGFloat = 6030
    static func fold(_ g: CGFloat) -> CGFloat { slow(BZ.seg(g, 500, 1620)) }
    static func exit(_ g: CGFloat) -> CGFloat { BZ.out(BZ.seg(g, 2610, 3015)) }
    static func black(_ g: CGFloat) -> CGFloat { slow(BZ.seg(g, 2880, 3825)) }
    /// 주인공 칸이 줌 장면에 자리를 넘기는 정도
    static func hand(_ g: CGFloat) -> CGFloat { g < zoom ? 0 : BZ.out(BZ.seg(g - zoom, 0, 230)) }
}

struct BizMomentsWide: View {
    @State private var track = BizTrack()
    @State private var entered = false
    @State private var cta = false
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    private typealias C = BizCopy.Moments

    var body: some View {
        let h = box.h, px = h / 900
        VStack(spacing: 0) {
            BizPinned(track: track, height: h * 7.7) {
                ZStack {
                    Color.white.ftUnderRail()
                    Color.black.ftUnderRail().bizScrub(track) { BizPose(opacity: Cut.black($0 / px)) }
                    board
                    ZoomStage(track: track, box: box, k: k).bizScrub(track) { BizPose(opacity: Cut.hand($0 / px)) }
                }
                .frame(width: box.w, height: h)
            }
            .overlay(alignment: .bottom) { statement.frame(height: h) }
            .background { BizCue(track: track, value: { $0 / px >= -575 }) { if $0 { entered = true } } }
            .bizShade("moments") { $0 / px > 3352 }
            BizMomentsScene.band(200)
        }
    }

    /// 판 배율 — 웹은 .7~1.4
    private var k: CGFloat { min(1.4, max(0.7, min(box.w / 1440, box.h / 900))) }

    // MARK: 격자

    private var board: some View {
        let k = k, px = box.h / 900, small = max(14, 16 * k), title = max(34, 48 * k)
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(0..<14, id: \.self) { card($0) }
                photo(0); photo(2); photo(3)
            }
            .frame(width: 1503 * k, height: 1000 * k, alignment: .topLeading)
            .mask { BizGlow(center: .center, rx: 0.54, ry: 0.4, stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.92), location: 0.6037), .init(color: .clear, location: 1)]) }
            .offset(x: -31.5 * k, y: -120 * k)
            // 주인공 칸은 가림막 밖에서 위로
            photo(1).frame(width: 1503 * k, height: 1000 * k, alignment: .topLeading).offset(x: -31.5 * k, y: -120 * k)
            VStack(alignment: .leading, spacing: 24 * k) {
                BizMomentTitle(text: C.heading1.now, size: title, second: false).opacity(entered ? 1 : 0).blur(radius: entered ? 0 : 16).animation(.timingCurve(0.37, 0.31, 0, 1, duration: 0.7), value: entered)
                Text(BizMomentsScene.twoLines(C.desc.now)).ft(small, .regular, .ftInk3, lh: 1.6, ls: -0.02 * small)
            }
            .frame(width: 732 * k, alignment: .leading)
            .bizScrub(track) { BizPose(opacity: 1 - BZ.out(BZ.seg($0 / px, 675, 1175))) }
            .offset(x: 221.5 * k, y: 150 * k)
            VStack(alignment: .leading, spacing: 24 * k) {
                BizMomentTitle(text: C.heading2.now, size: title, second: true)
                Text(C.desc2.now).ft(small, .regular, .ftInk3, lh: 1.6, ls: -0.02 * small)
            }
            .frame(width: 760 * k, alignment: .leading)
            .background(alignment: .topLeading) {
                LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: 0.25)], startPoint: .top, endPoint: .bottom).frame(width: 1440 * k, height: 336.6 * k).offset(x: -221.5 * k, y: -40 * k)
            }
            .bizScrub(track) { let g = $0 / px; return BizPose(opacity: BZ.out(BZ.seg(g, 1440, 1763)) * (1 - BZ.out(BZ.seg(g, 2475, 3015)))) }
            .offset(x: 221.5 * k, y: 646.375 * k)
        }
        .frame(width: 1440 * k, height: 900 * k, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func card(_ i: Int) -> some View {
        let k = k, px = box.h / 900, d = Cut.cards[i], c = CGFloat(d.c), inner = d.r == 2 && (1...4).contains(d.c)
        let top = d.r == 0 ? 50 * c : d.r == 1 ? 50 * c + Cut.pitch : 50 * c + 2 * Cut.pitch
        return Group {
            if d.label >= 0 { BizGlassTile(label: C.tiles[d.label].now, kind: d.label, k: k) } else { RoundedRectangle(cornerRadius: 33 * k, style: .continuous).fill(Color.ftFill) }
        }
        .frame(width: 238 * k, height: 238 * k)
        .bizScrub(track) { rel in
            let g = rel / px, a = BZ.out(BZ.seg(g, 1440 + 48.5 * CGFloat(i), 1844 + 48.5 * CGFloat(i)))
            // 사진 아래 칸은 사진이 다 접힐 때까지 같이 올라온다
            return BizPose(y: inner ? (Cut.tall - 238) * (1 - Cut.fold(g)) * k : 0, scale: 0.5 + 0.5 * a, opacity: a * (1 - Cut.exit(g)))
        }
        .offset(x: Cut.pitch * c * k, y: top * k)
        .accessibilityHidden(true)
    }

    /// 둘째(주인공)만 가운데로 미끄러지고 나머지는 떠오르며 사라진다
    private func photo(_ i: Int) -> some View {
        let k = k, px = box.h / 900, c = CGFloat(i + 1), names = [C.photos[0], C.hero, C.photos[1], C.photos[3]]
        return Fold(track: track, px: px, k: k) { BizPicture(name: names[i], side: 480 * k, placeholder: .ftFill, load: track.near).scaleEffect(i == 1 ? 1.5 : 1) }
            .bizScrub(track) { rel in
                let g = rel / px, step = Cut.steps[i] * (1 - Cut.fold(g))
                guard i == 1 else { return BizPose(y: (step - 40 * Cut.exit(g)) * k, opacity: 1 - Cut.exit(g)) }
                let glide = BZ.inOut(BZ.seg(g, 2475, 3825))
                return BizPose(x: 126.5 * glide * k, y: (step + 98 * glide) * k, opacity: 1 - Cut.hand(g))
            }
            .bizRise(entered, y: 120 * k, .timingCurve(0.22, 1, 0.36, 1, duration: 0.8), delay: Double(3 - i) * 0.08)
            .offset(x: Cut.pitch * c * k, y: (50 * c + Cut.pitch) * k)
    }

    // MARK: 맺음말

    /// 문단 위 끝이 화면 83% → 24% 를 지나는 동안 낱말이 차례로 밝아진다
    private func light(_ rel: CGFloat) -> CGFloat {
        let h = box.h, web = h + 56, top = 6.7 * h - rel + h / 2 - 44.8
        return BZ.clamp((0.83 * web - top - 56) / (0.59 * web))
    }
    private var statement: some View {
        let count = CGFloat(max(1, C.closing.reduce(0) { $0 + $1.now.split(separator: " ").count })), size: CGFloat = 32
        return ZStack {
            LinearGradient(stops: [.init(color: BizMomentsScene.navy.opacity(0), location: 0), .init(color: BizMomentsScene.navy.opacity(0.85), location: 0.7), .init(color: BizMomentsScene.navy, location: 1)], startPoint: .top, endPoint: .bottom)
                .ftUnderRail().frame(height: box.h * 0.34).frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
            BizMomentWords(size: size, lh: 1.4, ls: -0.8) { i, word in
                word.bizScrub(track) { rel in
                    let x = BZ.seg(light(rel), CGFloat(i) / count, (CGFloat(i) + 0.87) / count), q = x * x * (3 - 2 * x)
                    return BizPose(opacity: 0.1 + 0.9 * q, blur: 6 * (1 - q))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .bottomLeading) {
                BizPill(C.closingCta.now, .white, size: 15) { nav.push("/biz/inquiry") }.bizRise(cta, y: 16, .bizLift(0.6)).allowsHitTesting(cta).offset(y: 88)
            }
            // 문단은 글 폭만큼만(최대 556) — 가운데 놓인다
            .padding(.horizontal, max(24, (box.w - 556) / 2))
        }
        .background { BizCue(track: track, value: { light($0) > (cta ? 0.85 : 0.97) }) { cta = $0 } }
    }
}

/// 사진 칸의 높이만 접는다(325 → 238)
private struct Fold<Content: View>: View {
    let track: BizTrack, px: CGFloat, k: CGFloat
    @ViewBuilder let content: () -> Content
    var body: some View {
        let h = BZ.lerp(Cut.tall, 238, Cut.fold(track.rel / px)) * k
        content().frame(width: 238 * k, height: h).clipShape(.rect(cornerRadius: 33 * k, style: .continuous))
    }
}

/// 주인공 사진의 둥근 창이 화면 밖까지 커지며 사진 속으로 들어간다
private struct ZoomStage: View {
    let track: BizTrack, box: BizBox, k: CGFloat
    var body: some View {
        let full = box.w + box.rail * 2, h = box.h, px = h / 900, tile = 238 * k
        ZStack {
            Color.black.frame(width: full)
            ZStack {
                BizPicture(name: BizCopy.Moments.hero, side: max(full, h * 1.78), placeholder: BizMomentsScene.navy, load: track.near).frame(width: full, height: h)
                    .bizScrub(track) { rel in
                        let z = rel / px - Cut.zoom, side = tile + 1.9765 * max(0, z - 229) * px
                        let first = 1.5 * tile / 901 / max(full / 1600, h / 901)
                        let grow = z < 855 ? BZ.lerp(first, 1, BZ.outQuad(BZ.seg(z, 229, 855))) : BZ.lerp(1, 1.25, BZ.seg(z, 855, 2250))
                        // 창보다 작아지지 않게
                        let scale = max(grow, min(side, h) / h, min(side, full) / full)
                        return BizPose(y: max(0, (scale - 1) * h * 0.425) * BZ.seg(z, 1170, 2250), scale: scale)
                    }
                // 사진보다 빠르게 올라오는 어두운 띠
                LinearGradient(stops: [(0, 0), (0.42, 0.22), (0.68, 0.45), (0.8, 0.7), (0.86, 1)].map { .init(color: BizMomentsScene.navy.opacity($0.0), location: $0.1) }, startPoint: .top, endPoint: .bottom)
                    .frame(width: full, height: h * 2).frame(height: h, alignment: .top)
                    .bizScrub(track) { let z = $0 / px - Cut.zoom; return BizPose(y: BZ.lerp(0.5, -0.45, BZ.inOut(BZ.seg(z, 810, 2250))) * 2 * h, opacity: BZ.seg(z, 650, 1000)) }
            }
            .frame(width: box.w, height: h)
            .modifier(Porthole(track: track, box: box, tile: tile))
        }
        .frame(width: box.w, height: h)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Porthole: ViewModifier {
        let track: BizTrack, box: BizBox, tile: CGFloat
        func body(content: Content) -> some View {
            let side = tile + 1.9765 * max(0, track.rel / (box.h / 900) - Cut.zoom - 229) * box.h / 900
            content.clipShape(BizRect(rect: CGRect(x: (box.w - side) / 2, y: (box.h - side) / 2, width: side, height: side), radius: 0.1387 * side))
        }
    }
}
