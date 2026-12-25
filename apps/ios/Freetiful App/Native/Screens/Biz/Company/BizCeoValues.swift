import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// 쌓이는 카드의 자리 셈 — s = 목록 위 끝이 머리줄 아래를 지나 올라간 길이
private struct BizCeoStack {
    let n = 4
    let h: CGFloat, gap: CGFloat, base: CGFloat, step: CGFloat, foot: CGFloat, still: Bool

    @MainActor init(_ box: BizCeoBox, still: Bool) {
        let seen = box.h - box.bottom
        if box.wide {
            // 웹은 머리줄 아래 110 — 키 낮은 펼친 듀오는 네 장이 다 들어오게 당긴다
            base = seen > 700 ? 110 : 32; step = seen > 700 ? 18 : 12; gap = 40
            h = min(560, max(380, seen - base - step * 3 - 28))
        } else {
            base = 20; step = 12; gap = 28
            h = min(500, max(380, min(box.h - 150, seen - 72)))
        }
        foot = box.h * 0.06
        self.still = still
    }
    var total: CGFloat { CGFloat(n) * h + CGFloat(n - 1) * gap + foot }
    func top(_ i: Int) -> CGFloat { base + CGFloat(i) * step }
    func seat(_ i: Int) -> CGFloat { CGFloat(i) * (h + gap) }
    /// 목록 안에서 카드의 지금 자리(붙었으면 스크롤을 따라 내려온다)
    func y(_ i: Int, _ s: CGFloat) -> CGFloat {
        still ? seat(i) : min(max(seat(i), top(i) + s), total - foot - h - (i < n - 1 ? gap : 0))
    }
    /// 다음 카드가 얼마나 덮었나
    func cover(_ i: Int, _ s: CGFloat) -> CGFloat {
        guard !still, i < n - 1 else { return 0 }
        return CX.clamp(1 - (y(i + 1, s) - s - top(i + 1)) / (h + 40))
    }
    func front(_ s: CGFloat, _ view: CGFloat) -> Int {
        if still { return (0..<n).last { seat($0) - s < view * 0.5 } ?? 0 }
        return (0..<(n - 1)).last { cover($0, s) > 0.5 }.map { $0 + 1 } ?? 0
    }
}

