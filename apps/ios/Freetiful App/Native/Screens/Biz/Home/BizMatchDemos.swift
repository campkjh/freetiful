import SwiftUI

// 매칭 카드 속 움직이는 화면(웹 SceneMatch.parts.tsx) — 400×510 판 기준

private struct BizDoneMark: View {
    var size: CGFloat = 26
    var body: some View { BizGlyph(d: "M7.6 13.4l3.6 3.5 7.2-7.6", box: 26, size: size, line: 2.6).background(Color.ftBlue, in: .circle) }
}

/// 카드 1 — 적합도: 숫자가 구르고 뼈대 막대가 차고 비다가, 결과가 나오면 진행자 줄이 미끄러져 들어온다
struct BizFitDemo: View {
    let done: Bool, live: Bool
    @State private var index = 0
    /// 결과로 바뀐 때 — 막대가 그 자리에서 이어 움직인다
    @State private var flip = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Match.Cards.Match
    private static let idle = [82, 74, 91, 68, 87]
    private static let tint: [(UInt32, Double)] = [(0x3182F6, 0.13), (0x8B95A1, 0.15), (0x13B4A6, 0.14), (0xF2B100, 0.15), (0xB0B8C1, 0.16)]

    var body: some View {
        let value = done ? Int(C.scores.max() ?? 0) : Self.idle[index]
        VStack(alignment: .leading, spacing: 6) {
            Text((done ? C.demoLabel : C.demoTitle).now).ft(16, .medium, Color(ft: 0x727780, 0.4), lh: 1.2, ls: -0.16)
            Text("\(value)%").ft(24, .bold, Color(ft: 0x333840), ls: -0.24).monospacedDigit().contentTransition(.numericText(value: Double(value))).fixedSize()
                .frame(height: 24)
                .overlay(alignment: .topTrailing) { BizDoneMark().scaleEffect(done ? 1 : 0.6).opacity(done ? 1 : 0).animation(.spring(duration: 0.3, bounce: 0.35), value: done).offset(x: 32, y: -1) }
            VStack(spacing: 10) { ForEach(0..<5, id: \.self) { row($0) } }
                .background(alignment: .topLeading) { bars }
                .padding(.top, 26)
        }
        .padding(.leading, 40).padding(.top, 44)
        .frame(width: 400, height: 510, alignment: .topLeading)
        .background { BizGlow(center: UnitPoint(x: 0.3017, y: 0.0216), rx: 0.7144, ry: 0.9784, stops: [.init(color: .white.opacity(0.9), location: 0), .init(color: .white.opacity(0.6), location: 1)]) }
        .clipShape(.rect(cornerRadius: 36, style: .continuous))
        .mask { BizGlow(center: UnitPoint(x: 0.089, y: 0.093), rx: 1.25, ry: 1.1009, stops: [.init(color: .black, location: 0.4688), .init(color: .black.opacity(0.5), location: 0.7464), .init(color: .clear, location: 1)]) }
        .animation(.timingCurve(0.2, 0.7, 0.3, 1, duration: 0.25), value: value)
        .onChange(of: done) { flip = .now }
        .task(id: live && !done) {
            guard live, !done, !still else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(650))
                if !Task.isCancelled { index = (index + 1) % Self.idle.count }
            }
        }
    }
    private func row(_ i: Int) -> some View {
        HStack(spacing: 10) {
            Canvas { c, _ in
                let color = Color(ft: Self.tint[i].0)
                c.fill(Path(ellipseIn: CGRect(x: 6.4, y: 3, width: 7.2, height: 7.2)), with: .color(color))
                c.fill(BizSVG.parsed("M3.4 17.2c.5-3.6 3.2-5.6 6.6-5.6s6.1 2 6.6 5.6c.06.45-.3.8-.75.8H4.15c-.45 0-.81-.35-.75-.8Z"), with: .color(color))
            }
            .frame(width: 20, height: 20).frame(width: 32, height: 32)
            .background(Color(ft: Self.tint[i].0, Self.tint[i].1), in: .rect(cornerRadius: 10, style: .continuous))
            Text(C.rows[i].now).ft(19, .semibold, Color(ft: 0x1A1F29), ls: -0.38).fixedSize()
            Text("\(Int(C.scores[i]))%").ft(19, .semibold, Color(ft: 0x2972E8), ls: -0.19).fixedSize()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15).frame(width: 360, height: 60)
        .opacity(done ? 1 : 0).offset(x: done ? 0 : 24)
        .animation(done ? .ftOut(0.35).delay(Double(i) * 0.04) : .easeOut(duration: 0.17), value: done)
    }
    /// 막대 다섯 — 2.6초에 한 바퀴(차례로 차고 함께 비고)
    private var bars: some View {
        TimelineView(.animation(paused: !live || still)) { line in
            Canvas { c, _ in
                let now = line.date.timeIntervalSinceReferenceDate, t = (now / 2.6).truncatingRemainder(dividingBy: 1)
                let mix = still ? 1 : BZ.out(BZ.clamp(CGFloat(line.date.timeIntervalSince(flip) / 0.3)))
                for i in 0..<5 {
                    let top = 0.9 - 0.1 * CGFloat(i), from = 0.0615 * CGFloat(i)
                    let idle = t < 0.8846 ? top * BZ.seg(t, from, from + 0.1615) : top * (1 - BZ.seg(t, 0.8846, 0.9962))
                    let w = 360 * (done ? BZ.lerp(idle, 0.9, mix) : BZ.lerp(0.9, idle, mix))
                    if w > 1 { c.fill(Path(roundedRect: CGRect(x: 0, y: CGFloat(i) * 70, width: w, height: 60), cornerRadius: min(16, w / 2), style: .continuous), with: .color(.white)) }
                }
            }
        }
        .frame(width: 360, height: 340)
    }
}

