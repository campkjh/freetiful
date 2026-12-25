import SwiftUI
import UIKit

/// 채팅이 비었을 때의 말풍선 두 개 — 앞(아래)에서 새로 튀어 들어오고, 앞에 있던 것은 뒤(위)로 밀려 올라가고, 뒤에 있던 것은 사라진다(웹 ChatEmptyBubbles)
struct ChatEmptyBubbles: UIViewRepresentable {
    var size: CGFloat = 176
    func makeUIView(context: Context) -> BubblesView { BubblesView(size) }
    func updateUIView(_ v: BubblesView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BubblesView, context: Context) -> CGSize? { uiView.intrinsicContentSize }

    final class BubblesView: UIView {
        private let size: CGFloat, bubble: CGFloat, shift: CGFloat
        private let dark: CALayer, darkGhost: CALayer, blue: CALayer, blueGhost: CALayer

        init(_ size: CGFloat) {
            self.size = size
            bubble = size * 0.64
            shift = bubble * 0.44
            dark = Self.make(bubble, UIColor(ft: 0x2B313D), flip: false); darkGhost = Self.make(bubble, UIColor(ft: 0x2B313D), flip: false)
            blue = Self.make(bubble, UIColor(ft: 0x3180F7), flip: true); blueGhost = Self.make(bubble, UIColor(ft: 0x3180F7), flip: true)
            super.init(frame: CGRect(x: 0, y: 0, width: size, height: size * 0.64 * 1.44))
            for l in [darkGhost, blueGhost, dark, blue] { l.anchorPoint = CGPoint(x: 0.5, y: 0.85); layer.addSublayer(l) }
            dark.position = CGPoint(x: bubble / 2, y: bubble * 0.85); darkGhost.position = dark.position
            blue.position = CGPoint(x: size - bubble / 2, y: shift + bubble * 0.85); blueGhost.position = CGPoint(x: blue.position.x, y: bubble * 0.85)
            dark.zPosition = 2; blue.zPosition = 4; darkGhost.opacity = 0; blueGhost.opacity = 0
            isAccessibilityElement = false
            isUserInteractionEnabled = false
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override var intrinsicContentSize: CGSize { CGSize(width: size, height: bubble + shift) }

        private static func make(_ side: CGFloat, _ color: UIColor, flip: Bool) -> CALayer {
            let k = side / 24
            let p = UIBezierPath()
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (flip ? 24 - x : x) * k, y: y * k) }
            p.move(to: at(12, 2.259))
            p.addCurve(to: at(2.186, 11.181), controlPoint1: at(6.589, 2.259), controlPoint2: at(2.186, 6.261))
            p.addCurve(to: at(5.557, 18.002), controlPoint1: at(2.186, 13.287), controlPoint2: at(3.077, 16.153))
            p.addLine(to: at(5.265, 21.058))
            p.addCurve(to: at(5.541, 21.637), controlPoint1: at(5.243, 21.287), controlPoint2: at(5.349, 21.509))
            p.addCurve(to: at(5.886, 21.741), controlPoint1: at(5.645, 21.707), controlPoint2: at(5.766, 21.741))
            p.addCurve(to: at(6.182, 21.667), controlPoint1: at(5.988, 21.741), controlPoint2: at(6.089, 21.716))
            p.addLine(to: at(9.365, 19.956))
            p.addCurve(to: at(12.001, 20.103), controlPoint1: at(9.762, 19.995), controlPoint2: at(10.925, 20.103))
            p.addCurve(to: at(21.815, 11.181), controlPoint1: at(17.412, 20.103), controlPoint2: at(21.815, 16.101))
            p.addCurve(to: at(12, 2.259), controlPoint1: at(21.814, 6.261), controlPoint2: at(17.411, 2.259))
            p.close()
            let shape = CAShapeLayer()
            shape.path = p.cgPath
            shape.fillColor = color.cgColor
            shape.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let dots = CAShapeLayer()
            let d = UIBezierPath()
            for x in [7.532, 11.998, 16.461] { let c = at(x, 11.19); d.move(to: CGPoint(x: c.x + 1.24 * k, y: c.y)); d.addArc(withCenter: c, radius: 1.24 * k, startAngle: 0, endAngle: .pi * 2, clockwise: true) }
            dots.path = d.cgPath
            dots.fillColor = UIColor.white.cgColor
            shape.addSublayer(dots)
            return shape
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }
            let begin = CACurrentMediaTime()
            let ease = CAMediaTimingFunction(controlPoints: 0.34, 1.2, 0.4, 1)
            let r = CGFloat.pi / 180
            // (때, 세로, 크기, 기울기, 짙기, 앞뒤)
            run(dark, begin, ease, [(0, 0, 1, 0, 1, 2), (0.349, 0, 1, 0, 1, 2), (0.35, shift + 7, 0.8, -11 * r, 0, 4), (0.41, shift - 2, 1.07, 4 * r, 1, 4), (0.45, shift, 0.98, -1.5 * r, 1, 4),
                                    (0.48, shift, 1, 0, 1, 4), (0.85, shift, 1, 0, 1, 4), (0.98, 0, 1, 0, 1, 2), (1, 0, 1, 0, 1, 2)])
            run(blue, begin, ease, [(0, 0, 1, 0, 1, 4), (0.35, 0, 1, 0, 1, 4), (0.48, -shift, 1, 0, 1, 2), (0.849, -shift, 1, 0, 1, 2), (0.85, 7, 0.8, 11 * r, 0, 4), (0.91, -2, 1.07, -4 * r, 1, 4),
                                    (0.95, 0, 0.98, 1.5 * r, 1, 4), (0.98, 0, 1, 0, 1, 4), (1, 0, 1, 0, 1, 4)])
            fade(darkGhost, begin, [0, 0.349, 0.35, 0.48, 1], [0, 0, 1, 0, 0])
            fade(blueGhost, begin, [0, 0.849, 0.85, 0.98, 1], [0, 0, 1, 0, 0])
        }

        private func run(_ l: CALayer, _ begin: CFTimeInterval, _ ease: CAMediaTimingFunction, _ k: [(t: Double, y: CGFloat, s: CGFloat, a: CGFloat, o: Double, z: CGFloat)]) {
            func make(_ path: String, _ values: [Any]) -> CAKeyframeAnimation {
                let a = CAKeyframeAnimation(keyPath: path)
                a.values = values
                a.keyTimes = k.map { NSNumber(value: $0.t) }
                a.timingFunctions = Array(repeating: ease, count: k.count - 1)
                return a
            }
            let depth = make("zPosition", k.map(\.z))
            depth.calculationMode = .discrete
            depth.keyTimes = k.map { NSNumber(value: $0.t) } + [1]
            depth.timingFunctions = nil
            let g = CAAnimationGroup()
            g.animations = [make("transform.translation.y", k.map(\.y)), make("transform.scale", k.map(\.s)), make("transform.rotation.z", k.map(\.a)), make("opacity", k.map(\.o)), depth]
            g.duration = 1.8
            g.repeatCount = .infinity
            g.beginTime = begin
            g.isRemovedOnCompletion = false
            l.add(g, forKey: "run")
        }
        private func fade(_ l: CALayer, _ begin: CFTimeInterval, _ times: [NSNumber], _ values: [Double]) {
            let a = CAKeyframeAnimation(keyPath: "opacity")
            a.values = values
            a.keyTimes = times
            a.duration = 1.8
            a.repeatCount = .infinity
            a.beginTime = begin
            a.isRemovedOnCompletion = false
            l.add(a, forKey: "run")
        }
    }
}