/// ③ 경영 철학(웹 CeoValues) — 카드 네 장이 쌓인다. 다음 카드가 덮는 만큼 앞 카드는 줄며 어두워진다.
/// 넓은 화면은 왼쪽 제목 · 목록이 따라오며 지금 카드가 진해진다(누르면 그 카드로)
struct BizCeoValues: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoAwake) private var awake
    @Environment(\.ceoScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var play = BizCeoPlay()
    @State private var front = 0
    /// 04 카드 — 화면에 걸쳤나 · 폰이 반 넘게 보이나
    @State private var last = Show()
    @State private var tall: CGFloat = 0
    private struct Show: Equatable { var visible = false, near = false }

    var body: some View {
        let m = BizCeoStack(box, still: still), wide = box.wide
        let gap: CGFloat = box.column >= 900 ? 72 : 44, side = (box.column - gap) * 0.41
        Group {
            if wide {
                cards(m).padding(.leading, side + gap)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 0) { head; index(m).padding(.top, box.column >= 900 ? 48 : 32) }
                            .frame(width: side, alignment: .leading)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                            .modifier(BizCeoStick(top: m.base, tall: tall))
                    }
            } else {
                VStack(alignment: .leading, spacing: 40) { head; cards(m) }
            }
        }
        .frame(width: box.column)
        .padding(.top, wide ? 130 : box.roomy ? 130 : 110).padding(.bottom, wide ? 110 : 90)
        .frame(maxWidth: .infinity)
        .background(Color.ftFill)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 14) {
            BizCeoEyebrow("OUR PHILOSOPHY")
            BizCeoTitle(BizCeoCopy.valuesTitle.now)
        }
        .bizSubRise()
    }

    private func index(_ m: BizCeoStack) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(BizCeoCopy.values.enumerated()), id: \.offset) { i, v in
                Button {
                    FTHaptic.select()
                    scroll(m.seat(i) - (still ? 24 : m.top(i)) + 2 - play.y, 1)
                } label: {
                    HStack(spacing: 16) {
                        Text(v.num).font(.ft(14, .semibold)).monospacedDigit().frame(width: 24, alignment: .leading)
                        Text(v.title.now).font(.ft(box.column >= 900 ? 18 : 17, .semibold)).tracking(-0.36).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(front == i ? Color.ftInk : .ftMute).animation(.easeInOut(duration: 0.4), value: front)
                    .padding(.vertical, 15)
                    .overlay(alignment: .top) { Rectangle().fill(Color.ftLine).frame(height: 1) }
                    .overlay(alignment: .bottom) { if i == m.n - 1 { Rectangle().fill(Color.ftLine).frame(height: 1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.98))
                .accessibilityAddTraits(front == i ? .isSelected : [])
            }
        }
    }

    private func cards(_ m: BizCeoStack) -> some View {
        let view = box.h, phone = BizCeoTech.front(m.h, box)
        return ZStack(alignment: .top) {
            ForEach(Array(BizCeoCopy.values.enumerated()), id: \.offset) { i, v in
                Group {
                    if let photo = v.photo {
                        BizCeoPhotoCard(src: photo, at: UnitPoint(x: v.at?[0] ?? 0.5, y: v.at?[1] ?? 0.5), title: v.title.now, desc: v.desc.now)
                    } else {
                        BizCeoTech(title: v.title.now, desc: v.desc.now, height: m.h, visible: last.visible && awake, want: front == i || last.near)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: m.h)
                .overlay { if i < m.n - 1 { BizCeoDim(play: play, i: i, m: m) } }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .background { RoundedRectangle(cornerRadius: 5).fill(.black).padding(30).shadow(color: Color(ft: 0x022047, 0.35), radius: 30, y: 30) }
                .visualEffect { [m] c, g in
                    let s = -g.frame(in: .scrollView(axis: .vertical)).minY
                    return c.scaleEffect(1 - 0.06 * m.cover(i, s), anchor: .top).offset(y: m.y(i, s))
                }
            }
        }
        .frame(height: m.total, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView(axis: .vertical)).minY } action: { s in
            play.y = s
            // 멀리 있는 동안은 끝 값에 묶어 카드 막이 다시 그려지지 않는다
            play.set(CX.clamp(s, -view, m.total))
            let now = m.front(s, view)
            if now != front { front = now }
            let top = m.y(m.n - 1, s) - s, seen = (view - box.bottom - top - phone.y) / BizCeoDevice<EmptyView>.height(phone.w)
            let show = Show(visible: top < view && top > -m.h, near: top > -m.h * 0.6 && seen > (last.near ? 0.25 : 0.5))
            if show != last { last = show }
        }
    }
}

private struct BizCeoDim: View {
    let play: BizCeoPlay
    let i: Int
    let m: BizCeoStack
    var body: some View { Color(ft: 0x0B1220).opacity(0.42 * m.cover(i, play.p)).allowsHitTesting(false) }
}

// MARK: - 사진 카드

