import SwiftUI

/// ③ 경력(웹 SceneCareer) — 돔처럼 도는 용어 구름 + 부제 + 검은 카드 셋
struct BizCareerScene: View {
    @State private var on = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Career

    var body: some View {
        let wide = box.wide, seen = on || still
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                BizWordCloud(words: C.terms.map(\.now), size: wide ? CGSize(width: 352, height: 175) : CGSize(width: 350, height: 201))
                    .padding(.bottom, wide ? -52 : -78)
                Group {
                    if wide { Text(C.sub.map(\.now).joined(separator: " ")).ft(32, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.64) } else {
                        VStack(spacing: 0) { ForEach(Array(C.sub.enumerated()), id: \.offset) { Text($1.now).ft(28, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.56) } }
                    }
                }
                .multilineTextAlignment(.center).padding(.horizontal, 20)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                .bizRise(seen, y: 40, .timingCurve(0.2, 0, 0.25, 1, duration: 0.68))
            }
            .bizSeen(0.44) { on = true }
            row(wide, seen).padding(.top, wide ? 60 : 33)
        }
        .padding(.top, wide ? 200 : 160).padding(.bottom, wide ? 100 : 160)
        .frame(maxWidth: .infinity)
        .background { Color.white.ftUnderRail() }
        .bizAnchor("dock-career")
    }

    private func row(_ wide: Bool, _ seen: Bool) -> some View {
        let w = wide ? (min(box.w - 96, 1500) / 3).rounded(.down) : min(440, box.w - 40)
        let stack = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 60))
        let captions = [C.Cards.Translate.caption, C.Cards.Cuesheet.caption, C.Cards.Map.caption]
        return stack {
            ForEach(0..<3, id: \.self) { i in
                VStack(alignment: .leading, spacing: wide ? 20 : 18) {
                    BizDarkCard(index: i, width: w, radius: wide ? 0 : 32)
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) { ForEach(Array(captions[i].enumerated()), id: \.offset) { Text($1.now).ft(wide ? 20 : 18, wide ? .bold : .semibold, Color(ft: 0x333840), lh: 1.48, ls: wide ? -0.4 : -0.36) } }
                        Text(BZ.phrases(C.body[i].now)).ft(16, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.32)
                    }
                    .padding(.horizontal, 8).accessibilityElement(children: .combine)
                }
                .frame(width: w)
                .bizRise(seen, y: 120, .timingCurve(0.3, 0.2, 0.3, 1, duration: 0.78), delay: 0.2 + Double(i) * 0.2)
            }
        }
    }
}

extension BZ {
    /// '|' 로 나눈 어절 안에서는 줄이 안 끊기게(일본어 · 중국어)
    static func phrases(_ s: String) -> String {
        guard s.contains("|") else { return s }
        return s.split(separator: "|").map { $0.map(String.init).joined(separator: "\u{2060}") }.joined(separator: "\u{200B}")
    }
}

private struct BizDarkCard: View {
    let index: Int, width: CGFloat, radius: CGFloat
    @State private var live = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                switch index {
                case 0: BizTranslateDemo(live: live && !still, still: still)
                case 1: BizCueDemo(live: live && !still, still: still)
                default: BizKoreaDemo(live: live && !still, still: still)
                }
            }
            .frame(width: 500, height: 600, alignment: .topLeading)
            .scaleEffect(width / 500, anchor: .topLeading)
            .frame(width: width, height: width * 1.2, alignment: .topLeading)
        }
        .background { if index == 2 { LinearGradient(colors: [.black, Color(ft: 0x101010)], startPoint: .bottomLeading, endPoint: .topTrailing) } else { Color.black } }
        .overlay(alignment: .bottomTrailing) {
            // 웹과 같이 장식(누르는 곳이 아니다)
            BizGlyph(d: "M24 15L33 24L24 33M33 24H14", box: 48, size: 48, line: 2.4).background(.white.opacity(0.13), in: .circle).overlay { Circle().strokeBorder(.white.opacity(0.11), lineWidth: 1) }.padding(32)
        }
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .bizLive($live, margin: 0.15)
        .accessibilityHidden(true)
    }
}

// MARK: - 용어 구름

/// 낱말 자리 — 돔 위의 경도 · 위도. gate = 앞쪽일 때만 보인다(되풀이 낱말이 동시에 두 번 안 보이게)
private struct BizStar { var th = 0.0, e = 0.0, gate = false, hide = true }

/// 자리 잡기 — 한 바퀴 도는 동안 진한 낱말끼리 겹치지 않는 자리를 찾는다(웹 layoutCloud 그대로)
private enum BizDome {
    struct Geo { let cx, rx, base, ry: Double }
    static func geo(_ w: Double, _ h: Double) -> Geo { Geo(cx: w / 2, rx: min(w * 0.37, 132), base: h * 0.52, ry: h * 0.58) }
    static func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
    static func op(_ z: Double) -> Double { pow(clamp((z + 0.35) / 1.35), 1.2) * 0.95 }
    static func sc(_ z: Double) -> Double { 0.83 + ((z + 1) / 2) * 0.44 }
    private static let front = 1.35 * pow(0.42 / 0.95, 1 / 1.2) - 0.35, lh = 16.1, steps = 240, cand = 360, lat = 24, lo = 0.04, hi = 0.9

