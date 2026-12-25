import MetalKit
import SwiftUI

/// 궤도에서 본 밤(웹 CeoSpace) — 남흑색 하늘 · 잔별 · 작은 달 · 비스듬한 빛줄기 · 아래 둥근 지구 가장자리.
/// 첫 장이 그려지기 전엔 같은 세로 밝기의 정지 그라데이션이 보인다
struct BizSpace: View {
    /// 붙는 무대(가로) · 폰 카드(세로) — 지평선 · 달 · 빛줄기 자리가 다르다
    enum Kind { case stage, card }
    let kind: Kind
    /// 스크롤 진행률 — 지평선이 살짝 올라온다(시차)
    let play: BizCeoPlay
    /// 본문 폭 ÷ 그리는 폭 — 기둥 밑까지 넓혀 그려도 달 · 빛줄기는 인물 옆 제자리에
    var span: CGFloat = 1
    var active = true

    var body: some View {
        ZStack {
            LinearGradient(stops: kind == .stage ? Self.stageSky : Self.cardSky, startPoint: .top, endPoint: .bottom)
            BizShaderView(shader: BizShader(code: Self.code, start: 6, scale: kind == .stage ? 1 : 1.5, values: { [kind, play, span] px, pt, time in
                let w = Float(px.width), h = Float(px.height), a = w / h, b = a * Float(span)
                let hz: Float, apex: Float, sag: Float, moon: SIMD4<Float>, beam: SIMD4<Float>
                if kind == .stage {
                    (hz, apex, sag, moon, beam) = (0.17, 0.6 * b, 0.014, SIMD4(0.575 * b, 0.82, 0.0165, 0), SIMD4(0.715 * b, -0.1, 0, 1))
                } else {
                    (hz, apex, sag, moon, beam) = (0.4, 0.55 * a, 0.02, SIMD4(0.19 * a, 0.83, 0.021, 0), SIMD4(0.63 * a, 0.1, -0.07, 0.85))
                }
                let far = max(apex, a - apex)
                let p = MainActor.assumeIsolated { Float(play.p) }
                return [SIMD4(w, h, time, max(1 / Float(pt.height), 0.8 / h)), SIMD4(hz, apex, sag / (far * far), p), moon, beam]
            }, table: Self.light), active: active)
        }
        .background(Color(ft: 0x050812))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func sky(_ list: [(UInt32, Double)]) -> [Gradient.Stop] { list.map { .init(color: Color(ft: $0.0), location: $0.1 / 100) } }
    private static let stageSky = sky([(0x04070F, 0), (0x05080F, 18), (0x060918, 36), (0x0B1025, 48), (0x11193E, 58), (0x16214F, 63), (0x1C3166, 69), (0x28487F, 73.5), (0x3B5E97, 77), (0x64829F, 80),
                                       (0x8597B5, 82.4), (0x8C9DB7, 83), (0x6F87AE, 84.2), (0x43639A, 86.5), (0x2A4378, 90), (0x1F305F, 95), (0x1B2A58, 100)])
    private static let cardSky = sky([(0x04070F, 0), (0x060918, 22), (0x0B1025, 36), (0x12193F, 46), (0x19274F, 52), (0x22396F, 57), (0x36578F, 62), (0x6A86A6, 67), (0x8C9DB7, 70), (0x6A84AD, 71.5),
                                      (0x40619A, 74.5), (0x273F72, 80), (0x1D2D5C, 90), (0x1A2856, 100)])

    // MARK: - 세로 밝기 표

    /// [대기선에서의 거리(화면 높이 비), r, g, b] — 대기선(가장 밝은 줄) → 위로 푸른 안개 → 남흑색
    private static let up: [SIMD4<Float>] = [
        [0, 0.555, 0.622, 0.727], [0.0049, 0.541, 0.618, 0.708], [0.0099, 0.523, 0.613, 0.714], [0.0164, 0.478, 0.597, 0.719], [0.0247, 0.416, 0.564, 0.72],
        [0.0329, 0.361, 0.52, 0.71], [0.0493, 0.286, 0.441, 0.678], [0.0658, 0.218, 0.367, 0.616], [0.0987, 0.143, 0.262, 0.507], [0.125, 0.115, 0.205, 0.43],
        [0.1645, 0.099, 0.154, 0.345], [0.2, 0.082, 0.118, 0.28], [0.2467, 0.072, 0.095, 0.229], [0.275, 0.058, 0.08, 0.196], [0.325, 0.047, 0.067, 0.145],
        [0.425, 0.031, 0.047, 0.108], [0.525, 0.025, 0.035, 0.08], [0.625, 0.02, 0.028, 0.07], [0.725, 0.017, 0.025, 0.064], [0.82, 0.016, 0.025, 0.06],
        [1, 0.014, 0.022, 0.054],
    ]
    /// 대기선 → 아래로 빠르게 어두워지는 파란 땅
    private static let down: [SIMD4<Float>] = [
        [0, 0.555, 0.622, 0.727], [0.0049, 0.469, 0.542, 0.678], [0.0099, 0.378, 0.472, 0.645], [0.0148, 0.315, 0.427, 0.625], [0.0197, 0.271, 0.395, 0.602],
        [0.0247, 0.244, 0.37, 0.581], [0.0329, 0.217, 0.328, 0.546], [0.0411, 0.19, 0.292, 0.508], [0.0493, 0.162, 0.257, 0.468], [0.0576, 0.142, 0.231, 0.437],
        [0.07, 0.13, 0.211, 0.406], [0.0822, 0.118, 0.192, 0.385], [0.0987, 0.109, 0.166, 0.353], [0.1151, 0.104, 0.153, 0.334], [0.1398, 0.09, 0.135, 0.312],
        [0.1645, 0.083, 0.119, 0.279], [0.3, 0.07, 0.1, 0.24],
    ]

    /// 256칸 × 2줄 — 윗줄 하늘(u = √h) · 아랫줄 땅(u = √(d/.3)). 꺾인 자리가 줄무늬로 안 보이게 두 번 부드럽게
    private static func light(_ gpu: MTLDevice) -> MTLTexture? {
        let n = 256
        func row(_ tab: [SIMD4<Float>], _ span: Float) -> [SIMD4<Float>] {
            var out = (0..<n).map { i -> SIMD4<Float> in
                let u = Float(i) / Float(n - 1), x = u * u * span
                var k = 0
                while k < tab.count - 2, tab[k + 1].x < x { k += 1 }
                let a = tab[k], b = tab[k + 1], f = max(0, min(1, (x - a.x) / (b.x - a.x)))
                return a + (b - a) * f
            }
            for _ in 0..<2 {
                let src = out
                for i in 2..<(n - 1) { out[i] = (src[i - 1] + 2 * src[i] + src[i + 1]) / 4 }
            }
            return out
        }
        let bytes = (row(up, 1) + row(down, 0.3)).flatMap { c in [c.y, c.z, c.w].map { UInt8(max(0, min(255, ($0 * 255).rounded()))) } + [255] }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: n, height: 2, mipmapped: false)
        guard let table = gpu.makeTexture(descriptor: plan) else { return nil }
        table.replace(region: MTLRegionMake2D(0, 0, n, 2), mipmapLevel: 0, withBytes: bytes, bytesPerRow: n * 4)
        return table
    }

