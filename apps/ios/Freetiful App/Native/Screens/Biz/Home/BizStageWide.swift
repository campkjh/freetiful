import SwiftUI

// 무대 — 넓은 화면. 길이는 웹처럼 900 높이 기준 px(s)로 적고 화면 높이로 늘인다

private enum Act {
    /// 검은 모양이 화면을 채우는 곳 · 고정이 풀리는 곳
    static let fill: CGFloat = 2000, run: CGFloat = 7248
    /// 모양 단계: 키 큰 알약 → 숨 고르기 → 넓어짐
    static let tall: CGFloat = 774, rest: CGFloat = 1249, open: CGFloat = 1674
    static let leave: [(CGFloat, CGFloat)] = [(2044, 0), (2074, 0.012), (2124, 0.113), (2174, 0.349), (2224, 0.704), (2274, 0.966), (2299, 1)]
    static let windows: [(CGFloat, CGFloat)] = [(2824, 3680), (3840, 4616), (5200, .infinity)]
    static let film: [(CGFloat, CGFloat)] = [(2000, 0), (2824, 2), (3680, 5.4), (3840, 6), (4616, 21.4), (5200, 32), (run, 71)]
    static let veil: [(CGFloat, CGFloat)] = [(2000, 1), (2300, 0.86), (2700, 0.52), (2850, 0.18)]

    /// 검은 모양의 크기 · 모서리(px)
    static func shape(_ s: CGFloat, _ vw: CGFloat, _ vh: CGFloat) -> (w: CGFloat, h: CGFloat, r: CGFloat) {
        let u = vh / 900, out = BZ.outQuad, lerp = BZ.lerp
        if s <= 0 { return (0, 0, 0) }
        if s < tall { let e = out(s / tall), w = 194.94 * u * e; return (w, 665.8 * u * e, min(w / 2, (20 + 28 * e) * u)) }
        if s < rest { let e = out((s - tall) / (rest - tall)); return (lerp(194.94, 229, e) * u, lerp(665.8, 698, e) * u, lerp(48, 53, e) * u) }
        let w = lerp(229 * u, vw, out(BZ.seg(s, rest, fill)))
        if s < open { let e = out((s - rest) / (open - rest)); return (w, lerp(698, 782, e) * u, lerp(53, 91, e) * u) }
        let e = out(BZ.seg(s, open, fill))
        return (w, lerp(782 * u, vh, e), lerp(91 * u, 0, e))
    }
}

struct BizStageWide: View {
    let act: (Int) -> Void
    @State private var track = BizTrack()
    @State private var reel = BizReel("biz-stage", 72)
    @State private var block = -1
    @State private var ended = false
    @Environment(\.bizBox) private var box
    private typealias C = BizCopy.Stage

    var body: some View {
        let h = box.h, u = h / 900, full = box.w + box.rail * 2
        BizPinned(track: track, height: h + Act.run * u) {
            ZStack {
                Color.white.ftUnderRail()
                words
                BizStageShape(track: track, size: CGSize(width: box.w, height: h), full: full)
                card.bizScrub(track) { BizPose(opacity: $0 >= Act.fill * u ? 1 : 0) }
                overlay
            }
            .frame(width: box.w, height: h)
            .background {
                BizCue(track: track, value: { rel in Act.windows.firstIndex { rel / u >= $0.0 && rel / u < $0.1 } ?? -1 }) { block = $0 }
                BizCue(track: track, value: { $0 / u >= Act.run * 0.9995 }) { ended = $0 }
            }
        }
        .onChange(of: track.near, initial: true) { _, on in reel.open(on) }
        .bizShade("stage") { [w = box.w] rel in let s = rel / u; return s < Act.fill ? Act.shape(s, full, h).w > w - 60 : s < Act.run * 0.9995 }
    }

