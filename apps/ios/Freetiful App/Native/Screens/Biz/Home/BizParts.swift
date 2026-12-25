import SwiftUI
import UIKit

// 비즈 홈 장면들이 같이 쓰는 조각 — SVG 경로 · 알약 단추 · 그림 · 흐르는 줄

// MARK: - 웹 SVG 경로 그대로

/// 웹 아이콘의 d 문자열을 그대로 그린다(box = viewBox)
struct BizSVG: Shape {
    let d: String
    var box: CGSize
    init(_ d: String, _ w: CGFloat, _ h: CGFloat? = nil) { self.d = d; box = CGSize(width: w, height: h ?? w) }

    func path(in r: CGRect) -> Path {
        Self.parsed(d).applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / box.width, y: r.height / box.height))
    }
    private static let cache = NSCache<NSString, UIBezierPath>()
    static func parsed(_ d: String) -> Path {
        if let hit = cache.object(forKey: d as NSString) { return Path(hit.cgPath) }
        let path = parse(d)
        cache.setObject(UIBezierPath(cgPath: path.cgPath), forKey: d as NSString)
        return path
    }

    private static func parse(_ d: String) -> Path {
        var p = Path(), at = CGPoint.zero, start = CGPoint.zero, control = CGPoint.zero, last: Character = " "
        let s = Array(d.unicodeScalars)
        var i = 0
        func skip() { while i < s.count, s[i] == " " || s[i] == "," || s[i] == "\n" { i += 1 } }
        func number() -> CGFloat {
            skip()
            let from = i
            if i < s.count, s[i] == "-" || s[i] == "+" { i += 1 }
            var dot = false
            while i < s.count {
                let c = s[i]
                if c == "." { if dot { break }; dot = true; i += 1 } else if c.value >= 48, c.value <= 57 { i += 1 }
                else if c == "e" { i += 1; if i < s.count, s[i] == "-" { i += 1 } } else { break }
            }
            var text = String.UnicodeScalarView(); text.append(contentsOf: s[from..<i])
            return CGFloat(Double(String(text)) ?? 0)
        }
        /// 호의 깃발(0 · 1)은 붙여 쓰기도 한다
        func flag() -> Bool { skip(); defer { i += 1 }; return i < s.count && s[i] == "1" }
        var cmd: Character = "M"
        while true {
            skip()
            guard i < s.count else { break }
            let c = Character(s[i])
            if c.isLetter, c != "e" { cmd = c; i += 1 }
            let rel = cmd.isLowercase, o = rel ? at : .zero
            func point() -> CGPoint { let x = number(), y = number(); return CGPoint(x: o.x + x, y: o.y + y) }
            switch Character(cmd.uppercased()) {
            case "M": at = point(); start = at; p.move(to: at); cmd = rel ? "l" : "L"; last = "M"; continue
            case "L": at = point(); p.addLine(to: at)
            case "H": at.x = o.x + number(); p.addLine(to: at)
            case "V": at.y = o.y + number(); p.addLine(to: at)
            case "C": let a = point(), b = point(), e = point(); p.addCurve(to: e, control1: a, control2: b); control = b; at = e
            case "S":
                let a = "CS".contains(last) ? CGPoint(x: at.x * 2 - control.x, y: at.y * 2 - control.y) : at
                let b = point(), e = point(); p.addCurve(to: e, control1: a, control2: b); control = b; at = e
            case "Q": let a = point(), e = point(); p.addQuadCurve(to: e, control: a); control = a; at = e
            case "T":
                let a = "QT".contains(last) ? CGPoint(x: at.x * 2 - control.x, y: at.y * 2 - control.y) : at
                let e = point(); p.addQuadCurve(to: e, control: a); control = a; at = e
            case "A":
                let rx = number(), ry = number(), turn = number(), large = flag(), sweep = flag(), e = point()
                arc(&p, at, e, rx, ry, turn, large, sweep); at = e
            default: p.closeSubpath(); at = start; last = "Z"; if !c.isLetter { i += 1 }; continue
            }
            last = Character(cmd.uppercased())
        }
        return p
    }
    /// 끝점으로 적은 타원 호 → 가운데 · 각도(SVG 부록 B.2.4)
    private static func arc(_ p: inout Path, _ a: CGPoint, _ b: CGPoint, _ rx0: CGFloat, _ ry0: CGFloat, _ deg: CGFloat, _ large: Bool, _ sweep: Bool) {
        guard a != b, rx0 != 0, ry0 != 0 else { p.addLine(to: b); return }
        var rx = abs(rx0), ry = abs(ry0)
        let f = deg * .pi / 180, cf = cos(f), sf = sin(f)
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let x1 = cf * dx + sf * dy, y1 = -sf * dx + cf * dy
        let l = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
        if l > 1 { rx *= l.squareRoot(); ry *= l.squareRoot() }
        let top = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let k = (large == sweep ? -1 : 1) * max(0, top / (rx * rx * y1 * y1 + ry * ry * x1 * x1)).squareRoot()
        let cx1 = k * rx * y1 / ry, cy1 = -k * ry * x1 / rx
        let c = CGPoint(x: cf * cx1 - sf * cy1 + (a.x + b.x) / 2, y: sf * cx1 + cf * cy1 + (a.y + b.y) / 2)
        let t1 = atan2((y1 - cy1) / ry, (x1 - cx1) / rx)
        var dt = atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx) - t1
        if sweep, dt < 0 { dt += 2 * .pi } else if !sweep, dt > 0 { dt -= 2 * .pi }
        let m = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: f).scaledBy(x: rx, y: ry)
        var unit = Path()
        unit.addRelativeArc(center: .zero, radius: 1, startAngle: .radians(Double(t1)), delta: .radians(Double(dt)))
        // 이어 그리려면 앞 조각 없이 곡선만 붙여야 한다
        unit.applying(m).forEach { if case .move = $0 { return }; if case .curve(let e, let c1, let c2) = $0 { p.addCurve(to: e, control1: c1, control2: c2) } else if case .line(let e) = $0 { p.addLine(to: e) } }
    }
}

