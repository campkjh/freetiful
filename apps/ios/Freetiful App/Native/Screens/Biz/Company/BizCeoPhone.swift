import SwiftUI

/// 아이폰 한 대(웹 valuesStyles 의 기기) — 티타늄 띠 · 검은 베젤 · 상태 줄 · 섬 · 옆 단추. 안쪽 길이는 모두 기기 폭의 몫이다
struct BizCeoDevice<Content: View>: View {
    let width: CGFloat
    /// 상태 줄 아래에 그릴 화면 — 화면 칸 크기를 준다
    @ViewBuilder let content: (CGSize) -> Content
    static func height(_ width: CGFloat) -> CGFloat { width * 2.093 }

    var body: some View {
        let u = width / 100, height = Self.height(width), sw = width * 0.936
        let screen = CGSize(width: sw, height: height - width * 0.064)
        ZStack(alignment: .topLeading) {
            // 닿는 그림자 · 가운데 · 넓게 퍼지는 것
            shell(16.3 * u).fill(.black).padding(12 * u).shadow(color: Color(ft: 0x142C70, 0.32), radius: 18 * u, y: 22 * u)
            shell(16.3 * u).fill(.black).padding(3 * u).shadow(color: Color(ft: 0x102254, 0.22), radius: 5 * u, y: 5 * u)
            key(x: -0.75, y: 33, h: 11); key(x: -0.75, y: 50, h: 18); key(x: -0.75, y: 72, h: 18); key(x: 99.35, y: 55, h: 28)
            BizGradient(angle: 135, stops: [(0xD2D5D9, 0), (0x7A7D82, 0.08), (0x3C3E42, 0.22), (0x8B8E93, 0.45), (0x3A3C40, 0.63), (0x6E7176, 0.83), (0xC6C9CD, 1)].map { .init(color: Color(ft: $0.0), location: $0.1) })
                .clipShape(shell(16.3 * u))
                .overlay { shell(16.3 * u).strokeBorder(.white.opacity(0.16), lineWidth: 0.4 * u) }
                .overlay { shell(16.3 * u).strokeBorder(.black.opacity(0.6), lineWidth: 0.15 * u) }
                .shadow(color: Color(ft: 0x0C1834, 0.22), radius: 0.6 * u, y: 0.6 * u)
            shell(15.1 * u).fill(Color(ft: 0x050507)).overlay { shell(15.1 * u).strokeBorder(.white.opacity(0.05), lineWidth: 0.2 * u) }.padding(1.2 * u)
            ZStack(alignment: .topLeading) {
                Color.white
                content(screen)
                status(sw)
                BizGradient(angle: 118, stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .white.opacity(0.04), location: 0.24), .init(color: .white.opacity(0), location: 0.4)])
            }
            .frame(width: screen.width, height: screen.height)
            .clipShape(shell(13.1 * u))
            .padding(3.2 * u)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private func shell(_ r: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }
    private func key(x: CGFloat, y: CGFloat, h: CGFloat) -> some View {
        let u = width / 100
        return RoundedRectangle(cornerRadius: 0.7 * u)
            .fill(LinearGradient(colors: [Color(ft: 0x4A4D52), Color(ft: 0xA9ACB1), Color(ft: 0x55585D)], startPoint: .leading, endPoint: .trailing))
            .frame(width: 1.4 * u, height: h * u).offset(x: x * u, y: y * u)
    }

    /// 상태 줄 — 시간은 왼쪽 귀, 아이콘은 오른쪽 귀 가운데
    private func status(_ w: CGFloat) -> some View {
        let v = w / 100
        return ZStack(alignment: .topLeading) {
            Color.white.frame(height: 13.8 * v)
            Text(verbatim: "9:41").font(.system(size: 4.35 * v, weight: .semibold)).foregroundStyle(Color(ft: 0x0B0B0F)).fixedSize()
                .padding(.leading, 2.4 * v).frame(width: 34 * v, height: 9.5 * v).offset(y: 2.8 * v)
            HStack(spacing: 1.4 * v) {
                Image("bizp-sb-bars").resizable().scaledToFit().frame(height: 2.95 * v)
                Image("bizp-sb-wifi").resizable().scaledToFit().frame(height: 2.8 * v)
                Image("bizp-sb-battery").resizable().scaledToFit().frame(height: 3.2 * v)
            }
            .padding(.trailing, 2.6 * v).frame(width: 34 * v, height: 9.5 * v).offset(x: 66 * v, y: 2.8 * v)
            Capsule().fill(RadialGradient(stops: [.init(color: Color(ft: 0x2A3550), location: 0), .init(color: Color(ft: 0x11151F), location: 0.53), .init(color: .black, location: 1)], center: UnitPoint(x: 0.8, y: 0.5), startRadius: 0, endRadius: 1.7 * v))
                .frame(width: 32 * v, height: 9.5 * v).offset(x: 34 * v, y: 2.8 * v)
        }
        .frame(width: w, height: 13.8 * v, alignment: .topLeading)
    }
}