    /// 검은 모양에 밀려 양옆으로 비켜 서는 두 낱말
    private var words: some View {
        let h = box.h, u = h / 900, full = box.w + box.rail * 2
        let list = [C.wordLeft.now, C.wordRight.now], size = BZ.fit(list, base: 48, ls: -0.96, width: box.w / 2 - 114.5 * u - 46), k = size / 48
        return HStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { i in
                Text(list[i]).ft(size, .bold, Color(ft: 0x1C1F25), lh: 1.28, ls: -0.02 * size).lineLimit(1).fixedSize()
                    .bizScrub(track) { rel in
                        let s = rel / u, q = 1 - pow(1 - BZ.seg(s, 1344, 1874), 2.8)
                        let gap = (s < Act.tall ? 10 + 20 * BZ.outQuad(max(0, s) / Act.tall) : 30) * k, off = Act.shape(s, full, h).w / 2 + gap
                        return BizPose(x: i == 0 ? -off : off, y: -24 * q * k, opacity: 1 - q, blur: 8 * q * k)
                    }
                    .frame(maxWidth: .infinity, alignment: i == 0 ? .trailing : .leading)
            }
        }
        .accessibilityElement().accessibilityAddTraits(.isHeader)
        .accessibilityLabel("\(list[0]), \(list[1]). \(C.overlay.map(\.now).joined(separator: " "))")
    }

    /// 넓어지는 검은 모양 안에서만 읽히는 흰 두 줄
    private var overlay: some View {
        let u = box.h / 900, lines = C.overlay.map(\.now), size = BZ.fit(lines, base: 48, ls: -0.96, width: box.w - 96), k = size / 48
        return VStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { i in
                Text(lines[i]).ft(size, .bold, .white, lh: 1.28, ls: -0.02 * size).lineLimit(1).fixedSize()
                    .bizScrub(track) { rel in
                        let s = rel / u
                        guard s >= 1250, s < 2304 else { return BizPose(opacity: 0) }
                        let t = pow(BZ.seg(s, i == 0 ? 1274 : 1344, i == 0 ? 1374 : 1444), 0.93), e = (1 - cos(.pi * t)) / 2, out = BZ.interp(Act.leave, s)
                        return BizPose(y: 40 * (1 - e) * k, opacity: e * (1 - out), blur: (10 * (1 - e) + 53.2 * out) * k)
                    }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// 송년회 사진 72장 + 검은 막 + 글 세 묶음 — 끝에서 둥근 카드로 줄어든다
    private var card: some View {
        let h = box.h, w = box.w, u = h / 900, full = w + box.rail * 2
        return ZStack {
            Color.black.frame(width: full)
            BizReelScrub(reel: reel, track: track, melt: 0.18, every: true) { Int(BZ.interp(Act.film, $0 / u).rounded()) }
                .frame(width: full, height: h)
                .bizScrub(track) { BizPose(scale: 1.06 - 0.06 * BZ.seg($0 / u, Act.fill, Act.run)) }
            Color.black.frame(width: full).bizScrub(track) { BizPose(opacity: BZ.interp(Act.veil, $0 / u)) }
            BizGlow(center: UnitPoint(x: 0.22, y: 0.5), rx: 0.7, ry: 1.15, stops: [.init(color: .black.opacity(0.66), location: 0), .init(color: .black.opacity(0.44), location: 0.38), .init(color: .black.opacity(0.2), location: 0.6), .init(color: .clear, location: 0.82)])
                .frame(width: full * 0.44, height: h).offset(x: -full * 0.28)
            ForEach(0..<3, id: \.self) { panel($0) }
        }
        .frame(width: w, height: h)
        .scaleEffect(ended ? 0.8 : 1)
        .clipShape(StageCard(t: ended ? 1 : 0, outer: CGRect(x: -box.rail, y: 0, width: full, height: h), inner: CGRect(x: w * 0.1, y: h * 0.1, width: w * 0.8, height: h * 0.8), radius: 54.4))
        .animation(.bizLift(0.6), value: ended)
    }

    private func panel(_ i: Int) -> some View {
        let b = C.blocks[i], on = block == i, last = i == 2
        return VStack(alignment: .leading, spacing: last ? 64 : 36) {
            VStack(alignment: .leading, spacing: last ? 40 : 20) {
                Text(b.label).ft(14, .medium, .white, lh: 1.6, ls: -0.14).padding(.horizontal, 12).padding(.vertical, last ? 7 : 6).overlay { Capsule().strokeBorder(.white.opacity(last ? 0.1 : 0.12), lineWidth: 1) }.modifier(Part(on: on, delay: 0))
                VStack(alignment: .leading, spacing: last ? 24 : 8) {
                    Text(b.title.now).ft(32, .bold, .white, lh: 1.4, ls: -0.64).frame(maxWidth: min(560, box.w * 0.4), alignment: .leading).accessibilityAddTraits(.isHeader).modifier(Part(on: on, delay: 0.1))
                    Text(b.desc.now).ft(16, .regular, .white.opacity(0.75), lh: 1.6, ls: -0.32).frame(maxWidth: 304, alignment: .leading).modifier(Part(on: on, delay: 0.2))
                }
            }
            BizPill(b.cta.now, .night, size: 16) { act(i) }.modifier(Part(on: on, delay: 0.3))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 48).padding(.top, last ? 0 : box.h * 0.312)
        // 바탕은 기둥 밑까지 넓다 — 글은 내용 폭에 맞춘다
        .frame(width: box.w, height: box.h, alignment: last ? .leading : .topLeading)
        .allowsHitTesting(on).accessibilityHidden(!on)
    }

    /// 차례로 떠오르고, 물러날 때는 함께 가라앉는다
    private struct Part: ViewModifier {
        let on: Bool, delay: Double
        func body(content: Content) -> some View {
            content.opacity(on ? 1 : 0).offset(y: on ? 0 : 40).animation(.timingCurve(0.6, 0, 0, 0.6, duration: 0.8).delay(on ? delay : 0), value: on)
        }
    }
}

private struct BizStageShape: View {
    let track: BizTrack, size: CGSize, full: CGFloat
    var body: some View {
        // 다 차면 사진 무대가 이어받는다 — 끝에서 카드로 줄 때 흰 바탕이 보이게 비운다
        let at = track.rel / (size.height / 900), s = Act.shape(at < Act.fill ? at : 0, full, size.height)
        BizRect(rect: CGRect(x: (size.width - s.w) / 2, y: (size.height - s.h) / 2, width: s.w, height: s.h), radius: s.r).fill(.black).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// 꽉 찬 무대(0) → 가운데 둥근 카드(1)
private struct StageCard: Shape {
    var t: CGFloat
    let outer: CGRect, inner: CGRect, radius: CGFloat
    var animatableData: CGFloat { get { t } set { t = newValue } }
    func path(in r: CGRect) -> Path {
        let l = BZ.lerp
        return Path(roundedRect: CGRect(x: l(outer.minX, inner.minX, t), y: l(outer.minY, inner.minY, t), width: l(outer.width, inner.width, t), height: l(outer.height, inner.height, t)), cornerRadius: radius * t, style: .continuous)
    }
}