    private static func clash(_ a: BizStar, _ wa: Double, _ b: BizStar, _ wb: Double, _ g: Geo) -> Bool {
        let ca = cos(a.e), cb = cos(b.e)
        if ca < front || cb < front { return false }
        let sa = sin(a.e), sb = sin(b.e)
        if abs(g.ry * (sa - sb)) > lh * 1.27 + 24 { return false }
        for k in 0..<steps {
            let r = Double(k) / Double(steps) * .pi * 2, za = ca * cos(a.th + r), zb = cb * cos(b.th + r)
            if za < front || zb < front { continue }
            let s1 = sc(za), s2 = sc(zb)
            let dx = abs(g.rx * (ca * sin(a.th + r) - cb * sin(b.th + r))), dy = abs(g.ry * (sb - sa) + 10 * (za - zb))
            if dx < (wa * s1 + wb * s2) / 2 + 4, dy < (lh * (s1 + s2)) / 2 + 2 { return true }
        }
        return false
    }

    /// widths 뒤쪽 twins 개는 앞쪽 낱말의 되풀이
    static func place(_ widths: [Double], twins: Int, _ w: Double, _ h: Double) -> [BizStar] {
        let g = geo(w, h), n = widths.count, heads = n - twins, gold = Double.pi * (3 - 5.0.squareRoot())
        var out = Array(repeating: BizStar(), count: n), placed: [(BizStar, Double, Int)] = []
        let spots = (0..<cand).map { BizStar(th: Double($0) * gold, e: asin(lo + (hi - lo) * (Double($0) + 0.5) / Double(cand)), hide: false) }
        let bands = (0..<lat).map { asin(lo + (hi - lo) * (Double($0) + 0.5) / Double(lat)) }
        func free(_ p: BizStar, _ w: Double, skip: Int = -1) -> Bool { placed.allSatisfy { $0.2 == skip || !clash(p, w, $0.0, $0.1, g) } }
        for i in (0..<heads).sorted(by: { widths[$0] > widths[$1] }) {
            let k0 = Int((Double((i * 7) % heads) + 0.5) / Double(heads) * Double(cand))
            var hit: BizStar?
            for d in 0..<cand where hit == nil {
                let q = spots[(k0 + (d % 2 == 1 ? -(d + 1) / 2 : d / 2) + cand * 2) % cand]
                if free(q, widths[i]) { hit = q }
            }
            let p = hit ?? spots.min { a, b in placed.filter { clash(a, widths[i], $0.0, $0.1, g) }.count < placed.filter { clash(b, widths[i], $0.0, $0.1, g) }.count }!
            out[i] = p
            placed.append((p, widths[i], i))
        }
        for i in 0..<twins {
            let j = heads + i, h = out[i]
            guard let e = bands.sorted(by: { abs($0 - h.e) < abs($1 - h.e) }).first(where: { free(BizStar(th: h.th + .pi, e: $0, gate: true, hide: false), widths[j], skip: i) }) else { continue }
            out[j] = BizStar(th: h.th + .pi, e: e, gate: true, hide: false)
            out[i].gate = true
            placed.append((out[j], widths[j], j))
        }
        return out
    }
}

/// 용어 구름 — 들어올 때 터져 나와 천천히 돌고, 위로 빠질 때 날아간다. 완전히 나갔다 오면 다시
private struct BizWordCloud: View {
    let words: [String], size: CGSize
    private enum Phase { case idle, inn, out, gone }
    private struct Word { let image: UIImage, delay, time, leave: Double }
    @State private var track = BizTrack()
    @State private var phase = Phase.idle
    @State private var began = Date.now
    @State private var left = Date.now
    @State private var zone = 0
    @State private var list: [Word] = []
    @State private var stars: [BizStar] = []
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    private static let margin = EdgeInsets(top: 200, leading: 70, bottom: 30, trailing: 70)

