import SwiftUI

// 경력 검은 카드 속 움직이는 화면(웹 SceneCareer.demos.tsx) — 모두 500×600 무대 기준, 화면에 보일 때만 돈다

/// 퍼지는 점 — 2초마다 번진다
private func ping(_ c: GraphicsContext, _ at: CGPoint, _ r: CGFloat, _ color: Color, _ halo: Color, _ t: Double) {
    let u = (t / 2).truncatingRemainder(dividingBy: 1), e = CGFloat(1 - pow(1 - u, 2)), s = (r + 8) * (0.5 + 1.9 * e)
    c.fill(Path(ellipseIn: CGRect(x: at.x - s, y: at.y - s, width: s * 2, height: s * 2)), with: .color(halo.opacity(0.8 * (1 - e))))
    c.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)), with: .color(color))
}

// MARK: - ① 영어 진행 — 원문 타이핑 → 번역이 훑고 지나간다

struct BizTranslateDemo: View {
    let live: Bool, still: Bool
    private typealias C = BizCopy.Career.Cards.Translate
    @State private var start = Date.now
    private static let caret: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 4.2, height: 22)).image { _ in UIColor(white: 1, alpha: 0.85).setFill(); UIBezierPath(roundedRect: CGRect(x: 1, y: 0, width: 2.2, height: 22), cornerRadius: 1).fill() }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle().strokeBorder(.white, lineWidth: 34).frame(width: 670, height: 670).blur(radius: 56).opacity(0.92).offset(x: -85, y: 360)
            ZStack(alignment: .topLeading) {
                Text(BizCopy.Career.terms[0].now).ft(17.9, .medium, Color(ft: 0xF6F7F9, 0.5), ls: -0.16).frame(height: 26).offset(x: 27, y: 27)
                HStack(spacing: 4) {
                    Text(C.badge.now).ft(16.4, .medium, .white.opacity(0.45), ls: -0.16).fixedSize()
                    BizGlyph(d: "M3 4.5 6 7.5 9 4.5", box: 12, size: 11, color: .white.opacity(0.45), line: 1.4)
                }
                .padding(.leading, 14).padding(.trailing, 11).frame(height: 35)
                .background(Color(ft: 0xD9D9D9, 0.03), in: .capsule).overlay { Capsule().strokeBorder(Color(ft: 0x4E4D4C, 0.44), lineWidth: 1.1) }
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 20).padding(.top, 15)
                TimelineView(.animation(minimumInterval: 1 / 40, paused: !live)) { line in
                    let t = line.date.timeIntervalSince(start), frame = words(t)
                    ZStack(alignment: .topLeading) {
                        frame.text.font(.ft(22.3, .semibold)).tracking(-0.22).lineSpacing(35.8 - 22.3 * 1.193).padding(.top, (35.8 - 22.3 * 1.193) / 2)
                            .frame(width: 346, alignment: .leading).opacity(frame.opacity).offset(x: 27, y: 92)
                        Canvas { c, _ in
                            for i in 0..<4 {
                                let u = ((t - Double(i) * 0.13) / 1.1).truncatingRemainder(dividingBy: 1), k = still ? 0.6 : 0.35 + 0.65 * (0.5 - 0.5 * cos(u * 2 * .pi)), h = 16 * k
                                c.fill(Path(roundedRect: CGRect(x: Double(i) * 8, y: 10 - h / 2, width: 4, height: h), cornerRadius: 2), with: .color(Color(white: 0.604)))
                            }
                        }
                        .frame(width: 28, height: 20).offset(x: 186, y: 196)
                    }
                }
            }
            .frame(width: 400, height: 240, alignment: .topLeading)
            .background { LinearGradient(stops: [.init(color: .black.opacity(0.286), location: 0.1855), .init(color: .black.opacity(0.39), location: 0.8075)], startPoint: BZ.css(131.44, 400, 240).0, endPoint: BZ.css(131.44, 400, 240).1) }
            .clipShape(.rect(cornerRadius: 24.4, style: .circular))
            .overlay { RoundedRectangle(cornerRadius: 24.4, style: .circular).strokeBorder(Color(ft: 0x333840), lineWidth: 1.1) }
            .offset(x: 50, y: 180)
        }
        .frame(width: 500, height: 600, alignment: .topLeading)
    }

    private static func mix(_ t: Double) -> Color { Color(red: (246 + (115 - 246) * t) / 255, green: (247 + (115 - 247) * t) / 255, blue: (249 + (115 - 249) * t) / 255) }
    private func words(_ t: Double) -> (text: Text, opacity: Double) {
        let src = Array(C.source.now), tgt = Array(C.target.now)
        if still { return (Text(String(tgt)).foregroundStyle(Self.mix(0)), 1) }
        let type = Double(src.count) / 26, pause = 0.4, sweep = 1.6, hold = 1.2, fade = 0.3
        let c = t.truncatingRemainder(dividingBy: type + pause + sweep + hold + fade + 0.3)
        let bar = Text("\(Image(uiImage: Self.caret))").baselineOffset(-3)
        func plain(_ s: some Sequence<Character>, _ k: Double) -> Text { Text(String(s)).foregroundStyle(Self.mix(k)) }
        if c < type { return (plain(src.prefix(Int(c / type * Double(src.count)) + 1), 1) + bar, 1) }
        if c < type + pause { return (Int(c / 0.26) % 2 == 1 ? plain(src, 1) : plain(src, 1) + bar, 1) }
        if c < type + pause + sweep {
            let s = Double(BZ.inOut(CGFloat((c - type - pause) / sweep))), nt = Int((s * Double(tgt.count)).rounded()), ns = Int((s * Double(src.count)).rounded())
            let from = max(0, nt - 5), ramp = tgt[from..<nt]
            var text = plain(tgt.prefix(from), 0)
            for (i, ch) in ramp.enumerated() { text = text + plain([ch], Double(5 - ramp.count + i + 1) / 6) }
            return (text + bar + plain(src.dropFirst(ns), 1), 1)
        }
        let h = c - type - pause - sweep - hold
        return (plain(tgt, 0), h > 0 ? max(0, 1 - h / fade) : 1)
    }
}

