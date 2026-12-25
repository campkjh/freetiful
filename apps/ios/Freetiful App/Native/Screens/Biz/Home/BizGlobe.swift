import MetalKit
import SwiftUI

/// 바닥글의 점 지구본(웹 TossChrome.globe) — 위선 · 경선은 멈춰 있고 대륙 점만 극축을 따라 천천히 돈다(초당 1.2도)
struct BizGlobe: View {
    let size: CGSize
    @State private var live = false
    @State private var near = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            Canvas { c, s in
                let r = s.width * 0.5083, center = CGPoint(x: s.width / 2, y: r + 1)
                func line(_ pts: [(Double, Double)]) {
                    var p = Path(), pen = false
                    for (lat, lon) in pts {
                        let v = Globe.point(lat, lon)
                        guard v.z >= 0 else { pen = false; continue }
                        let at = CGPoint(x: center.x + r * v.x, y: center.y - r * v.y)
                        if pen { p.addLine(to: at) } else { p.move(to: at); pen = true }
                    }
                    c.stroke(p, with: .color(.white.opacity(0.42)), lineWidth: 1)
                }
                for lon in stride(from: 0.0, to: 360, by: 10) { line(stride(from: -90.0, through: 90, by: 2).map { ($0, lon) }) }
                for lat in stride(from: -75.0, through: 75, by: 15) { line(stride(from: -180.0, through: 180, by: 2).map { (lat, $0) }) }
            }
            if near { Dots(live: live && !still).transition(.opacity) }
        }
        .frame(width: size.width, height: size.height)
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 0.9)], startPoint: .top, endPoint: .bottom) }
        .bizLive($live)
        .bizNear(1) { on in withAnimation(.easeOut(duration: 0.3)) { near = on } }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private struct Dots: UIViewRepresentable {
        let live: Bool
        func makeCoordinator() -> Globe { Globe() }
        func makeUIView(context: Context) -> MTKView {
            let v = MTKView(frame: .zero, device: Globe.device)
            v.colorPixelFormat = .bgra8Unorm
            v.isOpaque = false
            v.backgroundColor = .clear
            v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            v.isPaused = true
            v.isUserInteractionEnabled = false
            v.delegate = context.coordinator
            Task { await context.coordinator.prepare(v) }
            return v
        }
        func updateUIView(_ v: MTKView, context: Context) {
            context.coordinator.last = 0
            if v.isPaused == live { v.isPaused = !live }
        }
    }
}

@MainActor
private final class Globe: NSObject, MTKViewDelegate {
    static let device = MTLCreateSystemDefaultDevice()
    /// 북극이 보는 쪽으로 기운 각
    nonisolated static let tilt = 24.5 * Double.pi / 180
    var last = 0.0
    private var turn = 0.6
    private lazy var queue = Self.device?.makeCommandQueue()
    private var pipe: MTLRenderPipelineState?
    private var dots: MTLBuffer?
    private var count = 0

    nonisolated static func point(_ lat: Double, _ lon: Double) -> (x: Double, y: Double, z: Double) {
        let a = lat * .pi / 180, o = lon * .pi / 180, y = sin(a), z = cos(a) * cos(o)
        return (cos(a) * sin(o), y * cos(tilt) - z * sin(tilt), y * sin(tilt) + z * cos(tilt))
    }