/// 한 줄 아이콘 — line 을 주면 선, 없으면 채움. 값은 웹 viewBox 기준
struct BizGlyph: View {
    let d: String
    var box: CGFloat = 14
    var size: CGFloat = 14
    var color: Color = .white
    var line: CGFloat?
    var body: some View {
        let shape = BizSVG(d, box)
        Group {
            if let line { shape.stroke(color, style: StrokeStyle(lineWidth: line * size / box, lineCap: .round, lineJoin: .round)) } else { shape.fill(color, style: FillStyle(eoFill: false)) }
        }
        .frame(width: size, height: size)
    }
}

extension BZ {
    /// CSS linear-gradient(각도) 의 시작 · 끝점
    static func css(_ deg: Double, _ w: CGFloat, _ h: CGFloat) -> (UnitPoint, UnitPoint) {
        let a = deg * .pi / 180, sx = sin(a), sy = -cos(a)
        let len = abs(Double(w) * sx) + abs(Double(h) * sy)
        let dx = sx * len / 2 / Double(w), dy = sy * len / 2 / Double(h)
        return (UnitPoint(x: 0.5 - dx, y: 0.5 - dy), UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

// MARK: - 알약 단추

/// 토스식 알약(높이 48 · 글자 + 동그란 화살표). 웹은 마우스를 대면 글자가 구르고 화살표가 갈아 끼워진다 — 앱에서는 누르는 동안
struct BizPill: View {
    enum Tone { case soft, night, white }
    let label: String
    var tone: Tone = .soft
    var size: CGFloat = 14
    let action: () -> Void
    init(_ label: String, _ tone: Tone = .soft, size: CGFloat = 14, action: @escaping () -> Void) { self.label = label; self.tone = tone; self.size = size; self.action = action }

    var body: some View {
        Button { FTHaptic.tap(); action() } label: { Color.clear.frame(width: 1, height: 1) }
            .buttonStyle(Look(label: label, tone: tone, size: size))
            .accessibilityLabel(label)
    }

    private struct Look: ButtonStyle {
        let label: String, tone: Tone, size: CGFloat
        func makeBody(configuration: Configuration) -> some View {
            let on = configuration.isPressed, dark = Color(ft: 0x1C1F25)
            HStack(spacing: tone == .white ? 8 : 12) {
                ZStack {
                    word.offset(y: on ? -16 : 0).opacity(on ? 0 : 1).blur(radius: on ? 4 : 0)
                    word.offset(y: on ? 0 : 16).opacity(on ? 1 : 0)
                }
                .clipped()
                HStack(spacing: 14) { arrow; arrow }
                    .offset(x: on ? 7 : -21)
                    .frame(width: 28, height: 28, alignment: .leading)
                    .background(tone == .night ? .white : dark).clipShape(.circle)
            }
            .padding(.leading, tone == .white ? 20 : 18).padding(.trailing, 10)
            .frame(height: 48)
            .background { background(on) }
            .contentShape(.capsule)
            .scaleEffect(on && tone == .white ? 0.97 : 1)
            .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.42), value: on)
        }
        private var word: some View { Text(label).ft(size, .semibold, tone == .night ? .white : Color(ft: 0x1C1F25), lh: 1.6, ls: -0.02 * size).lineLimit(1).fixedSize() }
        private var arrow: some View { BizGlyph(d: "M2.2 7h9.4M7.6 2.9 11.7 7l-4.1 4.1", color: tone == .night ? .black : .white, line: 1.6) }
        @ViewBuilder private func background(_ on: Bool) -> some View {
            switch tone {
            case .soft: Capsule().fill(Color(ft: 0x07194C, on ? 0.09 : 0.05)).overlay { Capsule().strokeBorder(Color(ft: 0x0D194A, 0.04), lineWidth: 0.66) }
            case .night: Capsule().fill(Color(ft: 0xD6E0EF, on ? 0.18 : 0.11))
            case .white: Capsule().fill(on ? Color.ftFill : .white).shadow(color: .black.opacity(0.18), radius: 14, y: 8)
            }
        }
    }
}

// MARK: - 앱 안 그림(BizImages.xcassets)

/// 원본(webp · jpg)을 보일 크기로 줄여 뒤에서 푼다. 멀어진 그림은 내려놓는다
final class BizArt: @unchecked Sendable {
    static let shared = BizArt()
    private let memory = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "ft.biz.art", qos: .userInitiated, attributes: .concurrent)
    private init() { memory.totalCostLimit = 90 << 20 }

