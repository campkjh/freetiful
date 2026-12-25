import SwiftUI

// 넓은 화면의 기울어진 폰 · 떠다니는 점(웹 SceneIntro.parts.tsx TiltPhone · HostScreenLayers · Particles)

/// 기울어진 폰 — 1920×1080 판 위 (969.67, 139.25). 직교 투영이라 2D 변환 하나로 그린다
struct BizTiltPhone<Screen: View, Pop: View>: View {
    var paper: Color = .white
    @ViewBuilder let screen: () -> Screen
    @ViewBuilder let pop: () -> Pop
    var body: some View {
        ZStack(alignment: .topLeading) {
            BizPhoneSide(u: 18.378, v: 14.61, layers: 22)
            ForEach([214, 296], id: \.self) { y in
                RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Color(ft: 0xDDE3EC), Color(ft: 0x9AA6BA)], startPoint: .leading, endPoint: .trailing))
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(ft: 0x7D899E)).offset(x: 3, y: 3))
                    .frame(width: 6, height: 68).offset(x: 351.5, y: CGFloat(y))
            }
            Canvas { c, _ in
                c.concatenate(CGAffineTransform(a: 1, b: 0, c: -tan(12 * .pi / 180), d: 1, tx: 2, ty: 0))
                for i in 0..<5 { for x in [0, 143] { c.fill(Path(ellipseIn: CGRect(x: CGFloat(x + i * 11), y: 0.5, width: 4, height: 4)), with: .color(Color(ft: 0x4A5466))) } }
                c.fill(Path(roundedRect: CGRect(x: 65, y: 0, width: 58, height: 5).insetBy(dx: 5, dy: 0), cornerRadius: 2.5), with: .color(Color(ft: 0x3E4757)))
            }
            .frame(width: 196, height: 6).offset(x: 105, y: 777.5)
            BizPhoneFace(paper: paper, screen: screen)
            pop().frame(width: 332, height: 745, alignment: .topLeading).offset(x: 10, y: 15)
        }
        .frame(width: 352, height: 775, alignment: .topLeading)
        .transformEffect(BizPhoneFrame.tilt)
        .offset(x: 969.67, y: 144.25)
    }
}

/// 떠다니는 흰 점 470개 — 스크롤과 무관하게 천천히 내려온다. 자리는 시간에서 바로 나온다
struct BizDust: View {
    private struct Dot { let x, y, r, a, v, ph, f: Double }
    private static let dots: [Dot] = {
        var g = SystemRandomNumberGenerator()
        return (0..<470).map { _ in
            Dot(x: .random(in: 0...1, using: &g), y: .random(in: 0...1, using: &g), r: 1 + pow(.random(in: 0...1, using: &g), 1.8) * 8, a: 0.23 + .random(in: 0...0.28, using: &g), v: 4 + .random(in: 0...6, using: &g), ph: .random(in: 0...6.28, using: &g), f: 0.3 + .random(in: 0...0.5, using: &g))
        }
    }()
    private static let sprite: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { c in
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.white.cgColor, UIColor(white: 1, alpha: 0.85).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.45, 1])!
        c.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 16, y: 16), startRadius: 0, endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
    }
    @State private var live = false
    @Environment(\.accessibilityReduceMotion) private var still
    private let start = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !live || still)) { line in
            Canvas { c, s in
                let t = line.date.timeIntervalSince(start), image = c.resolve(Image(uiImage: Self.sprite)), h = Double(s.height), w = Double(s.width)
                for d in Self.dots {
                    let run = d.y + d.v * t / h, lap = run.rounded(.down), spot = d.x + lap * 0.618
                    let x = (spot - spot.rounded(.down)) * w + sin(d.ph + d.f * t) * 6, y = (run - lap) * (h + 20) - 10
                    c.opacity = d.a
                    c.draw(image, in: CGRect(x: x - d.r / 2, y: y - d.r / 2, width: d.r, height: d.r))
                }
            }
        }
        .bizLive($live)
    }
}

// MARK: - 진행자 화면

