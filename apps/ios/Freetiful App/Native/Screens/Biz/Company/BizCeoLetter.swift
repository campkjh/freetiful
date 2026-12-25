import SwiftUI

/// 인사말 글 조각 — hl = 형광펜, strong = 파란 글
struct BizCeoSeg {
    enum Kind { case hl, strong }
    let s: String
    let k: Kind?
    init(_ s: String, _ k: Kind? = nil) { self.s = s; self.k = k }
}

/// ② 인사말(웹 CeoLetter) — 문단이 스크롤에 맞춰 연회색에서 진한 글자로 차오르고, 핵심 문장에 형광펜이 그어진다.
/// 넓은 화면은 왼쪽에 대표 얼굴 · 읽은 만큼 차는 선이 따라온다
struct BizCeoLetter: View {
    @Environment(\.ceoBox) private var box
    /// 문단 다섯 + '감사합니다'
    @State private var fills = (0...BizCeoLetterCopy.paragraphs.count).map { _ in BizCeoFollow(0.14) }
    @State private var tall: CGFloat = 0

    var body: some View {
        let lang = BizLanguage.shared.now, big = box.column >= 900
        let rail: CGFloat = big ? 260 : 208, gap: CGFloat = big ? 88 : 56
        letter(lang)
            .padding(.leading, box.wide ? rail + gap : 0)
            .overlay(alignment: .topLeading) {
                if box.wide {
                    BizCeoRail(fills: fills).frame(width: rail, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                        .modifier(BizCeoStick(top: 100, tall: tall))
                }
            }
            .frame(maxWidth: 1140)
            .padding(.horizontal, box.gutter)
            .padding(.top, box.wide ? 160 : box.roomy ? 140 : 96).padding(.bottom, box.wide ? 160 : box.roomy ? 150 : 120)
            .frame(maxWidth: .infinity)
            .background(Color.white)
    }

    private func letter(_ lang: BizLang) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !box.wide {
                BizCeoEyebrow("CEO MESSAGE")
                BizCeoFrom().padding(.top, 20).padding(.bottom, 40)
            }
            ForEach(Array(BizCeoLetterCopy.paragraphs.enumerated()), id: \.offset) { i, p in
                BizCeoFill(segs: p[lang] ?? [], follow: fills[i]).padding(.bottom, box.wide ? 44 : box.roomy ? 36 : 28)
                if i == 1 { BizCeoStat().padding(.top, box.roomy ? 8 : 4).padding(.bottom, box.roomy ? 52 : 40) }
            }
            .id(lang)
            BizCeoFill(segs: [BizCeoSeg(BizCeoCopy.thanks.now)], ink: .ftSub, follow: fills[fills.count - 1]).id(lang).padding(.top, 8)
            BizCeoSign().padding(.top, (box.wide ? 64 : 48) + (box.wide ? 44 : box.roomy ? 36 : 28))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 긴 본문 옆에서 따라오는 칸(웹 sticky) — 바깥 칸 끝에 닿으면 멈춘다
struct BizCeoStick: ViewModifier {
    let top: CGFloat
    /// 따라오는 칸의 높이
    let tall: CGFloat
    @State private var room: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .visualEffect { [top, tall, room] v, g in v.offset(y: min(max(0, top - g.frame(in: .scrollView(axis: .vertical)).minY), max(0, room - tall))) }
            .frame(maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
    }
}

/// 보내는 사람 — 얼굴 · 이름 · 자리
private struct BizCeoFrom: View {
    var body: some View {
        HStack(spacing: 14) {
            FTImage(BizCeoCopy.face, side: 80, placeholder: .clear).frame(width: 56, height: 56)
                .background { RadialGradient(colors: [Color(ft: 0x2C4468), Color(ft: 0x0E1A30)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 48) }
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(BizCeoCopy.name.now).ft(17, .bold, .ftInk, lh: 1.5)
                Text("\(BizCeoCopy.company.now) · \(BizCeoCopy.role.now)").ft(14, .regular, .ftHint, lh: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct BizCeoRail: View {
    let fills: [BizCeoFollow]
    @Environment(\.ceoBox) private var box
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BizCeoEyebrow("CEO MESSAGE")
            BizCeoFrom().padding(.top, 20)
            Capsule().fill(Color.ftLine).frame(width: 2, height: min(280, box.h * 0.36))
                .overlay { Line(fills: fills) }
                .clipShape(Capsule())
                .padding(.leading, 27).padding(.top, 32)
        }
        .accessibilityHidden(true)
    }
    /// 문단들이 찬 평균만큼 파랑
    private struct Line: View {
        let fills: [BizCeoFollow]
        var body: some View { Color.ftBlue.scaleEffect(y: fills.reduce(0) { $0 + $1.now } / CGFloat(fills.count), anchor: .top) }
    }
}

// MARK: - 차오르는 문단

private struct BizCeoFill: View {
    let segs: [BizCeoSeg]
    var ink: Color = .ftInk
    let follow: BizCeoFollow
    @Environment(\.ceoBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var marked = false
    @State private var measured = false

    var body: some View {
        let size: CGFloat = box.wide ? (box.column >= 900 ? 26 : 24) : box.roomy ? 23 : box.w < 375 ? 18.5 : 20
        let (base, full, count, last) = texts(size)
        let high = box.h + 56
        // 아래 = 연회색 글과 형광펜, 위 = 낱말마다 드러나는 진한 글
        ZStack(alignment: .topLeading) {
            base.style(size, .ftDash).textRenderer(BizCeoMarkerPen(x: marked ? 1 : 0)).animation(.ftSlide(1.1), value: marked)
            full.style(size, ink).modifier(Ink(follow: follow, count: count)).accessibilityHidden(true)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Cue(follow: follow, count: count, last: last, on: $marked))
        .onGeometryChange(for: CGFloat.self) { g in
            // 문단 위 끝이 화면 86% 에 오면 차기 시작해 아래 끝이 50% 를 지날 때 다 찬다
            let f = g.frame(in: .scrollView(axis: .vertical))
            return CX.clamp((high * 0.86 - 56 - f.minY) / (f.height + high * 0.36))
        } action: { v in
            follow.aim(still ? 1 : v, at: !measured || still)
            measured = true
        }
    }

    private func texts(_ size: CGFloat) -> (Text, Text, Int, Int) {
        var base = Text(verbatim: ""), full = Text(verbatim: ""), i = 0, last = -1
        for seg in segs {
            for w in BizCeoSplit.fill(seg.s, BizLanguage.shared.now) {
                let mark = BizCeoMark(i: i, hl: seg.k == .hl), bold = seg.k == .strong
                let one = Text(verbatim: w).font(.ft(size, bold ? .bold : .semibold))
                base = base + one.customAttribute(mark)
                full = full + (bold ? one.foregroundStyle(Color.ftBlue) : one).customAttribute(mark)
                if seg.k == .hl { last = i }
                i += 1
            }
        }
        return (base, full, i, last)
    }

    private struct Ink: ViewModifier {
        let follow: BizCeoFollow
        let count: Int
        func body(content: Content) -> some View {
            content.textRenderer(BizCeoWordPen(t: follow.now * CGFloat(count + 3)) { u, i in BizCeoLook(alpha: CX.clamp((u - CGFloat(i)) / 3)) })
        }
    }
    /// 형광펜 문장의 마지막 낱말까지 차면 긋고, 되돌아가면 걷는다
    private struct Cue: ViewModifier {
        let follow: BizCeoFollow
        let count: Int
        let last: Int
        @Binding var on: Bool
        func body(content: Content) -> some View {
            let x = last < 0 ? 0 : CX.clamp((follow.now * CGFloat(count + 3) - CGFloat(last)) / 3)
            content.onChange(of: x >= 0.98 ? 1 : x < 0.5 ? 0 : -1, initial: true) { _, v in if v >= 0, on != (v == 1) { on = v == 1 } }
        }
    }
}

private extension Text {
    func style(_ size: CGFloat, _ color: Color) -> some View { ft(size, .semibold, color, lh: size >= 24 ? 1.62 : size >= 23 ? 1.66 : 1.7, ls: -0.02 * size) }
}

/// 글자 상자의 62~94% 에 파란 형광펜 — 여러 줄이면 앞줄부터 이어서 긋는다
private struct BizCeoMarkerPen: TextRenderer {
    var x: CGFloat
    var animatableData: CGFloat { get { x } set { x = newValue } }
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        var lines: [CGRect] = []
        for line in layout {
            let marked = line.filter { $0[BizCeoMark.self]?.hl == true }.map(\.typographicBounds.rect)
            if let first = marked.first { lines.append(marked.dropFirst().reduce(first) { $0.union($1) }) }
        }
        var left = lines.reduce(0) { $0 + $1.width } * x
        for r in lines where left > 0 {
            ctx.fill(Path(CGRect(x: r.minX, y: r.minY + r.height * 0.62, width: min(left, r.width), height: r.height * 0.32)), with: .color(.ftBlue.opacity(0.22)))
            left -= r.width
        }
        for line in layout { ctx.draw(line) }
    }
}

// MARK: - 숫자 칸 · 서명

/// 1,000여 명 · 방송사 — 문단의 사실을 크게
private struct BizCeoStat: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var on = false

    var body: some View {
        let roomy = box.roomy, wide = box.wide
        Group {
            if roomy {
                HStack(alignment: .bottom, spacing: 22) { number(wide); Spacer(minLength: 0); hosts(.trailing) }.padding(.horizontal, wide && box.column < 900 ? 32 : 40).padding(.vertical, 36)
            } else {
                VStack(alignment: .leading, spacing: 22) { number(wide); hosts(.leading) }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 28)
            }
        }
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onScrollVisibilityChange(threshold: 0.35) { if $0 { on = true } }
    }

    private func number(_ wide: Bool) -> some View {
        // 펼친 듀오는 칸이 좁아 방송사 칩과 나란히 들어가게 줄인다
        let tight = wide && box.column < 900, size: CGFloat = tight ? 52 : wide ? 64 : 56
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                BizSubCount(target: 1000, size: size, tracking: -0.04 * size)
                Text(BizCeoCopy.statSuffix.now).font(.ft(wide && !tight ? 28 : 24, .bold)).tracking(-0.5).foregroundStyle(Color.ftInk)
            }
            .fixedSize()
            .frame(height: size)
            Text(BizCeoCopy.statLabel.now).ft(wide ? 17 : 16, .medium, .ftInk3).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func hosts(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(Array(BizCeoCopy.statChips.enumerated()), id: \.offset) { i, chip in
                    let shown = on || still
                    Text(chip).ft(15, .bold, .ftInk2, ls: 0.3).padding(.horizontal, 16).frame(height: 40)
                        .background(.white, in: Capsule()).shadow(color: Color(ft: 0x022047, 0.05), radius: 5, y: 2)
                        .scaleEffect(shown ? 1 : 0.9).offset(y: shown ? 0 : 10)
                        .animation(.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.6).delay(Double(i) * 0.09 + 0.3), value: on)
                        .opacity(shown ? 1 : 0).animation(.ftSlide(0.5).delay(Double(i) * 0.09 + 0.3), value: on)
                }
            }
            Text(BizCeoCopy.statChipsLabel.now).ft(14, .regular, .ftHint)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// 서명 줄 — 왼쪽 선이 그어지고 서명이 왼쪽부터 펜으로 쓰듯 드러난다
private struct BizCeoSign: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var lined = false
    @State private var ink: CGFloat = 0

    var body: some View {
        let width: CGFloat = box.wide ? 210 : 180
        HStack(alignment: .bottom, spacing: 24) {
            Rectangle().fill(Color.ftLine).frame(height: 1).scaleEffect(x: lined || still ? 1 : 0, anchor: .leading).padding(.bottom, 30)
            VStack(alignment: .trailing, spacing: 0) {
                Text(BizCeoCopy.company.now).ft(16, .bold, .ftInk, lh: 1.5)
                (Text(BizCeoCopy.role.now + " ") + Text(BizCeoCopy.name.now).font(.ft(15, .bold)).foregroundStyle(Color.ftInk2)).ft(15, .regular, .ftSub, lh: 1.5).padding(.top, 4)
                Image("web-ceo-signature").resizable().scaledToFit().frame(width: width).opacity(0.88)
                    .modifier(Pen(v: still ? 1 : ink))
                    .onScrollVisibilityChange(threshold: 0.6) { if $0, ink == 0 { withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: 1.9)) { ink = 1 } } }
                    .padding(.top, 10)
            }
            .fixedSize()
        }
        .onScrollVisibilityChange(threshold: 0.4) { if $0, !lined { withAnimation(.ftSlide(1.2)) { lined = true } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BizCeoCopy.company.now) \(BizCeoCopy.role.now) \(BizCeoCopy.name.now)")
    }

    /// 부드러운 끝(30%)이 왼쪽에서 오른쪽으로 지나간다
    private struct Pen: ViewModifier, Animatable {
        var v: CGFloat
        nonisolated var animatableData: CGFloat { get { v } set { v = newValue } }
        func body(content: Content) -> some View {
            content.mask {
                LinearGradient(colors: [.black, .clear], startPoint: UnitPoint(x: v * 1.3 - 0.3, y: 0.5), endPoint: UnitPoint(x: v * 1.3, y: 0.5))
            }
        }
    }
}
