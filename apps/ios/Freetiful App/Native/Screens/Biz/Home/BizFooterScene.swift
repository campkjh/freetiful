import CoreText
import SwiftUI

/// 바닥글(웹 BizFooter) — 밤하늘에서 라벤더 안개로, 도는 점 지구본, 링크 묶음, 회사 정보, 큰 반투명 글자
struct BizFooterScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.bizTab) private var tab
    @Environment(\.ftNav) private var nav
    private typealias C = BizCopy.Footer
    private struct Item: Identifiable { let label: String, to: String; var id: String { to }; var out: Bool { to.hasPrefix("http") } }

    var body: some View {
        let wide = box.wide, side: CGFloat = wide ? 32 : 20
        let globe = wide ? min(1140, box.w - min(200, max(40, box.w * 0.1042)) * 2) : 780
        VStack(spacing: 0) {
            BizGlobe(size: CGSize(width: globe, height: wide ? globe * 0.6 : 546)).frame(width: box.w).padding(.top, wide ? 110 : 40)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BizCopy.Intro.heroWords[0].now)
                    Text("\(BizCopy.Intro.heroWords[1].now) \(BizCopy.Intro.heroWords[2].now)")
                }
                .ft(wide ? 28 : 24, .bold, .white.opacity(0.89), lh: 1.4, ls: wide ? -0.56 : -0.48).accessibilityElement(children: .combine)
                if wide { columns.padding(.top, 48).padding(.bottom, 92) } else { rows.padding(.top, 28).padding(.bottom, 40) }
                company.padding(.bottom, 40)
                Button { FTHaptic.tap(); nav.push("/terms/privacy") } label: { Text(C.privacy.now).ft(14, .bold, .white.opacity(0.6), lh: 1.6, ls: -0.14).frame(minHeight: 28).contentShape(.rect) }.buttonStyle(FTPress())
                Wordmark().fill(.white.opacity(0.11)).aspectRatio(Wordmark.ratio, contentMode: .fit).blendMode(.plusLighter).padding(.top, wide ? 32 : 54).accessibilityHidden(true)
                Text("Copyright © Freetiful. All rights reserved.").ft(14, .medium, .white.opacity(0.6), lh: 1.6, ls: -0.14).padding(.top, wide ? 16 : 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, side).padding(.top, wide ? 48 : 32).padding(.bottom, box.bottom + (wide ? 40 : 32))
            .padding(.top, wide ? -36 : -156)
        }
        .background { sky.ftUnderRail() }
        .bizShade("footer")
    }

    /// 바깥 사이트는 앱 안 사파리로, 뉴스 · 기업소개는 옆 탭으로
    private func open(_ i: Item) {
        FTHaptic.tap()
        switch i.to {
        case "/biz/news": tab.select("news")
        case "/biz/ceo": tab.select("company")
        case "/main": nav.tab("home")
        default: if i.out { nav.open(i.to) } else { nav.push(i.to) }
        }
    }
    private var items: [Item] {
        [Item(label: C.news.now, to: "/biz/news"), Item(label: C.about.now, to: "/biz/ceo"), Item(label: C.contact.now, to: "/biz/inquiry"), Item(label: C.history.now, to: "/biz/history"),
         Item(label: C.clients.now, to: "/biz/clients"), Item(label: C.faq.now, to: "/biz/faq"), Item(label: C.careers.now, to: "/careers"), Item(label: C.blog.now, to: "https://blog.naver.com/freetiful2025"),
         Item(label: "Instagram", to: "https://instagram.com/freetiful_"), Item(label: "YouTube", to: "https://www.youtube.com/@freetiful"), Item(label: "TikTok", to: "https://www.tiktok.com/@freetiful"), Item(label: C.toApp.now, to: "/main")]
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(items) { i in
                Button { open(i) } label: {
                    HStack {
                        Text(i.label).ft(16, .regular, .white.opacity(0.7), lh: 1.15)
                        Spacer(minLength: 12)
                        BizGlyph(d: i.out ? "M5 11l6-6M6 5h5v5" : "M6 3.5L10.5 8 6 12.5", box: 16, size: 16, color: .white.opacity(0.5), line: 1.6)
                    }
                    .frame(height: 55).contentShape(.rect)
                }
                .buttonStyle(FTPress())
                .overlay(alignment: .bottom) { Color.white.opacity(0.19).frame(height: 1) }
            }
        }
        .overlay(alignment: .top) { Color.white.opacity(0.19).frame(height: 1) }
    }
    private var columns: some View {
        HStack(alignment: .top, spacing: 30) {
            ForEach(0..<4, id: \.self) { c in
                VStack(alignment: .leading, spacing: 4.4) {
                    ForEach(Array(items.dropFirst(c * 3).prefix(3))) { i in
                        Button { open(i) } label: { Text(i.label).ft(16, .semibold, .white.opacity(0.75), lh: 1.6, ls: -0.32).frame(minHeight: 32, alignment: .leading).contentShape(.rect) }.buttonStyle(FTPress())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private var company: some View {
        let lines = [[BizCopy.Location.name.now, "\(C.ceoLabel.now) \(C.ceo.now)"], ["T 02-765-8882", "E freetiful2025@gmail.com"], [BizCopy.Location.address.now]]
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.self) { parts in
                HStack(spacing: 10) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                        if i > 0 { Text("|").ft(14, .medium, .white.opacity(0.48), lh: 1.6) }
                        Text(p).ft(14, .medium, .white.opacity(0.6), lh: 1.6, ls: -0.14)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// 앞에 적은 빛이 위로 온다. 위쪽은 흰 구획에서 스며들게 비운다
    private var sky: some View {
        let glows: [(rx: CGFloat, ry: CGFloat, x: CGFloat, y: CGFloat, color: UInt32, a: Double)] = [(0.4, 0.09, 0.96, 0.99, 0x182C5C, 0.85), (0.34, 0.11, 0.04, 0.97, 0x343A5C, 0.6), (0.42, 0.08, 0.24, 0.86, 0xC4A0B2, 0.55), (0.48, 0.09, 0.52, 0.76, 0xB29CB2, 0.5), (0.4, 0.07, 0.82, 0.7, 0x9694B0, 0.35)]
        let base: [(UInt32, CGFloat)] = [(0x000C18, 0), (0x001A33, 0.12), (0x002342, 0.24), (0x11345B, 0.34), (0x2C4F78, 0.45), (0x4A6890, 0.56), (0x7E88A3, 0.68), (0x968FA2, 0.76), (0x8C869E, 0.84), (0x5C627E, 0.92), (0x3D445F, 1)]
        return GeometryReader { g in
            ZStack {
                LinearGradient(stops: base.map { .init(color: Color(ft: $0.0), location: $0.1) }, startPoint: .top, endPoint: .bottom)
                ForEach(glows.indices.reversed(), id: \.self) { i in
                    let l = glows[i]
                    RadialGradient(colors: [Color(ft: l.color, l.a), Color(ft: l.color, 0)], center: .center, startRadius: 0, endRadius: 100).frame(width: 200, height: 200)
                        .scaleEffect(x: g.size.width * l.rx / 100, y: g.size.height * l.ry / 100).position(x: g.size.width * l.x, y: g.size.height * l.y)
                }
            }
        }
        .clipped()
        .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: box.wide ? 170 : 140); Color.black } }
    }

    /// 'Freetiful' — 글자 잉크 상자에 딱 맞춰 가로를 꽉 채운다
    private struct Wordmark: Shape {
        static let ratio = ink.box.width / ink.box.height
        func path(in r: CGRect) -> Path {
            let b = Self.ink.box, k = r.width / b.width
            return Self.ink.path.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: k, y: k).translatedBy(x: -b.minX, y: -b.minY))
        }
        private static let ink: (path: Path, box: CGRect) = {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Freetiful", attributes: [.font: UIFont.ft(200, .semibold)])), all = CGMutablePath()
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                let n = CTRunGetGlyphCount(run), font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
                var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
                CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
                CTRunGetPositions(run, CFRange(location: 0, length: n), &at)
                for i in 0..<n { if let g = CTFontCreatePathForGlyph(font, glyphs[i], nil) { all.addPath(g, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: at[i].x, ty: -at[i].y)) } }
            }
            return (Path(all), all.boundingBoxOfPath)
        }()
    }
}
