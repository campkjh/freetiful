import MetalKit
import SwiftUI

// 규모 장면의 살아 움직이는 점 지형(웹 SceneScale.terrain.ts) — 점 12,000개의 높이 · 색은 그림 장치(Metal)가 셈하고,
// 핀 · 이름 · 지평선 글은 그 위에 얇게 얹는다. 스크롤과 무관하게 시간으로만 흐르고, 화면 밖이면 멈춘다

@MainActor
final class BizTerrain: NSObject, MTKViewDelegate {
    struct Pin { let x, z, radius, power, strength: Double }
    /// 자리 · 반경 · 솟음은 실측값(x 는 폭의 절반 기준)
    static let pins: [Pin] = [Pin(x: -1.3, z: 250, radius: 800, power: 1.4, strength: 320), Pin(x: -0.85, z: 625, radius: 650, power: 1.4, strength: 350), Pin(x: 0.85, z: 750, radius: 700, power: 2, strength: 300),
                              Pin(x: 1.35, z: 1000, radius: 400, power: 3.5, strength: 280), Pin(x: 1.9, z: 375, radius: 1000, power: 3, strength: 340)]
    struct Label { var amt = 0.0, rise = 0.0, alpha = 0.0, words: [String] = [], shown = 0, scramble: [String] = [], frame = 0.0
        var text: String { words.enumerated().map { $0 < shown ? $1 : scramble.indices.contains($0) ? scramble[$0] : $1 }.joined(separator: " ") }
    }

    var size = CGSize(width: 393, height: 688)
    private(set) var labels = Array(repeating: Label(), count: 5)
    private(set) var count = "", red = 0.0, ring = 0.0
    private var names: [String] = [], target = "", shown = 0, frame = 0.0, hold = 0.0
    private var active: Int? = 2
    private var t = 0.0, last = 0.0
    private let still: Bool

    init(still: Bool) { self.still = still }

    func set(names: [String], count: String) {
        guard names != self.names || count != target else { return }
        self.names = names
        target = count; self.count = count; shown = count.count
        guard let active else { return }
        start(active)
        if still { labels[active].amt = 1; labels[active].rise = 1; labels[active].alpha = 1; labels[active].shown = 99 }
    }
    private static func mix(_ n: Int) -> String { String((0..<max(0, n)).map { _ in "0123456789,+".randomElement() ?? "0" }) }
    private func start(_ i: Int) {
        let words = names.indices.contains(i) ? names[i].split(separator: " ").map(String.init) : []
        labels[i].words = words; labels[i].shown = 0; labels[i].frame = 0
        labels[i].scramble = words.map { Self.mix($0.count) }
    }

    /// 지평선 아래에서 가장 가까운 핀을 켠다
    func pick(_ p: CGPoint) -> Bool {
        guard p.y > size.height * 0.38 else { return false }
        let near = Self.pins.indices.map { i -> (Int, Double) in let g = place(i); return (i, hypot(p.x - g.x, p.y - g.base)) }.filter { $0.1 < Self.pins[$0.0].radius }.min { $0.1 < $1.1 }
        guard let hit = near?.0, hit != active else { return false }
        active = hit
        start(hit)
        shown = 0; frame = 0; red = 1; hold = 90
        if still { for i in labels.indices { let on = i == hit ? 1.0 : 0; labels[i].amt = on; labels[i].rise = on; labels[i].alpha = on; labels[i].shown = 99 }; count = target; red = 0 }
        return true
    }
    func place(_ i: Int) -> (s: Double, x: Double, base: Double) {
        let p = Self.pins[i], s = 500 / (750 + p.z), w = Double(size.width)
        return (s, 0.5 * w * p.x * s + w / 2, 600 * s + 0.4 * Double(size.height))
    }

    /// 시간 흘리기 — 웹의 '프레임'(1/60초) 단위 값을 그대로 쓴다
    func advance(_ now: Double) {
        defer { last = now }
        guard !still, last > 0, now > last else { return }
        let k = min(0.1, now - last) * 60
        t += 0.3 / 60 * k
        ring = (ring + k / 90).truncatingRemainder(dividingBy: 1)
        func toward(_ v: Double, _ to: Double, _ rate: Double) -> Double { v + (to - v) * (1 - pow(1 - rate, k)) }
        func ticks(_ from: Double, _ to: Double, _ n: Double) -> Int { Int(to / n) - Int(from / n) }
        for i in labels.indices {
            let on = i == active ? 1.0 : 0
            labels[i].amt = toward(labels[i].amt, on, 0.08); labels[i].rise = toward(labels[i].rise, on, 0.1); labels[i].alpha = toward(labels[i].alpha, on, 0.1)
            guard on > 0 else { continue }
            let was = labels[i].frame
            labels[i].frame += k
            if ticks(was, was + k, 8) > 0 { labels[i].shown = min(labels[i].words.count, labels[i].shown + 1) }
            if ticks(was, was + k, 5) > 0, labels[i].shown < labels[i].words.count { labels[i].scramble = labels[i].words.map { Self.mix($0.count) } }
        }
        if shown < target.count {
            shown = min(target.count, shown + max(0, ticks(frame, frame + k, 3)))
            frame += k
            count = String(target.prefix(shown)) + Self.mix(target.count - shown)
        } else if count != target { count = target }
        if hold > 0 { hold -= k } else if red > 0 { red = max(0, red - 0.01 * k) }
    }

