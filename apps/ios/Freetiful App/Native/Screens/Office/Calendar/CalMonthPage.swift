import UIKit

/// 손 뗀 속도를 이어받는 스프링(웹 motion.ts 와 같은 식) — 매 프레임 값만 넘겨준다
final class CalSpring: NSObject {
    private var link: CADisplayLink?
    private var x: CGFloat = 0, v: CGFloat = 0, to: CGFloat = 0, last: CFTimeInterval = 0
    private var k: CGFloat = 330, c: CGFloat = 33, eps: CGFloat = 0.0006
    private var step: ((CGFloat) -> Void)?
    private var done: (() -> Void)?
    var running: Bool { link != nil }

    func run(from: CGFloat, to: CGFloat, velocity: CGFloat = 0, stiffness: CGFloat = 330, damping: CGFloat = 33, precision: CGFloat = 0.0006, step: @escaping (CGFloat) -> Void, done: @escaping () -> Void = {}) {
        stop()
        guard !UIAccessibility.isReduceMotionEnabled else { step(to); done(); return }
        x = from; v = velocity; self.to = to; k = stiffness; c = damping; eps = precision; last = 0
        self.step = step; self.done = done
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    func stop() { link?.invalidate(); link = nil; step = nil; done = nil }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = last > 0 ? min(0.034, l.targetTimestamp - last) : 1.0 / 120
        last = l.targetTimestamp
        let h = CGFloat(dt) / 4
        for _ in 0..<4 { v += (-k * (x - to) - c * v) * h; x += v * h }
        let step = step
        if abs(x - to) < eps, abs(v) < eps * 20 { let done = done; stop(); step?(to); done?() } else { step?(x) }
    }
}

/// 한 주의 일정 막대 — 한 번 그려 두고 접힐 때는 투명도만 바뀐다
private final class CalBarsView: UIView {
    private var segs: [CalWeek.Seg] = [], more: [Int] = [], lanes = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false; backgroundColor = .clear; contentMode = .redraw; isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ segs: [CalWeek.Seg], _ more: [Int], lanes: Int) { self.segs = segs; self.more = more; self.lanes = lanes; setNeedsDisplay() }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let cw = bounds.width / 7
        for s in segs { CalBar.paint(s, in: c, column: cw, y: CGFloat(s.lane) * CalMonthPage.lane) }
        let gray: [NSAttributedString.Key: Any] = [.font: UIFont.ft(10.5, .semibold), .foregroundColor: UIColor(ft: 0x8B95A1)]
        for (i, n) in more.enumerated() where n > 0 {
            let t = NSAttributedString(string: "+\(n)", attributes: gray), size = t.size()
            t.draw(at: CGPoint(x: (CGFloat(i) + 0.5) * cw - size.width / 2, y: CGFloat(lanes - 1) * CalMonthPage.lane + (16 - size.height) / 2))
        }
    }
}