    private func key(_ name: String, _ px: Int, _ crop: CGRect?) -> NSString { "\(name)|\(px)|\(crop.map { "\(Int($0.minY)),\(Int($0.height))" } ?? "")" as NSString }
    func cached(_ name: String, px: Int, crop: CGRect? = nil) -> UIImage? { memory.object(forKey: key(name, px, crop)) }

    func load(_ name: String, px: Int, crop: CGRect? = nil) async -> UIImage? {
        let k = key(name, px, crop)
        if let hit = memory.object(forKey: k) { return hit }
        return await withCheckedContinuation { done in
            queue.async { [memory] in
                let image = autoreleasepool { Self.decode(name, px, crop) }
                if let image { memory.setObject(image, forKey: k, cost: Int(image.size.width * image.size.height * 4)) }
                done.resume(returning: image)
            }
        }
    }
    /// crop = 원본 픽셀 칸(긴 화면 캡처에서 한 토막만 쓸 때 — 나머지는 바로 버린다)
    private static func decode(_ name: String, _ px: Int, _ crop: CGRect?) -> UIImage? {
        guard let data = NSDataAsset(name: name)?.data else { return nil }
        guard let crop else { return FTImageLoader.downsample(data, px: px) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let whole = CGImageSourceCreateImageAtIndex(source, 0, nil), let part = whole.cropping(to: crop) else { return nil }
        let k = min(1, CGFloat(px) / max(crop.width, crop.height)), size = CGSize(width: crop.width * k, height: crop.height * k)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { c in
            c.cgContext.interpolationQuality = .high
            UIImage(cgImage: part).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// 칸을 채우는 그림. side = 화면에 보일 긴 변(pt)
struct BizPicture: View {
    let name: String
    var side: CGFloat = 400
    var crop: CGRect?
    var anchor: UnitPoint = .center
    var placeholder: Color = .clear
    /// 붙는 무대 안에서는 장면이 알려 준다(자리로 재면 어긋난다)
    var load: Bool?
    @State private var image: UIImage?
    @State private var near = false
    @Environment(\.displayScale) private var scale

    private var px: Int { Int((side * min(scale, 3)).rounded(.up)) }
    var body: some View {
        let want = load ?? near
        placeholder
            .overlay {
                if let image {
                    GeometryReader { g in
                        let s = Self.cover(image.size, g.size)
                        Image(uiImage: image).resizable().interpolation(.high).frame(width: s.width, height: s.height)
                            .offset(x: (g.size.width - s.width) * anchor.x, y: (g.size.height - s.height) * anchor.y)
                    }
                    .transition(.opacity)
                }
            }
            .clipped()
            .bizNear(1.6) { near = $0 }
            .task(id: want) {
                guard want else { image = nil; return }
                if let hit = BizArt.shared.cached(name, px: px, crop: crop) { image = hit; return }
                let got = await BizArt.shared.load(name, px: px, crop: crop)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { image = got }
            }
            .accessibilityHidden(true)
    }
    static func cover(_ image: CGSize, _ box: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return box }
        let k = max(box.width / image.width, box.height / image.height)
        return CGSize(width: image.width * k, height: image.height * k)
    }
}

// MARK: - 옆으로 흐르는 줄

/// 끊김 없이 한 방향으로 흐르는 줄 — 내용을 두 벌 이어 놓고 그림 서버(Core Animation)가 옮긴다. 화면이 아니라 여기서 시간이 간다
struct BizTicker<Content: View>: UIViewRepresentable {
    /// 한 벌의 길이(사이 간격까지) · 한 바퀴 시간(초)
    let loop: CGFloat
    let time: Double
    var reverse = false
    let live: Bool
    @ViewBuilder let content: () -> Content

    func makeUIView(context: Context) -> Lane { Lane(config(context.environment).makeContentView()) }
    func updateUIView(_ v: Lane, context: Context) {
        v.inner.configuration = config(context.environment)
        v.set(loop: loop, time: time, reverse: reverse, live: live && !UIAccessibility.isReduceMotionEnabled)
    }
    /// 만들 때와 갈아 끼울 때 형이 같아야 한다(다르면 iOS 가 앱을 멈춘다)
    private func config(_ env: EnvironmentValues) -> some UIContentConfiguration {
        UIHostingConfiguration { HStack(spacing: 0) { content(); content().accessibilityHidden(true) }.fixedSize().environment(\.self, env) }.margins(.all, 0)
    }

    final class Lane: UIView {
        let inner: UIView & UIContentView
        private var key = "", loop: CGFloat = 0
        init(_ v: UIView & UIContentView) {
            inner = v
            super.init(frame: .zero)
            clipsToBounds = false
            inner.backgroundColor = .clear
            addSubview(inner)
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() {
            super.layoutSubviews()
            // 움직이는 중에도 자리가 안 흔들리게 bounds · center 로만
            let size = CGSize(width: loop * 2, height: bounds.height)
            inner.bounds = CGRect(origin: .zero, size: size)
            inner.center = CGPoint(x: size.width / 2, y: size.height / 2)
        }
        func set(loop: CGFloat, time: Double, reverse: Bool, live: Bool) {
            if self.loop != loop { self.loop = loop; setNeedsLayout() }
            let next = "\(Int(loop))|\(time)|\(reverse)"
            if next != key || inner.layer.animation(forKey: "flow") == nil {
                key = next
                let a = CABasicAnimation(keyPath: "transform.translation.x")
                a.fromValue = reverse ? -loop : 0
                a.toValue = reverse ? 0 : -loop
                a.duration = time
                a.repeatCount = .infinity
                a.isRemovedOnCompletion = false
                inner.layer.add(a, forKey: "flow")
            }
            pause(!live)
        }
        private func pause(_ stop: Bool) {
            let l = inner.layer
            if stop, l.speed != 0 { let t = l.convertTime(CACurrentMediaTime(), from: nil); l.speed = 0; l.timeOffset = t }
            else if !stop, l.speed == 0 { let t = l.timeOffset; l.speed = 1; l.timeOffset = 0; l.beginTime = 0; l.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) - t }
        }
    }
}

// MARK: - 겹친 그러데이션 바탕

/// CSS background 의 타원 그러데이션 여러 겹 + 세로 바탕 한 장. 앞에 적은 것이 위
struct BizWash: View {
    /// rx · ry · x · y = 칸 크기에 대한 몫
    struct Glow { let rx, ry, x, y: CGFloat; let color: UInt32; init(_ rx: CGFloat, _ ry: CGFloat, _ x: CGFloat, _ y: CGFloat, _ color: UInt32) { self.rx = rx; self.ry = ry; self.x = x; self.y = y; self.color = color } }
    let glows: [Glow]
    let base: [(UInt32, CGFloat)]
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(stops: base.map { .init(color: Color(ft: $0.0), location: $0.1) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            for g in glows.reversed() {
                var layer = c
                layer.translateBy(x: s.width * g.x, y: s.height * g.y)
                layer.scaleBy(x: s.width * g.rx, y: s.height * g.ry)
                layer.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(Gradient(colors: [Color(ft: g.color), Color(ft: g.color, 0)]), center: .zero, startRadius: 0, endRadius: 1))
            }
        }
    }
}

/// 타원 빛 번짐 — CSS radial-gradient(rx% ry% at x% y%). 끝 색이 칸 끝까지 이어진다
struct BizGlow: View {
    let center: UnitPoint, rx: CGFloat, ry: CGFloat, stops: [Gradient.Stop]
    var body: some View {
        Canvas { c, s in
            c.translateBy(x: s.width * center.x, y: s.height * center.y)
            c.scaleBy(x: s.width * rx, y: s.height * ry)
            c.fill(Path(CGRect(x: -9, y: -9, width: 18, height: 18)), with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1))
        }
    }
}

// MARK: - 둥근 화살표 단추

/// 카드 오른쪽 아래 동그란 화살표 — 누르면 화살표가 오른쪽으로 빠지고 왼쪽에서 새로 들어온다
struct BizArrowButton: View {
    let label: String
    var tone: Color = Color(ft: 0x020913, 0.91), fill: Color = Color(ft: 0x07194C, 0.051)
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: { Color.clear }.buttonStyle(Look(tone: tone, fill: fill)).accessibilityLabel(label)
    }
    private struct Look: ButtonStyle {
        let tone: Color, fill: Color
        func makeBody(configuration: Configuration) -> some View {
            let on = configuration.isPressed
            HStack(spacing: 0) { arrow; arrow }.offset(x: on ? 24 : -24).frame(width: 48, height: 48).clipShape(.circle)
                .background { Circle().fill(.ultraThinMaterial).opacity(0.6) }
                .background(fill, in: .circle).overlay { Circle().strokeBorder(fill, lineWidth: 1) }
                .contentShape(.circle.inset(by: -6))
                .animation(.timingCurve(0.7, 0, 0.3, 1, duration: on ? 0.42 : 0.4), value: on)
        }
        private var arrow: some View { BizGlyph(d: "M24 15L33 24L24 33M33 24H14", box: 48, size: 48, color: tone, line: 2.4) }
    }
}