    var body: some View {
        let m = Self.margin, moving = phase == .inn || phase == .out
        TimelineView(.animation(paused: !moving || still)) { line in
            Canvas { c, _ in paint(&c, line.date) }
        }
        .frame(width: size.width + m.leading + m.trailing, height: size.height + m.top + m.bottom)
        .padding(EdgeInsets(top: -m.top, leading: -m.leading, bottom: -m.bottom, trailing: -m.trailing))
        .frame(width: size.width, height: size.height)
        .background { BizCue(track: track, value: where_, act: move) }
        .bizTrack(track)
        .task(id: words) { await prepare() }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// 0 = 화면 밖 · 1 = 아래쪽 · 2 = 위 45% 안 · 3 = 위로 빠지는 중
    private func where_(_ rel: CGFloat) -> Int {
        let top = -rel
        if top > box.h || top + size.height < 0 { return 0 }
        return top < -6 ? 3 : top <= (box.h + 56) * 0.45 - 56 ? 2 : 1
    }
    private func move(_ next: Int) {
        let was = zone
        zone = next
        if next == 0 { phase = .idle; return }
        if next >= 2, phase == .idle { phase = .inn; began = .now }
        guard next == 3, was == 2, phase == .inn else { return }
        phase = .out; left = .now
        Task { try? await Task.sleep(for: .seconds(2.8)); if phase == .out { phase = .gone } }
    }

    private func prepare() async {
        let twins = words.count > 12 ? 8 : 0, all = words + words.prefix(twins)
        func rnd(_ i: Int) -> Double { let x = sin(Double(i) * 12.9898 + 4.1414) * 43758.5453; return x - x.rounded(.down) }
        let style: [NSAttributedString.Key: Any] = [.font: UIFont.ft(14, .semibold), .kern: 0.28, .foregroundColor: UIColor(ft: 0x4E535C)]
        let next = all.enumerated().map { i, w -> Word in
            let s = (w as NSString).size(withAttributes: style), r = CGSize(width: s.width.rounded(.up), height: s.height.rounded(.up))
            let image = UIGraphicsImageRenderer(size: r).image { _ in (w as NSString).draw(at: .zero, withAttributes: style) }
            return Word(image: image, delay: Double(i) * 0.025 + rnd(i) * 0.01, time: 0.6 + rnd(i + 50) * 0.3, leave: rnd(i + 99) * 1.9)
        }
        let widths = next.map { Double($0.image.size.width) }, w = Double(size.width), h = Double(size.height)
        let found = await Task.detached(priority: .userInitiated) { BizDome.place(widths, twins: twins, w, h) }.value
        guard !Task.isCancelled else { return }
        list = next; stars = found
        if still { phase = .inn }
    }

    private func paint(_ c: inout GraphicsContext, _ now: Date) {
        guard phase == .inn || phase == .out, stars.count == list.count else { return }
        c.translateBy(x: Self.margin.leading, y: Self.margin.top)
        let w = Double(size.width), h = Double(size.height), g = BizDome.geo(w, h)
        let t = still ? 99 : now.timeIntervalSince(began), turn = still ? 0.4 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 120) * 3 * .pi / 180
        let foot = CGPoint(x: g.cx, y: h * 1.046)
        struct Shot { let i: Int, x, y, z, s, a, l: Double }
        var shots: [Shot] = []
        for (i, s) in stars.enumerated() where !s.hide {
            let a = s.th + turn, ce = cos(s.e), z = ce * cos(a), gate = s.gate ? BizDome.clamp(z / 0.08) : 1
            var x = g.cx + g.rx * ce * sin(a), y = g.base - g.ry * sin(s.e) + 10 * z
            let k = 1 - pow(1 - BizDome.clamp((t - list[i].delay) / list[i].time), 3)
            var op = BizDome.op(z) * gate * k, beam = z < -0.2 ? 0 : 0.39 * BizDome.clamp((z + 0.2) / 1.2) * gate * k
            x = g.cx + (x - g.cx) * k; y = h * 0.83 + (y - h * 0.83) * k
            if phase == .out {
                let u = BizDome.clamp((now.timeIntervalSince(left) - list[i].leave) / 0.8)
                y -= 600 * u * u; op *= 1 - u; beam *= 1 - u
            }
            shots.append(Shot(i: i, x: x, y: y, z: z, s: BizDome.sc(z) * k, a: op, l: beam))
        }
        let slate = Color(ft: 0x94A3B8), stops: [Gradient.Stop] = [.init(color: slate.opacity(0), location: 0.35), .init(color: slate.opacity(0.7), location: 0.55), .init(color: slate.opacity(0.7), location: 0.85), .init(color: slate.opacity(0), location: 1)]
        for s in shots where s.l > 0.004 {
            var p = Path(), end = CGPoint(x: s.x, y: s.y)
            p.move(to: foot); p.addLine(to: end); end.x += 0.01
            c.opacity = s.l
            c.stroke(p, with: .linearGradient(Gradient(stops: stops), startPoint: foot, endPoint: end), lineWidth: 0.7 + 0.22 * BizDome.clamp((s.z + 1) / 2))
        }
        for s in shots.sorted(by: { $0.z < $1.z }) where s.a > 0.004 {
            let image = list[s.i].image, w = image.size.width * s.s, h = image.size.height * s.s
            c.opacity = s.a
            c.draw(Image(uiImage: image), in: CGRect(x: s.x - w / 2, y: s.y - h / 2, width: w, height: h))
        }
    }
}