/// 카드 3 — 리포트: 돌다가 점수 배지가 차례로, 5.0 은 '최고'
struct BizReportDemo: View {
    let done: Bool, live: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Match.Cards.Report

    var body: some View {
        let top = C.scores.max() ?? 5
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .leading) {
                Text(C.analyzing.now).ft(16, .medium, Color(ft: 0x727780, 0.4), ls: -0.16).opacity(done ? 0 : 1)
                HStack(spacing: 5) { BizDoneMark(size: 16); Text("\(C.best.now) \(Self.score(top))").ft(16, .medium, Color(ft: 0x727780, 0.4), ls: -0.16) }.opacity(done ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.18), value: done)
            .frame(height: 19)
            Text(C.demoTitle.now).ft(24, .bold, Color(ft: 0x333840), ls: -0.48).frame(height: 24)
            VStack(spacing: 8) { ForEach(0..<5, id: \.self) { row($0, best: C.scores[$0] >= top) } }.padding(.top, 8)
        }
        .padding(.horizontal, 32).padding(.top, 36)
        .frame(width: 400, height: 510, alignment: .topLeading)
        .background { BizGlow(center: UnitPoint(x: 0.65, y: 0.0973), rx: 0.6637, ry: 0.9027, stops: [.init(color: .white.opacity(0.9), location: 0), .init(color: .white.opacity(0.6), location: 1)]) }
        .clipShape(.rect(cornerRadius: 32, style: .continuous))
        .mask { BizGlow(center: UnitPoint(x: 0.624, y: 0.244), rx: 1.1, ry: 0.75, stops: [.init(color: .black, location: 0.735), .init(color: .clear, location: 1)]) }
    }
    private static func score(_ v: Double) -> String { String(format: "%.1f", v) }

    private func row(_ i: Int, best: Bool) -> some View {
        let wait = 0.3 + Double(i) * 0.08
        return HStack(spacing: 8) {
            BizReportIcon(index: i, on: done)
            Text(C.rows[i].now).ft(19, .semibold, done ? .black : Color(ft: 0x1A1F29, 0.89), ls: -0.38).fixedSize()
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                BizSpinner(live: live && !done && !still).opacity(done ? 0 : 1).animation(.easeOut(duration: 0.12), value: done)
                Text(best ? "\(C.best.now) \(Self.score(C.scores[i]))" : Self.score(C.scores[i])).ft(14, .semibold, best ? Color(ft: 0x1B64DA) : .ftInk3, ls: -0.2).fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(best ? Color(ft: 0x3182F6, 0.16) : Color(ft: 0x07194C, 0.05), in: .capsule)
                    .offset(x: done ? 0 : 32).opacity(done ? 1 : 0)
                    .animation(done ? .timingCurve(0.22, 0.61, 0.36, 1, duration: 0.285).delay(wait) : .easeOut(duration: 0.12), value: done)
            }
        }
        .padding(.horizontal, 14).frame(height: 60)
        .background {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous), lit = done && best
            shape.fill(lit ? Color(ft: 0xEAF2FE) : .white.opacity(0.4)).strokeBorder(lit ? Color.ftBlue : .white.opacity(0.6), lineWidth: 1)
                .animation(.easeInOut(duration: 0.29).delay(done && best ? wait + 0.285 : 0), value: done)
        }
    }
}

