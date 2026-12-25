import Observation
import SwiftUI

// 비즈 홈 장면 엔진 — 웹 components/biz/toss/scene.tsx 와 같은 뜻.
// 스크롤 값은 여기 한곳(BizScroll)으로만 들어오고, 장면은 자기 자리표(BizTrack) 하나만 읽는다.
// 그래서 스크롤마다 다시 그려지는 것은 자리표를 읽는 작은 수정자(.bizScrub) · Canvas 뿐이다.

// MARK: - 계산(웹 seg · lerp · ease)

enum BZ {
    static func clamp(_ v: CGFloat, _ a: CGFloat = 0, _ b: CGFloat = 1) -> CGFloat { min(b, max(a, v)) }
    /// p 가 a → b 를 지나는 동안 0 → 1
    static func seg(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { b == a ? (p >= b ? 1 : 0) : clamp((p - a) / (b - a)) }
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    static func out(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 3) }
    static func inn(_ t: CGFloat) -> CGFloat { t * t * t }
    static func inOut(_ t: CGFloat) -> CGFloat { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    static func outQuart(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 4) }
    static func outQuad(_ t: CGFloat) -> CGFloat { 1 - (1 - t) * (1 - t) }
    /// 꺾은선 표에서 값 읽기
    static func interp(_ keys: [(CGFloat, CGFloat)], _ x: CGFloat) -> CGFloat {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }
        for i in 1..<keys.count where x <= keys[i].0 {
            let a = keys[i - 1], b = keys[i]
            return a.1 + (b.1 - a.1) * (x - a.0) / (b.0 - a.0)
        }
        return last.1
    }
    static func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> (CGFloat) -> CGFloat {
        let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2))
        return { CGFloat(curve.value(at: Double(clamp($0)))) }
    }
}

extension Animation {
    /// 토스식 흐림 등장 — CSS ease(cubic-bezier(.25,.1,.25,1))
    static func bizEase(_ duration: Double = 1) -> Animation { .timingCurve(0.25, 0.1, 0.25, 1, duration: duration) }
    /// 카드 떠오름 — cubic-bezier(.33,1,.68,1)
    static func bizLift(_ duration: Double = 0.8) -> Animation { .timingCurve(0.33, 1, 0.68, 1, duration: duration) }
}

// MARK: - 화면 크기

/// 장면 배치가 읽는 화면 크기 — 접고 펼 때만 바뀐다
struct BizBox: Equatable {
    /// 기둥을 뺀 폭 · 머리줄 아래부터 화면 맨 아래까지의 높이
    var w: CGFloat = 393
    var h: CGFloat = 736
    /// 아래 탭 · 홈 표시줄이 덮는 높이
    var bottom: CGFloat = 80
    var rail: CGFloat = 0
    /// 웹 PC 배치(lg)로 보일 만큼 넓은가
    var wide: Bool { w >= 760 }
    /// 바탕이 기둥 밑까지 이어지는 칸(ftUnderRail 과 같은 자리)
    @MainActor var bleed: CGRect {
        let l = FTLayout.shared, left = l.rail == .left && !l.isWide ? rail : 0, right = l.rail == .right ? rail : 0
        return CGRect(x: -left, y: 0, width: w + left + right, height: h)
    }
}

extension EnvironmentValues {
    @Entry var bizBox = BizBox()
    @Entry var bizScroll = BizScroll.idle
    /// 이 화면이 지금 살아 있는가(비즈 탭이 보이고 앱이 앞에 있다) — 영상 · 되풀이 시연은 이때만
    @Entry var bizAwake = true
}

// MARK: - 스크롤

/// 장면 하나의 자리표 — rel = 장면 위 끝이 화면 위 끝을 지나 올라간 길이(px, 아래에 있으면 음수)
@MainActor
@Observable
final class BizTrack {
    fileprivate(set) var rel: CGFloat = -100_000
    /// 이 장면이 화면에 걸쳐 있는가(앞뒤 반 화면 여유)
    fileprivate(set) var near = false
    @ObservationIgnored fileprivate(set) var top: CGFloat = 0
    @ObservationIgnored fileprivate(set) var height: CGFloat = 0
}