private struct BizCeoCardText: View {
    let title: String
    let desc: String
    var dark = false
    @Environment(\.ceoBox) private var box
    var body: some View {
        let big = box.column >= 900, size: CGFloat = box.wide ? (big ? 36 : 30) : 26
        VStack(alignment: .leading, spacing: 10) {
            BizCeoBalance { Text(title).ft(size, .bold, dark ? .ftInk : .white, lh: 1.3, ls: -0.03 * size) }.accessibilityAddTraits(.isHeader)
            Text(desc).ft(box.wide ? (big ? 17 : 16) : 15, .regular, dark ? .ftInk3 : .white.opacity(0.84), lh: 1.65)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    static func inset(_ box: BizCeoBox) -> EdgeInsets {
        box.wide ? (box.column >= 900 ? EdgeInsets(top: 0, leading: 40, bottom: 38, trailing: 40) : EdgeInsets(top: 0, leading: 32, bottom: 32, trailing: 32)) : EdgeInsets(top: 0, leading: 24, bottom: 26, trailing: 24)
    }
}

/// 행사 사진 + 아래쪽 그라데이션 흐림 + 색 막 + 글
private struct BizCeoPhotoCard: View {
    let src: String
    let at: UnitPoint
    let title: String
    let desc: String
    @Environment(\.ceoBox) private var box
    @State private var frost: UIImage?

    var body: some View {
        ZStack(alignment: .bottom) {
            FTImage(src, side: 500, anchor: at, placeholder: .ftInk, onLoad: { image in
                guard frost == nil else { return }
                Task { let made = await BizCeoFrost.make(image); withAnimation(.easeOut(duration: 0.2)) { frost = made } }
            })
            if let frost {
                BizCeoCover(image: frost, at: at)
                    .mask {
                        LinearGradient(stops: [.init(color: .clear, location: 0.38), .init(color: .black.opacity(0.5), location: 0.38 + 0.62 * 0.3), .init(color: .black, location: 0.38 + 0.62 * 0.6)], startPoint: .top, endPoint: .bottom)
                    }
                    .transition(.opacity)
            }
            LinearGradient(stops: [.init(color: Color(ft: 0x020913, 0.2), location: 0), .init(color: Color(ft: 0x020913, 0), location: 0.26), .init(color: Color(ft: 0x020913, 0.4), location: 0.54), .init(color: Color(ft: 0x020913, 0.88), location: 1)], startPoint: .top, endPoint: .bottom)
            BizCeoCardText(title: title, desc: desc).padding(BizCeoCardText.inset(box))
        }
        .background(Color.ftInk)
        .accessibilityElement(children: .combine)
    }
}

/// FTImage 와 같은 자리에 놓이는 그림
private struct BizCeoCover: View {
    let image: UIImage
    let at: UnitPoint
    var body: some View {
        GeometryReader { g in
            let k = max(g.size.width / image.size.width, g.size.height / image.size.height), w = image.size.width * k, h = image.size.height * k
            Image(uiImage: image).resizable().frame(width: w, height: h).offset(x: (g.size.width - w) * at.x, y: (g.size.height - h) * at.y)
        }
        .clipped()
    }
}

/// 흐린 사진 한 장을 미리 구워 둔다(웹 backdrop-filter blur 28 · saturate 150%) — 스크롤하는 동안 흐림을 다시 셈하지 않게
private enum BizCeoFrost {
    private static let maker = CIContext()
    static func make(_ image: UIImage) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CIImage(image: image) else { return nil }
            // 카드에 놓이는 배율의 어림(짧은 변 = 카드 높이 500pt)에 맞춰 줄인 뒤 흐린다
            let k = 250 / max(1, min(source.extent.width, source.extent.height))
            let small = source.transformed(by: CGAffineTransform(scaleX: k, y: k))
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = small.clampedToExtent(); blur.radius = 14
            let rich = CIFilter.colorControls()
            rich.inputImage = blur.outputImage; rich.saturation = 1.5
            guard let out = rich.outputImage, let cg = maker.createCGImage(out, from: small.extent) else { return nil }
            return UIImage(cgImage: cg)
        }.value
    }
}

// MARK: - 04 기술 기반 혁신(비단 + 폰)

private struct BizCeoTech: View {
    let title: String
    let desc: String
    let height: CGFloat
    let visible: Bool
    let want: Bool
    @Environment(\.ceoBox) private var box
    /// 글 칸 위 끝 ~ 카드 바닥 — 글이 길어도 폰과 겹치지 않게 폰 크기 · 막이 이걸 본다
    @State private var text: CGFloat = 0

