import SwiftUI

/// 바닥글 점 지구본(웹 TossChrome.globe) — 위선 · 경선은 그대로 있고 대륙 점만 극축을 따라 천천히 돈다(초당 1.2도)
struct BizNightGlobe: View {
    let active: Bool
    /// 북극이 보는 쪽으로 기운 각
    fileprivate static let tilt = 24.5 * Double.pi / 180
    /// 지름은 가로의 1.017배, 구 위 끝 = 그림 위 끝
    fileprivate static func radius(_ w: CGFloat) -> CGFloat { w * 0.5083 }

    var body: some View {
        ZStack {
            BizNightGrid()
            BizShaderView(shader: Self.shader, active: active)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let shader = BizShader(code: code, start: 0, scale: 2, maxPixels: 4_000_000, values: { px, size, time in
        let r = radius(size.width)
        return [SIMD4(Float(px.width), Float(px.height), 0.6 + time * Float(1.2 * Double.pi / 180), Float(px.width / size.width)),
                SIMD4(Float(r), Float(size.width / 2), Float(r + 1), Float(max(1.1, size.width / 720))),
                SIMD4(Float(cos(tilt)), Float(sin(tilt)), 0, 0)]
    }, dots: land)

    private static let code = """
    struct Dot { float4 pos [[position]]; float size [[point_size]]; float2 box; float fade; };
    vertex Dot bizDot(uint id [[vertex_id]], constant float4 *u [[buffer(0)]], const device float4 *all [[buffer(1)]]) {
      float4 d = all[id]; float2 res = u[0].xy; float k = u[0].w, R = u[1].x, ct = u[2].x, st = u[2].y;
      float lo = d.z + u[0].z, x = d.x*sin(lo), z = d.x*cos(lo);
      float2 at = float2(u[1].y + R*x, u[1].z - R*(d.y*ct - z*st)) * k;
      Dot o;
      o.box = float2(u[1].w*k*0.5, u[1].w*k + 2.0);
      o.size = o.box.y;
      o.fade = 1.0 - clamp((at.y/res.y - 0.62)/0.28, 0.0, 1.0);
      bool back = d.y*st + z*ct <= 0.02 || o.fade <= 0.0;
      o.pos = back ? float4(4.0, 4.0, 0.0, 1.0) : float4(at.x/res.x*2.0 - 1.0, 1.0 - at.y/res.y*2.0, 0.0, 1.0);
      return o;
    }
    fragment float4 bizPixel(Dot in [[stage_in]], float2 c [[point_coord]]) {
      float2 a = clamp(in.box.x + 0.5 - abs(c - 0.5)*in.box.y, 0.0, 1.0);
      return float4(a.x*a.y*0.92*in.fade);
    }
    """

    /// 대륙 점 — 위도 줄마다 같은 간격(1.05도)으로 훑어 땅 위에 있는 것만. (cos 위도, sin 위도, 경도)
    @Sendable private static func land() -> [SIMD4<Float>] {
        let shapes = BizNightCopy.lands.map { p in stride(from: 0, to: p.count, by: 2).map { (x: Double(p[$0]), y: Double(p[$0 + 1])) } }
        func inside(_ lon: Double, _ lat: Double, _ s: [(x: Double, y: Double)]) -> Bool {
            var hit = false, j = s.count - 1
            for i in s.indices {
                if (s[i].y > lat) != (s[j].y > lat), lon < (s[j].x - s[i].x) * (lat - s[i].y) / (s[j].y - s[i].y) + s[i].x { hit.toggle() }
                j = i
            }
            return hit
        }
        var out: [SIMD4<Float>] = []
        for lat in stride(from: -58.0, through: 84, by: 1.05) {
            let near = shapes.filter { s in s.contains { $0.y >= lat } && s.contains { $0.y <= lat } }
            guard !near.isEmpty else { continue }
            let c = cos(lat * .pi / 180), sn = sin(lat * .pi / 180)
            for lon in stride(from: -180.0, to: 180, by: 1.05 / max(0.12, c)) where near.contains(where: { inside(lon, lat, $0) }) {
                out.append(SIMD4(Float(c), Float(sn), Float(lon * .pi / 180), 0))
            }
        }
        return out
    }
}

/// 경선 10도 · 위선 15도 — 아래로 갈수록 녹는다. 크기가 바뀔 때만 그린다
private struct BizNightGrid: View {
    var body: some View {
        Canvas { ctx, size in
            let r = BizNightGlobe.radius(size.width), ct = cos(BizNightGlobe.tilt), st = sin(BizNightGlobe.tilt)
            let ink = GraphicsContext.Shading.linearGradient(Gradient(stops: [.init(color: .white.opacity(0.42), location: 0.62), .init(color: .white.opacity(0), location: 0.9)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
            func line(_ points: [(lat: Double, lon: Double)]) {
                var path = Path(), pen = false
                for p in points {
                    let la = p.lat * .pi / 180, lo = p.lon * .pi / 180, y = sin(la), z = cos(la) * cos(lo)
                    guard y * st + z * ct >= 0 else { pen = false; continue }
                    let at = CGPoint(x: size.width / 2 + r * cos(la) * sin(lo), y: r + 1 - r * (y * ct - z * st))
                    if pen { path.addLine(to: at) } else { path.move(to: at); pen = true }
                }
                ctx.stroke(path, with: ink, lineWidth: 1)
            }
            for lon in stride(from: 0.0, to: 360, by: 10) { line(stride(from: -90.0, through: 90, by: 2).map { ($0, lon) }) }
            for lat in stride(from: -75.0, through: 75, by: 15) { line(stride(from: -180.0, through: 180, by: 2).map { (lat, $0) }) }
        }
    }
}