@MainActor
final class BizScroll {
    static let idle = BizScroll()
    static let space = "biz-page"

    private(set) var y: CGFloat = 0
    private(set) var view: CGFloat = 736
    /// 섹션 이름 → 자리(내용 좌표)
    private(set) var anchors: [String: CGRect] = [:]
    /// 화면 크기가 그대로일 때의 마지막 자리 — 접고 펴서 배치가 바뀌면 여기서 되찾는다
    private var steady: (y: CGFloat, anchors: [String: CGRect]) = (0, [:])
    /// 페이지가 굴려 주는 손잡이(내용 좌표 · 초)
    var glide: ((CGFloat, Double) -> Void)?

    private struct Weak { weak var track: BizTrack? }
    private var tracks: [ObjectIdentifier: Weak] = [:]
    fileprivate struct Watch {
        var top: CGFloat, bottom: CGFloat
        /// 한 번만 = 화면 아래에서 line 만큼 올라온 선에 위 끝이 닿으면 · 아니면 화면에 걸친 동안(앞뒤 margin 화면 여유)
        var once: Bool, line: CGFloat, whole: Bool, margin: CGFloat
        var inside = false
        var act: (Bool) -> Void
    }
    private var watches: [UUID: Watch] = [:]
    /// 스크롤 값을 그대로 받아 가는 곳(왼쪽 눈금)
    var onMove: ((CGFloat, CGFloat) -> Void)?
    /// 눈금이 흰색이 되어야 하는 어두운 무대 — 장면이 제 자리(rel)로 답한다
    fileprivate struct Shade { var frame: CGRect; var dark: (CGFloat) -> Bool }
    private var shades: [String: Shade] = [:]
    /// 화면 위에서 at 만큼 내려온 자리가 어두운가
    func isDark(at: CGFloat) -> Bool { shades.values.contains { $0.frame.minY <= y + at && $0.frame.maxY > y + at && $0.dark(y - $0.frame.minY) } }
    fileprivate func shade(_ id: String, _ s: Shade) { shades[id] = s }

    func move(y: CGFloat, view: CGFloat) {
        guard y != self.y || view != self.view else { return }
        if view == self.view { steady = (y, anchors) }
        self.y = y; self.view = view
        for (key, w) in tracks { if let t = w.track { place(t) } else { tracks[key] = nil } }
        for (id, w) in watches { check(id, w) }
        onMove?(y, view)
    }

    fileprivate func track(_ t: BizTrack, _ frame: CGRect) {
        t.top = frame.minY; t.height = frame.height
        tracks[ObjectIdentifier(t)] = Weak(track: t)
        place(t)
    }
    private func place(_ t: BizTrack) {
        // 멀리 있는 동안은 끝 값에 묶어 두어 그 장면이 다시 그려지지 않는다
        let rel = min(max(y - t.top, -view * 1.6), t.height + view * 0.6)
        if abs(rel - t.rel) > 0.01 { t.rel = rel }
        let near = rel > -view * 1.5 && rel < t.height + view * 0.5
        if near != t.near { t.near = near }
    }

    fileprivate func watch(_ id: UUID, _ w: Watch) {
        var next = w
        next.inside = watches[id]?.inside ?? false
        watches[id] = next
        check(id, next)
    }
    fileprivate func unwatch(_ id: UUID) { watches[id] = nil }
    private func check(_ id: UUID, _ w: Watch) {
        if w.once {
            // 웹 화면 높이에는 머리줄(56)이 들어 있다 — 아래에서 잰 몫은 그 높이로
            let line = y + view - w.line * (view + 56)
            guard w.bottom > y, w.whole ? w.bottom <= y + view : w.top <= line else { return }
            watches[id] = nil
            w.act(true)
        } else {
            let inside = w.top < y + view * (1 + w.margin) && w.bottom > y - view * w.margin
            guard inside != w.inside else { return }
            watches[id]?.inside = inside
            w.act(inside)
        }
    }
    fileprivate func anchor(_ id: String, _ frame: CGRect) { anchors[id] = frame }

