import SwiftUI

/// ⑤ 예약(웹 SceneBook) — 넓은 화면은 폰 하나로 문의 → 결제 → 완료까지 문지르는 무대, 폰은 카드 두 장
struct BizBookScene: View {
    @Environment(\.bizBox) private var box
    var body: some View {
        if box.wide { BizBookWide() } else {
            BizBookCards().background { Color.white.ftUnderRail() }.bizAnchor("dock-book")
        }
    }
}

// MARK: - 폰 배치

private struct BizBookCards: View {
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 60) { ForEach(0..<2, id: \.self) { card($0) } }
            BizPill(BizCopy.Match.Cards.Match.cta.now) { nav.push(BizCopy.Match.Cards.Match.href) }.padding(.top, 20)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 48)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
    }

    private func card(_ i: Int) -> some View {
        let w = min(680, box.w - 40), k = w * 0.47 / 350, step = BizCopy.Book.steps[i]
        return BizInView(0.24, shift: 80) { on in
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    if i == 0 {
                        thumb(1, w).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).offset(x: -w * 0.01, y: w * 0.47)
                        thumb(0, w).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).offset(x: w * 0.01, y: w * 0.18)
                    }
                    BizDeskPhone {
                        ZStack {
                            BizPicture(name: i == 0 ? BizCopy.Book.Screens.profile : BizCopy.Book.Screens.checkout, side: 738 * k, anchor: .top)
                            if i == 1 { BizCheckoutSheet() }
                        }
                    }
                    // 첫째는 폰 위쪽, 둘째는 결제 시트가 보이게 아래쪽
                    .scaleEffect(k, anchor: i == 0 ? .top : .bottom).frame(width: 350 * k, height: 762 * k, alignment: i == 0 ? .top : .bottom)
                    .frame(maxHeight: .infinity, alignment: i == 0 ? .top : .bottom)
                    .offset(y: i == 0 ? w * 0.2 : -w * 0.09)
                }
                .frame(width: w, height: w)
                .background(LinearGradient(colors: [Color(ft: 0xF5F6F7), Color(ft: 0xECEEF0)], startPoint: .top, endPoint: .bottom))
                .clipShape(.rect(cornerRadius: 32, style: .continuous)).accessibilityHidden(true)
                Text(BZ.keep(step.title.map(\.now).joined(separator: " "))).ft(18, .bold, Color(ft: 0x333840), lh: 1.48, ls: -0.36).padding(.top, 24)
                Text(BZ.keep(step.desc.now)).ft(14, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.28).padding(.top, 4)
            }
            .bizRise(on, y: 80, .bizLift())
        }
    }
    private func thumb(_ n: Int, _ w: CGFloat) -> some View {
        BizPicture(name: "biz-thumb-\(n)", side: w * 0.274, placeholder: Color(ft: 0xE5E7EA)).frame(width: w * 0.23, height: w * 0.23 * 1.19).clipShape(.rect(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - 넓은 화면

/// 붙어 있는 거리(px) — 웹 실측
private let far: CGFloat = 3852

private struct BizBookWide: View {
    @State private var track = BizTrack()
    /// 갈라섰나(폰 왼쪽 · 글 오른쪽) · 눈금 세로줄을 그었나
    @State private var split = false
    @State private var lines = false
    /// 첫 자세 · 되감기는 움직임 없이 놓을 때가 있다
    @State private var instant = true
    @State private var heights: [CGFloat] = [150, 200]
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still

    private static let cCta = BZ.bezier(0, 0, 0.44, 1.06)
    private static let splitting = Animation.timingCurve(0.28, 1.05, 0.59, 0.99, duration: 0.75)

    var body: some View {
        BizPinned(track: track, height: box.h + (still ? 0 : far), spill: box.h) { stage }
            .bizAnchor("dock-book")
            .background { SplitWatch(track: track) { on, now in set(on, instant: now) } draw: { lines = true } }
            .onAppear { if still { set(true, instant: true); lines = true } }
    }
    private func set(_ on: Bool, instant now: Bool) {
        guard on != split || now else { return }
        instant = now
        split = on
    }

    private var stage: some View {
        let k = BizDesk.k(box), h = box.h
        return ZStack {
            Color.white.ftUnderRail()
            ForEach(0..<3, id: \.self) { i in
                Color(ft: 0x001B37, 0.08).frame(width: 1, height: h)
                    .scaleEffect(y: lines ? 1 : 0, anchor: .top).opacity(lines ? 1 : 0)
                    .animation(.timingCurve(0.55, 0.085, 0.68, 0.53, duration: 0.78).delay([0, 0.06, 0.1][i]), value: lines)
                    .offset(x: [-500, 100, 500][i] * k)
            }
            .accessibilityHidden(true)
            phone(k)
            column(k).frame(width: box.w, height: h, alignment: .topLeading)
        }
        .frame(width: box.w, height: h)
    }
    private func at(_ rel: CGFloat) -> CGFloat { still ? far + 10 : rel }

    // MARK: 폰

    private func phone(_ k: CGFloat) -> some View {
        let track = still ? nil : track, load = self.track.near, now = at
        return ZStack(alignment: .topLeading) {
            thumb(1, delay: 0.65).offset(x: -350, y: 152.4)
            BizDeskPhone {
                ZStack {
                    BizPicture(name: BizCopy.Book.Screens.profile, side: 738, anchor: .top, load: load)
                    BizPicture(name: BizCopy.Book.Screens.checkout, side: 738, anchor: .top, load: load).bizScrub(self.track) { BizPose(opacity: BizPay.dim(now($0))) }
                    BizCheckoutSheet(track: track, load: load)
                    BizPicture(name: BizCopy.Book.Screens.paid, side: 738, anchor: .top, load: load).bizScrub(self.track) { BizPose(opacity: BZ.out(BZ.seg(now($0), 3324, 3854))) }
                }
            }
            BizDoneToast().frame(width: 294)
                .bizScrub(self.track) { let t = BZ.out(BZ.seg(now($0), 3460, 3854)); return BizPose(y: -18 * (1 - t), scale: 0.96 + 0.04 * t, opacity: t) }
                .bizScrub(self.track) { [still, h = box.h] in still ? BizPose() : Leave.pose($0 - far, h, k) }
                .offset(x: 28, y: 70)
            thumb(0, delay: 0.5).offset(x: -105, y: -114.3)
        }
        .frame(width: 350, height: 762, alignment: .topLeading)
        .bizScrub(self.track) { let b = BZ.inOut(BZ.seg(now($0), 780, 1817)); return BizPose(y: -136 * b, scale: 1 - 0.15 * b) }
        .offset(x: split ? 0 : 307, y: split ? 0 : -116)
        .animation(instant ? nil : Self.splitting, value: split)
        .position(x: 238 + 175, y: 205 + 381)
        .frame(width: 1440, height: 900).scaleEffect(k)
        .frame(width: box.w, height: box.h)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// 떠 있는 사진 — 갈라설 때 늦게 떠오르고, 폰이 내려앉을 때 위로 날아간다
    private func thumb(_ n: Int, delay: Double) -> some View {
        BizPicture(name: "biz-thumb-\(n)", side: 238, placeholder: Color(ft: 0xECEEF0), load: track.near).frame(width: 200, height: 238).clipShape(.rect(cornerRadius: 33, style: .circular))
            .opacity(split ? 1 : 0).offset(y: split ? 0 : 60)
            .animation(instant ? nil : split ? .timingCurve(0.38, 1, 0.78, 0.97, duration: 0.69).delay(delay) : .timingCurve(0.38, 1, 0.78, 0.97, duration: 0.4), value: split)
            .bizScrub(track) { [now = at] in BizPose(y: -900 * BZ.inn(BZ.seg(now($0), 798, 1847))) }
    }

    // MARK: 글

    private func column(_ k: CGFloat) -> some View {
        let now = at, h0 = heights[0], grow = heights[1] / max(1, h0)
        return ZStack(alignment: .topLeading) {
            LinearGradient(stops: [.init(color: Color(ft: 0x7890B1, 0), location: 0), .init(color: Color(ft: 0x7890B1), location: 0.4), .init(color: Color(ft: 0x333D4B), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: 1, height: h0)
                .modifier(StepLine(track: track, now: now, k: k, grow: grow))
                .offset(x: -28.5 * k)
            step(0, k).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[0] = $0 }
                .bizScrub(track) { BizPose(opacity: 1 - 0.5 * BZ.outQuad(BZ.seg(now($0), 780, 1824))) }
            VStack(alignment: .leading, spacing: 28 * k) {
                step(1, k).bizScrub(track) { BizPose(opacity: 0.3 + 0.7 * BZ.outQuad(BZ.seg(now($0), 780, 1824))) }
                BizPill(BizCopy.Match.Cards.Match.cta.now, size: max(14, 16 * k)) { nav.push(BizCopy.Match.Cards.Match.href) }
                    .bizScrub(track) { let rel = now($0); return BizPose(opacity: rel > 854 ? min(1, Self.cCta(BZ.seg(rel, 1109, 1664))) : 0) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[1] = $0 - 15 }
            .offset(y: 337 * k)
        }
        .frame(width: 360 * k, alignment: .topLeading)
        .bizScrub(track) { BizPose(y: -204.5 * k * BZ.inOut(BZ.seg(now($0), 780, 1817))) }
        .opacity(split ? 1 : 0).offset(y: split ? 0 : 40 * k)
        .animation(instant ? nil : Self.splitting, value: split)
        .allowsHitTesting(split)
        .offset(x: box.w / 2 + 128 * k, y: box.h / 2 - 176.6 * k)
    }
    private func step(_ i: Int, _ k: CGFloat) -> some View {
        let s = BizCopy.Book.steps[i], size = max(18, 24 * k), small = max(14, 16 * k)
        return VStack(alignment: .leading, spacing: 3.4) {
            VStack(alignment: .leading, spacing: 0) { ForEach(Array(s.title.enumerated()), id: \.offset) { Text($1.now).ft(size, .bold, Color(ft: 0x1A1F29, 0.89), lh: 1.4, ls: -0.02 * size) } }
            Text(BZ.keep(s.desc.now)).ft(small, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.02 * small)
        }
        .frame(width: 360 * k, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// 진행 선 — 첫 글 옆에서 둘째 글 옆으로 내려가며 그 글 높이만큼 늘어난다
private struct StepLine: ViewModifier {
    let track: BizTrack, now: (CGFloat) -> CGFloat, k: CGFloat, grow: CGFloat
    func body(content: Content) -> some View {
        let b = BZ.inOut(BZ.seg(now(track.rel), 780, 1817))
        content.scaleEffect(y: 1 + (grow - 1) * b, anchor: .top).offset(y: 337 * k * b)
    }
}

/// 스크롤 방향까지 보고 갈라서기를 켜고 끈다 — 내려가며 72 를 넘으면 켜고, 올라가며 616 아래면 되감는다
private struct SplitWatch: View {
    let track: BizTrack
    let set: (Bool, Bool) -> Void, draw: () -> Void
    @State private var last: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var still
    init(track: BizTrack, set: @escaping (Bool, Bool) -> Void, draw: @escaping () -> Void) { self.track = track; self.set = set; self.draw = draw }
    var body: some View {
        Color.clear.onChange(of: BZ.clamp(track.rel, 0, far), initial: true) { _, rel in
            guard !still, track.rel > -90_000 else { return }
            let prev = last
            last = rel
            if rel > 10 { draw() }
            if prev < 0 { if rel > 72 { set(true, true) } } else if rel > 616 { set(true, false) } else if rel > prev, rel > 72 { set(true, false) } else if rel < prev { set(false, false) }
        }
        .accessibilityHidden(true)
    }
}

/// 풀려날 때 — 완료 알림이 화면에 머문 채 살짝 떠오르며 기울고, 다음 장면 위에서 사라진다
private enum Leave {
    private static let q: [CGFloat] = [0, 0.058, 0.113, 0.224, 0.336, 0.447, 0.558, 0.669, 0.78, 0.891, 1]
    private static let xs: [CGFloat] = [0, 0, 13, 34, 48, 53, 50, 40, 22, -4, -37], ys: [CGFloat] = [0, 0, -11, -33, -53, -73, -91, -109, -125, -141, -155]
    static func pose(_ over: CGFloat, _ h: CGFloat, _ k: CGFloat) -> BizPose {
        guard over > 0 else { return BizPose() }
        let t = BZ.clamp(over / h), u = 1 / (k * 0.85), tilt = BZ.out(BZ.seg(t, 0.04, 0.6))
        return BizPose(x: BZ.interp(Array(zip(q, xs)), t) * k * u, y: (t * h + BZ.interp(Array(zip(q, ys)), t) * k * 0.45) * u,
                       scale: 1 + 0.06 * tilt, opacity: 1 - BZ.inn(BZ.seg(t, 0.6, 0.95)), rotation: -6 * tilt)
    }
}