/// 앞 폰의 화면(웹 CeoReviewPhone) — 키워드 판이 먼저 돌고, 리뷰 화면 속 제자리로 내려앉으며 위아래가 채워진 뒤 리뷰 줄 쪽으로 천천히 굴러간다.
/// 크기는 모두 390 디자인 폭의 몫. 한국어는 판이 캡처 속 같은 판에 녹아들고, 다른 언어는 그 언어 판이 끝까지 남는다
struct BizCeoReview: View {
    let screen: CGSize
    /// 화면에 걸쳐 있다 · 시작할 만큼 보인다(카드가 맨 앞이거나 폰이 반 넘게)
    let visible: Bool
    let want: Bool
    let wide: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var phase = Phase.idle
    /// 몇 번째 재생 — 판을 새로 붙인다
    @State private var play = 0
    @State private var picture: UIImage?
    @State private var runner: Task<Void, Never>?
    /// 한 번 돌았으면 물러났다 다시 올 때까지 쉰다
    @State private var armed = true
    private enum Phase { case idle, orb, morph, scroll, out }
    private static let shot = BizCeoCopy.screens[1]

    var body: some View {
        let s = screen.width / 390, height = screen.height - screen.width * 0.0354, bh = height / s - 156
        let run = min(450, 1290 - bh), start: CGFloat = wide ? 100 : 44, land = 221.8 - start
        let phase = still ? Phase.scroll : phase
        let late = phase == .morph || phase == .scroll, gone = phase == .out, rolled = still ? !wide : phase == .scroll || gone
        let keep = !still && BizLanguage.shared.now != .ko
        let roll: Animation? = phase == .scroll && !still ? .timingCurve(0.45, 0, 0.25, 1, duration: 3) : nil
        let clear: Animation = .easeOut(duration: 0.3)

        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    slice(0, 310, s).blur(radius: late || gone ? 0 : 6 * s).offset(y: late || gone ? 0 : -16 * s)
                        .animation(late ? .ftSlide(0.75).delay(0.3) : nil, value: late || gone)
                        .opacity(late ? 1 : 0).animation(late ? .easeInOut(duration: 0.5).delay(0.34) : gone ? clear : nil, value: late)
                    slice(310, 700, s).opacity(late && !keep ? 1 : 0).animation(late ? .linear(duration: 0.01).delay(0.65) : gone ? clear : nil, value: late)
                    slice(700, 1290, s).opacity(late ? 1 : 0).animation(late ? .easeInOut(duration: 0.4).delay(0.45) : gone ? clear : nil, value: late)
                }
                .offset(y: -(rolled ? run : 96) * s).animation(roll, value: rolled)
                if !still {
                    ZStack(alignment: .topLeading) {
                        BizCeoOrbSeat(s: s, idle: phase == .idle)
                        if phase == .orb || phase == .morph || (keep && rolled) { BizCeoOrb(width: 350 * s, live: phase == .orb && visible).id(play).transition(.identity) }
                    }
                    .offset(x: 20 * s, y: (start + (late || gone ? land : 0)) * s)
                    .animation(late ? .timingCurve(0.65, 0, 0.35, 1, duration: 0.65) : nil, value: late || gone)
                    .opacity(gone || (late && !keep) ? 0 : 1).animation(gone ? clear : late ? .linear(duration: 0.14).delay(0.65) : nil, value: gone || (late && !keep))
                    .offset(y: (rolled ? 96 - run : 0) * s).animation(roll, value: rolled)
                }
            }
            .frame(width: screen.width, height: bh * s, alignment: .topLeading).clipped()
            .offset(y: 156 * s)
            slice(-116, 0, s).background(.white).offset(y: 40 * s)
        }
        .frame(width: screen.width, height: height, alignment: .topLeading)
        .background(.white).clipped()
        .offset(y: screen.width * 0.0354)
        .onChange(of: Key(visible: visible, want: want), initial: true) { cue() }
        .onDisappear { runner?.cancel(); runner = nil }
        .task { if picture == nil, let url = FTAPI.asset(Self.shot) { picture = await FTImageLoader.shared.load(url, px: 2812) } }
    }

    /// 캡처(780×2812 = 390 폭 두 배)의 한 토막 — 위 116 은 머리줄, 그 아래가 띠
    private func slice(_ a: CGFloat, _ b: CGFloat, _ s: CGFloat) -> some View {
        Color.clear.frame(width: 390 * s, height: (b - a) * s)
            .overlay(alignment: .top) { if let picture { Image(uiImage: picture).resizable().interpolation(.high).frame(width: 390 * s, height: 1406 * s).offset(y: -(116 + a) * s) } }
            .clipped()
            .offset(y: max(0, a) * s)
    }

    private struct Key: Equatable { let visible, want: Bool }

    /// 보이고 시작할 자리면 한 번. 화면 밖에 나갔다 오거나 앞에서 물러났다 오면 처음부터
    private func cue() {
        guard !still else { return }
        guard visible else {
            runner?.cancel(); runner = nil
            armed = true; phase = .idle
            return
        }
        guard want else { armed = true; return }
        guard armed, runner == nil else { return }
        armed = false
        runner = Task {
            await run()
            if !Task.isCancelled { runner = nil }
        }
    }

    private func run() async {
        if phase != .idle {
            phase = .out
            try? await Task.sleep(for: .milliseconds(340))
            if Task.isCancelled { return }
        }
        play += 1
        phase = .orb
        try? await Task.sleep(for: .milliseconds(2400))
        // 리뷰 화면이 아직 안 왔으면 조금 더 기다린다(판이 빈 바탕에 내려앉지 않게)
        for _ in 0..<15 where picture == nil && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        if Task.isCancelled { return }
        phase = .morph
        try? await Task.sleep(for: .milliseconds(650))
        if Task.isCancelled { return }
        phase = .scroll
    }
}

