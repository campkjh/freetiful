import SwiftUI
import UIKit

/// 카드 줄의 자리 셈(웹 CeoLeaders layout) — 세로로 1 굴릴 때 카드 줄이 왼쪽으로 1 흐른다
private struct BizCeoLine {
    let n: Int, w: CGFloat, cw: CGFloat, gap: CGFloat
    /// 첫 카드 자리 · 왼쪽에서 녹는 띠(x0 에서 0 → x1 에서 1)
    let lead: CGFloat, x0: CGFloat, x1: CGFloat
    let travel: CGFloat
    /// 카드마다 첫 자리(끝 구간은 고르게 나눈 자리)에 오는 흐른 거리
    let stops: [CGFloat]
    var step: CGFloat { cw + gap }

    init(n: Int, w: CGFloat, cw: CGFloat, gap: CGFloat, lead: CGFloat, x0: CGFloat, near: CGFloat, side: CGFloat, wide: Bool) {
        self.n = n; self.w = w; self.cw = cw; self.gap = gap; self.lead = lead; self.x0 = x0; x1 = lead - near
        let step = cw + gap, right = wide ? side : lead
        let k = max(1, min(n, Int((w - min(48, right) - lead + gap) / step)))
        let spare = w - (lead + CGFloat(k) * step - gap)
        // 끝 화면 = 첫 자리부터 다 들어가는 카드 k 장. 넓은 화면에서 오른쪽이 반 장 넘게 비면 마지막 카드를 오른쪽 여백에 맞춘다
        let travel = max(0, !wide || spare <= right + cw / 2 ? CGFloat(n - k) * step : lead + CGFloat(n - 1) * step + cw - (w - right)).rounded()
        self.travel = travel
        var stops = (0..<n).map { min(CGFloat($0) * step, travel) }
        if let last = stops.firstIndex(where: { $0 >= travel - 1 }), last > 0, last < n - 1 {
            let base = stops[last - 1]
            for i in last..<n { stops[i] = base + (travel - base) * CGFloat(i - last + 1) / CGFloat(n - last) }
        }
        self.stops = stops
    }
    func near(_ pos: CGFloat) -> Int { stops.indices.min { abs(stops[$0] - pos) < abs(stops[$1] - pos) } ?? 0 }
}