// MARK: - 줄바꿈

extension BZ {
    /// 웹과 같은 줄바꿈 — 한국어(keep-all)는 '1,000여'를 가운데서 끊지 않고 가운뎃점은 앞 낱말에 붙인다. 일본어(auto-phrase)는 토씨 뒤에서만 끊는다
    @MainActor static func keep(_ s: String) -> String {
        guard BizLanguage.shared.now == .ja else { return s.replacing(" · ", with: "\u{A0}· ").replacing(#/\d(?=[가-힣])/#) { "\($0.output)\u{2060}" } }
        let c = Array(s)
        func kana(_ i: Int) -> Bool { c.indices.contains(i) && ("ぁ"..."ん").contains(c[i]) }
        /// お待ち · ご担当 의 앞 글자
        func polite(_ i: Int) -> Bool { (c[i] == "お" || c[i] == "ご") && c.indices.contains(i + 1) && !kana(i + 1) }
        /// 問い合わせ · 盛り上げ 의 가운데
        func stem(_ i: Int) -> Bool { i > 0 && !kana(i - 1) && "いきしちみりけせめれげべびぎえ".contains(c[i]) }
        var open = c.indices.map { i in i + 1 >= c.count || (c[i].isASCII && c[i + 1].isASCII) || "、。・，） 」".contains(c[i]) || c[i + 1] == " " || (kana(i) && !polite(i) && !stem(i) && (!kana(i + 1) || polite(i + 1))) }
        // 한 줄에 다 못 들어갈 긴 합성어는 가타카나 ↔ 한자가 바뀌는 곳에서도 끊는다(작은 글자 앞에서 잘리지 않게)
        func kata(_ i: Int) -> Bool { ("ァ"..."ヶ").contains(c[i]) || c[i] == "ー" }
        var start = 0
        for end in c.indices where open[end] {
            if end - start >= 10 { for i in start..<end where kata(i) != kata(i + 1) && !kana(i + 1) { open[i] = true } }
            start = end + 1
        }
        return c.indices.reduce(into: "") { out, i in
            out.append(c[i])
            if !open[i] { out.append("\u{2060}") }
        }
    }
    /// '|' 로 나눈 어절 안에서는 줄이 안 끊기게(일본어 · 중국어)
    static func phrases(_ s: String) -> String {
        guard s.contains("|") else { return s }
        return s.split(separator: "|").map { $0.map(String.init).joined(separator: "\u{2060}") }.joined(separator: "\u{200B}")
    }
}