// MARK: - ② 식순 — 시간표 + 진행 표시

struct BizCueDemo: View {
    let live: Bool, still: Bool
    private typealias C = BizCopy.Career.Cards.Cuesheet
    @State private var active = 0
    @State private var start = Date.now
    private static let row: CGFloat = 34

    var body: some View {
        let n = C.steps.count, row = Self.row
        ZStack(alignment: .topLeading) {
            HStack { Text(C.title.now).ft(18, .bold, .white.opacity(0.9), lh: 1.4, ls: -0.16); Spacer(minLength: 0) }.padding(.horizontal, 24).padding(.top, 22)
            Capsule().fill(.white.opacity(0.06)).strokeBorder(.white.opacity(0.06), lineWidth: 1).frame(width: 36, height: 20).offset(x: 270, y: 24.6)
            // 줄 강조 — 한 칸씩 째깍
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.07)).frame(width: 298, height: row - 2).offset(x: 16, y: 64 + CGFloat(active) * row)
                .animation(.timingCurve(0.25, 1, 0.5, 1, duration: 0.38), value: active)
            RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.1)).frame(width: 2, height: CGFloat(n - 1) * row).offset(x: 31, y: 64 + row / 2 - 1)
            ForEach(Array(C.steps.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 0) {
                    Circle().fill(.white.opacity(i > active ? 0.18 : 0.55)).frame(width: 6, height: 6).frame(width: 50, alignment: .leading)
                    Text(s.time).ft(13, .medium, Color(ft: 0xE8EBF0, i == active ? 0.8 : i < active ? 0.45 : 0.27), ls: -0.16).monospacedDigit().frame(width: 54, alignment: .leading).padding(.leading, -29)
                    Text(s.label.now).ft(15, .semibold, .white.opacity(i == active ? 1 : i < active ? 0.5 : 0.3), ls: -0.16).lineLimit(1)
                }
                .frame(height: row).offset(x: 29, y: 64 + CGFloat(i) * row)
            }
            .animation(.easeInOut(duration: 0.3), value: active)
            TimelineView(.animation(paused: !live)) { line in
                let t = line.date.timeIntervalSince(start), p = Self.at(t, n, still)
                Canvas { c, _ in
                    let pos = p.pos * row
                    c.fill(Path(CGRect(x: 31, y: 64 + row / 2 - 1, width: 2, height: max(0, pos))), with: .linearGradient(Gradient(colors: [Color(ft: 0xF04251, 0.15), Color(ft: 0xF04251)]), startPoint: CGPoint(x: 0, y: 64 + row / 2), endPoint: CGPoint(x: 0, y: 64 + row / 2 + max(1, pos))))
                    ping(c, CGPoint(x: 305 - 4 - 1, y: 34.6), 4, Color(ft: 0xF04251), Color(ft: 0xF04251, 0.45), t)
                    let at = CGPoint(x: 32, y: 64 + row / 2 + pos)
                    c.fill(Path(ellipseIn: CGRect(x: at.x - 7, y: at.y - 7, width: 14, height: 14)), with: .color(.black.opacity(0.5)))
                    ping(c, at, 5, Color(ft: 0xF04251), Color(ft: 0xF04251, 0.4), t)
                }
                .onChange(of: p.index, initial: true) { _, i in active = i }
            }
            VStack(spacing: 4) {
                Text(C.now.now).ft(15, .medium, Color(ft: 0xF6F7F9, 0.5), ls: -0.16)
                Text(C.steps[active].time).ft(30, .bold, .white, ls: -0.3).monospacedDigit().contentTransition(.numericText()).frame(height: 39)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.15), .init(color: .black, location: 0.75), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .animation(.ftSlide(0.42), value: active)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 16)
        }
        .frame(width: 330, height: 380, alignment: .topLeading)
        .background { LinearGradient(colors: [.black.opacity(0.48), .black.opacity(0.65)], startPoint: .leading, endPoint: .trailing).background(Color(ft: 0x4F525D, 0.44)) }
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(ft: 0x333840, 0.5), lineWidth: 1) }
        .offset(x: 85, y: 110)
        .frame(width: 500, height: 600, alignment: .topLeading)
    }
    /// 1.5초마다 한 칸 — 옮긴 뒤엔 다음 칸 쪽으로 조금씩 기어간다. 끝에서 2.6초 쉬고 처음으로 감긴다
    private static func at(_ t: Double, _ n: Int, _ still: Bool) -> (pos: CGFloat, index: Int) {
        if still { return (2, 2) }
        let last = Double(n - 1), run = last * 1.5 + 2.6, c = t.truncatingRemainder(dividingBy: run + 0.9)
        guard c < run else { return (BZ.lerp(CGFloat(last), 0, BZ.inOut(BZ.clamp(CGFloat((c - run) / 0.9)))), 0) }
        let i = min(n - 1, Int(c / 1.5)), local = c - Double(i) * 1.5
        let move = i == 0 ? 0 : BZ.lerp(CGFloat(i) - 1 + 0.24, CGFloat(i), BZ.outQuart(BZ.clamp(CGFloat(local / 0.52))))
        return (move + (i < n - 1 ? 0.24 * BZ.clamp(CGFloat((local - 0.52) / 0.98)) : 0), i)
    }
}

