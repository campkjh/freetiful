import SwiftUI
import UIKit

/// 홈 왼쪽 끝을 오른쪽으로 끌면 비즈 화면이 손가락을 따라 나온다(웹 HomeSwipeTabs 의 왼쪽 끝 끌기)
struct HomeBizPull: UIViewRepresentable {
    let enabled: Bool
    @Environment(\.ftNav) private var nav

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.onWindow = { [weak c = context.coordinator, weak host = nav.host] in c?.install(on: host?.view) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.enabled = enabled }
    static func dismantleUIView(_ v: UIView, coordinator: Coordinator) { coordinator.pan.view?.removeGestureRecognizer(coordinator.pan) }

    private final class Probe: UIView {
        var onWindow: (() -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { onWindow?() }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var enabled = true
        let pan = UIPanGestureRecognizer()
        private var slide: FTLeftSlide?

        override init() {
            super.init()
            pan.addTarget(self, action: #selector(move))
            pan.delegate = self
            pan.maximumNumberOfTouches = 1
        }
        /// SwiftUI 화면을 담은 뷰에 단다(그 안의 스크롤보다 먼저 판단하게)
        func install(on host: UIView?) {
            guard let host, pan.view !== host else { return }
            host.addGestureRecognizer(pan)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard enabled, let view = g.view, !FTLayout.shared.isWide else { return false }
            return touch.location(in: view).x < view.safeAreaInsets.left + 56
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            let v = pan.velocity(in: pan.view)
            return enabled && v.x > 0 && v.x > abs(v.y) * 1.2 && FTNav.shared.root?.main.transitionCoordinator == nil
        }
        /// 왼쪽 끝에서 시작한 손가락은 이 끌기인지 먼저 본다 — 아니면 바로 스크롤로 넘어간다
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer && other.view is UIScrollView }

        @objc private func move() {
            guard let view = pan.view, let nav = FTNav.shared.root?.main else { return }
            let width = max(1, view.window?.bounds.width ?? view.bounds.width)
            let part = min(1, max(0, pan.translation(in: view).x / width))
            switch pan.state {
            case .began:
                let next = FTLeftSlide()
                slide = next
                nav.leftSlide = next
                FTNav.shared.push("/biz")
            case .changed: slide?.update(part)
            case .ended, .cancelled, .failed:
                let speed = pan.velocity(in: view).x
                if pan.state == .ended, part > 0.3 || (speed > 450 && part * width > 40) {
                    FTHaptic.tap()
                    slide?.completionSpeed = max(0.6, 1 - part * 0.4)
                    slide?.finish()
                } else {
                    slide?.completionSpeed = 0.9
                    slide?.cancel()
                }
                slide = nil
            default: break
            }
        }
    }
}

/// 비즈 화면이 왼쪽에서 들어오는 전환 — 홈은 그 30% 만큼만 밀리고, 맞닿은 끝은 흰 그라데이션으로 이어진다
final class FTLeftSlide: UIPercentDrivenInteractiveTransition, UIViewControllerAnimatedTransitioning {
    func transitionDuration(using ctx: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.32 }
    func animateTransition(using ctx: any UIViewControllerContextTransitioning) {
        guard let to = ctx.view(forKey: .to), let from = ctx.view(forKey: .from), let vc = ctx.viewController(forKey: .to) else { ctx.completeTransition(false); return }
        let box = ctx.containerView, width = box.bounds.width
        to.frame = ctx.finalFrame(for: vc)
        let edge = FTEdgeFade(frame: CGRect(x: width, y: 0, width: 48, height: box.bounds.height))
        let mover = UIView(frame: box.bounds)
        mover.addSubview(to)
        mover.addSubview(edge)
        box.addSubview(mover)
        mover.transform = CGAffineTransform(translationX: -width - 48, y: 0)
        UIView.animate(withDuration: transitionDuration(using: ctx), delay: 0, options: ctx.isInteractive ? .curveLinear : .curveEaseOut) {
            mover.transform = .identity
            from.transform = CGAffineTransform(translationX: width * 0.3, y: 0)
        } completion: { _ in
            from.transform = .identity
            if ctx.transitionWasCancelled { mover.removeFromSuperview() } else { box.addSubview(to); mover.removeFromSuperview() }
            ctx.completeTransition(!ctx.transitionWasCancelled)
        }
    }
}

/// 흰색 → 투명 띠
final class FTEdgeFade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let g = layer as? CAGradientLayer else { return }
        g.colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        g.startPoint = CGPoint(x: 0, y: 0.5); g.endPoint = CGPoint(x: 1, y: 0.5)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

/// 기기당 한 번 '비즈 페이지가 추가되었어요' — 비즈 화면이 왼쪽에서 '보잉' 엿보고 말풍선이 뜬다(5초). 스프링 값은 웹 BizSwipeHint 와 같다
final class HomeBizHintController: UIViewController {
    private enum Mode { case script, free, drag, closing, open, gone }
    private let biz = FTNav.shared.controller("/biz")
    private let peek = UIView()
    private let dim = UIView()
    private let bubble = UIHostingController(rootView: HomeBizBubble(shown: false, width: 300, onOpen: {}, onClose: {}))
    private weak var home: UIView?
    private let onDone: () -> Void
    private var link: CADisplayLink?
    private var mode = Mode.script
    private var x: CGFloat = 0, v: CGFloat = 0, to: CGFloat = 0, w: CGFloat = 16, z: CGFloat = 0.5
    private var start: CFTimeInterval = 0, last: CFTimeInterval = 0, closeAt = 4.54
    private var step = 0
    private var bubbleShown = false
    private var dragFrom: CGFloat = 0

