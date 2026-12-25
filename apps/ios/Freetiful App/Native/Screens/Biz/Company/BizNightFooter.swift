import SwiftUI

/// 기업소개 맨 아래 밤하늘 바닥글(웹 toss/TossChrome BizFooter) — 밤하늘에서 라벤더 안개로, 도는 점 지구본, 링크, 회사 정보, 큰 반투명 글자
struct BizNightFooter: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.ceoAwake) private var awake
    @Environment(\.bizTab) private var tab
    @Environment(\.ftNav) private var nav
    @State private var near = false

    private typealias Link = (label: BizText, href: String, external: Bool)
    // 약관은 회사 정보 아래 줄, 나머지는 링크 묶음
    private static let policy = BizNightCopy.links.filter { $0.href.hasPrefix("/terms") }
    private static let rest = BizNightCopy.links.filter { !$0.href.hasPrefix("/terms") }

    var body: some View {
        let wide = box.wide, row = box.w >= 1024
        let globe = wide ? min(1140, box.w - 2 * min(200, max(40, box.w * 0.1042))) : 780
        VStack(spacing: 0) {
            BizNightGlobe(active: awake && near)
                .frame(width: globe, height: wide ? globe * 0.6 : 546)
                .frame(width: box.w)
                .padding(.top, wide ? 110 : 40)
                .onScrollVisibilityChange(threshold: 0.001) { near = $0 }
            VStack(alignment: .leading, spacing: 0) {
                let top = row ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: wide ? 48 : 28))
                top {
                    Text("\(BizNightCopy.slogan[0].now)\n\(BizNightCopy.slogan[1].now) \(BizNightCopy.slogan[2].now)")
                        .ft(wide ? 28 : 24, .bold, .white.opacity(0.89), lh: 1.4, ls: wide ? -0.56 : -0.48)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if wide { columns.frame(maxWidth: row ? 660 : .infinity) } else { rows }
                }
                .padding(.bottom, wide ? 92 : 40)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        pair(BizNightCopy.name.now, "\(BizNightCopy.ceo.now) \(BizCeoCopy.name.now)")
                        pair("T \(BizNightCopy.phone)", "E \(BizNightCopy.email)")
                        small(BizNightCopy.address.now)
                    }
                    .padding(.bottom, 40)
                    HStack(spacing: 20) {
                        ForEach(Self.policy, id: \.href) { l in
                            Button { open(l) } label: { small(l.label.now, .bold).contentShape(.rect.inset(by: -10)) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .frame(maxWidth: row ? 660 : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .trailing)
                BizNightMark().fill(.white.opacity(0.11)).aspectRatio(BizNightMark.ratio, contentMode: .fit)
                    .blendMode(.plusLighter).padding(.top, wide ? 8 : 32).accessibilityHidden(true)
                small("Copyright © Freetiful. All rights reserved.").padding(.top, wide ? 16 : 8)
            }
            .padding(EdgeInsets(top: wide ? 48 : 32, leading: wide ? 32 : 20, bottom: box.bottom + 40, trailing: wide ? 32 : 20))
            .padding(.top, wide ? -36 : -156)
        }
        .frame(width: box.w)
        .background { BizNightSky(melt: wide ? 170 : 140).ftUnderRail() }
        .clipShape(BizCeoSlit())
        // 끝에서 더 당겨도 흰 바탕이 드러나지 않게
        .background(alignment: .bottom) { BizNightSky.floor.frame(height: 700).offset(y: 700) }
    }

    /// 넓은 화면 — 네 칸에 앞에서부터 고르게
    private var columns: some View {
        HStack(alignment: .top, spacing: 30) {
            ForEach(0..<4, id: \.self) { c in
                VStack(alignment: .leading, spacing: 4.4) {
                    ForEach(Self.column(c), id: \.href) { l in
                        Button { open(l) } label: {
                            Text(l.label.now).ft(16, .semibold, .white.opacity(0.75), lh: 1.6, ls: -0.32).contentShape(.rect.inset(by: -3))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private static func column(_ c: Int) -> [Link] {
        var k = 0
        for i in 0..<c { k += Int((Double(rest.count - k) / Double(4 - i)).rounded(.up)) }
        return Array(rest[k..<min(rest.count, k + Int((Double(rest.count - k) / Double(4 - c)).rounded(.up)))])
    }

    private var rows: some View {
        VStack(spacing: 0) {
            Color.white.opacity(0.19).frame(height: 1)
            ForEach(Self.rest, id: \.href) { l in
                Button { open(l) } label: {
                    HStack {
                        Text(l.label.now).ft(16, .regular, .white.opacity(0.7), ls: -0.2)
                        Spacer(minLength: 12)
                        Image(systemName: l.external ? "arrow.up.right" : "chevron.right").font(.system(size: l.external ? 12 : 13, weight: .semibold)).foregroundStyle(.white.opacity(0.49)).frame(width: 16)
                    }
                    .frame(height: 54).contentShape(.rect)
                    .overlay(alignment: .bottom) { Color.white.opacity(0.19).frame(height: 1).offset(y: 1) }
                }
                .buttonStyle(.plain)
                .padding(.bottom, 1)
            }
        }
    }

    private func small(_ s: String, _ weight: FTWeight = .medium) -> some View {
        Text(s).ft(14, weight, .white.opacity(0.6), lh: 1.6, ls: -0.14).fixedSize(horizontal: false, vertical: true)
    }
    private func pair(_ a: String, _ b: String) -> some View { HStack(spacing: 10) { small(a); small("|").opacity(0.8); small(b) } }

    private func open(_ l: Link) {
        FTHaptic.tap()
        switch l.href {
        case "/main": nav.tab("home")
        // 홈 · 뉴스는 이 묶음의 옆 칸이다
        case "/biz": tab.select("home")
        case "/biz/news": tab.select("news")
        default: if l.external { nav.open(l.href) } else { nav.push(l.href) }
        }
    }
}

/// 밤하늘 — 세로로 어두운 남색에서 라벤더로 갔다가 다시 어두워지고, 아래쪽에 옅은 구름 다섯
private struct BizNightSky: View {
    /// 위 끝에서 앞 장면의 남색이 녹아 드는 길이
    let melt: CGFloat
    static let navy = Color(ft: 0x020E20), floor = Color(ft: 0x3D445F)
    private static let steps: [(UInt32, Double)] = [(0x000C18, 0), (0x001A33, 0.12), (0x002342, 0.24), (0x11345B, 0.34), (0x2C4F78, 0.45), (0x4A6890, 0.56), (0x7E88A3, 0.68), (0x968FA2, 0.76), (0x8C869E, 0.84), (0x5C627E, 0.92), (0x3D445F, 1)]
    private static let clouds: [(rx: CGFloat, ry: CGFloat, x: CGFloat, y: CGFloat, color: Color)] = [
        (0.40, 0.07, 0.82, 0.70, Color(ft: 0x9694B0, 0.35)), (0.48, 0.09, 0.52, 0.76, Color(ft: 0xB29CB2, 0.5)), (0.42, 0.08, 0.24, 0.86, Color(ft: 0xC4A0B2, 0.55)),
        (0.34, 0.11, 0.04, 0.97, Color(ft: 0x343A5C, 0.6)), (0.40, 0.09, 0.96, 0.99, Color(ft: 0x182C5C, 0.85)),
    ]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            LinearGradient(stops: Self.steps.map { .init(color: Color(ft: $0.0), location: $0.1) }, startPoint: .top, endPoint: .bottom)
            ForEach(Self.clouds.indices, id: \.self) { i in
                let c = Self.clouds[i]
                EllipticalGradient(colors: [c.color, c.color.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: 2 * c.rx * w, height: 2 * c.ry * h).position(x: c.x * w, y: c.y * h)
            }
            LinearGradient(colors: [Self.navy, Self.navy.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: melt)
        }
        .allowsHitTesting(false)
    }
}

/// 가로를 꽉 채우는 'Freetiful' — 글자 잉크에 딱 맞춘 상자
private struct BizNightMark: Shape {
    private static let ink = Path(glyphs: "Freetiful", font: UIFont.ft(200, .semibold))
    static let ratio = ink.boundingRect.width / max(1, ink.boundingRect.height)
    func path(in r: CGRect) -> Path {
        let b = Self.ink.boundingRect, k = r.width / max(1, b.width)
        return Self.ink.applying(CGAffineTransform(translationX: -b.minX, y: -b.minY).concatenating(CGAffineTransform(scaleX: k, y: k)).concatenating(CGAffineTransform(translationX: r.minX, y: r.minY)))
    }
}