    /// 앞 폰의 어림 크기 · 자리(시작할 때를 재는 데 쓴다)
    static func front(_ h: CGFloat, _ box: BizCeoBox) -> (w: CGFloat, y: CGFloat) {
        box.wide ? (h * 0.38, h * 0.12) : (min(box.column * 0.59, h * 0.415), max(28, h * 0.056))
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = height, tb = text > 0 ? text : box.wide ? 179 : 144
            ZStack(alignment: .topLeading) {
                BizSilk(active: visible).zIndex(-2)
                if box.wide { pair(w, h, tb) } else { single(w, h, tb) }
                // 폰 아래 끝이 글 위에서 스며드는 흐림
                Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .light)
                    .frame(height: box.wide ? h * 0.3 : tb + 66)
                    .mask {
                        if box.wide {
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.5), location: 0.3), .init(color: .black, location: 0.6)], startPoint: .top, endPoint: .bottom)
                        } else {
                            let k = 1 / (tb + 66)
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.12), location: 16 * k), .init(color: .black.opacity(0.38), location: 33 * k), .init(color: .black.opacity(0.72), location: 50 * k), .init(color: .black, location: 66 * k)], startPoint: .top, endPoint: .bottom)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .zIndex(box.wide ? -1 : 0)
                LinearGradient(stops: veil(h, tb), startPoint: .top, endPoint: .bottom).zIndex(box.wide ? -1 : 0)
                BizCeoCardText(title: title, desc: desc, dark: true)
                    .padding(BizCeoCardText.inset(box))
                    .frame(width: box.wide ? w * 0.575 - 60 + BizCeoCardText.inset(box).leading + BizCeoCardText.inset(box).trailing : w)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { text = $0 }
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
            .frame(width: w, height: h)
        }
        .accessibilityElement(children: .combine)
    }

    private func veil(_ h: CGFloat, _ tb: CGFloat) -> [Gradient.Stop] {
        func at(_ a: Double, _ y: CGFloat) -> Gradient.Stop { .init(color: Color(ft: 0xF6F9FF, a), location: CX.clamp(y / h)) }
        return box.wide ? [at(0, h * 0.64), at(0.55, h * 0.84), at(0.85, h)] : [at(0, h - tb - 56), at(0.2, h - tb - 21), at(0.6, h - tb + 24), at(0.9, h)]
    }

    /// 폰 · 펼친 세로 — 앞 폰 한 대, 아래는 글 위에서 투명하게 사라진다
    private func single(_ w: CGFloat, _ h: CGFloat, _ tb: CGFloat) -> some View {
        let top = max(28, h * 0.056), pw = max(60, min(w * 0.59, h * 0.415, (h - tb - 30 - top) * 0.686))
        return review(pw).offset(x: (w - pw) / 2, y: top)
            .frame(width: w, height: h, alignment: .topLeading)
            .mask {
                LinearGradient(stops: [.init(color: .black, location: CX.clamp((h - tb - 52) / h)), .init(color: .black.opacity(0.38), location: CX.clamp((h - tb - 14) / h)), .init(color: .clear, location: CX.clamp((h - tb + 10) / h))], startPoint: .top, endPoint: .bottom)
            }
    }

    /// 넓은 화면 — 앞 폰은 오른쪽에 크게 똑바로, 뒤 폰(진행자 목록)은 왼쪽 위로 비켜 작게
    @ViewBuilder private func pair(_ w: CGFloat, _ h: CGFloat, _ tb: CGFloat) -> some View {
        let fw = min(w * 0.34, h * 0.38), top = max(30, h * 0.054)
        let bw = min(fw * 0.68, (h - tb - 36 - top) * 0.47)
        if bw >= fw * 0.55 {
            BizCeoFloat(on: visible, late: true) {
                BizCeoDevice(width: bw) { screen in
                    FTImage(BizCeoCopy.screens[0], side: 500, anchor: .top, placeholder: .white).frame(width: screen.width, height: screen.height - screen.width * 0.138).offset(y: screen.width * 0.138)
                }
                .rotationEffect(.degrees(-3))
            }
            .offset(x: w * 0.945 - fw - bw * 0.62, y: top)
        }
        review(fw).offset(x: w * 0.945 - fw, y: min(h * 0.12, h - fw * 2.093 - 40))
    }

    private func review(_ width: CGFloat) -> some View {
        BizCeoFloat(on: visible) {
            BizCeoDevice(width: width) { screen in BizCeoReview(screen: screen, visible: visible, want: want, wide: box.wide) }
        }
    }
}

/// 9초에 한 번 살짝 떠오르내린다
private struct BizCeoFloat<Content: View>: View {
    let on: Bool
    /// 뒤 폰은 반대로
    var late = false
    @ViewBuilder let content: Content
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        content
            .visualEffect { [up, late] v, g in v.offset(y: up != late ? -0.01 * g.size.height : 0) }
            .onChange(of: on && !still, initial: true) { _, go in
                withAnimation(go ? .easeInOut(duration: 4.5).repeatForever(autoreverses: true) : .easeOut(duration: 0.4)) { up = go }
            }
    }
}
