import MetalKit
import SwiftUI

// 푸리링 — 프리티풀 AI 의 이름과 얼굴(261226 사장 "푸리링 · 시리 그래픽"). 아이콘 · 살아 있는 구슬 · 둘레의 빛 셋이 같은 다섯 빛을 쓴다.
// 시리의 빛깔 · 결만 참고해 직접 그린 것 — 애플 그림은 쓰지 않는다(심사 5.2.5). 웹 components/icons/AiIcon · AdminAiOrb · ad3.css .glow 와 같이 고칠 것

enum FTPuri {
    static let pink = Color(ft: 0xFF5FA8), peach = Color(ft: 0xFF9A5A), aqua = Color(ft: 0x38D6F5), blue = Color(ft: 0x3D7BFF), violet = Color(ft: 0x8B5CFF)
    /// 한 바퀴 돌아 처음 빛으로 이어진다
    static let round = [pink, peach, aqua, blue, violet, pink]
    static let ink = LinearGradient(stops: [.init(color: Color(ft: 0x2F6BEB), location: 0), .init(color: Color(ft: 0x7A4FE0), location: 0.55), .init(color: Color(ft: 0xD9468F), location: 1)], startPoint: .leading, endPoint: .trailing)
}

/// 푸리링 아이콘 — 여러 빛이 섞인 유리 구슬에 흰 물결. tile = 둘레의 옅은 빛무리까지, spin = 생각 중(안의 빛이 돈다)
struct FTAiIcon: View {
    var size: CGFloat = 24
    var tile = true
    var spin = false
    @State private var turn = false
    var body: some View {
        let d = size * (tile ? 0.783 : 0.917)
        ZStack {
            if tile { Circle().fill(RadialGradient(stops: [.init(color: FTPuri.violet.opacity(0.42), location: 0.72), .init(color: FTPuri.violet.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: size / 2)) }
            ZStack {
                Color(ft: 0xC9D4FF)
                Canvas { g, box in
                    let k = box.width / 22
                    for (c, x, y, r) in [(FTPuri.blue, 7.0, 17.5, 10.0), (FTPuri.aqua, 18.5, 16.5, 9), (FTPuri.peach, 18, 6, 7.5), (FTPuri.pink, 7, 6, 9), (FTPuri.violet, 12.5, 12, 6.5)] {
                        let at = CGPoint(x: (x - 1) * k, y: (y - 1) * k), far = r * k
                        g.fill(Path(ellipseIn: CGRect(x: at.x - far, y: at.y - far, width: far * 2, height: far * 2)),
                               with: .radialGradient(Gradient(stops: [.init(color: c, location: 0), .init(color: c.opacity(0.72), location: 0.45), .init(color: c.opacity(0), location: 1)]), center: at, startRadius: 0, endRadius: far))
                    }
                }
                .rotationEffect(.degrees(spin && turn ? 360 : 0))
                .animation(spin ? .linear(duration: 1.6).repeatForever(autoreverses: false) : .default, value: turn)
                Canvas { g, box in
                    let k = box.width / 22
                    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - 1) * k, y: (y - 1) * k) }
                    let light = GraphicsContext.Shading.linearGradient(Gradient(colors: [.white.opacity(0), .white, .white.opacity(0)]), startPoint: p(2, 12), endPoint: p(22, 12))
                    var a = Path(), b = Path()
                    a.move(to: p(1, 12.4)); a.addCurve(to: p(9, 8.6), control1: p(5, 12.4), control2: p(6, 8.6)); a.addCurve(to: p(16, 15.6), control1: p(12, 8.6), control2: p(13, 15.6)); a.addCurve(to: p(23, 12), control1: p(19, 15.6), control2: p(19.6, 12))
                    b.move(to: p(1, 12)); b.addCurve(to: p(9.4, 14.6), control1: p(5, 12), control2: p(6.6, 14.6)); b.addCurve(to: p(16.2, 9.8), control1: p(12.2, 14.6), control2: p(13.4, 9.8)); b.addCurve(to: p(23, 12.2), control1: p(19, 9.8), control2: p(20, 12.2))
                    g.stroke(a, with: light, style: StrokeStyle(lineWidth: 1.7 * k, lineCap: .round))
                    g.opacity = 0.7
                    g.stroke(b, with: light, style: StrokeStyle(lineWidth: 0.9 * k, lineCap: .round))
                    g.opacity = 1
                    g.fill(Path(ellipseIn: CGRect(x: 3 * k, y: 0.4 * k, width: 16 * k, height: 9.2 * k)), with: .linearGradient(Gradient(colors: [.white.opacity(0.6), .white.opacity(0)]), startPoint: p(12, 2), endPoint: p(12, 11)))
                }
            }
            .frame(width: d, height: d).clipShape(Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.55), lineWidth: max(0.5, d * 0.036)) }
        }
        .frame(width: size, height: size)
        .onAppear { turn = true }
        .accessibilityHidden(true)
    }
}