    static func show(onDone: @escaping () -> Void) {
        guard let root = FTNav.shared.root, root.presentedViewController == nil else { onDone(); return }
        let c = HomeBizHintController(onDone: onDone)
        c.home = root.tabs.page?.view
        c.modalPresentationStyle = .overFullScreen
        root.present(c, animated: false)
    }
    private init(onDone: @escaping () -> Void) { self.onDone = onDone; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private var width: CGFloat { view.bounds.width }
    /// 말풍선 글이 안 잘리게 좁은 폰에선 덜 나온다
    private var rest: CGFloat { max(width * 0.15, min(width * 0.185, width - 306)) }

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(biz)
        peek.addSubview(biz.view)
        biz.view.isUserInteractionEnabled = false
        biz.didMove(toParent: self)
        let edge = FTEdgeFade()
        edge.tag = 7
        peek.addSubview(edge)
        view.addSubview(peek)
        dim.backgroundColor = .black
        dim.alpha = 0
        dim.isUserInteractionEnabled = false
        view.addSubview(dim)
        addChild(bubble)
        bubble.view.backgroundColor = .clear
        view.addSubview(bubble.view)
        bubble.didMove(toParent: self)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        peek.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged)))
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard peek.transform.isIdentity || peek.bounds.size != view.bounds.size else { return }
        peek.transform = .identity
        peek.frame = view.bounds
        biz.view.frame = peek.bounds
        peek.viewWithTag(7)?.frame = CGRect(x: width, y: 0, width: 48, height: view.bounds.height)
        dim.frame = view.bounds
        paint()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIView.animate(withDuration: 0.36, delay: 0, options: .curveEaseOut) { self.dim.alpha = 0.14 }
        if UIAccessibility.isReduceMotionEnabled {
            x = rest; to = rest; mode = .free; step = 3; closeAt = 5; showBubble()
        }
        link = CADisplayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
    }

    private func paint() {
        let n = max(0, min(width, x))
        peek.transform = CGAffineTransform(translationX: n - width, y: 0)
        peek.viewWithTag(7)?.alpha = min(1, n / 48)
        let size = bubble.sizeThatFits(in: CGSize(width: width - rest - 6, height: 200))
        bubble.view.bounds.size = size
        bubble.view.center = CGPoint(x: n + 2 + size.width / 2, y: view.bounds.height * 0.46)
        if mode != .closing, mode != .gone { home?.transform = CGAffineTransform(translationX: max(0, x) * 0.3, y: 0) }
    }
    private func showBubble() {
        bubbleShown = true
        setBubble(true)
    }
    private func setBubble(_ on: Bool) {
        bubble.rootView = HomeBizBubble(shown: on, width: max(200, width - rest - 6), onOpen: { [weak self] in self?.open() }, onClose: { [weak self] in self?.close() })
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard mode != .gone, mode != .open else { return }
        if start == 0 { start = link.timestamp; last = link.timestamp }
        let t = link.timestamp - start
        let dt = min(0.05, link.timestamp - last)
        last = link.timestamp
        if mode == .script {
            // 보잉(19%) → 쏙(3.5%) → 보잉(제자리)
            let plan: [(at: Double, to: CGFloat, w: CGFloat, z: CGFloat)] = [(0.12, width * 0.19, 16, 0.5), (0.52, width * 0.035, 18, 0.55), (0.86, rest, 15, 0.45)]
            while step < plan.count, t >= plan[step].at { to = plan[step].to; w = plan[step].w; z = plan[step].z; step += 1 }
            if step == plan.count { mode = .free }
        }
        if !bubbleShown, t >= 1.05, mode == .script || mode == .free { showBubble() }
        if mode == .free, t >= closeAt { close() }
        guard mode != .drag else { return }
        for _ in 0..<8 {
            let h = CGFloat(dt / 8)
            v += (w * w * (to - x) - 2 * z * w * v) * h
            x += v * h
        }
        paint()
        if mode == .closing, abs(x) < 0.5, abs(v) < 30 { finish() }
    }

    private func close() {
        guard mode != .closing, mode != .open, mode != .gone else { return }
        mode = .closing
        to = 0; w = 15; z = 1
        setBubble(false)
        UIView.animate(withDuration: 0.36) { self.dim.alpha = 0; self.home?.transform = .identity }
    }
    private func open() {
        guard mode != .open, mode != .gone else { return }
        mode = .open
        setBubble(false)
        FTHaptic.tap()
        UIView.animate(withDuration: 0.28, delay: 0, options: .curveEaseOut) {
            self.dim.alpha = 0
            self.peek.transform = .identity
            self.home?.transform = CGAffineTransform(translationX: self.width * 0.3, y: 0)
        } completion: { _ in
            self.home?.transform = .identity
            self.finish { FTNav.shared.push("/biz", animated: false) }
        }
    }
    private func finish(_ then: (() -> Void)? = nil) {
        guard mode != .gone else { return }
        mode = .gone
        link?.invalidate()
        link = nil
        home?.transform = .identity
        if let then { then() }   // 비즈 화면이 뒤에 먼저 선 다음 걷는다(번쩍임 없이)
        dismiss(animated: false) { self.onDone() }
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        if g.location(in: view).x <= x { open() } else { close() }
    }
    @objc private func dragged(_ g: UIPanGestureRecognizer) {
        guard mode == .free || mode == .drag || mode == .script else { return }
        let dx = g.translation(in: view).x
        switch g.state {
        case .began: mode = .drag; dragFrom = x
        case .changed: x = max(0, min(width, dragFrom + (dx < 0 ? dx * 0.6 : dx))); v = 0; paint()
        default:
            let speed = g.velocity(in: view).x
            if x > width * 0.45 || (dx > 30 && speed > 450) { mode = .free; open(); return }
            mode = .free
            if dx < -24 || speed < -450 { close(); return }
            to = rest; w = 15; z = 0.6
            closeAt = last - start + 2.6
        }
    }
}

struct HomeBizBubble: View {
    let shown: Bool
    let width: CGFloat
    let onOpen: () -> Void
    let onClose: () -> Void
    var body: some View {
        ZStack {
            if shown {
                FTBubble(tail: .left, onClose: onClose, action: onOpen) {
                    Image("web-icons-biz-folder").resizable().scaledToFit().frame(width: 28, height: 28)
                } title: {
                    FTBubbleTitle("비즈 페이지가 추가되었어요", colors: FTBubbleTitle.sky)
                } sub: {
                    Text("왼쪽 끝을 밀면 언제든 열려요").ft(15, .medium, .ftSub, ls: -0.2)
                }
                .transition(.ftBubble(UnitPoint(x: 0, y: 0.5)))
            }
        }
        .animation(shown ? .spring(response: 0.42, dampingFraction: 0.62) : .easeIn(duration: 0.18), value: shown)
        .frame(width: min(300, width), height: 90)
    }
}
