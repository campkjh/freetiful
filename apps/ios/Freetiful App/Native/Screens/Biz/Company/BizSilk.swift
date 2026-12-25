import SwiftUI

/// 일렁이는 비단 바탕(웹 CeoSilk) — 연하늘에서 흰색으로 가는 바탕 위로 반투명한 띠 4줄이 천천히 휘고 비틀린다.
/// 기업소개의 이사진 소개 · 핵심가치 04, 상담 채팅이 같이 쓴다
struct BizSilk: View {
    var active = true
    var body: some View {
        ZStack {
            BizGradient(angle: 158, stops: [.init(color: Color(ft: 0xF8FAFF), location: 0), .init(color: Color(ft: 0xEAF1FE), location: 0.4), .init(color: Color(ft: 0xD7E5FC), location: 0.72), .init(color: Color(ft: 0xBCD2F8), location: 1)])
            BizGradient(angle: 166, stops: [.init(color: .white.opacity(0), location: 0.3), .init(color: .white.opacity(0.8), location: 0.43), .init(color: .white.opacity(0), location: 0.56)])
            EllipticalGradient(colors: [.white.opacity(0.95), .white.opacity(0)], center: UnitPoint(x: 0.16, y: 0.18), startRadiusFraction: 0, endRadiusFraction: 0.44)
            BizShaderView(shader: Self.shader, active: active)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static let shader = BizShader(code: code, start: 8, scale: 0.75, values: { px, _, time in
        // 넓은 화면은 띠가 살짝 오른쪽 위로, 세로로 긴 폰은 더 비스듬히 — 띠 굵기는 화면 크기에 맞춘다
        let w = Float(px.width), h = Float(px.height)
        let k = max(0, min(1, (w / h - 0.6) / 0.8))
        let span = k * min(h, w * 0.75) + (1 - k) * h * 0.62, tilt = 0.12 + (1 - k) * 0.38
        return [SIMD4(w, h, time, 0), SIMD4(span, cos(tilt), sin(tilt), 0)]
    })

    private static let code = """
    static float hash(float2 p){ p = fract(p*float2(123.34, 456.21)); p += dot(p, p+45.32); return fract(p.x*p.y); }
    static float3 film(float x){ return 0.5+0.5*cos(6.28318*(x+float3(0.0,0.33,0.67))); }
    static float4 ribbon(thread float &sh, float2 q, float t, float y0, float a1, float f1, float a2, float f2, float ph, float sp, float wid, float tw, float curv, float3 tint, float op){
      float x = q.x;
      float s1 = x*f1 + ph + t*sp;
      float s2 = x*f2 - ph*1.7 - t*sp*1.31;
      float c = y0 + a1*sin(s1) + a2*sin(s2);
      float dc = a1*f1*cos(s1) + a2*f2*cos(s2);
      float th = tw*x + ph + t*sp*0.7 + 0.9*sin(x*0.9 + t*sp*0.5 + ph*2.1);
      float ct = cos(th);
      float w = wid*(0.9 + 0.25*sin(x*1.7 + ph - t*0.1));
      float sl = sqrt(1.0 + dc*dc);
      float v = (q.y - c) / (sqrt(ct*ct + 0.004) * w * sl);
      float av = abs(v);
      sh = 1.0 - smoothstep(0.3, 1.8, abs((q.y + 0.035 - c) / (w * sl)));
      float edge = 1.0 - smoothstep(0.82, 1.0, av);
      if (edge <= 0.0) return float4(0.0);
      float phi = th + curv*v;
      float2 nd = normalize(float2(-dc, 1.0));
      float3 n = normalize(float3(nd * -sin(phi), cos(phi)));
      float3 L = normalize(float3(-0.35, 0.55, 0.76));
      float diff = abs(dot(n, L));
      float nh = abs(dot(n, normalize(L + float3(0.0, 0.0, 1.0))));
      float spec = pow(nh, 56.0) + 0.14*pow(nh, 8.0);
      float fres = pow(max(1.0 - abs(n.z), 0.0), 1.6);
      float3 col = mix(tint, float3(1.0), 0.06 + 0.72*diff*diff*diff);
      col = mix(col, film(fres*0.9 + x*0.12 + t*0.02), 0.10*fres);
      col += spec*0.7;
      float rim = smoothstep(0.6, 0.98, av)*edge;
      col = mix(col, film(v*0.5 + x*0.2 + 0.1), rim*0.12);
      float a = edge * clamp(op*(0.32 + 0.85*fres) + spec*0.6 + rim*0.12, 0.0, 0.92);
      return float4(col, a);
    }
    fragment float4 bizPixel(BizOut in [[stage_in]], constant float4 *u [[buffer(0)]]){
      float2 res = u[0].xy; float t = u[0].z; float3 frame = u[1].xyz;
      float2 pt = float2(in.pos.x, res.y - in.pos.y);
      float2 uv = pt / res;
      float2 q = (pt - 0.5*res) / frame.x;
      q = float2(q.x*frame.y + q.y*frame.z, -q.x*frame.z + q.y*frame.y);
      float g = smoothstep(0.0, 1.25, (1.0-uv.y)*0.85 + uv.x*0.45);
      float3 col = mix(float3(0.995,0.997,1.0), float3(0.86,0.91,1.0), smoothstep(0.0, 0.6, g));
      col = mix(col, float3(0.58,0.72,0.97), smoothstep(0.5, 1.0, g));
      float3 shade = float3(0.93,0.955,1.0);
      float4 r; float sh;
      r = ribbon(sh, q, t, -0.46, 0.14, 0.9, 0.05, 2.1, 0.4, 0.12, 0.46, 0.25, 0.9, float3(0.38,0.55,0.96), 0.70); col *= mix(float3(1.0), shade, sh*0.5); col = mix(col, r.rgb, r.a);
      r = ribbon(sh, q, t,  0.24, 0.20, 0.8, 0.06, 1.9, 2.1, 0.15, 0.32, 0.45, 1.5, float3(0.52,0.69,1.00), 0.58); col *= mix(float3(1.0), shade, sh*0.5); col = mix(col, r.rgb, r.a);
      r = ribbon(sh, q, t,  0.00, 0.16, 1.1, 0.05, 2.6, 4.0, 0.19, 0.16, 1.00, 1.2, float3(0.66,0.79,1.00), 0.46); col *= mix(float3(1.0), shade, sh*0.5); col = mix(col, r.rgb, r.a);
      r = ribbon(sh, q, t,  0.40, 0.10, 1.5, 0.04, 3.1, 5.3, 0.14, 0.06, 1.60, 1.4, float3(0.84,0.90,1.00), 0.32); col *= mix(float3(1.0), shade, sh*0.5); col = mix(col, r.rgb, r.a);
      col += (hash(pt + fract(t)) - 0.5) / 255.0;
      return float4(col, 1.0);
    }
    """
}
