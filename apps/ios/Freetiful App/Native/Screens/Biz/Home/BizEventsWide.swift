import SwiftUI

// 행사 장면의 넓은 화면 배치 — 1440×900 기준 치수를 k 배로. 스크롤 값은 모두 이 기준 px 로 바꿔 쓴다

private struct Desk {
    static let pinA: CGFloat = 1350, pinB: CGFloat = 1294, gap: CGFloat = 160
    static let tops: [CGFloat] = [420, 357, 448, 487, 427, 362]
    let k: CGFloat, w: CGFloat, h: CGFloat
    init(_ box: BizBox) { k = BZ.clamp(min(box.w / 1200, box.h / 900), 0.6, 1.25); w = box.w; h = box.h }
    /// 첫 무대 · 둘째 무대의 자리
    func a(_ rel: CGFloat) -> CGFloat { rel / k }
    func b(_ rel: CGFloat) -> CGFloat { (rel - h - (Self.pinA + Self.gap) * k) / k }
    /// 가로 이동 — 바깥 792 → 0, 안쪽 0 → 끝까지
    func slide(_ rel: CGFloat, _ count: Int) -> CGFloat {
        let b = b(rel), end = max(0, CGFloat(count) * 352 - 20 - (min(1440, w / k) - 280))
        return 792 * (1 - BZ.seg(b, -264, 269)) - end * BZ.seg(b, 269, Self.pinB)
    }
}

struct BizEventsWide: View {
    @State private var track = BizTrack()
    @State private var live = false
    @State private var shown = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias E = BizCopy.Events

    var body: some View {
        let d = Desk(box), n = E.cards.count
        VStack(spacing: 0) {
            BizPinned(height: d.h + Desk.pinA * d.k) { head(d) }.bizLive($live)
            Color.clear.frame(height: Desk.gap * d.k)
            BizPinned(height: d.h + (still ? 0 : Desk.pinB * d.k)) { row(d) }
        }
        .background { GridLines(track: track, d: d) }
        .bizTrack(track)
        // 카드 줄 아래 빈 자리만큼 다음 장면을 끌어올린다
        .padding(.bottom, (617 * d.k - d.h) / 2)
        .background { BizCue(track: track, value: { d.a($0) >= 665 }) { shown = $0 || still } }
        .bizShade("events") { rel in
            guard d.b(rel) > -264 else { return false }
            let x = (31 / d.k - 140 - d.slide(rel, n)) / 352, part = (x - x.rounded(.down)) * 352
            return x >= 0 && x < CGFloat(n) && part > 12 && part < 320
        }
    }

    // MARK: 타이핑 제목 + 카드 시연

    private func head(_ d: Desk) -> some View {
        let k = d.k, still = still
        return ZStack {
            EventCards(d: d, shown: shown || still, live: live && !still, load: track.near)
            // 1.8배일 때 또렷하도록 크게 그려 놓고 줄인다
            TypingTitle(track: track, lines: E.typing.map(\.now), size: 48 * 1.8 * k, d: d)
                .bizScrub(track) { rel in
                    let s = still ? 1 : 1.8 - 0.8 * BZ.outQuart(BZ.seg(d.a(rel), 400, 1150))
                    return BizPose(y: 238.56 * (s - 1) / 0.8 * k, scale: s / 1.8)
                }
                .offset(y: (211.44 - 450) * k)
            Text(E.sub.now).ft(max(14, 16 * k), .regular, Color(ft: 0x181F2B, 0.77), lh: 1.6, ls: -0.32).multilineTextAlignment(.center).padding(.horizontal, 48)
                .bizScrub(track) { rel in let q = still ? 1 : BZ.outQuart(BZ.seg(d.a(rel), 624, 1154)); return BizPose(y: 40 * (1 - q) * k, opacity: q) }
                .offset(y: (307.8 - 450) * k)
        }
        .frame(width: d.w, height: d.h)
    }

    // MARK: 큰 사진 카드 가로 이동