/// 판의 첫 자리 — 점 셋 · 제목 자리 회색 줄 · 옅은 보라 원. 판이 들어오며 걷힌다
private struct BizCeoOrbSeat: View {
    let s: CGFloat
    let idle: Bool
    var body: some View {
        ZStack(alignment: .topLeading) {
            dot(172.388, 0, 5.224, 0xB4B4B8); dot(172.806, 12.955, 4.388, 0xD3D3D7); dot(173.224, 25.911, 3.552, 0xE5E4E9)
            Group { bar(176, 71.57); bar(288, 99.78) }.opacity(idle ? 1 : 0).animation(idle ? nil : .easeInOut(duration: 0.3), value: idle)
            RadialGradient(stops: [.init(color: Color(ft: 0x7668F4, 0.16), location: 0), .init(color: Color(ft: 0x7668F4, 0.08), location: 0.62), .init(color: Color(ft: 0x7668F4, 0), location: 1)], center: .center, startRadius: 0, endRadius: 90.4 * s)
                .frame(width: 180.8 * s, height: 180.8 * s).offset(x: 84.6 * s, y: 157.2 * s)
                .opacity(idle ? 1 : 0).animation(idle ? nil : .easeInOut(duration: 0.5).delay(0.8), value: idle)
        }
        .frame(width: 350 * s, height: 380.3 * s, alignment: .topLeading)
    }
    private func dot(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, _ color: UInt32) -> some View { Circle().fill(Color(ft: color)).frame(width: d * s, height: d * s).offset(x: x * s, y: y * s) }
    private func bar(_ w: CGFloat, _ y: CGFloat) -> some View { Capsule().fill(Color(ft: 0xEFF0F3)).frame(width: w * s, height: 14 * s).offset(x: (350 - w) / 2 * s, y: (y - 7) * s) }
}
