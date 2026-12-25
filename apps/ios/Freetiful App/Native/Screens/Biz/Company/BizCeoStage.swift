import Observation
import SwiftUI

// 기업소개(웹 components/biz/ceo) 장면들이 같이 쓰는 바탕 — 화면 크기 · 진행률 · 붙는 무대.
// 스크롤 값은 장면마다 진행률(BizCeoPlay) 하나로만 들어오고, 그걸 읽는 건 작은 수정자 · 셰이더뿐이라 본문은 다시 그려지지 않는다.

/// 구간 · 곡선(웹 toss/scene 의 seg · lerp · ease)
enum CX {
    static func clamp(_ v: CGFloat, _ a: CGFloat = 0, _ b: CGFloat = 1) -> CGFloat { min(b, max(a, v)) }
    static func seg(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { clamp((p - a) / (b - a)) }
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    static func smooth(_ x: CGFloat) -> CGFloat { x * x * (3 - 2 * x) }
    static func out(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 3) }
    static func inOut(_ t: CGFloat) -> CGFloat { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    private static let slideCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.22, y: 1), endControlPoint: UnitPoint(x: 0.36, y: 1))
    private static let easeCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.25, y: 0.1), endControlPoint: UnitPoint(x: 0.25, y: 1))
    /// 떠오름 cubic-bezier(.22,1,.36,1) · 색이 밝아짐 cubic-bezier(.25,.1,.25,1)
    static func slide(_ t: CGFloat) -> CGFloat { slideCurve.value(at: clamp(t)) }
    static func ease(_ t: CGFloat) -> CGFloat { easeCurve.value(at: clamp(t)) }
}

/// 배치가 읽는 화면 크기 — 접고 펼 때만 바뀐다. h = 머리줄 아래부터 화면 맨 아래까지, bottom = 아래 탭이 덮는 높이
struct BizCeoBox: Equatable {
    var w: CGFloat = 393
    var h: CGFloat = 736
    var bottom: CGFloat = 80
    /// 웹 PC 배치(lg) · 태블릿 배치(md — 펼친 세로)
    var wide: Bool { w >= 760 }
    var roomy: Bool { w >= 600 }
    var gutter: CGFloat { wide ? 48 : roomy ? 40 : 24 }
    /// 본문 칸(최대 1140)
    var column: CGFloat { min(1140, w - gutter * 2) }
    var side: CGFloat { (w - column) / 2 }
    /// 큰 제목 clamp(30, 22 + 2.2vw, 56)
    var h2: CGFloat { min(56, max(30, 22 + w * 0.022)) }
}

extension EnvironmentValues {
    @Entry var ceoBox = BizCeoBox()
    /// 이 칸이 보이고 앱이 앞에 있다 — 셰이더 · 되풀이 움직임은 이때만
    @Entry var ceoAwake = true
    /// 페이지를 굴려 주는 손잡이 — 지금 자리에서 dy 만큼(초)
    @Entry var ceoScroll: (_ dy: CGFloat, _ seconds: Double) -> Void = { _, _ in }
    /// 넓은 첫 장면의 밤하늘이 기둥 밑까지 왔다 · 물러갔다
    @Entry var ceoNight: (Bool) -> Void = { _ in }
}

/// 장면 하나의 진행률. y = 장면 위 끝이 머리줄 아래를 지나 올라간 길이(붙는 무대만)
@MainActor
@Observable
final class BizCeoPlay {
    var p: CGFloat = 0
    @ObservationIgnored var y: CGFloat = -10_000
    init(_ p: CGFloat = 0) { self.p = p }
    func set(_ v: CGFloat) { if abs(v - p) > 0.0002 || (v != p && (v == 0 || v == 1)) { p = v } }
}

/// 목표값을 뒤따라가는 값(웹 rAF 따라가기) — 손가락이 뚝뚝 끊어 굴려도 부드럽게 흐르고, 다 따라가면 쉰다
@MainActor
@Observable
final class BizCeoFollow {
    private(set) var now: CGFloat = 0
    @ObservationIgnored private var target: CGFloat = 0
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private let tau: Double
    init(_ tau: Double) { self.tau = tau }