// MARK: - ③ 전국 — 점 지도 + 도시 핀

struct BizKoreaDemo: View {
    let live: Bool, still: Bool
    private typealias C = BizCopy.Career.Cards.Map
    @State private var start = Date.now
    private static let center = CGPoint(x: 258, y: 250)
    private static let coast: [(Double, Double)] = [
        (126.55, 37.76), (126.42, 37.5), (126.62, 37.22), (126.85, 36.96), (126.48, 36.92), (126.15, 36.75), (126.38, 36.55), (126.52, 36.3), (126.7, 36.0), (126.48, 35.62), (126.42, 35.3), (126.33, 35.0), (126.38, 34.72),
        (126.3, 34.38), (126.6, 34.4), (126.9, 34.42), (127.25, 34.5), (127.45, 34.62), (127.75, 34.72), (128.05, 34.85), (128.4, 34.84), (128.68, 34.75), (128.75, 35.0), (129.05, 35.05), (129.3, 35.32), (129.45, 35.7),
        (129.57, 36.08), (129.42, 36.5), (129.38, 37.0), (129.2, 37.35), (128.95, 37.72), (128.62, 38.12), (128.36, 38.6), (128.1, 38.33), (127.75, 38.3), (127.3, 38.3), (127.05, 38.12), (126.85, 37.95), (126.68, 37.92),
    ]
    private static func flat(_ lon: Double, _ lat: Double) -> CGPoint { CGPoint(x: (lon - 127.85) * 0.81 * 84, y: (35.95 - lat) * 84) }
    private static let cities = [(126.98, 37.57), (126.66, 37.46), (127.38, 36.35), (128.6, 35.87), (126.85, 35.16), (129.06, 35.18), (126.53, 33.47)].map { flat($0.0, $0.1) }
    /// 이름표 차례 — 붙어 있는 도시가 같이 뜨지 않게
    private static let order = [0, 5, 1, 3, 6, 2, 4]
    private static let dots: [(p: CGPoint, edge: Bool)] = {
        var land = Path()
        land.addLines(coast.map { flat($0.0, $0.1) }); land.closeSubpath()
        let j = flat(126.55, 33.38)
        land.addEllipse(in: CGRect(x: j.x - 0.34 * 0.81 * 84, y: j.y - 0.15 * 84, width: 0.68 * 0.81 * 84, height: 0.3 * 84))
        var out: [(CGPoint, Bool)] = []
        for y in stride(from: -260.0, through: 270, by: 6) {
            for x in stride(from: -150.0, through: 150, by: 6) where land.contains(CGPoint(x: x, y: y)) {
                out.append((CGPoint(x: x, y: y), [(6.0, 0.0), (-6, 0), (0, 6), (0, -6)].contains { !land.contains(CGPoint(x: x + $0.0, y: y + $0.1)) }))
            }
        }
        return out
    }()