    // MARK: - 셰이더(웹 CeoSpace 의 조각 셰이더 그대로)

    private static let code = """
    constexpr sampler lut(coord::normalized, address::clamp_to_edge, filter::linear);
    static float h12(float2 p){ float3 q = fract(float3(p.xyx)*0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y)*q.z); }
    static float2 h22(float2 p){ float3 q = fract(float3(p.xyx)*float3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz)*q.zy); }
    static float vn(float2 p){ float2 i = floor(p); float2 f = fract(p); f = f*f*(3.0 - 2.0*f);
      return mix(mix(h12(i), h12(i + float2(1.0, 0.0)), f.x), mix(h12(i + float2(0.0, 1.0)), h12(i + float2(1.0, 1.0)), f.x), f.y); }
    static float fbm(float2 p){ float s = 0.0; float a = 0.5; for (int i = 0; i < 5; i++){ s += a*vn(p); p = float2x2(float2(1.6, 1.2), float2(-1.2, 1.6))*p + float2(3.1, 1.7); a *= 0.5; } return s; }
    static float3 stars(float2 p, float cells, float keep, float b0, float b1, float rad, float t, float seed){
      float2 g = p*cells; float2 id = floor(g);
      float r = h12(id + seed);
      if (r > keep) return float3(0.0);
      r /= keep;
      float2 d = (fract(g) - 0.18 - 0.64*h22(id + seed*1.7))/cells;
      float b = mix(b0, b1, r*r);
      float tw = 0.72 + 0.28*sin(t*(0.35 + 1.1*fract(r*31.7)) + r*60.0);
      float3 tint = mix(float3(0.78, 0.86, 1.0), float3(1.0, 0.96, 0.9), fract(r*7.13));
      return tint*b*tw*exp(-dot(d, d)/(rad*rad));
    }
    static float ridge(float x){ return 0.5*vn(float2(x, 0.5)) + 0.3*vn(float2(x*2.3, 3.5)) + 0.2*vn(float2(x*5.1, 6.5)); }
    static float g1(float a, float c, float w){ float k = (a - c)/w; return exp(-0.5*k*k); }
    static float beams(float2 p, float t, float4 beam){
      float2 d = p - beam.xy;
      float a = atan2(d.x, d.y) - beam.z;
      float L = length(d);
      float sp = 1.0 + 0.7*(1.0 - smoothstep(0.3, 0.62, L));
      float s = (0.6*g1(a, 0.284, 0.016*sp) + 0.6*g1(a, 0.304, 0.016*sp) + 0.45*g1(a, 0.2715, 0.0032*sp))*(0.9 + 0.1*sin(t*0.31))
              + 0.5*g1(a, 0.355, 0.022*sp)*(0.85 + 0.15*sin(t*0.23 + 2.0))
              + 0.34*g1(a, 0.218, 0.0019*sp)*(0.8 + 0.2*sin(t*0.41 + 4.0))
              + 0.16*g1(a, 0.246, 0.0016*sp)*(0.8 + 0.2*sin(t*0.37 + 1.0))
              + 0.12*g1(a, 0.300, 0.085);
      float fil = 0.82 + 0.14*vn(float2(a*120.0 + t*0.03, L*1.1)) + 0.09*vn(float2(a*360.0 - t*0.05, L*2.2 + 7.0));
      return s*fil/mix(1.0, sp, 0.6);
    }
    fragment float4 bizPixel(BizOut in [[stage_in]], constant float4 *u [[buffer(0)]], texture2d<float> tone [[texture(0)]]){
      float2 res = u[0].xy; float t = u[0].z; float px = u[0].w;
      float4 hzn = u[1], moon = u[2], beam = u[3];
      float2 pt = float2(in.pos.x, res.y - in.pos.y);
      float2 uv = pt/res;
      float asp = res.x/res.y;
      float2 p = float2(uv.x*asp, uv.y);
      float sh = hzn.w;
      float dx = p.x - hzn.y;
      float h = p.y - (hzn.x - hzn.z*dx*dx + sh*0.026);
      float3 col;
      if (h >= 0.0) {
        col = tone.sample(lut, float2(sqrt(min(h, 1.0)), 0.25)).rgb;
        col += float3(0.0, 0.022, 0.07)*smoothstep(0.42, 1.0, uv.x)*exp(-h/0.3);
        float2 sp = p + float2(t*0.0011, -sh*0.012);
        float3 st = stars(sp, 6.0, 0.30, 0.45, 1.05, px*1.25, t, 1.0)
                  + stars(sp, 14.0, 0.30, 0.10, 0.42, px*0.95, t, 7.0)
                  + stars(sp, 30.0, 0.35, 0.03, 0.13, px*0.85, t, 13.0);
        col += st*smoothstep(0.02, 0.32, h);
        float2 m = (p - moon.xy - float2(0.0, sh*0.014))/moon.z;
        float r2 = dot(m, m);
        if (r2 < 9.0) {
          float rr = sqrt(r2);
          col += float3(0.62, 0.70, 0.90)*(0.08*exp(-max(rr - 1.0, 0.0)*1.6) + 0.10*exp(-max(rr - 1.0, 0.0)*6.0));
          if (rr < 1.2) {
            float e = 1.5*px/moon.z;
            float on = 1.0 - smoothstep(1.0 - e, 1.0 + e, rr);
            float3 n = float3(m, sqrt(max(0.0, 1.0 - r2)));
            float lam = clamp(dot(n, normalize(float3(-0.22, 0.18, 0.96))), 0.0, 1.0);
            float mar = fbm(m*1.7 + float2(4.2, 1.3));
            float alb = mix(1.0, 0.87, smoothstep(0.5, 0.7, mar))*(0.95 + 0.05*vn(m*8.0 + 2.0));
            float3 mc = float3(0.9, 0.88, 0.91)*alb*(0.56 + 0.44*lam)*(0.9 + 0.1*n.z);
            col = mix(col, mc, on);
          }
        }
      } else {
        float d = -h;
        col = tone.sample(lut, float2(sqrt(min(d/0.3, 1.0)), 0.75)).rgb;
        float sx = dx + t*0.0035;
        float sh2 = 1.0;
        for (int i = 0; i < 4; i++) {
          float fi = float(i);
          float rl = 0.009 + 0.021*fi + 0.009*fi*fi + (0.005 + 0.009*fi)*(ridge(sx*(8.0 - 1.4*fi) + fi*17.0) - 0.5)*2.0;
          float e = 0.0015 + 0.0015*fi;
          float inl = smoothstep(rl - e, rl + e, d);
          float edge = exp(-max(d - rl, 0.0)/(0.005 + 0.008*fi));
          sh2 = mix(sh2, 1.05 - (0.24 - 0.035*fi)*edge, inl);
        }
        float z = 1.0/(d + 0.06);
        float2 q = float2(dx*z*0.9 + t*0.012, z*0.5);
        float n1 = fbm(q*1.1);
        float n2 = fbm(q*0.55 + 9.0);
        float n3 = fbm(float2(dx*z*2.4, z*1.1) + 21.0);
        float k = sh2*(1.0 + 0.22*(n1 - 0.48) + 0.30*(n2 - 0.48) + 0.10*smoothstep(0.6, 0.86, n1))*(0.86 + 0.28*n3);
        col *= mix(1.0, k, smoothstep(0.003, 0.03, d));
        col = mix(col, col*float3(1.3, 0.92, 0.78), smoothstep(0.03, 0.12, d)*smoothstep(0.38, 0.6, n3)*0.9);
      }
      if (h > 0.004) col += float3(0.78, 0.92, 0.90)*0.27*beams(p - float2(0.0, sh*0.016), t, beam)*beam.w*smoothstep(0.004, 0.07, h);
      float bx = beam.x + (hzn.x - beam.y)*tan(0.29 + beam.z);
      float bq = (p.x - bx)/0.2;
      col += float3(0.05, 0.07, 0.09)*beam.w*exp(-bq*bq)*exp(-abs(h)/0.06);
      float2 vg = (uv - float2(0.6, 0.45))*float2(asp*0.55, 1.0);
      col *= 1.0 - 0.22*smoothstep(0.35, 1.05, length(vg));
      col += (h12(pt + fract(t*3.7)*91.0) - 0.5)*(1.6/255.0);
      return float4(col, 1.0);
    }
    """
}