/// 살아 있는 구슬 — 다섯 빛이 물감처럼 섞여 흐르고 흰 물결 두 줄이 지나간다(구슬은 칸의 78%, 나머지는 빛무리).
/// 초당 30장, live 가 꺼지거나 움직임 줄이기면 멈춘 그림. busy = 생각 중이면 빨라진다
struct FTPuriOrb: View {
    var size: CGFloat = 80
    var live = true
    var busy = false
    @State private var ready = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    private var front: Bool {
        #if targetEnvironment(macCatalyst)
        phase == .active
        #else
        true   // 폰은 앱이 뒤로 가면 화면 시계가 저절로 멈춘다
        #endif
    }
    var body: some View {
        ZStack {
            if !ready { FTAiIcon(size: size * 0.78 / 0.917, tile: false) }
            FTPuriView(size: size, run: live && !still && front, busy: busy) { ready = true }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 둘레의 빛 — 가는 선 하나와 번진 빛 한 겹이 같이 돈다. 바탕 뒤가 아니라 위에 얹는다(누름은 지나간다).
/// 도는 일은 화면 장치(Core Animation)가 한다 — SwiftUI 로 돌리면 매 장면 앱이 다시 그려 CPU 를 쓴다(261226 맥 40%)
struct FTPuriGlow: UIViewRepresentable {
    let radius: CGFloat
    var busy = false
    var soft: CGFloat = 9
    @Environment(\.accessibilityReduceMotion) private var still

    func makeUIView(context: Context) -> Glow { Glow() }
    func updateUIView(_ v: Glow, context: Context) { v.set(radius: radius, soft: soft, busy: busy, still: still) }

    final class Glow: UIView {
        /// 원뿔 빛은 가운데서 돌고, 고리 모양 틀(mask)은 가만히 있다
        private let halo = CALayer(), line = CALayer()
        private let haloLight = CAGradientLayer(), lineLight = CAGradientLayer()
        private let haloRing = CALayer(), lineRing = CAShapeLayer()
        private var radius: CGFloat = 0, soft: CGFloat = 0, busy = false, still = false, drawn = CGSize.zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            for (box, light, ring) in [(halo, haloLight, haloRing), (line, lineLight, lineRing as CALayer)] {
                light.type = .conic
                light.colors = FTPuri.round.map { UIColor($0).cgColor }
                light.startPoint = CGPoint(x: 0.5, y: 0.5)
                light.endPoint = CGPoint(x: 0.5, y: 0)
                box.addSublayer(light)
                box.mask = ring
                layer.addSublayer(box)
            }
            lineRing.fillColor = nil
            lineRing.strokeColor = UIColor.black.cgColor
            lineRing.lineWidth = 2
            NotificationCenter.default.addObserver(self, selector: #selector(spin), name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() { super.didMoveToWindow(); spin() }

        func set(radius: CGFloat, soft: CGFloat, busy: Bool, still: Bool) {
            if radius != self.radius || soft != self.soft { self.radius = radius; self.soft = soft; drawn = .zero; setNeedsLayout() }
            halo.opacity = busy ? 0.95 : 0.5
            guard busy != self.busy || still != self.still else { return }
            self.busy = busy
            self.still = still
            spin()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != drawn, bounds.width > 1, bounds.height > 1 else { return }
            drawn = bounds.size
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let out = soft * 3, wide = bounds.insetBy(dx: -out, dy: -out), side = hypot(wide.width, wide.height)
            halo.frame = wide
            line.frame = bounds
            for (box, light) in [(halo, haloLight), (line, lineLight)] {
                light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
                light.position = CGPoint(x: box.bounds.midX, y: box.bounds.midY)
            }
            lineRing.frame = line.bounds
            lineRing.path = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
            haloRing.frame = halo.bounds
            haloRing.contents = ring(size: wide.size, inset: out).cgImage
            CATransaction.commit()
        }
        /// 번진 고리 한 장 — 선을 그리고 그 그림자를 겹친다(크기가 바뀔 때만 다시)
        private func ring(size: CGSize, inset: CGFloat) -> UIImage {
            let format = UIGraphicsImageRendererFormat.preferred()
            format.opaque = false
            format.scale = 1   // 번진 그림이라 낮은 해상도로 넉넉하다
            return UIGraphicsImageRenderer(size: size, format: format).image { c in
                let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: inset - 1, dy: inset - 1), cornerRadius: radius + 1)
                path.lineWidth = soft
                // 선은 화면 밖에 그리고 그림자만 안에 남긴다 → 고르게 번진 고리
                c.cgContext.setShadow(offset: CGSize(width: size.width * 2, height: 0), blur: soft * 2, color: UIColor.black.cgColor)
                c.cgContext.translateBy(x: -size.width * 2, y: 0)
                UIColor.black.setStroke()
                path.stroke()
            }
        }
        @objc private func spin() {
            for light in [haloLight, lineLight] {
                light.removeAnimation(forKey: "turn")
                guard window != nil, !still else { continue }
                let turn = CABasicAnimation(keyPath: "transform.rotation.z")
                turn.fromValue = 0
                turn.toValue = Double.pi * 2
                turn.duration = busy ? 2.4 : 7
                turn.repeatCount = .infinity
                turn.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
                light.add(turn, forKey: "turn")
            }
        }
    }
}

private struct FTPuriView: UIViewRepresentable {
    let size: CGFloat
    let run: Bool
    let busy: Bool
    let ready: () -> Void
    func makeCoordinator() -> Paint { Paint() }
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: CGRect(x: 0, y: 0, width: size, height: size), device: MTLCreateSystemDefaultDevice())
        v.isOpaque = false
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        v.colorPixelFormat = .bgra8Unorm
        v.preferredFramesPerSecond = 30
        v.isPaused = true
        v.enableSetNeedsDisplay = true
        v.delegate = context.coordinator
        context.coordinator.prepare(v, ready)
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) { context.coordinator.busy = busy; context.coordinator.set(v, run) }
    static func dismantleUIView(_ v: MTKView, coordinator: Paint) { v.isPaused = true; v.delegate = nil }