    /// at = true 면 따라가지 않고 바로 그 자리
    func aim(_ v: CGFloat, at: Bool = false) {
        target = v
        if at { now = v; stop(); return }
        guard link == nil, abs(target - now) > 0.0008 else { return }
        last = 0
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    @objc private func step(_ link: CADisplayLink) {
        let dt = last == 0 ? 0.016 : min(0.064, link.timestamp - last)
        last = link.timestamp
        let d = target - now
        if abs(d) < 0.0008 { now = target; stop() } else { now += d * (1 - exp(-dt / tau)) }
    }
    private func stop() { link?.invalidate(); link = nil }
}

/// 화면 높이보다 travel 만큼 긴 칸 안에서 무대가 머리줄 아래에 붙어 있는다(웹 부모 + sticky). 진행률은 움직이지 않는 바깥 칸에서 잰다
struct BizCeoPin<Stage: View>: View {
    let play: BizCeoPlay
    let travel: CGFloat
    @ViewBuilder let stage: () -> Stage
    @Environment(\.ceoBox) private var box

    var body: some View {
        let travel = max(1, travel)
        Color.clear.frame(height: box.h + travel)
            .overlay(alignment: .top) {
                stage()
                    .frame(maxWidth: .infinity).frame(height: box.h).clipShape(BizCeoSlit())
                    .visualEffect { view, g in view.offset(y: min(max(0, -g.frame(in: .scrollView(axis: .vertical)).minY), travel)) }
            }
            .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView(axis: .vertical)).minY } action: { y in
                play.y = y
                play.set(CX.clamp(y / travel))
            }
    }
}

/// 위아래만 자른다 — 바탕은 듀오 기둥 밑까지 이어진다
struct BizCeoSlit: Shape {
    func path(in r: CGRect) -> Path { Path(r.insetBy(dx: -160, dy: 0)) }
}

// MARK: - 진행률 → 모양

struct BizCeoPose {
    var alpha: Double = 1
    var x: CGFloat = 0
    var y: CGFloat = 0
    var blur: CGFloat = 0
    var scale: CGFloat = 1
}
private struct BizCeoScrub: ViewModifier {
    let play: BizCeoPlay
    let pose: (CGFloat) -> BizCeoPose
    func body(content: Content) -> some View {
        let v = pose(play.p)
        content.scaleEffect(v.scale).blur(radius: v.blur).opacity(v.alpha).offset(x: v.x, y: v.y)
    }
}
private struct BizCeoCue: ViewModifier {
    let play: BizCeoPlay
    @Binding var on: Bool
    let test: (CGFloat) -> Bool
    func body(content: Content) -> some View { content.onChange(of: test(play.p), initial: true) { _, now in if on != now { on = now } } }
}

extension View {
    /// 진행률에 따라 모양만 바꾼다 — 안쪽은 다시 그려지지 않는다
    func ceoScrub(_ play: BizCeoPlay, _ pose: @escaping (CGFloat) -> BizCeoPose) -> some View { modifier(BizCeoScrub(play: play, pose: pose)) }
    /// 진행률이 선을 넘는 순간에만 켜고 끈다
    func ceoCue(_ play: BizCeoPlay, _ on: Binding<Bool>, _ test: @escaping (CGFloat) -> Bool) -> some View { modifier(BizCeoCue(play: play, on: on, test: test)) }
}

// MARK: - 떠오르기

private struct BizCeoRise: ViewModifier {
    let i: Int
    var extra: Double
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(on || still ? 1 : 0).blur(radius: on || still ? 0 : 12).offset(y: on || still ? 0 : 26)
            .onAppear { withAnimation(.ftSlide(1).delay(Double(i) * 0.08 + 0.12 + extra)) { on = true } }
    }
}

extension View {
    /// 들어올 때 한 번 — 흐림이 풀리며 떠오른다(웹 cx-rise). i = 몇 번째
    func ceoRise(_ i: Int, extra: Double = 0) -> some View { modifier(BizCeoRise(i: i, extra: extra)) }
}

/// 영문 소제목(쿨그레이 · 얇게)
struct BizCeoEyebrow: View {
    let text: String
    @Environment(\.ceoBox) private var box
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(box.roomy ? 17 : 15, .regular, .ftHint, lh: 1.4, ls: -0.15) }
}

/// 장면 제목 30~56
struct BizCeoTitle: View {
    let text: String
    @Environment(\.ceoBox) private var box
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(box.h2, .bold, .ftInk, lh: 1.3, ls: -0.035 * box.h2).accessibilityAddTraits(.isHeader) }
}