    func prepare(_ view: MTKView) async {
        guard let device = Self.device else { return }
        let list = await Task.detached(priority: .utility) { Self.build() }.value
        guard !list.isEmpty, let lib = try? await device.makeLibrary(source: Self.shader, options: nil) else { return }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "land"); d.fragmentFunction = lib.makeFunction(name: "dot")
        let c = d.colorAttachments[0]!
        c.pixelFormat = view.colorPixelFormat; c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipe = try? await device.makeRenderPipelineState(descriptor: d)
        dots = device.makeBuffer(bytes: list, length: MemoryLayout<SIMD3<Float>>.stride * list.count)
        count = list.count
        // 멈춘 그림에서도 점이 보이게 한 장
        if view.isPaused { view.draw() }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if last > 0 { turn += min(0.1, now - last) * 1.2 * .pi / 180 }
        last = view.isPaused ? 0 : now
        guard let pipe, let dots, view.bounds.width > 0, let pass = view.currentRenderPassDescriptor, let buffer = queue?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let w = Float(view.bounds.width), h = Float(view.bounds.height), px = Float(view.contentScaleFactor)
        var u = [SIMD4<Float>(w, h, Float(turn), max(1.1, w / 720) * px), SIMD4(Float(cos(Self.tilt)), Float(sin(Self.tilt)), 0, 0)]
        e.setRenderPipelineState(pipe)
        e.setVertexBytes(&u, length: MemoryLayout<SIMD4<Float>>.stride * 2, index: 0)
        e.setVertexBuffer(dots, offset: 0, index: 1)
        e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count)
        e.endEncoding()
        if let drawable = view.currentDrawable { buffer.present(drawable) }
        buffer.commit()
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Dot { float4 at [[position]]; float size [[point_size]]; };
    vertex Dot land(uint id [[vertex_id]], constant float4 *U [[buffer(0)]], constant float3 *P [[buffer(1)]]) {
        Dot o; o.at = float4(2, 2, 0, 1); o.size = U[0].w;
        float3 p = P[id];
        float W = U[0].x, H = U[0].y, R = W * 0.5083, lo = p.z + U[0].z, x = p.x * sin(lo), z = p.x * cos(lo);
        if (p.y * U[1].y + z * U[1].x <= 0.02) return o;
        float2 at = float2(W / 2 + R * x, R + 1 - R * (p.y * U[1].x - z * U[1].y));
        o.at = float4(at.x / W * 2 - 1, 1 - at.y / H * 2, 0, 1);
        return o;
    }
    fragment float4 dot(Dot in [[stage_in]]) { return float4(0.92); }
    """

    // MARK: 대륙 점

    /// 위도 줄마다 같은 호 길이 간격으로 찍고 대륙 안에 든 것만 — (cos 위도, sin 위도, 경도)
    nonisolated private static func build() -> [SIMD3<Float>] {
        let step = 1.05, polys = lands.map { l in stride(from: 0, to: l.count, by: 2).map { (Double(l[$0]), Double(l[$0 + 1])) } }
        let boxes = polys.map { p in (p.map(\.0).min()!, p.map(\.0).max()!, p.map(\.1).min()!, p.map(\.1).max()!) }
        func inside(_ x: Double, _ y: Double, _ p: [(Double, Double)]) -> Bool {
            var hit = false, j = p.count - 1
            for i in p.indices { if (p[i].1 > y) != (p[j].1 > y), x < (p[j].0 - p[i].0) * (y - p[i].1) / (p[j].1 - p[i].1) + p[i].0 { hit.toggle() }; j = i }
            return hit
        }
        var out: [SIMD3<Float>] = []
        for lat in stride(from: -58.0, through: 84, by: step) {
            let c = cos(lat * .pi / 180), s = sin(lat * .pi / 180), near = boxes.indices.filter { lat >= boxes[$0].2 && lat <= boxes[$0].3 }
            guard !near.isEmpty else { continue }
            for lon in stride(from: -180.0, to: 180, by: step / max(0.12, c)) where near.contains(where: { lon >= boxes[$0].0 && lon <= boxes[$0].1 && inside(lon, lat, polys[$0]) }) {
                out.append(SIMD3(Float(c), Float(s), Float(lon * .pi / 180)))
            }
        }
        return out
    }
    /// 손으로 잡은 거친 대륙 모양(경도, 위도가 번갈아)
    nonisolated private static let lands: [[Int]] = [
        /* 북아메리카 */ [-168, 66, -162, 70, -140, 70, -125, 70, -95, 72, -80, 73, -65, 62, -56, 52, -66, 45, -70, 42, -76, 35, -81, 31, -80, 25, -83, 29, -90, 30, -97, 27, -97, 21, -90, 21, -87, 15, -83, 10, -79, 8, -85, 12, -92, 15, -105, 20, -112, 30, -117, 33, -124, 40, -125, 48, -135, 58, -150, 60, -165, 60],
        /* 그린란드 */ [-73, 78, -60, 82, -30, 83, -20, 75, -22, 70, -42, 60, -50, 64, -56, 72],
        /* 남아메리카 */ [-80, 9, -72, 12, -62, 10, -50, 0, -35, -6, -38, -13, -40, -22, -48, -26, -53, -34, -58, -38, -65, -42, -68, -52, -72, -50, -75, -40, -72, -30, -70, -18, -76, -14, -81, -5, -80, 1],
        /* 유럽(스칸디나비아 포함) */ [-10, 36, -9, 43, -2, 44, -5, 48, 2, 51, 5, 53, 8, 57, 10, 54, 12, 56, 18, 60, 22, 65, 15, 68, 25, 71, 40, 68, 45, 60, 40, 48, 30, 45, 28, 41, 23, 37, 18, 40, 12, 44, 13, 38, 8, 44, 3, 43, -2, 37],
        /* 영국 */ [-6, 50, 1, 51, 2, 53, -1, 58, -5, 58, -6, 54],
        /* 아프리카 */ [-17, 21, -10, 30, -5, 36, 10, 37, 20, 32, 32, 31, 35, 28, 43, 12, 51, 12, 42, -2, 40, -10, 35, -23, 32, -29, 20, -35, 17, -30, 12, -17, 13, -6, 9, 4, -5, 5, -12, 8, -17, 14],
        /* 마다가스카르 */ [44, -25, 47, -25, 50, -15, 49, -12, 44, -17],
        /* 아라비아 */ [35, 28, 38, 20, 43, 13, 53, 16, 59, 22, 56, 26, 50, 30, 48, 30, 40, 32],
        /* 아시아 */ [26, 41, 40, 42, 45, 40, 48, 30, 56, 26, 62, 25, 67, 24, 72, 20, 77, 8, 80, 15, 88, 22, 92, 22, 98, 16, 100, 5, 104, 1, 104, 10, 109, 12, 108, 20, 117, 24, 122, 30, 121, 37, 126, 38, 129, 35, 130, 43, 140, 48, 142, 54, 135, 55, 140, 60, 160, 62, 163, 70, 180, 68, 180, 72, 140, 73, 110, 77, 100, 78, 80, 73, 70, 73, 60, 69, 45, 68, 40, 68, 45, 60, 40, 48, 30, 45],
        /* 일본 */ [130, 31, 135, 34, 140, 36, 142, 40, 141, 45, 145, 44, 140, 41, 137, 37, 132, 34],
        /* 수마트라 · 자바 */ [95, 5, 105, -6, 115, -8, 120, -9, 125, -8, 120, -5, 106, -3, 100, 2],
        /* 보르네오 */ [109, 2, 117, 7, 119, 1, 116, -4, 110, -3],
        /* 뉴기니 */ [131, -1, 141, -3, 150, -10, 141, -9, 135, -4],
        /* 오스트레일리아 */ [114, -22, 122, -18, 130, -12, 137, -12, 142, -11, 145, -15, 153, -25, 150, -37, 140, -38, 135, -34, 130, -32, 115, -34, 113, -26],
    ]
}
