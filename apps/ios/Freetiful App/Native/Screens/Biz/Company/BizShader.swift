import MetalKit
import SwiftUI

/// 웹 CeoSilk · CeoSpace 의 WebGL 자리 — 화면 가득 칠하는 조각 셰이더 하나. 셰이더 글은 앱이 켜진 뒤 뒤쪽에서 옮긴다 —
/// 첫 장이 그려져야 서서히 나타나고, 그 전 · 못 그리는 기기에서는 뒤에 깐 그라데이션이 그대로 보인다
struct BizShader {
    /// `fragment float4 bizPixel(BizOut in [[stage_in]], constant float4 *u [[buffer(0)]] …)` — 좌표는 웹처럼 왼쪽 아래가 0
    let code: String
    /// 첫 장(움직임 줄이기면 이 한 장)의 시각
    let start: Double
    /// 1pt 를 몇 칸으로 그릴지 — 부드러운 그림이라 줄여 그리고 늘린다
    let scale: CGFloat
    var maxPixels: CGFloat = 560_000
    /// (그림 칸 크기, 화면 크기, 시각) → 셰이더가 읽는 값
    let values: (CGSize, CGSize, Float) -> [SIMD4<Float>]
    var table: ((MTLDevice) -> MTLTexture?)?
    /// 점을 하나하나 찍는 그림(바닥글 지구본)이면 그 점들 — 셰이더의 `bizDot` 이 자리를 정하고, 점 사이로는 뒤가 비친다
    var dots: (@Sendable () -> [SIMD4<Float>])?

    static let head = """
    #include <metal_stdlib>
    using namespace metal;
    struct BizOut { float4 pos [[position]]; };
    vertex BizOut bizCorner(uint id [[vertex_id]]) {
      BizOut o; o.pos = float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0); return o;
    }

    """
}

/// 보일 때만 초당 30장. 움직임 줄이기면 한 장만 그린다
struct BizShaderView: UIViewRepresentable {
    let shader: BizShader
    var active = true
    @Environment(\.accessibilityReduceMotion) private var still

    func makeUIView(context: Context) -> BizShaderCanvas { BizShaderCanvas(shader) }
    func updateUIView(_ view: BizShaderCanvas, context: Context) { view.run = active && !still }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BizShaderCanvas, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions(by: .zero) }
}

final class BizShaderCanvas: MTKView, MTKViewDelegate {
    private static let gpu = MTLCreateSystemDefaultDevice()
    private static let queue = gpu?.makeCommandQueue()
    private static var ready: [String: MTLRenderPipelineState] = [:]

    private let shader: BizShader
    private var pipeline: MTLRenderPipelineState?
    private var table: MTLTexture?
    private var dots: MTLBuffer?
    private var dotCount = 0
    private var time: Double
    private var last: CFTimeInterval = 0
    var run = false { didSet { if run != oldValue { sync() } } }

    init(_ shader: BizShader) {
        self.shader = shader
        time = shader.start
        super.init(frame: .zero, device: Self.gpu)
        colorPixelFormat = .bgra8Unorm
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        autoResizeDrawable = false
        preferredFramesPerSecond = 30
        isPaused = true
        enableSetNeedsDisplay = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = shader.dots == nil
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        alpha = 0
        delegate = self
        Task { await prepare() }
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    private func prepare() async {
        guard let gpu = Self.gpu else { return }
        if let hit = Self.ready[shader.code] {
            pipeline = hit
        } else {
            guard let library = try? await gpu.makeLibrary(source: BizShader.head + shader.code, options: nil) else { return }
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: shader.dots == nil ? "bizCorner" : "bizDot")
            plan.fragmentFunction = library.makeFunction(name: "bizPixel")
            let ink = plan.colorAttachments[0]!
            ink.pixelFormat = .bgra8Unorm
            if shader.dots != nil {
                ink.isBlendingEnabled = true
                ink.destinationRGBBlendFactor = .oneMinusSourceAlpha
                ink.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            guard let made = try? await gpu.makeRenderPipelineState(descriptor: plan) else { return }
            Self.ready[shader.code] = made
            pipeline = made
        }
        table = shader.table?(gpu)
        if let make = shader.dots {
            let list = await Task.detached(priority: .utility, operation: make).value
            dots = gpu.makeBuffer(bytes: list, length: MemoryLayout<SIMD4<Float>>.stride * max(1, list.count))
            dotCount = list.count
        }
        sync()
        if isPaused { draw() }
    }

    private func sync() {
        last = 0
        isPaused = !(run && window != nil && pipeline != nil)
    }
    override func didMoveToWindow() { super.didMoveToWindow(); sync() }

    /// 크기가 바뀌면 그림이 지워지므로 멈춰 있어도 바로 한 장 다시 그린다
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        var k = shader.scale
        let area = bounds.width * bounds.height * k * k
        if area > shader.maxPixels { k *= (shader.maxPixels / area).squareRoot() }
        let size = CGSize(width: (bounds.width * k).rounded(), height: (bounds.height * k).rounded())
        guard size != drawableSize else { return }
        drawableSize = size
        if isPaused { draw() }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard let pipeline, window != nil, drawableSize.width > 1, bounds.width > 1, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = Self.queue?.makeCommandBuffer(), let pen = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        if !isPaused { time += last == 0 ? 0 : min(now - last, 0.05) }   // 쉬다 돌아와도 한 번에 건너뛰지 않게
        last = now
        let values = shader.values(drawableSize, bounds.size, Float(time))
        pen.setRenderPipelineState(pipeline)
        pen.setFragmentBytes(values, length: MemoryLayout<SIMD4<Float>>.stride * values.count, index: 0)
        if let table { pen.setFragmentTexture(table, index: 0) }
        if let dots {
            pen.setVertexBytes(values, length: MemoryLayout<SIMD4<Float>>.stride * values.count, index: 0)
            pen.setVertexBuffer(dots, offset: 0, index: 1)
            pen.drawPrimitives(type: .point, vertexStart: 0, vertexCount: dotCount)
        } else {
            pen.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        pen.endEncoding()
        buffer.present(drawable)
        buffer.commit()
        if alpha == 0 { UIView.animate(withDuration: 1.4, delay: 0, options: .curveEaseOut) { self.alpha = 1 } }
    }
}

/// CSS linear-gradient 와 같은 각도 · 길이
struct BizGradient: View {
    let angle: Double
    let stops: [Gradient.Stop]
    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width, 1), h = max(g.size.height, 1)
            let dx = sin(angle * .pi / 180), dy = -cos(angle * .pi / 180)
            let half = (abs(w * dx) + abs(h * dy)) / 2
            LinearGradient(stops: stops, startPoint: UnitPoint(x: 0.5 - dx * half / w, y: 0.5 - dy * half / h), endPoint: UnitPoint(x: 0.5 + dx * half / w, y: 0.5 + dy * half / h))
        }
    }
}