/// 목록이 비었을 때
struct ChatEmptyList: View {
    let title: String
    var message: String?
    var button: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            ChatEmptyBubbles(size: 176).padding(.bottom, 24)
            Text(title).ft(16, .bold, Color(ft: 0x2B313D))
            if let message { Text(message).ft(13, .regular, Color(ft: 0xA4ABBA), lh: 1.5).multilineTextAlignment(.center).padding(.top, 6) }
            if let button { FTPill(title: button, fg: .white, bg: .ftBlue, height: 44, action: action).padding(.top, 14) }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

/// 두 칸 배치에서 아직 방을 안 골랐을 때 오른쪽(웹 PC 판과 같은 모습)
struct ChatSplitEmpty: View {
    /// 공용 빈 안내 위에 얹는다 — 목록이 보일 때 · 펼칠 때 · 방이 닫힐 때마다 부른다
    @MainActor
    static func dress(_ host: UIViewController?) {
        var vc = host
        while let now = vc, !(now is FTTabPage) { vc = now.parent }
        guard let empty = (vc as? FTTabPage)?.detail?.viewControllers.first as? FTSplitEmptyController, empty.children.isEmpty else { return }
        let cover = UIHostingController(rootView: ChatSplitEmpty())
        empty.addChild(cover)
        cover.view.frame = empty.view.bounds
        cover.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        empty.view.addSubview(cover.view)
        cover.didMove(toParent: empty)
    }

    var body: some View {
        VStack(spacing: 0) {
            ChatEmptyBubbles(size: 190).padding(.bottom, 20)
            Text("이어가던 대화를 다시 시작해 볼까요?").ft(16, .bold, Color(ft: 0x2B313D))
            Text("대화를 선택하고 자유롭게 이야기해 보세요.").ft(13, .regular, Color(ft: 0xA4ABBA)).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
    }
}