    // MARK: 점 그리기

    static let device = MTLCreateSystemDefaultDevice()
    private lazy var queue = Self.device?.makeCommandQueue()
    private var pipe: MTLRenderPipelineState?
    private lazy var table: MTLBuffer? = Self.device?.makeBuffer(bytes: Self.shuffle, length: 512)

    func prepare(_ view: MTKView) async {
        guard pipe == nil, let device = Self.device, let lib = try? await device.makeLibrary(source: Self.shader, options: nil) else { return }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "land"); d.fragmentFunction = lib.makeFunction(name: "dot")
        let c = d.colorAttachments[0]!
        c.pixelFormat = view.colorPixelFormat; c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipe = try? await device.makeRenderPipelineState(descriptor: d)
        if view.isPaused { view.draw() }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        advance(CACurrentMediaTime())
        guard let pipe, let table, let pass = view.currentRenderPassDescriptor, let buffer = queue?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let w = Float(size.width), h = Float(size.height)
        var u = [SIMD4<Float>(w, h, Float(view.contentScaleFactor), Float(t)), SIMD4(max(30, w * 4.4 / 200), Float(view.bounds.width), Float(view.bounds.height), 0)]
        for (i, p) in Self.pins.enumerated() {
            u.append(SIMD4(0.5 * w * Float(p.x), Float(p.z), Float(p.radius), Float(p.power)))
            u.append(SIMD4(Float(labels[i].amt), Float(p.strength), 0, 0))
        }
        e.setRenderPipelineState(pipe)
        e.setVertexBytes(u, length: MemoryLayout<SIMD4<Float>>.stride * u.count, index: 0)
        e.setVertexBuffer(table, offset: 0, index: 1)
        e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: 60 * 200)
        e.endEncoding()
        if let drawable = view.currentDrawable { buffer.present(drawable) }
        buffer.commit()
    }

    /// 펄린 노이즈 순열 — 웹과 같은 씨앗이라 같은 산이 선다
    private static let shuffle: [UInt8] = {
        var p = (0..<256).map { UInt8($0) }, s: UInt32 = 0x2F6B9D31
        func next() -> Double {
            s = s &+ 0x6D2B79F5
            var t = (s ^ (s >> 15)) &* (1 | s)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4294967296
        }
        for i in stride(from: 255, to: 0, by: -1) { p.swapAt(i, Int(next() * Double(i + 1))) }
        return p + p
    }()
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Dot { float4 at [[position]]; float size [[point_size]]; float4 color; float r; };
    static float fade(float t) { return t * t * t * (t * (t * 6 - 15) + 10); }
    static float grad(int h, float x, float y, float z) {
        int k = h & 15; float u = k < 8 ? x : y, v = k < 4 ? y : (k == 12 || k == 14 ? x : z);
        return ((k & 1) ? -u : u) + ((k & 2) ? -v : v);
    }
    static float noise(constant uchar *P, float x, float y, float z) {
        float fx = floor(x), fy = floor(y), fz = floor(z);
        int X = int(fx) & 255, Y = int(fy) & 255, Z = int(fz) & 255;
        x -= fx; y -= fy; z -= fz;
        float u = fade(x), v = fade(y), w = fade(z);
        int A = P[X] + Y, AA = P[A] + Z, AB = P[A + 1] + Z, B = P[X + 1] + Y, BA = P[B] + Z, BB = P[B + 1] + Z;
        return mix(mix(mix(grad(P[AA], x, y, z), grad(P[BA], x - 1, y, z), u), mix(grad(P[AB], x, y - 1, z), grad(P[BB], x - 1, y - 1, z), u), v),
                   mix(mix(grad(P[AA + 1], x, y, z - 1), grad(P[BA + 1], x - 1, y, z - 1), u), mix(grad(P[AB + 1], x, y - 1, z - 1), grad(P[BB + 1], x - 1, y - 1, z - 1), u), v), w);
    }
    vertex Dot land(uint id [[vertex_id]], constant float4 *U [[buffer(0)]], constant uchar *P [[buffer(1)]]) {
        Dot o; o.at = float4(2, 2, 0, 1); o.size = 1; o.color = float4(0); o.r = 0;
        float W = U[0].x, H = U[0].y, px = U[0].z, t = U[0].w;
        float z = float(id / 200) * 25, x = (float(id % 200) - 99.5) * U[1].x, s = 500 / (750 + z), far = z / 1475;
        float sx = x * s + W / 2, d = abs(sx - W / 2), edge = clamp(1 - (d - 0.35 * W) / (0.2 * W), 0.0, 1.0);
        if (edge <= 0.02) return o;
        float f = 0, up = 0, near = 0;
        for (int i = 0; i < 5; i++) {
            float4 p = U[2 + i * 2], a = U[3 + i * 2];
            float u = max(0.0, 1 - length(float2(x - p.x, z - p.y)) / p.z), v = u > 0 ? a.x * pow(u, p.w) : 0;
            if (v > f) { f = v; up = a.y; }
            near = max(near, u * u * 0.35);
        }
        float h = clamp(noise(P, x * 0.0025, z * 0.0025 + t, 0.4 * t) * 1.5, -1.0, 1.0) * 250;
        float y = 600 * s + 0.4 * H - (h * (1 - f) + f * up) * s;
        float hot = clamp((f - 0.2) * 2, 0.0, 1.0), m = max(hot, near), tint = clamp((h + 250) / 500, 0.0, 1.0);
        float3 c = mix(float3(100, 115, 130), float3(40, 70, 80), far) + float3(50, 50, 60) * tint;
        c = mix(c, float3(255, 96, 64), m) / 255;
        float alpha = min(1.0, min(1.0, max(0.2, 2 * s - 0.1)) * edge + 0.4 * hot + 0.07 * near / 0.35);
        if (alpha < 0.05) return o;
        o.r = 2.2 * s * (1 + 0.8 * hot) * px; o.size = o.r * 2 + 2; o.color = float4(c, alpha);
        o.at = float4(sx / U[1].y * 2 - 1, 1 - y / U[1].z * 2, 0, 1);
        return o;
    }
    fragment float4 dot(Dot in [[stage_in]], float2 p [[point_coord]]) {
        return float4(in.color.rgb, in.color.a * clamp(in.r + 0.5 - length(p - 0.5) * in.size, 0.0, 1.0));
    }
    """
}

private struct TerrainDots: UIViewRepresentable {
    let engine: BizTerrain, live: Bool, turn: Int
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: BizTerrain.device)
        v.colorPixelFormat = .bgra8Unorm
        v.clearColor = MTLClearColor(red: 243 / 255, green: 243 / 255, blue: 243 / 255, alpha: 1)
        v.preferredFramesPerSecond = 60
        v.isPaused = true
        v.enableSetNeedsDisplay = false
        v.isUserInteractionEnabled = false
        v.delegate = engine
        Task { await engine.prepare(v) }
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {
        if v.isPaused == live { v.isPaused = !live }
        // 멈춘 그림도 크기 · 핀이 바뀌면 다시 한 장
        if !live { DispatchQueue.main.async { v.draw() } }
    }
}

/// 지형 한 폭 — w × h 기준으로 셈하고, bleed 만큼 오른쪽으로 더 그린다(기둥 밑)
struct BizTerrainView: View {
    let size: CGSize, bleed: CGRect
    /// 넓은 화면은 지평선 줄에 시각 · 행사 종류도 적는다
    let wide: Bool
    @State private var engine: BizTerrain
    @State private var live = false
    @State private var turn = 0
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Scale

    init(size: CGSize, bleed: CGRect, wide: Bool) {
        self.size = size; self.bleed = bleed; self.wide = wide
        _engine = State(initialValue: BizTerrain(still: UIAccessibility.isReduceMotionEnabled))
    }

    var body: some View {
        // 왼쪽 → 오른쪽 핀에 붙는 도시: 광주 · 대전 · 서울 · 대구 · 부산
        let cities = BizCopy.Career.Cards.Map.cities, names = [4, 2, 0, 3, 5].map { cities[$0].now }, run = live && !still
        ZStack(alignment: .topLeading) {
            TerrainDots(engine: engine, live: run, turn: turn).padding(.trailing, -(bleed.width - size.width))
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !run)) { line in
                Canvas { c, _ in _ = turn; engine.advance(CACurrentMediaTime()); for i in BizTerrain.pins.indices { pin(c, i) }; info(c, line.date) }
            }
            .padding(.trailing, -(bleed.width - size.width))
        }
        .frame(width: size.width, height: size.height)
        .contentShape(.rect)
        .gesture(SpatialTapGesture().onEnded { touch($0.location) })
        .gesture(BizSideDrag { touch($0) })
        .bizLive($live, margin: 0.3)
        .onChange(of: size, initial: true) { _, s in engine.size = s; turn += 1 }
        .onChange(of: names, initial: true) { _, n in engine.set(names: n, count: Int(C.stats[0].value).formatted(.number.locale(Locale(identifier: "en_US"))) + C.stats[0].suffix.now); turn += 1 }
        .accessibilityHidden(true)
    }
    private func touch(_ p: CGPoint) { if engine.pick(p) { FTHaptic.select(); turn += 1 } }

    private func pin(_ c: GraphicsContext, _ i: Int) {
        let p = BizTerrain.pins[i], st = engine.labels[i], g = engine.place(i), a = st.amt
        guard g.x > -20, g.x < Double(bleed.width) + 20 else { return }
        let head = g.base - (p.strength - 40) * g.s - 0.6 * p.strength * g.s * st.rise, at = CGPoint(x: g.x, y: head)
        func tone(_ r: Double, _ gr: Double, _ b: Double, _ o: Double) -> Color { Color(red: (r + (255 - r) * a) / 255, green: (gr + (96 - gr) * a) / 255, blue: (b + (64 - b) * a) / 255, opacity: o) }
        func ball(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)) }
        c.fill(Path(CGRect(x: g.x - 0.5, y: head, width: 1, height: g.base - head)), with: .linearGradient(Gradient(colors: [tone(160, 160, 160, 1), tone(160, 160, 160, 0.3 * a)]), startPoint: at, endPoint: CGPoint(x: g.x, y: g.base)))
        c.fill(ball(3 + a), with: .color(tone(160, 170, 180, 0.8 + 0.2 * a)))
        if a < 0.98 { c.fill(ball(1.5), with: .color(.white.opacity(1 - a))) }
        if a > 0.05 { c.stroke(ball(4 + 12 * engine.ring), with: .color(Color(ft: 0xFF6040, 0.6 * (1 - engine.ring) * a)), lineWidth: 1.5) }
        guard st.alpha > 0.01, !st.words.isEmpty else { return }
        var words = c
        words.addFilter(.shadow(color: .white.opacity(0.8), radius: 2))
        words.draw(Text(st.text).font(.ft(max(13, 16 * g.s), .bold)).foregroundStyle(Color(ft: 0xFF6040, st.alpha)), at: CGPoint(x: g.x, y: head - 14), anchor: .bottom)
    }

    /// 지평선 줄 — 왼쪽 이름 · 짧은 금 · 오른쪽 수(핀을 바꾸면 빨갛게 다시 풀린다)
    private func info(_ c: GraphicsContext, _ now: Date) {
        let y = size.height * 0.38, w = size.width, red = engine.red
        func grey(_ a: Double) -> Color { Color(ft: 0x78828C, a) }
        func word(_ s: String, _ color: Color) -> GraphicsContext.ResolvedText { c.resolve(Text(s).font(.ft(13)).foregroundStyle(color)) }
        c.draw(word(C.stats[0].label.now, grey(0.5)), at: CGPoint(x: w / 2 - 50, y: y), anchor: .trailing)
        c.fill(Path(CGRect(x: w / 2 - 42, y: y - 0.25, width: 84, height: 0.5)), with: .color(grey(0.3)))
        let number = word(engine.count, Color(red: (120 + 135 * red) / 255, green: (130 - 34 * red) / 255, blue: (140 - 76 * red) / 255, opacity: 0.5 + 0.5 * red))
        c.draw(number, at: CGPoint(x: w / 2 + 50, y: y), anchor: .leading)
        guard wide else { return }
        let day = now.formatted(.dateTime.year().month(.wide).day().locale(BizLanguage.shared.now.locale)), clock = now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits).locale(Locale(identifier: "en_GB")))
        c.draw(word("\(day) \(clock)", grey(0.5)), at: CGPoint(x: w * 0.1, y: y), anchor: .leading)
        var line = Text("\(BizCopy.Events.tag.now) : ").foregroundStyle(grey(0.5))
        for (i, p) in BizCopy.Match.subPills.enumerated() { line = line + Text(i > 0 ? " | " : "").foregroundStyle(grey(0.2)) + Text(p.now).foregroundStyle(grey(0.5)) }
        let end = c.resolve(line.font(.ft(13))), wide = end.measure(in: CGSize(width: 900, height: 40)).width
        // 긴 언어는 오른쪽 여백을 줄여 수와 겹치지 않게
        let right = min(w * 0.97, max(w * 0.9, w / 2 + 50 + number.measure(in: CGSize(width: 300, height: 40)).width + 20 + wide))
        c.draw(end, at: CGPoint(x: right, y: y), anchor: .trailing)
    }
}

/// 옆으로 끄는 손짓만 받는다(세로 스크롤은 그대로 페이지가)
struct BizSideDrag: UIGestureRecognizerRepresentable {
    let move: (CGPoint) -> Void
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Gate { Gate() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        return g
    }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        if g.state == .began || g.state == .changed { move(context.converter.localLocation) }
    }
    final class Gate: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y) * 1.4
        }
    }
}