    /// 섹션으로 굴러가기(웹 Lenis 1.2초)
    func go(_ id: String, plus: CGFloat = 0, _ seconds: Double = 1.2) {
        guard let f = anchors[id] else { return }
        glide?(f.minY + plus, seconds)
    }
    /// 지금 보던 자리 — 큰 섹션(#…)과 그 안에서의 몫
    func mark() -> (id: String, part: CGFloat)? {
        let y = steady.y
        guard y > 1, let hit = steady.anchors.first(where: { $0.key.hasPrefix("#") && $0.value.minY <= y && $0.value.maxY > y }) else { return nil }
        return (hit.key, (y - hit.value.minY) / max(1, hit.value.height))
    }
    func place(of mark: (id: String, part: CGFloat)) -> CGFloat? { anchors[mark.id].map { $0.minY + $0.height * mark.part } }
}

private struct BizWatchModifier: ViewModifier {
    var once: Bool, line: CGFloat = 0, whole = false, margin: CGFloat = 0
    /// 등장 전 아래로 밀어 둔 만큼 — 웹은 밀린 자리로 잰다
    var shift: CGFloat = 0
    let act: (Bool) -> Void
    @Environment(\.bizScroll) private var scroll
    @State private var spot = Spot()
    private final class Spot { let id = UUID(); var frame: CGRect? }
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BizScroll.space)) } action: { spot.frame = $0; watch() }
            // 다른 화면에 다녀오면 자리가 그대로라 다시 재 주지 않는다 — 적어 둔 자리로 다시 건다
            .onAppear(perform: watch)
            .onDisappear { scroll.unwatch(spot.id); if !once { act(false) } }
    }
    private func watch() {
        guard let f = spot.frame else { return }
        scroll.watch(spot.id, .init(top: f.minY + shift, bottom: f.maxY + shift, once: once, line: line, whole: whole, margin: margin, act: act))
    }
}

private struct BizLiveModifier: ViewModifier {
    @Binding var live: Bool
    let margin: CGFloat
    @State private var inside = false
    @Environment(\.bizAwake) private var awake
    func body(content: Content) -> some View {
        content
            .modifier(BizWatchModifier(once: false, margin: margin) { inside = $0 })
            .onChange(of: inside && awake, initial: true) { _, on in if live != on { live = on } }
    }
}

extension View {
    /// 화면에 걸쳐 있는 동안(앞뒤로 margin 화면 여유) 부른다
    func bizNear(_ margin: CGFloat = 0, _ act: @escaping (Bool) -> Void) -> some View { modifier(BizWatchModifier(once: false, margin: margin, act: act)) }
    /// 보이고 있고 이 탭이 살아 있을 때만 true — 되풀이 시연 · 영상
    func bizLive(_ live: Binding<Bool>, margin: CGFloat = 0) -> some View { modifier(BizLiveModifier(live: live, margin: margin)) }
    /// 장면 자리표 달기
    func bizTrack(_ track: BizTrack) -> some View { modifier(BizTrackModifier(track: track)) }
    /// 화면 아래에서 line(몫)만큼 올라오면 한 번
    func bizSeen(_ line: CGFloat, whole: Bool = false, shift: CGFloat = 0, _ act: @escaping () -> Void) -> some View { modifier(BizWatchModifier(once: true, line: line, whole: whole, shift: shift) { _ in act() }) }
    /// 섹션 자리(눈금 · 자료실의 '이용가이드'가 찾아간다)
    func bizAnchor(_ id: String) -> some View { modifier(BizAnchorModifier(id: id)) }
    /// 어두운 무대라고 눈금에 알리기
    func bizShade(_ id: String, _ dark: @escaping (CGFloat) -> Bool = { _ in true }) -> some View { modifier(BizShadeModifier(id: id, dark: dark)) }
}