    @MainActor
    final class Paint: NSObject, MTKViewDelegate {
        /// 한 번 엮은 그림틀은 다음 구슬도 같이 쓴다
        private static var made: MTLRenderPipelineState?
        private var pipe: MTLRenderPipelineState?
        private var queue: MTLCommandQueue?
        private var run = false
        /// 흐른 시간은 빠르기만큼 쌓는다 — 빨라지고 느려질 때 그림이 튀지 않게
        private var spent = 0.0, pace = 1.0
        private var last: CFTimeInterval?
        var busy = false

        func prepare(_ v: MTKView, _ ready: @escaping () -> Void) {
            guard let device = v.device else { return }
            queue = device.makeCommandQueue()
            if let done = Self.made { pipe = done; v.setNeedsDisplay(); DispatchQueue.main.async(execute: ready); return }
            device.makeLibrary(source: Self.source, options: nil) { [weak self, weak v] lib, _ in
                guard let lib, let vert = lib.makeFunction(name: "puriVertex"), let frag = lib.makeFunction(name: "puriFragment") else { return }
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = vert; d.fragmentFunction = frag
                d.colorAttachments[0].pixelFormat = .bgra8Unorm
                guard let made = try? device.makeRenderPipelineState(descriptor: d) else { return }
                DispatchQueue.main.async { Self.made = made; self?.pipe = made; v?.setNeedsDisplay(); if let self, let v { self.set(v, self.run) }; ready() }
            }
        }
        func set(_ v: MTKView, _ on: Bool) {
            run = on
            let go = on && pipe != nil
            if v.isPaused == go { v.enableSetNeedsDisplay = !go; v.isPaused = !go; last = nil }
        }
        func mtkView(_ v: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in v: MTKView) {
            guard let pipe, let pass = v.currentRenderPassDescriptor, let to = v.currentDrawable, let b = queue?.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: pass) else { return }
            let now = CACurrentMediaTime()
            pace += ((busy ? 3.2 : 1) - pace) * 0.06
            if let last { spent += min(0.1, now - last) * pace }
            last = now
            var t = Float(spent)
            e.setRenderPipelineState(pipe)
            e.setFragmentBytes(&t, length: 4, index: 0)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            e.endEncoding()
            b.present(to); b.commit()
        }
        private static let source = """
        #include <metal_stdlib>
        using namespace metal;
        struct V { float4 at [[position]]; float2 p; };
        vertex V puriVertex(uint i [[vertex_id]]) {
          float2 c = float2(i & 1 ? 1.0 : -1.0, i & 2 ? 1.0 : -1.0);
          return { float4(c, 0.0, 1.0), c / 0.78 };
        }
        static float2 spot(float i, float t) {
          float a = i*1.2566 + t*(0.55 + 0.09*i);
          return float2(cos(a), sin(a*0.9 + i)) * (0.52 + 0.14*sin(t*0.8 + i*2.1));
        }
        static float bell(float x) { return exp(-x*x); }
        fragment float4 puriFragment(V in [[stage_in]], constant float &t [[buffer(0)]]) {
          const float3 tint[5] = { float3(1.00,0.37,0.66), float3(1.00,0.60,0.35), float3(0.22,0.84,0.96), float3(0.24,0.48,1.00), float3(0.55,0.36,1.00) };
          float2 p = in.p;
          float r = length(p);
          float2 q = p + 0.16*float2(sin(p.y*3.1 + t*0.9), sin(p.x*2.7 - t*0.7));
          float3 sum = float3(0.80,0.86,1.00)*0.10, halo = float3(0.0);
          float all = 0.10, hs = 0.0;
          for (int i = 0; i < 5; i++) {
            float2 s = spot(float(i), t), d = q - s;
            float w = exp(-dot(d,d)*3.4);
            sum += tint[i]*w; all += w;
            float2 e = normalize(p + 0.0001) - normalize(s + 0.0001);
            float g = exp(-dot(e,e)*1.6);
            halo += tint[i]*g; hs += g;
          }
          float3 color = sum/all;
          float env = pow(max(0.0, 1.0 - p.x*p.x), 1.5);
          float y1 = env*0.34*sin(p.x*3.6 + t*2.1), y2 = env*0.24*sin(p.x*4.8 - t*1.6 + 1.3);
          float line = bell((p.y - y1)/0.05) + 0.6*bell((p.y - y2)/0.035);
          float haze = 0.42*bell((p.y - y1)/0.22) + 0.25*bell((p.y - y2)/0.18);
          color = mix(color, float3(1.0), clamp((line*0.9 + haze)*env, 0.0, 0.94));
          float z = sqrt(max(0.0, 1.0 - r*r));
          color = mix(color, float3(1.0), 0.45*pow(1.0 - z, 3.0));
          color += float3(0.26)*exp(-length((p - float2(-0.30,0.58))*float2(1.0,1.7))*5.0);
          float ball = 1.0 - smoothstep(0.985, 1.01, r);
          float glow = 0.62*exp(-max(0.0, r - 0.98)*13.0)*(1.0 - smoothstep(1.12, 1.27, r));
          float alpha = mix(glow, 0.97, ball);
          return float4(mix(halo/hs, saturate(color), ball) * alpha, alpha);
        }
        """
    }
}
