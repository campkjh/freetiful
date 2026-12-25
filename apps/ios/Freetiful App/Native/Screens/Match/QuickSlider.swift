import Observation
import SwiftUI
import UIKit

/// 사회자 카드 줄의 움직임 — 위치를 손가락과 용수철로 직접 굴린다(웹 QmProCarousel 과 같은 식).
/// 시스템 스크롤은 미끄러지는 중에 누르면 멈추기로만 먹어 체크가 안 되고, 끝에서 멈추는 속도도 바꿀 수 없다
@MainActor
@Observable
final class QuickSlider {
    /// 줄이 앞으로 간 거리(0 = 첫 카드). 끝을 넘으면 넘친 만큼 고무줄로 보인다
    private(set) var pos: CGFloat = 0
    /// 보는 카드(점 표시)
    private(set) var active = 0

    @ObservationIgnored private var count = 0
    @ObservationIgnored private var step: CGFloat = 1
    @ObservationIgnored private var end: CGFloat = 0
    @ObservationIgnored private var width: CGFloat = 390
    @ObservationIgnored private var speed: CGFloat = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var frame: ((Double) -> Bool)?
    @ObservationIgnored private var began: CFTimeInterval = 0
    @ObservationIgnored private var grabbed: CGFloat = 0
    /// 끄는 중 · 연출 중에는 카드 누르기를 받지 않는다
    @ObservationIgnored private(set) var dragging = false
    @ObservationIgnored private(set) var locked = false
    @ObservationIgnored private var held = false

    /// 멈추는 세기 — 임계 감쇠 용수철의 고유 진동수(rad/s). 작을수록 끝이 더 길게 천천히 닿는다
    private static let settle: CGFloat = 8

    // MARK: 자리

    /// 카드 폭 · 틈 · 줄 폭이 정해지거나 바뀔 때(접고 펼 때) — 보던 카드를 그대로 둔다
    func layout(count: Int, card: CGFloat, gap: CGFloat, inset: CGFloat, width: CGFloat) {
        let step = card + gap, end = max(0, inset * 2 + CGFloat(count) * step - gap - width)
        guard count != self.count || step != self.step || end != self.end || width != self.width else { return }
        self.count = count; self.step = step; self.end = end; self.width = width
        guard !locked else { return }
        stop()
        pos = at(active)
    }
    func reset() {
        stop()
        locked = false; dragging = false; held = false
        pos = 0; active = 0; speed = 0
    }
    private func at(_ i: Int) -> CGFloat { min(CGFloat(max(0, min(count - 1, i))) * step, end) }
    /// 몇 번째 카드쯤인지(소수) — 끝 쪽 칸은 줄 끝에서 멈추므로 칸 자리를 끝으로 자른 값으로 잰다
    func place(_ p: CGFloat) -> CGFloat {
        let x = min(end, max(0, p))
        var k = 0
        while k < count - 1, at(k + 1) <= x { k += 1 }
        let a = at(k), b = k < count - 1 ? at(k + 1) : a
        return CGFloat(k) + (b > a ? min(1, max(0, (x - a) / (b - a))) : 0)
    }
    /// 가운데 아닌 카드는 0.9배 — 걸친 두 카드가 1 ↔ 0.9 를 나눠 갖는다
    func scale(_ i: Int, _ f: CGFloat) -> CGFloat {
        let k = Int(f), t = f - CGFloat(k)
        return 1 - 0.1 * (i == k ? t : i == k + 1 ? 1 - t : 1)
    }
    private func move(to p: CGFloat) {
        pos = p
        let now = max(0, min(count - 1, Int(place(p).rounded())))
        if now != active { active = now }
    }

    // 끝을 넘겨 끌면 갈수록 덜 따라온다(iOS 와 같은 식)
    private func rubber(_ o: CGFloat) -> CGFloat { (1 - 1 / (o * 0.55 / width + 1)) * width }
    private func unrubber(_ r: CGFloat) -> CGFloat { r >= width * 0.999 ? width * 50 : (1 / (1 - r / width) - 1) * (width / 0.55) }
    private func bent(_ r: CGFloat) -> CGFloat { r < 0 ? -rubber(-r) : r > end ? end + rubber(r - end) : r }
    private func straight(_ p: CGFloat) -> CGFloat { p < 0 ? -unrubber(-p) : p > end ? end + unrubber(p - end) : p }

    // MARK: 손가락

    /// 닿는 순간 — 미끄러지던 줄이 그 자리에 선다
    func touch() {
        guard !locked else { return }
        held = link != nil
        stop()
        speed = 0
    }
    /// 끌지 않고 뗐다 — 누른 카드가 스스로 가지 않으면 가까운 카드로
    func lift() {
        guard held, !dragging else { return }
        held = false
        Task { if self.link == nil, !self.dragging, !self.locked { self.settle(to: Int(self.place(self.pos).rounded())) } }
    }
    func grab() {
        guard !locked else { return }
        dragging = true; held = false
        stop()
        grabbed = straight(pos)
    }
    func drag(_ dx: CGFloat) {
        guard dragging else { return }
        move(to: bent(grabbed - dx))
    }
    /// 휙 넘기면 그 방향 다음 카드(세게면 몇 장 더), 천천히 놓으면 가까운 카드
    func release(_ velocity: CGFloat) {
        guard dragging else { return }
        let f = place(pos)
        var target = Int(f.rounded())
        if velocity > 300 { target = max(Int(f) + 1, Int(place(pos + velocity * 0.16).rounded())) }
        if velocity < -300 { target = min(Int(f.rounded(.up)) - 1, Int(place(pos + velocity * 0.16).rounded())) }
        settle(to: target, velocity)
        Task { self.dragging = false }   // 이번 손짓의 누르기까지 막고 푼다
    }
    func go(_ i: Int) {
        guard !locked else { return }
        held = false
        settle(to: i, link == nil ? 0 : speed)
    }