/// 화면 네 장 — 고른 칸의 화면이 아래에서 올라오고, 열리면 뒤가 옅어진다
struct BizHostScreens: View {
    let active: Int
    private static let k: CGFloat = 332 / 780
    var body: some View {
        let shown = max(0, active)
        ZStack(alignment: .topLeading) {
            Color.white
            ForEach(0..<4, id: \.self) { i in
                let on = i == shown
                screen(i)
                    .opacity(on && active >= 0 ? 0.2 : 1).animation(.easeInOut(duration: 0.3).delay(0.03), value: active)
                    .animation(on ? .bizPop : .linear(duration: 0.01).delay(0.3)) { $0.offset(y: on ? 0 : 48) }
                    .animation(.easeInOut(duration: 0.3)) { $0.opacity(on ? 1 : 0) }
                    .offset(y: 30)
            }
            BizPhoneBar().background(.white)
        }
        .frame(width: 332, height: 745, alignment: .topLeading).clipped()
    }
    @ViewBuilder private func screen(_ i: Int) -> some View {
        switch i {
        case 0: BizPicture(name: "biz-screen-pros-tall", side: 745, crop: CGRect(x: 0, y: 0, width: 780, height: 1690), anchor: .top, load: true).frame(width: 332, height: 1690 * Self.k)
        case 1: BizPicture(name: "biz-screen-profile-tall", side: 745, crop: CGRect(x: 0, y: 370, width: 780, height: 1800), anchor: .top, load: true).frame(width: 332, height: 1800 * Self.k).offset(y: 370 * Self.k - 206)
        case 2: BizPicture(name: "biz-screen-ai-review-tall", side: 745, crop: CGRect(x: 0, y: 0, width: 780, height: 1690), anchor: .top, load: true).frame(width: 332, height: 1690 * Self.k)
        default: BizBoardScreen()
        }
    }
}

extension Animation { static let bizPop = Animation.timingCurve(0.6, 0, 0, 0.6, duration: 0.4) }

/// 화면 밖으로 튀어나오는 조각 카드
struct BizHostPops: View {
    let active: Int
    private static let k: CGFloat = 332 / 780, f: CGFloat = 284 / 732
    var body: some View {
        ZStack(alignment: .topLeading) {
            pop(0, cy: 30 + (226 + 294) * Self.k, h: 588 * Self.f + 20) { BizPicture(name: "biz-screen-pros-tall", side: 340, crop: CGRect(x: 0, y: 200, width: 780, height: 640), anchor: .top, load: true) }
            pop(1, cy: 30 - 206 + (1050 + 143) * Self.k, h: 286 * Self.f + 20) { BizPicture(name: "biz-screen-profile-tall", side: 340, crop: CGRect(x: 0, y: 1024, width: 780, height: 338), anchor: .top, load: true) }
            pop(2, cy: 30 + (380 + 212) * Self.k, h: 284 * 424 / 740 + 20) { BizPicture(name: "biz-screen-ai-review", side: 320, load: true).padding(10) }
            pop(3, cy: 30 + 198 + BizBoardCard.height(false) / 2, h: BizBoardCard.height(false) + 20) { BizBoardCard(animate: active == 3).id(active == 3).padding(10) }
        }
        .frame(width: 332, height: 745, alignment: .topLeading)
    }
    private func pop<V: View>(_ i: Int, cy: CGFloat, h: CGFloat, @ViewBuilder _ view: () -> V) -> some View {
        let on = i == active
        return view()
            .frame(width: 304, height: h)
            .background(Color(ft: 0xFBFBFC, 0.99))
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(ft: 0x07194C, 0.05), lineWidth: 1) }
            .shadow(color: Color(ft: 0x022047, on ? 0.1 : 0), radius: 24, y: 10)
            .animation(on ? .bizPop : .linear(duration: 0.01).delay(0.3)) { $0.scaleEffect(on ? (i == 0 ? 1.05 : 1.1) : 1, anchor: .trailing).offset(x: on ? -30 : 0, y: on ? 0 : 48) }
            .animation(.easeInOut(duration: on ? 0.2 : 0.25)) { $0.opacity(on ? 1 : 0) }
            .offset(x: 14, y: cy - h / 2)
    }
}