/// 막대 하나 그리기 — 달 칸과 시간표의 종일 줄이 함께 쓴다
@MainActor
enum CalBar {
    static func paint(_ s: CalWeek.Seg, in c: CGContext, column cw: CGFloat, y: CGFloat, inset: CGFloat = 3, icons: Bool = true) {
        let it = s.item, hol = it.isHoliday
        let l = s.contL ? 0 : inset, r = s.contR ? 0 : inset
        let box = CGRect(x: CGFloat(s.c0) * cw + l, y: y, width: CGFloat(s.c1 - s.c0 + 1) * cw - l - r, height: 16)
        guard box.width > 2 else { return }
        var corners: UIRectCorner = []
        if !s.contL { corners.formUnion([.topLeft, .bottomLeft]) }
        if !s.contR { corners.formUnion([.topRight, .bottomRight]) }
        c.saveGState()
        UIBezierPath(roundedRect: box, byRoundingCorners: corners, cornerRadii: CGSize(width: 3, height: 3)).addClip()
        if it.done { c.setAlpha(0.45); c.beginTransparencyLayer(auxiliaryInfo: nil) }
        if !hol {
            if it.approximate { CalHatch.paint(c, box, UIColor(ft: it.hex)) } else { c.setFillColor(UIColor(ft: it.hex).cgColor); c.fill(box) }
        }
        var x = box.minX + (hol ? 2 : 3)
        if !hol, icons, it.icon != nil {
            FTGlyph.image("of-" + it.glyph, 11, tint: .white)?.draw(in: CGRect(x: x, y: box.midY - 5.5, width: 11, height: 11))
            x += 13
        }
        let font = UIFont.ft(11, .semibold)
        var look: [NSAttributedString.Key: Any] = [.font: font, .kern: -0.4, .foregroundColor: hol ? UIColor(ft: 0xF04452) : .white]
        if it.done { look[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        NSAttributedString(string: it.title, attributes: look).draw(at: CGPoint(x: x, y: box.midY - font.lineHeight / 2))
        if it.done { c.endTransparencyLayer() }
        c.restoreGState()
    }
}

/// 달 한 장 — 주 줄마다 [가는 선 · 숫자 · 점 · 막대]. 접힘 p(0 = 달 전체 · 1 = 줄 54) 하나로 높이 · 글자 크기 · 투명도가 이어진다
final class CalMonthPage: UIView {
    static let compactRow: CGFloat = 54
    static let barTop: CGFloat = 26
    static let lane: CGFloat = 18

    struct Look: Equatable { var month: CalMonth; var weekStart = 0; var today = CalDay.today; var selected = CalDay.today; var gridH: CGFloat = 0; var width: CGFloat = 0 }

    private final class Day { let label = UILabel(); let dot = CALayer(); var out = false; var has = false }
    private final class Week {
        let view = UIView(), line = CALayer(), bars = CalBarsView(), days = (0..<7).map { _ in Day() }
        init() {
            view.clipsToBounds = true
            line.backgroundColor = UIColor(ft: 0xF0F1F3).cgColor
            view.layer.addSublayer(line)
            for d in days {
                d.label.textAlignment = .center
                d.label.layer.cornerRadius = 16; d.label.layer.masksToBounds = true
                d.label.layer.borderColor = UIColor(ft: 0x8B95A1).cgColor
                d.label.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
                view.addSubview(d.label)
                d.dot.bounds = CGRect(x: 0, y: 0, width: 4, height: 4); d.dot.cornerRadius = 2
                view.layer.addSublayer(d.dot)
            }
            view.addSubview(bars)
        }
    }
    private let weeks = (0..<6).map { _ in Week() }
    private var firsts: [CalDay] = []
    private var look: Look?
    private var mine: [CalItem] = []
    private var red: Set<CalDay> = []
    private(set) var p: CGFloat = 0

    var month: CalMonth? { look?.month }
    var rows: Int { max(1, firsts.count) }
    private var rowF: CGFloat { (look?.gridH ?? 0) / CGFloat(rows) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        for w in weeks { addSubview(w.view) }
    }
    required init?(coder: NSCoder) { fatalError() }

    /// 바뀐 것만 다시 그린다
    func show(_ next: Look, items: [CalItem], animated: Bool = false) {
        guard next.width > 0, next.gridH > 0 else { return }
        let old = look
        let shape = old?.month != next.month || old?.weekStart != next.weekStart || old?.gridH != next.gridH || old?.width != next.width
        if shape { firsts = next.month.weeks(next.weekStart) }
        look = next
        let from = firsts[0], to = firsts[firsts.count - 1] + 6
        let seen = items.filter { $0.start <= to && $0.end >= from }
        let changed = shape || seen != mine
        if changed { mine = seen; red = Set(seen.filter(\.isHoliday).map(\.start)); bars() }
        if changed || old?.today != next.today || old?.selected != next.selected { numbers(animated: animated && !shape) }
        if shape { apply(p) }
        cached = nil
    }

    private func bars() {
        let lanes = max(1, Int((rowF - Self.barTop - 2) / Self.lane)), w = look?.width ?? 0
        var dots: [CalDay: UInt32] = [:]
        let from = firsts[0], to = firsts[firsts.count - 1] + 6
        for it in mine where !it.isHoliday {
            var d = max(it.start, from)
            while d <= min(it.end, to) { if dots[d] == nil { dots[d] = it.done ? 0xB0B8C1 : it.hex }; d = d + 1 }
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, week) in weeks.enumerated() {
            week.view.isHidden = i >= firsts.count
            guard i < firsts.count else { continue }
            let r = CalWeek.layout(firsts[i], mine, lanes: lanes)
            week.bars.frame = CGRect(x: 0, y: Self.barTop, width: w, height: max(1, rowF - Self.barTop))
            week.bars.set(r.segs, r.more, lanes: lanes)
            for (c, day) in week.days.enumerated() {
                let hex = dots[firsts[i] + c]
                day.has = hex != nil
                if let hex { day.dot.backgroundColor = UIColor(ft: hex).cgColor }
            }
        }
        CATransaction.commit()
        apply(p)
    }

    private func numbers(animated: Bool) {
        guard let look else { return }
        for (i, first) in firsts.enumerated() {
            for (c, day) in weeks[i].days.enumerated() {
                let d = first + c, today = d == look.today, sel = d == look.selected
                day.out = d.month != look.month
                let set = {
                    day.label.text = "\(d.d)"
                    day.label.font = .ft(17, today ? .bold : .medium)
                    day.label.textColor = today ? .white : d.dow == 0 || self.red.contains(d) ? UIColor(ft: 0xF04452) : UIColor(ft: 0x333D4B)
                    day.label.alpha = day.out && !today ? 0.3 : 1
                    day.label.backgroundColor = today ? UIColor(ft: 0x3182F6) : .clear
                    day.label.layer.borderWidth = sel && !today ? 1.3 : 0
                }
                if animated { UIView.transition(with: day.label, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: set) } else { set() }
            }
        }
    }

    /// 접힘 정도를 옮긴다 — 손가락 · 스프링이 매 프레임 부른다
    func apply(_ next: CGFloat) {
        p = min(1, max(0, next))
        guard let look else { return }
        let h = rowF * (1 - p) + Self.compactRow * p, s = 0.72 + 0.28 * p, cw = look.width / 7
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, week) in weeks.enumerated() where i < firsts.count {
            week.view.frame = CGRect(x: 0, y: CGFloat(i) * h, width: look.width, height: h)
            week.line.frame = CGRect(x: 0, y: 0, width: look.width, height: 1)
            week.line.opacity = i == 0 ? 0 : Float(max(0, 1 - p * 2.5))
            week.bars.alpha = max(0, 1 - p * 3)
            for (c, day) in week.days.enumerated() {
                let x = (CGFloat(c) + 0.5) * cw
                day.label.center = CGPoint(x: x, y: 14 + 13 * p)
                day.label.transform = CGAffineTransform(scaleX: s, y: s)
                day.dot.position = CGPoint(x: x, y: 47)
                day.dot.opacity = day.has ? Float(max(0, p * 3 - 2)) * (day.out ? 0.35 : 1) : 0
            }
        }
        CATransaction.commit()
        cached = nil
    }

    func day(at point: CGPoint) -> CalDay? {
        guard let look, !firsts.isEmpty else { return nil }
        let h = rowF * (1 - p) + Self.compactRow * p, r = Int(point.y / h), c = Int(point.x / (look.width / 7))
        guard firsts.indices.contains(r), (0..<7).contains(c) else { return nil }
        return firsts[r] + c
    }
    /// 누른 날이 살짝 튄다
    func bounce(_ d: CalDay) {
        guard let f = firsts.first, let label = weeks[safe: (d - f) / 7]?.days[safe: (d - f) % 7]?.label else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.scale")
        a.values = [1, 0.84, 1.08, 1].map { $0 * (0.72 + 0.28 * p) }
        a.duration = 0.32
        label.layer.add(a, forKey: "bounce")
    }

    // MARK: 화면 낭독 — 날마다 '12월 26일' + 그날 일정 제목

    private var cached: [UIAccessibilityElement]?
    override var accessibilityElements: [Any]? {
        get {
            if let cached { return cached }
            guard let look else { return nil }
            let h = rowF * (1 - p) + Self.compactRow * p, cw = look.width / 7
            let list = firsts.enumerated().flatMap { r, first in (0..<7).map { c -> UIAccessibilityElement in
                let d = first + c, e = UIAccessibilityElement(accessibilityContainer: self), q = d.parts
                e.accessibilityLabel = "\(q.m)월 \(q.d)일"
                e.accessibilityValue = CalBuild.on(mine, d).map(\.title).joined(separator: ", ").ofNil
                e.accessibilityTraits = d == look.selected ? [.button, .selected] : .button
                e.accessibilityFrameInContainerSpace = CGRect(x: CGFloat(c) * cw, y: CGFloat(r) * h, width: cw, height: h)
                return e
            } }
            cached = list
            return list
        }
        set {}
    }
}