    /// 놓는 순간의 속도를 이어받아 미끄러지고 끝에서 아주 천천히 멈춘다. 튕기지 않게, 목표를 넘어갈 속도는 잘라 준다
    private func settle(to i: Int, _ v0: CGFloat = 0) {
        let w = Self.settle, target = at(i), x0 = pos - target
        var v = v0
        if x0 < 0, v > -w * x0 { v = -w * x0 }
        if x0 > 0, v < -w * x0 { v = -w * x0 }
        let b = v + w * x0
        run { [weak self] t in
            guard let self else { return false }
            let e = exp(-w * t), x = (x0 + b * t) * e
            self.speed = (v - w * b * t) * e
            let done = abs(x) < 0.2 && abs(self.speed) < 5
            self.move(to: done ? target : target + x)
            if done { self.speed = 0 }
            return !done
        }
    }

    /// 전체선택 — 멈춤 없이 한 번에 쭉 미끄러지며 반 이상 들어온 카드부터 차례로 알려 주고, 끝은 같은 식으로 천천히 닿는다
    func runAll(pick: @escaping (Int) -> Void, done: @escaping () -> Void) {
        stop()
        locked = true; dragging = false; held = false
        let w = Self.settle, p0 = pos, distance = max(0, at(count - 1) - p0)
        var next = 0
        let reach = { [weak self] (p: CGFloat) in
            guard let self else { return }
            while next < self.count, p >= self.at(next) - self.step * 0.55 { pick(next); next += 1 }
        }
        let finish = { [weak self] in
            reach(.infinity)
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                guard let self, self.locked else { return }
                self.locked = false
                done()
            }
        }
        reach(p0)
        guard distance >= 1 else { finish(); return }
        let ta: CGFloat = 0.22
        // 12장이면 1초쯤(장당 0.1초 남짓). 짧은 줄은 가속 · 감속이 들어갈 만큼만
        let v = min(3200, max(1400, distance), distance / (ta / 3 + 1 / w))
        let xa = v * ta / 3, r = v / w, tc = ta + (distance - r - xa) / v
        run { [weak self] time in
            guard let self, self.locked else { return false }
            let t = CGFloat(time)
            var x: CGFloat, ended = false
            if t < ta { x = v * t * t * t / (3 * ta * ta) } else if t < tc { x = xa + v * (t - ta) } else {
                let left = r * exp(-w * (t - tc))
                ended = left < 0.6
                x = ended ? distance : distance - left
            }
            self.move(to: p0 + x)
            reach(self.pos)
            if ended { finish() }
            return !ended
        }
    }

    // MARK: 매 프레임

    private func run(_ body: @escaping (Double) -> Bool) {
        stop()
        frame = body
        began = CACurrentMediaTime()
        let link = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    private func stop() {
        link?.invalidate()
        link = nil
        frame = nil
    }
    fileprivate func tick(_ link: CADisplayLink) {
        guard link === self.link, let frame else { return }
        if !frame(max(0, link.targetTimestamp - began)), link === self.link { stop() }
    }

    private final class Ticker: NSObject {
        weak var owner: QuickSlider?
        init(_ owner: QuickSlider) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) {
            MainActor.assumeIsolated {
                guard let owner else { link.invalidate(); return }
                owner.tick(link)
            }
        }
    }
}

/// 카드 줄 끌기 — 가로로 끌 때만 잡고(세로는 화면 스크롤), 닿는 순간과 떼는 순간도 알려 준다
struct QuickPan: UIGestureRecognizerRepresentable {
    let slider: QuickSlider

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let g = Recognizer()
        g.slider = slider
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        return g
    }
    func updateUIGestureRecognizer(_ g: Recognizer, context: Context) { g.slider = slider }
    func handleUIGestureRecognizerAction(_ g: Recognizer, context: Context) {
        switch g.state {
        case .began:
            slider.grab()
            g.setTranslation(.zero, in: g.view)   // 문턱만큼 툭 튀지 않게 여기서부터 잰다
        case .changed: slider.drag(g.translation(in: g.view).x)
        case .ended: slider.release(-g.velocity(in: g.view).x)
        case .cancelled, .failed: slider.release(0)
        default: break
        }
    }

    final class Recognizer: UIPanGestureRecognizer {
        weak var slider: QuickSlider?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            slider?.touch()
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesEnded(touches, with: event)
            slider?.lift()
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesCancelled(touches, with: event)
            slider?.lift()
        }
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
        /// 화면 왼쪽 끝에서 미는 뒤로 가기는 시스템에 양보한다
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { other is UIScreenEdgePanGestureRecognizer }
    }
}