private struct BizSpinner: View {
    let live: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1125, paused: !live)) { line in
            let step = Int(line.date.timeIntervalSinceReferenceDate / 0.1125) % 8
            Canvas { c, _ in
                for i in 0..<8 {
                    let a = Double(i + step) * .pi / 4
                    var p = Path()
                    p.move(to: CGPoint(x: 16 + sin(a) * 6.5, y: 16 - cos(a) * 6.5)); p.addLine(to: CGPoint(x: 16 + sin(a) * 11, y: 16 - cos(a) * 11))
                    c.stroke(p, with: .color(Color(ft: 0xAEB5BE, 1 - Double(i) * 0.11)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                }
            }
        }
        .frame(width: 32, height: 32)
    }
}

/// 리포트 항목 그림 — 경력 · 만족도 · 구성력 · 위트 · 발성
private struct BizReportIcon: View {
    let index: Int, on: Bool
    private static let colors: [UInt32] = [0xFFB331, 0xF04452, 0x3182F6, 0xFF8A3D, 0x1FC39B]
    var body: some View {
        ZStack {
            draw(Color(ft: 0xB9C0C8)).opacity(on ? 0 : 1)
            draw(Color(ft: Self.colors[index])).opacity(on ? 1 : 0)
        }
        .animation(.easeOut(duration: 0.2), value: on)
        .frame(width: 32, height: 32)
    }
    private func draw(_ color: Color) -> some View {
        Canvas { c, s in
            c.scaleBy(x: s.width / 24, y: s.height / 24)
            func fill(_ d: String) { c.fill(BizSVG.parsed(d), with: .color(color)) }
            func line(_ d: String, _ w: CGFloat, _ tone: Color? = nil) { c.stroke(BizSVG.parsed(d), with: .color(tone ?? color), style: StrokeStyle(lineWidth: w, lineCap: .round)) }
            func box(_ r: CGRect, _ k: CGFloat, _ a: Double = 1) { c.fill(Path(roundedRect: r, cornerRadius: k), with: .color(color.opacity(a))) }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tone: Color) { c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(tone)) }
            switch index {
            case 0:
                fill("M6.5 3.5h11v4.6a5.5 5.5 0 0 1-11 0V3.5Z"); line("M6.5 5H3.8v1.2a3.6 3.6 0 0 0 3.4 3.6M17.5 5h2.7v1.2a3.6 3.6 0 0 1-3.4 3.6", 1.8); fill("M10.6 13.2h2.8v3.6h-2.8z")
                box(CGRect(x: 7.4, y: 17.4, width: 9.2, height: 3.1), 1.2)
            case 1: fill("M12 20.6s-7.4-4.5-9.3-9C1.3 8.3 3.3 4.6 6.9 4.6c2 0 3.4 1.1 5.1 2.9 1.7-1.8 3.1-2.9 5.1-2.9 3.6 0 5.6 3.7 4.2 7-1.9 4.5-9.3 9-9.3 9Z")
            case 2: box(CGRect(x: 3.5, y: 3.6, width: 17, height: 4.4), 1.6); box(CGRect(x: 3.5, y: 9.8, width: 17, height: 4.4), 1.6, 0.8); box(CGRect(x: 3.5, y: 16, width: 11, height: 4.4), 1.6, 0.6)
            case 3: dot(12, 12, 9, color); dot(9, 10, 1.3, .white); dot(15, 10, 1.3, .white); line("M8.2 13.6a4.3 4.3 0 0 0 7.6 0", 1.8, .white)
            default: box(CGRect(x: 8.8, y: 2.8, width: 6.4, height: 11.4), 3.2); line("M5.6 10.8a6.4 6.4 0 0 0 12.8 0M12 17.4v3.4", 2)
            }
        }
    }
}