private struct BizShadeModifier: ViewModifier {
    let id: String, dark: (CGFloat) -> Bool
    @Environment(\.bizScroll) private var scroll
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BizScroll.space)) } action: { scroll.shade(id, .init(frame: $0, dark: dark)) }
    }
}

private struct BizTrackModifier: ViewModifier {
    let track: BizTrack?
    @Environment(\.bizScroll) private var scroll
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BizScroll.space)) } action: { if let track { scroll.track(track, $0) } }
    }
}
private struct BizAnchorModifier: ViewModifier {
    let id: String
    @Environment(\.bizScroll) private var scroll
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BizScroll.space)) } action: { scroll.anchor(id, $0) }
    }
}

// MARK: - 붙는 무대

/// 화면 높이의 N배인 칸 안에서 무대(화면 높이)가 머리줄 아래에 붙어 있다 — 웹의 부모 + sticky
struct BizPinned<Stage: View>: View {
    /// 바깥에서 재고 있으면 비운다
    var track: BizTrack?
    let height: CGFloat
    /// 무대 아래로 넘쳐도 되는 길이(다음 장면 위로 떠나가는 것이 있을 때)
    var spill: CGFloat = 0
    @ViewBuilder let stage: () -> Stage
    @Environment(\.bizBox) private var box
    var body: some View {
        let h = box.h, travel = max(0, height - h)
        Color.clear.frame(height: height)
            .overlay(alignment: .top) {
                stage()
                    .frame(maxWidth: .infinity).frame(height: h)
                    .clipShape(BizRect(rect: CGRect(x: box.bleed.minX, y: 0, width: box.bleed.width, height: h + spill), radius: 0))
                    .visualEffect { view, g in view.offset(y: min(max(0, -g.frame(in: .scrollView(axis: .vertical)).minY), travel)) }
            }
            .modifier(BizTrackModifier(track: track))
    }
}

// MARK: - 문지르기(스크롤 → 모양)

struct BizPose {
    var x: CGFloat = 0, y: CGFloat = 0, scale: CGFloat = 1, opacity: Double = 1, blur: CGFloat = 0, rotation: Double = 0
    var anchor: UnitPoint = .center
}

private struct BizScrubModifier: ViewModifier {
    let track: BizTrack
    let pose: (CGFloat) -> BizPose
    func body(content: Content) -> some View { content.bizPose(pose(track.rel)) }
}
private struct BizPoseModifier: ViewModifier {
    let p: BizPose
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(p.rotation), anchor: p.anchor)
            .scaleEffect(p.scale, anchor: p.anchor)
            .blur(radius: p.blur)
            .opacity(p.opacity)
            .offset(x: p.x, y: p.y)
    }
}

extension View {
    /// 스크롤 자리(rel, px)에 따라 모양만 바꾼다 — 안쪽 내용은 다시 그려지지 않는다
    func bizScrub(_ track: BizTrack, _ pose: @escaping (CGFloat) -> BizPose) -> some View { modifier(BizScrubModifier(track: track, pose: pose)) }
    func bizPose(_ p: BizPose) -> some View { modifier(BizPoseModifier(p: p)) }
}

/// 자리표를 읽어 값이 '바뀔 때만' 알려 준다(블록 차례 · 켜고 끄기) — 스크롤마다 본문을 다시 그리지 않으려고
struct BizCue<V: Equatable>: View {
    let track: BizTrack
    let value: (CGFloat) -> V
    let act: (V) -> Void
    var body: some View {
        Color.clear.frame(width: 0, height: 0).onChange(of: value(track.rel), initial: true) { _, v in act(v) }.accessibilityHidden(true)
    }
}

// MARK: - 등장