/// ④ 이사진(웹 CeoLeaders) — 일렁이는 비단 위로 반투명한 카드 아홉 장이 스크롤을 따라 오른쪽에서 왼쪽으로 흐르고, 왼쪽 끝에서 녹는다.
/// 무대가 낮은 화면(접힌 듀오) · 움직임 줄이기는 손으로 넘기는 줄
struct BizCeoLeaders: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoAwake) private var awake
    @Environment(\.ceoScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var play = BizCeoPlay()
    @State private var cur = 0
    /// 단추로 가는 중인 칸(연달아 누르면 이어서)
    @State private var goal: Int?
    @State private var spot: Int?
    @State private var arrived = false
    @State private var near = false
    @State private var head = CGSize(width: 185, height: 112)
    @State private var navWidth: CGFloat = 250
    @State private var from: CGFloat = 0
    private let people = BizCeoCopy.leaders

    var body: some View {
        let wide = box.wide, pad: CGFloat = box.roomy ? 40 : 24, gap: CGFloat = wide ? 20 : box.roomy ? 32 : 24
        let view = box.h + 110, above = min(30, max(16, view * 0.075 - 33)), below = min(30, max(14, view * 0.075 - 35))
        let seen = box.h - box.bottom
        let most: CGFloat = wide ? min(288, max(244, box.w * 0.174)) : min(300, box.w * 0.72)
        // 카드가 무대 높이에 들어가게 — 210 아래로 줄여야 하면 넘기는 줄
        let fit = ((seen - (wide ? 72 : head.height + above + below + 48 + 24)) * 0.7).rounded(.down)
        if still || (!wide && fit < 210) {
            pager(cw: box.roomy ? 300 : min(300, box.w * 0.72), gap: gap, pad: pad)
        } else {
            flow(cw: max(210, min(most, fit)), gap: gap, pad: pad, above: above, below: below, seen: seen)
        }
    }

    // MARK: - 흐르는 판

    private func flow(cw: CGFloat, gap: CGFloat, pad: CGFloat, above: CGFloat, below: CGFloat, seen: CGFloat) -> some View {
        let wide = box.wide, column = min(350, max(270, box.w * 0.24))
        // 넓은 화면은 제목 · 단추의 오른쪽 끝에서 녹고, 폰은 화면 왼쪽 끝에서
        let x0 = wide ? box.side + max(head.width, navWidth) + 28 : max(0, pad - gap)
        let lead = wide ? max(box.side + column + 24 + 16, x0 + 84 + 18) : pad
        let line = BizCeoLine(n: people.count, w: box.w, cw: cw, gap: gap, lead: lead, x0: x0, near: wide ? 18 : 0, side: box.side, wide: wide)
        return BizCeoPin(play: play, travel: line.travel) {
            ZStack(alignment: .topLeading) {
                BizSilk(active: awake && near).ftUnderRail()
                seams(line.travel).ftUnderRail()
                if wide {
                    row(line).frame(height: seen)
                    VStack(alignment: .leading, spacing: 44) { title; nav(line) }
                        .background(alignment: .leading) { haze(CGSize(width: min(box.w * 0.48, 660), height: 560), UnitPoint(x: 0.42, y: 0.5)).offset(x: -box.side) }
                        .frame(width: column, alignment: .leading).frame(height: seen).padding(.leading, box.side)
                } else {
                    VStack(spacing: 0) {
                        title.frame(maxWidth: .infinity, alignment: .leading)
                            .background { haze(CGSize(width: box.w, height: head.height + 64), UnitPoint(x: 0.3, y: 0.5)) }
                            .padding(.horizontal, pad).zIndex(1)
                        row(line).padding(.top, above)
                        nav(line).padding(.horizontal, pad).padding(.top, below)
                    }
                    .frame(width: box.w, height: seen)
                }
            }
        }
        .background { BizCeoAt(play: play, line: line) { if cur != $0 { cur = $0 } } }
        .onGeometryChange(for: Bool.self) { [h = box.h] in $0.frame(in: .scrollView(axis: .vertical)).minY < h * 0.82 } action: { if $0 { arrived = true } }
        .onScrollVisibilityChange(threshold: 0.001) { near = $0 }
        .onAppear { warm() }
    }

    private func row(_ line: BizCeoLine) -> some View {
        HStack(spacing: line.gap) { ForEach(people.indices, id: \.self) { card($0, line.cw) } }
            .padding(.leading, line.lead)
            .modifier(BizCeoRun(play: play, travel: line.travel))
            .frame(width: box.w, height: line.cw / 0.7, alignment: .leading)
            .mask { fade(line).padding(.vertical, -70).ftUnderRail() }
            .contentShape(Rectangle())
            .gesture(BizCeoSwipe { phase in
                switch phase {
                case .began: from = play.y; goal = nil
                case .moved(let dx): scroll(min(max(from - dx, 0), line.travel) - play.y, 0)
                case .ended(let speed): go(line.near(play.y - speed * 0.18), line)
                }
            })
    }

    private func fade(_ line: BizCeoLine) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: line.x0)
            BizCeoMelt().frame(width: max(1, line.x1 - line.x0))
            Color.black
        }
    }

    private func go(_ k: Int, _ line: BizCeoLine) {
        let k = min(max(0, k), people.count - 1)
        goal = k
        scroll(line.stops[k] - play.y, 0.9)
        Task { try? await Task.sleep(for: .seconds(1)); if goal == k { goal = nil } }
    }

    // MARK: - 넘기는 판

    private func pager(cw: CGFloat, gap: CGFloat, pad: CGFloat) -> some View {
        VStack(spacing: 0) {
            title.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, pad)
            ScrollView(.horizontal) {
                HStack(spacing: gap) { ForEach(people.indices, id: \.self) { card($0, cw).id($0) } }.scrollTargetLayout().padding(.bottom, 64)
            }
            .contentMargins(.leading, pad, for: .scrollContent).contentMargins(.trailing, max(pad, box.w - pad - cw), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $spot, anchor: .leading)
            .scrollIndicators(.hidden)
            .mask { HStack(spacing: 0) { BizCeoMelt().frame(width: pad); Color.black }.padding(.vertical, -40) }
            .padding(.bottom, -64).padding(.top, 30)
            nav(nil).padding(.horizontal, pad).padding(.top, 30)
        }
        .padding(.top, 96).padding(.bottom, 88)
        .background { ZStack { BizSilk(active: awake && near); seams(0) }.ftUnderRail() }
        .onChange(of: spot) { cur = spot ?? 0 }
        .onScrollVisibilityChange(threshold: 0.15) { if $0 { arrived = true } }
        .onScrollVisibilityChange(threshold: 0.001) { near = $0 }
        .onAppear { warm() }
    }

    // MARK: - 조각

    /// 위(경영 철학 회색) · 아래(조직도 흰색)와 이음새 없이 — 붙은 무대 안에서도 섹션 끝에 머문다
    private func seams(_ travel: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: [.ftFill, .ftFill.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 80).frame(maxHeight: .infinity, alignment: .top)
                .ceoScrub(play) { BizCeoPose(y: -$0 * travel) }
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.35), location: 0.35), .init(color: .white.opacity(0.8), location: 0.7), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 150).frame(maxHeight: .infinity, alignment: .bottom)
                .ceoScrub(play) { BizCeoPose(y: (1 - (travel > 0 ? $0 : 1)) * travel) }
        }
        .allowsHitTesting(false)
    }

    private func haze(_ size: CGSize, _ center: UnitPoint) -> some View {
        EllipticalGradient(stops: [.init(color: Color(ft: 0xFAFCFF, 0.8), location: 0), .init(color: Color(ft: 0xFAFCFF, 0.5), location: 0.55), .init(color: Color(ft: 0xFAFCFF, 0), location: 1)], center: center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: size.width, height: size.height).allowsHitTesting(false)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 12) {
            BizCeoEyebrow("LEADERSHIP")
            BizCeoBalance { BizCeoTitle(BizCeoCopy.leadersTitle.now) }
            Text(BizCeoCopy.leadersSub.now).ft(box.roomy ? 18 : 16, .medium, .ftInk3, lh: 1.6)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { head = $0 }
        .bizSubRise()
    }

    private func nav(_ line: BizCeoLine?) -> some View {
        let wide = box.wide, n = people.count
        let step = { (d: Int) in
            FTHaptic.select()
            if let line { go((goal ?? cur) + d, line) } else { withAnimation(.ftSlide(0.6)) { spot = min(max(0, cur + d), n - 1) } }
        }
        let count = HStack(spacing: 12) {
            Text(String(format: "%02d", cur + 1)).font(.ft(15, .bold)).foregroundStyle(Color.ftInk).contentTransition(.numericText(value: Double(cur))).animation(.ftSnappy, value: cur)
            Capsule().fill(Color.ftInk.opacity(0.2)).frame(width: wide ? min(88, max(48, box.w * 0.056)) : box.w <= 420 ? 56 : 88, height: 2)
                .overlay { BizCeoBar(play: line == nil ? nil : play, n: n, cur: cur) }.clipShape(Capsule())
            Text(String(format: "%02d", n)).font(.ft(15, .semibold))
        }
        .monospacedDigit().tracking(0.3).foregroundStyle(Color.ftInk3).accessibilityHidden(true)
        let buttons = HStack(spacing: 10) {
            BizCeoArrow(back: true, size: wide ? 52 : 48, off: cur <= 0, label: BizCeoCopy.prev.now) { step(-1) }
            BizCeoArrow(back: false, size: wide ? 52 : 48, off: cur >= n - 1, label: BizCeoCopy.next.now) { step(1) }
        }
        return Group {
            if wide {
                HStack(spacing: 28) { buttons; count }.fixedSize().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { navWidth = $0 }
            } else {
                HStack(spacing: 16) {
                    count.padding(.horizontal, 18).frame(height: 48).background(.white.opacity(0.62), in: Capsule()).overlay { Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1) }
                    Spacer(minLength: 0)
                    buttons
                }
            }
        }
        .bizSubRise(36, 0.12)
    }

    private func card(_ i: Int, _ width: CGFloat) -> some View {
        let p = people[i], on = arrived || still
        return BizCeoLeaderCard(name: p.name.now, role: p.role.now, code: p.code, src: p.src, tone: p.tone, cut: p.cut, no: i + 1, width: width, big: box.wide)
            .offset(x: on ? 0 : 72).animation(.ftSlide(1.1).delay(Double(min(i, 5)) * 0.07), value: arrived)
            .opacity(on ? 1 : 0).animation(.ftSlide(0.9).delay(Double(min(i, 5)) * 0.07), value: arrived)
    }

    /// 넘어온 카드가 비어 보이지 않게 사진 아홉 장을 미리
    private func warm() { FTImageLoader.shared.prefetch(people.compactMap { FTAPI.asset($0.src) }, px: BizCeoLeaderCard.px) }
}