    private func row(_ d: Desk) -> some View {
        let k = d.k, title = max(32, 24 / k), left = max(0, d.w / 2 - 720 * k) + 140 * k
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(E.typing.enumerated()), id: \.offset) { i, l in
                    HStack(spacing: 6) {
                        Text(l.now).ft(title * k, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.02 * title * k)
                        if i == E.typing.count - 1 { tag }
                    }
                }
            }
            .fixedSize().padding(.leading, left).frame(height: 149 * k, alignment: .topLeading)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Group {
                if still { ScrollView(.horizontal, showsIndicators: false) { cards(d).padding(.horizontal, left) }.scrollClipDisabled() }
                else { cards(d).bizScrub(track) { BizPose(x: d.slide($0, E.cards.count) * k) }.offset(x: left).frame(width: d.w, alignment: .leading) }
            }
            .frame(height: 468 * k, alignment: .top)
        }
        .frame(width: d.w, height: d.h, alignment: .leading)
    }
    private var tag: some View {
        Text(E.tag.now).ft(14, .bold, Color(ft: 0x1A1F29, 0.89), ls: -0.64).padding(.horizontal, 11).frame(height: 30)
            .background { Capsule().fill(LinearGradient(colors: [Color(ft: 0x031F3F, 0.09), Color(ft: 0x07194C, 0.05)], startPoint: .leading, endPoint: .trailing)).background(Color(ft: 0xF3F1F1), in: .capsule).compositingGroup().shadow(color: Color(ft: 0x031F3F, 0.09), radius: 12, y: 8) }
    }
    private func cards(_ d: Desk) -> some View {
        let k = d.k, small = max(16 * k, 13), big = max(18 * k, 14.5)
        return HStack(spacing: 20 * k) {
            ForEach(E.cards.indices, id: \.self) { i in
                let c = E.cards[i]
                VStack(alignment: .leading, spacing: 0) {
                    BizPicture(name: c.photo, side: 460 * k, placeholder: Color(ft: 0xECECEC), load: track.near).frame(width: 308 * k, height: 351 * k).clipShape(.rect(cornerRadius: 26 * k, style: .continuous))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c.desc.now).ft(small, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.02 * small)
                        Text(c.title.now).ft(big, .bold, .black, lh: 1.48, ls: -0.02 * big)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 24 * k).frame(maxHeight: .infinity)
                }
                .padding(12 * k).frame(width: 332 * k, height: 464 * k, alignment: .topLeading)
                .background(.white, in: .rect(cornerRadius: 36 * k, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - 격자선

/// 설계도 격자선 — 화면에 붙어 있고, 구간마다 켜지는 줄이 다르다
private struct GridLines: View {
    let track: BizTrack, d: Desk
    @State private var set = 0
    @Environment(\.accessibilityReduceMotion) private var still
    private static let v: [CGFloat] = [220, 420, 620, 820, 1020, 1220], h: [CGFloat] = [118, 339, 561, 782]
    /// 꺼짐 · 제목 · 전부 · 가로 이동 앞 · 가로 이동
    private static let sets: [(v: Set<CGFloat>, h: Set<CGFloat>)] = [([], []), ([420, 1020], [339, 561]), (Set(v), Set(h)), ([220, 820, 1220], [118, 782]), ([220, 1220], [118, 782])]

    var body: some View {
        let d = d, on = Self.sets[still && set > 0 ? 2 : set], rect = BizBox(w: d.w, h: d.h, rail: FTLayout.shared.railWidth).bleed
        ZStack(alignment: .topLeading) {
            ForEach(Self.v, id: \.self) { x in Color(ft: 0x001B37, 0.08).frame(width: 1, height: d.h).offset(x: d.w / 2 + (x - 720) * d.k).opacity(on.v.contains(x) ? 1 : 0) }
            ForEach(Self.h, id: \.self) { y in Color(ft: 0x001B37, 0.08).frame(width: rect.width, height: 1).offset(x: rect.minX, y: d.h / 2 + (y - 450) * d.k).opacity(on.h.contains(y) ? 1 : 0) }
        }
        .frame(width: d.w, height: d.h, alignment: .topLeading)
        .animation(.easeOut(duration: 0.25), value: set)
        .visualEffect { v, g in v.offset(y: -g.frame(in: .scrollView(axis: .vertical)).minY) }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipShape(BizRect(rect: CGRect(x: rect.minX, y: 0, width: rect.width, height: 100_000), radius: 0))
        .background {
            BizCue(track: track, value: { rel in
                let a = d.a(rel), b = d.b(rel)
                guard a > -598, b < Desk.pinB - 141 else { return 0 }
                return a < 900 ? 1 : b < -700 ? 2 : b < -264 ? 3 : 4
            }) { set = $0 }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: - 타이핑 제목

/// 스크롤에 맞춰 한 글자씩 진해진다 — 쓰는 낱말은 주황 그러데이션, 그 뒤에 주황 커서
private struct TypingTitle: View {
    let track: BizTrack, lines: [String], size: CGFloat, d: Desk
    @State private var typed = 0
    @Environment(\.accessibilityReduceMotion) private var still
    private static let base = Color(ft: 0xE7E3E2), ink = Color(ft: 0x3D3833)

    var body: some View {
        let total = lines.reduce(0) { $0 + $1.count }, count = still ? total : typed, first = lines.first?.count ?? 0
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                line(l, i == 0 ? min(count, first) : max(0, count - first), writing: count > 0 && count < total && (i == 0 ? count < first : count >= first), last: count < total && (i == 0 ? count <= first : count > first))
            }
        }
        .fixedSize()
        .background {
            BizCue(track: track, value: { rel -> Int in
                let n = d.a(rel), step = 755 / CGFloat(max(1, total - 1))
                return n < 165 ? 0 : min(total, Int((n - 165) / step + 1e-6) + 1)
            }) { typed = $0 }
        }
        .accessibilityElement().accessibilityLabel(lines.joined(separator: " ")).accessibilityAddTraits(.isHeader)
    }

    /// writing = 커서가 이 줄에 있다 · last = 방금 친 낱말이 이 줄에 있다
    private func line(_ s: String, _ n: Int, writing: Bool, last: Bool) -> some View {
        let done = String(s.prefix(n)), rest = String(s.dropFirst(n))
        // 방금 친 글자의 낱말(칸을 막 띄웠으면 그 앞 낱말)
        let head = done.trimmingCharacters(in: .whitespaces), start = head.lastIndex(of: " ").map { head.index(after: $0) } ?? head.startIndex
        let before = String(head[..<start]), word = String(head[start...]), space = String(done.dropFirst(head.count)), live = last && !word.isEmpty
        let whole = word + (space.isEmpty ? rest.prefix { $0 != " " } : "")
        return (Text(live ? before : done).foregroundStyle(Self.ink) + Text(live ? word : "").foregroundStyle(.clear) + Text(live ? space : "") + Text(rest).foregroundStyle(Self.base))
            .font(.ft(size, .bold)).tracking(-0.02 * size).frame(height: size * 1.28)
            .overlay(alignment: .leading) {
                if live {
                    LinearGradient(colors: [Color(ft: 0xFF6B35), Color(ft: 0xF7931E)], startPoint: .leading, endPoint: .trailing).frame(width: wide(whole), height: size * 1.28)
                        .mask(alignment: .leading) { Text(word).font(.ft(size, .bold)).tracking(-0.02 * size).fixedSize() }
                        .offset(x: wide(before))
                }
            }
            .overlay(alignment: .leading) {
                if writing { Color(ft: 0xFF6B35).frame(width: size * 5 / 48, height: size).offset(x: n == 0 ? 0 : wide(done) + size * 5 / 48) }
            }
    }
    private func wide(_ s: String) -> CGFloat { s.isEmpty ? 0 : (s as NSString).size(withAttributes: [.font: UIFont.ft(size, .bold), .kern: -0.02 * size]).width }
}

// MARK: - 유리 카드 줄 + 가짜 커서

private struct EventCards: View {
    let d: Desk, shown: Bool, live: Bool, load: Bool
    @State private var demo = Demo()
    @State private var start = Date.now
    /// 떠오르는 차례 2 · 5 · 1 · 3 · 4 · 6
    private static let order = [1, 4, 0, 2, 3, 5]
    private static func x(_ i: Int) -> CGFloat { CGFloat(i) * 279 }

    /// 7.3초 되풀이 — 상태 알약을 눌러 목록 열기 → 둘째 항목 위 → 닫기 → 옆 카드의 칸을 눌러 커서 깜빡 → 제자리
    private struct Demo: Equatable {
        var focus = false, pre = true, caret = false, menu = false, hover = false
        static func at(_ t: Double) -> Demo {
            let d = t - 2.7
            return Demo(focus: d >= 0.05 && d < 2.3, pre: true, caret: d >= 0.05 && d < 2.3 && Int((d - 0.05) / 0.4) % 2 == 0, menu: t >= 0.21 && t < 1.96, hover: t >= 0.82 && t < 1.96)
        }
    }
    private static let pill = CGPoint(x: x(3) + 208, y: Desk.tops[3] + 338), item = CGPoint(x: x(3) + 189, y: Desk.tops[3] + 283), field = CGPoint(x: x(2) + 160, y: Desk.tops[2] + 270)
    private static let path: [(t0: Double, t1: Double, a: CGPoint, b: CGPoint)] = [(0, 0.3, pill, pill), (0.3, 0.9, pill, item), (0.9, 1.9, item, item), (1.9, 2.7, item, field), (2.7, 5, field, field), (5, 6, field, pill), (6, 7.3, pill, pill)]
    private static func cursor(_ t: Double) -> BizPose {
        let s = path.first { t >= $0.t0 && t < $0.t1 } ?? path[path.count - 1], e = BZ.inOut(BZ.clamp(CGFloat((t - s.t0) / (s.t1 - s.t0))))
        let press = [0.15, 1.9, 2.7].map { t - $0 }.first { $0 >= 0 && $0 < 0.15 }
        return BizPose(x: BZ.lerp(s.a.x, s.b.x, e), y: BZ.lerp(s.a.y, s.b.y, e), scale: press.map { 1 - 0.12 * sin(.pi * $0 / 0.15) } ?? 1, anchor: UnitPoint(x: 4 / 32, y: 3 / 32))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<6, id: \.self) { i in
                let j = Double(Self.order.firstIndex(of: i) ?? 0), down: CGFloat = i == 2 ? 12 : 0
                BizEventFace(index: i, down: down, field: i == 2 ? (demo.focus ? .focus : .pre) : .idle, caret: i == 2 && demo.caret, menu: i == 3 ? (demo.menu, demo.hover) : nil, load: load)
                    .modifier(BizEventGlass(radius: 27, tone: i == 2 ? 0xF7F7F7 : 0xF9F9F9))
                    .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 80)
                    .animation(.timingCurve(0.25, 1, 0.5, 1, duration: 0.6).delay(shown ? 0.22 + 0.1 * j : 0.1 * (5 - j)), value: shown)
                    .offset(x: Self.x(i), y: Desk.tops[i])
            }
            TimelineView(.animation(paused: !(shown && live))) { line in
                let t = line.date.timeIntervalSince(start) - 1.3, c = t.truncatingRemainder(dividingBy: 7.3)
                BizSVG("M5 3.5 L25.5 15.2 L16.4 17.3 L12.2 26 Z", 32).fill(Color.ftBlue).stroke(.white, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)).frame(width: 32, height: 32)
                    .bizPose(Self.cursor(max(0, c)))
                    .opacity(shown && live && t >= 0 ? 1 : 0)
                    .onChange(of: t >= 0 && shown ? Demo.at(c) : Demo()) { _, v in demo = v }
            }
            .animation(.bizEase(0.3), value: shown)
        }
        .frame(width: 1440, height: 900, alignment: .topLeading)
        .scaleEffect(d.k)
        .frame(width: d.w, height: d.h)
        // 줄은 화면 왼쪽 끝에서 시작한다(기준 판이 화면보다 넓거나 좁은 만큼 민다)
        .offset(x: (1440 * d.k - d.w) / 2)
        .onChange(of: shown) { _, on in if on { start = .now } }
        .allowsHitTesting(false)
    }
}