/// 화면 아래에서 line(몫)만큼 올라오면 한 번 켜진다 — 안쪽 글 · 카드가 차례로 떠오른다
struct BizInView<Content: View>: View {
    var line: CGFloat = 0.14
    /// 통째로 들어와야 켜진다
    var whole = false
    var shift: CGFloat = 0
    @ViewBuilder let content: (Bool) -> Content
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var still
    init(_ line: CGFloat = 0.14, whole: Bool = false, shift: CGFloat = 0, @ViewBuilder content: @escaping (Bool) -> Content) {
        self.line = line; self.whole = whole; self.shift = shift; self.content = content
    }
    var body: some View {
        content(seen || still).modifier(BizWatchModifier(once: true, line: line, whole: whole, shift: shift) { _ in seen = true })
    }
}

extension View {
    /// 아래에서 떠오르며(흐림 풀림) 나타나기
    func bizRise(_ on: Bool, y: CGFloat = 24, blur: CGFloat = 0, _ animation: Animation = .bizEase(), delay: Double = 0) -> some View {
        opacity(on ? 1 : 0).blur(radius: on ? 0 : blur).offset(y: on ? 0 : y).animation(animation.delay(delay), value: on)
    }
}

/// 낱말마다 흐림이 풀리며 차례로 나타나는 제목(웹의 inline-block 낱말). 줄이 길면 낱말 사이에서 접힌다
struct BizWords: View {
    let lines: [String]
    let on: Bool
    var size: CGFloat, weight: FTWeight = .bold, color: Color = Color(ft: 0x1C1F25)
    var lh: CGFloat = 1.28, ls: CGFloat
    var align: HorizontalAlignment = .leading
    /// 낱말 사이 · 줄 사이 지연(초). restart = 줄마다 낱말을 처음부터 센다
    var step: Double = 0.067, gap: Double = 0, restart = false
    var y: CGFloat = 24, blur: CGFloat = 16
    var animation: Animation = .bizEase()

    var body: some View {
        VStack(alignment: align, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { li, line in
                let words = line.split(separator: " ").map(String.init)
                let before = lines.prefix(li).reduce(0) { $0 + $1.split(separator: " ").count }
                BizFlow(space: (" " as NSString).size(withAttributes: [.font: UIFont.ft(size, weight), .kern: ls]).width, align: align) {
                    ForEach(Array(words.enumerated()), id: \.offset) { wi, word in
                        Text(BZ.keep(word)).ft(size, weight, color, lh: lh, ls: ls).multilineTextAlignment(align == .center ? .center : .leading)
                            .bizRise(on, y: y, blur: blur, animation, delay: Double((restart ? 0 : before) + wi) * step + Double(li) * gap)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(lines.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }
}

/// 낱말 줄바꿈 배치
struct BizFlow: Layout {
    var space: CGFloat
    var align: HorizontalAlignment = .leading
    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [(Int, CGSize)], w: CGFloat, h: CGFloat)] {
        var out: [(items: [(Int, CGSize)], w: CGFloat, h: CGFloat)] = [], cur: [(Int, CGSize)] = [], w: CGFloat = 0, h: CGFloat = 0
        for (i, v) in subviews.enumerated() {
            var s = v.sizeThatFits(.unspecified)
            if s.width > width { s = v.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if !cur.isEmpty, w + space + s.width > width + 0.5 { out.append((cur, w, h)); cur = []; w = 0; h = 0 }
            w += (cur.isEmpty ? 0 : space) + s.width; h = max(h, s.height); cur.append((i, s))
        }
        if !cur.isEmpty { out.append((cur, w, h)) }
        return out
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = rows(proposal.width ?? .infinity, subviews)
        return CGSize(width: r.map(\.w).max() ?? 0, height: r.reduce(0) { $0 + $1.h })
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for row in rows(b.width, subviews) {
            var x = align == .center ? b.minX + (b.width - row.w) / 2 : b.minX
            for (i, s) in row.items {
                subviews[i].place(at: CGPoint(x: x, y: y + (row.h - s.height) / 2), proposal: ProposedViewSize(s))
                x += s.width + space
            }
            y += row.h
        }
    }
}