// MARK: - 진행률을 읽는 작은 것들

private struct BizCeoRun: ViewModifier {
    let play: BizCeoPlay
    let travel: CGFloat
    func body(content: Content) -> some View { content.offset(x: -play.p * travel) }
}
private struct BizCeoAt: View {
    let play: BizCeoPlay
    let line: BizCeoLine
    let act: (Int) -> Void
    var body: some View { Color.clear.onChange(of: line.near(play.p * line.travel), initial: true) { act($1) } }
}
/// 01 에서 1/9 부터 끝까지 차는 막대
private struct BizCeoBar: View {
    let play: BizCeoPlay?
    let n: Int
    let cur: Int
    var body: some View {
        let p = play?.p ?? CGFloat(cur) / CGFloat(max(1, n - 1))
        Color.ftInk.scaleEffect(x: (1 + CGFloat(n - 1) * p) / CGFloat(n), anchor: .leading).animation(play == nil ? .ftSlide(0.4) : nil, value: cur)
    }
}
/// 왼쪽 끝에서 녹는 부드러운 계단
private struct BizCeoMelt: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.1), location: 0.2), .init(color: .black.opacity(0.42), location: 0.45), .init(color: .black.opacity(0.8), location: 0.72), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
    }
}

private struct BizCeoArrow: View {
    let back: Bool
    let size: CGFloat
    let off: Bool
    let label: String
    let action: () -> Void
    var body: some View {
        Button { if !off { action() } } label: {
            Image(systemName: back ? "chevron.left" : "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(back ? Color.ftInk2 : .white)
                .frame(width: size, height: size)
                .background(back ? Color.white.opacity(0.74) : .ftBlue, in: Circle())
                .overlay { if back { Circle().strokeBorder(.white.opacity(0.95), lineWidth: 1) } }
                .shadow(color: off ? .clear : back ? Color(ft: 0x1E468C, 0.18) : Color.ftBlue.opacity(0.3), radius: 9, y: 6)
        }
        .buttonStyle(FTPress(scale: 0.94))
        .opacity(off ? 0.55 : 1).animation(.easeOut(duration: 0.2), value: off)
        .disabled(off)
        .accessibilityLabel(label)
    }
}

/// 가로로 밀 때만 잡는 끌기 — 세로로 밀면 페이지 스크롤이 그대로 받는다
struct BizCeoSwipe: UIGestureRecognizerRepresentable {
    enum Phase { case began, moved(CGFloat), ended(CGFloat) }
    let act: (Phase) -> Void
    init(_ act: @escaping (Phase) -> Void) { self.act = act }

    final class Judge: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
        /// 가로인지 먼저 보고, 아니면 바로 스크롤로 넘긴다
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer && other.view is UIScrollView }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Judge { Judge() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }
    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began: act(.began)
        case .changed: act(.moved(pan.translation(in: pan.view).x))
        case .ended: act(.ended(pan.velocity(in: pan.view).x))
        case .cancelled, .failed: act(.ended(0))
        default: break
        }
    }
}