    var body: some View {
        ZStack(alignment: .topLeading) {
            BizGlow(center: UnitPoint(x: 0.38, y: 0.32), rx: 0.92, ry: 0.92, stops: [.init(color: Color(ft: 0x535660, 0.42), location: 0), .init(color: Color(ft: 0x27292F, 0.6), location: 0.34), .init(color: Color(ft: 0x0C0D10, 0.9), location: 0.72), .init(color: Color(ft: 0x050506, 0), location: 1)])
                .clipShape(.circle).frame(width: 600, height: 600).shadow(color: Color(ft: 0x666C7D, 0.14), radius: 26).offset(x: -42, y: -40)
            TimelineView(.animation(minimumInterval: 1 / 40, paused: !live)) { line in
                Canvas { c, _ in draw(&c, still ? 0 : line.date.timeIntervalSince(start)) } symbols: {
                    ForEach(Array(C.cities.enumerated()), id: \.offset) { i, city in label(i, city.now).tag(i) }
                }
            }
            LinearGradient(stops: [.init(color: Color(ft: 0x111317), location: 0.25), .init(color: Color(ft: 0x111317, 0), location: 1)], startPoint: .bottom, endPoint: .top).frame(height: 130).frame(maxHeight: .infinity, alignment: .bottom)
            HStack(spacing: 7) {
                Circle().fill(.white.opacity(0.86)).frame(width: 7, height: 7)
                Text(C.pill.now).ft(18.2, .semibold, ls: -0.15).fixedSize()
                    .foregroundStyle(LinearGradient(stops: [.init(color: .white.opacity(0.86), location: 0.3), .init(color: Color(white: 0.667).opacity(0.62), location: 0.72), .init(color: Color(white: 0.75).opacity(0.62), location: 1)], startPoint: .leading, endPoint: .trailing))
            }
            .padding(.horizontal, 17).frame(height: 48)
            .background { Capsule().fill(Color(ft: 0xD9D9FF, 0.03)).overlay { Capsule().strokeBorder(Color(ft: 0x484B52, 0.5), lineWidth: 14).blur(radius: 9) }.clipShape(.capsule) }
            .frame(width: 392, height: 560, alignment: .bottom)
        }
        .frame(width: 500, height: 600, alignment: .topLeading)
    }
    private func label(_ i: Int, _ name: String) -> some View {
        Text(name).ft(15, .bold, Color(ft: 0xE4E4E5), ls: -0.16).fixedSize().frame(height: 19).padding(.horizontal, 13).padding(.vertical, 9)
            .background(Color(ft: i % 2 == 1 ? 0xF04251 : 0x3182F6, 0.16), in: .rect(cornerRadius: 12, style: .continuous))
            .background(Color(ft: 0x15171D, 0.78), in: .rect(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.07), lineWidth: 0.6) }
    }

    private func draw(_ c: inout GraphicsContext, _ t: Double) {
        let ay = sin(t / 16 * 2 * .pi) * 9 * .pi / 180, ax = (16 + sin(t / 11 * 2 * .pi) * 3) * .pi / 180, az = sin(t / 21 * 2 * .pi) * 1.6 * .pi / 180
        let cy = cos(ay), sy = sin(ay), cx = cos(ax), sx = sin(ax), cz = cos(az), sz = sin(az)
        func view(_ p: CGPoint) -> (x: Double, y: Double, z: Double, p: Double) {
            let x = p.x * cz - p.y * sz, y = p.x * sz + p.y * cz, x1 = x * cy, z1 = -x * sy, y2 = y * cx - z1 * sx, z2 = y * sx + z1 * cx, k = 900 / (900 + z2)
            return (Self.center.x + x1 * k, Self.center.y + y2 * k, z2, k)
        }
        // 대각선 빛 띠가 지나간다. 진하기를 열여섯 단으로 묶어 한 번에 칠한다
        let sweep = (t / 5.2).truncatingRemainder(dividingBy: 1) * 760 - 380
        var tones = Array(repeating: Path(), count: 17)
        for d in Self.dots {
            let v = view(d.p), band = d.p.x * 0.55 + d.p.y - sweep
            let a = min(1, (d.edge ? 0.82 : 0.34 + min(1, max(0, 0.5 - v.z / 260)) * 0.3) + exp(-(band * band) / 2600) * 0.45), r = (d.edge ? 1.7 : 1.45) * v.p
            tones[Int((a * 16).rounded())].addEllipse(in: CGRect(x: v.x - r, y: v.y - r, width: r * 2, height: r * 2))
        }
        for (i, p) in tones.enumerated() where !p.isEmpty { c.fill(p, with: .color(Color(ft: 0xE6E8EC, Double(i) / 16))) }
        let cycle = Double(Self.cities.count) * 1.7
        for (i, city) in Self.cities.enumerated() {
            let v = view(city), red = i % 2 == 1
            ping(c, CGPoint(x: v.x, y: v.y), 4, Color(ft: red ? 0xF04251 : 0x3182F6), Color(ft: red ? 0xF04251 : 0x3182F6, 0.3), t)
            // 이름표는 차례로 두 개씩 떠 있다
            let turn = (t - Double(Self.order.firstIndex(of: i) ?? 0) * 1.7).truncatingRemainder(dividingBy: cycle), age = turn < 0 ? turn + cycle : turn
            let on: Double = still ? (i == 0 || i == 5 ? 1 : 0) : age < 3.4 ? min(1, age / 0.6) : max(0, 1 - (age - 3.4) / 0.6)
            guard on > 0, t > 0.01 || still, let tag = c.resolveSymbol(id: i) else { continue }
            let e = 1 - pow(1 - on, 3)
            c.opacity = on * on * (3 - 2 * on)
            c.draw(tag, at: CGPoint(x: v.x + 10, y: v.y - 12 + 6 * (1 - e)), anchor: .bottomLeading)
            c.opacity = 1
        }
    }
}
