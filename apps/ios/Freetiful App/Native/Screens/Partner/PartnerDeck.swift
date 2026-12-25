import SwiftUI

/// 업체 사진 카드 덱 — 한 칸씩 왼쪽으로 넘어가다, 한 바퀴 돌면 한 장으로 모여 뒤집히고 부채처럼 다시 펼쳐진다(웹 MatchCardDeck).
/// 뒤에는 지금 가운데 사진이 흐리게 깔린다
struct PartnerDeck: View {
    let images: [String]
    let playing: Bool

    private static let size = CGSize(width: 84, height: 112)
    /// 가운데에서 떨어진 칸 → 옆으로 · 크기 · 투명도 · 겹침(3 = 안 보이는 대기 칸)
    private static let slots: [(x: CGFloat, scale: CGFloat, opacity: Double, z: Double)] = [(0, 1, 1, 6), (62, 0.8, 1, 5), (112, 0.64, 0.92, 4), (138, 0.5, 0, 3)]
    private enum Phase { case run, gather, back, flip, fan }
    private struct Step: Equatable { var index = 0; var phase = Phase.run }

    @State private var step = Step()
    @State private var turn = 0.0
    @State private var backShown = false

    private var n: Int { images.count }
    /// 다섯 장보다 적으면 '안 보이는 칸'에만 되풀이해 고리를 만든다(보이는 칸엔 같은 사진이 두 번 안 나온다)
    private var ring: Int { n <= 1 ? n : n * Int((7.0 / Double(n)).rounded(.up)) }

    var body: some View {
        ZStack {
            ForEach(0..<ring, id: \.self) { slot($0) }
            // 늘 놓아 두고 값만 바꾼다 — 그때 만들면 한 박자 늦게 뜬다
            Flip(turn: turn, image: n > 0 ? images[step.index % n] : "").scaleEffect(backShown ? 1 : 0.3).opacity(backShown ? 1 : 0).zIndex(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { backdrop }
        .clipped()
        .task(id: playing) { if playing { await play() } }
    }

    private var backdrop: some View {
        ZStack {
            Color(ft: 0xE9EEF5)
            ForEach(Array(images.enumerated()), id: \.offset) { i, src in
                FTImage(src, side: 40, placeholder: .clear).scaleEffect(1.3).blur(radius: 18).saturation(1.15)
                    .opacity(n > 0 && step.index % n == i ? 1 : 0)
            }
            LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.9), value: step.index)
    }

    private func slot(_ j: Int) -> some View {
        var off = ring <= 1 ? 0 : (j - step.index) % ring
        if off < 0 { off += ring }
        if off > ring / 2 { off -= ring }
        let far = abs(off)
        // 두 장이면 왼쪽 칸은 안 보이는 칸(가운데가 왼쪽으로 빠지며 흐려진다)
        let shown = far <= (n >= 5 ? 2 : 1) && !(n == 2 && off < 0)
        let place = Self.slots[shown ? far : min(max(far, 1), 3)]
        let gathered = step.phase == .gather || step.phase == .back || step.phase == .flip
        // 펼칠 때 가운데 카드는 뒤집힌 카드와 같은 자리라 바로, 나머지만 뒤에서 제자리로
        let move: Animation? = step.phase == .gather ? .timingCurve(0.55, 0, 0.8, 0.2, duration: 0.28)
            : step.phase == .fan && off == 0 ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.6)
        return Face(image: images[j % n])
            .scaleEffect(gathered ? 0.16 : place.scale)
            .offset(x: gathered ? 0 : CGFloat(off.signum()) * place.x)
            .animation(move, value: step)
            .opacity(gathered || !shown ? 0 : place.opacity)
            .animation(move == nil ? nil : .easeOut(duration: gathered ? 0.22 : 0.42), value: step)
            .zIndex(shown ? place.z : 2)
    }

    private func play() async {
        func hold(_ seconds: Double) async -> Bool { try? await Task.sleep(for: .seconds(seconds)); return !Task.isCancelled }
        guard n > 0 else { return }
        var count = 0
        // 넘어가던 도중에 멈췄다 다시 보이면 처음 장면부터
        if step.phase != .run { step.phase = .run; backShown = false; turn = 0 }
        while await hold(n == 1 ? 2.6 : 1.5) {
            count += 1
            guard n == 1 || count >= max(4, n) else { step.index = (step.index + 1) % ring; continue }
            count = 0
            step.phase = .gather
            guard await hold(0.2) else { return }
            step.phase = .back
            withAnimation(.spring(response: 0.34, dampingFraction: 0.68)) { backShown = true }
            guard await hold(0.86) else { return }
            step.phase = .flip
            withAnimation(.timingCurve(0.45, 0.05, 0.25, 1, duration: 0.62)) { turn = 1 }
            guard await hold(0.64) else { return }
            step.phase = .fan
            // 가운데 카드가 같은 자리에 선 다음 뒤집힌 카드를 거두고 뒷면으로 되돌려 둔다
            try? await Task.sleep(for: .milliseconds(40))
            backShown = false
            turn = 0
            guard await hold(0.52) else { return }
            step.phase = .run
        }
    }

    /// 카드 한 장 — 흰 테 · 모서리 ◆
    private struct Face: View {
        let image: String
        var body: some View { FTImage(image, side: 112, placeholder: Color(ft: 0xE9EEF5)).modifier(Edge(pip: .white.opacity(0.95))) }
    }
    private struct Edge: ViewModifier {
        let pip: Color
        func body(content: Content) -> some View {
            content.frame(width: PartnerDeck.size.width, height: PartnerDeck.size.height)
                .overlay(alignment: .topLeading) { mark }.overlay(alignment: .bottomTrailing) { mark }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white).padding(-2) }
        }
        private var mark: some View { RoundedRectangle(cornerRadius: 1).fill(pip).frame(width: 6, height: 6).rotationEffect(.degrees(45)).padding(8) }
    }
    /// 옆으로 돌아가는 한 장(0 = 파란 뒷면 → 1 = 사진)
    private struct Flip: View, Animatable {
        var turn: Double
        let image: String
        var animatableData: Double { get { turn } set { turn = newValue } }
        var body: some View {
            let bend = sin(turn * .pi)
            ZStack {
                if turn < 0.5 {
                    LinearGradient(stops: [.init(color: Color(ft: 0x5AA0FF), location: 0), .init(color: Color(ft: 0x3180F7), location: 0.55), .init(color: Color(ft: 0x2B6FE0), location: 1)],
                                   startPoint: UnitPoint(x: 0.28, y: 0), endPoint: UnitPoint(x: 0.72, y: 1))
                        .overlay { Image("web-logo-freetiful-wordmark").resizable().renderingMode(.template).scaledToFit().foregroundStyle(.white).frame(width: 56) }
                        .modifier(Edge(pip: Color(ft: 0xA9CBFF)))
                } else { Face(image: image).scaleEffect(x: -1) }
            }
            .rotation3DEffect(.degrees(turn * 180), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotationEffect(.degrees(-7 * bend))
            .scaleEffect(1 + 0.05 * bend)
        }
    }
}
