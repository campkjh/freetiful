import SwiftUI

/// ⑫ 함께한 순간(웹 SceneMoments) — 사진 격자가 열리고, 사진 한 장 위의 맺음말로 끝난다
struct BizMomentsScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    static let navy = Color(ft: 0x020E20)
    var body: some View {
        Group { if box.wide, !still { BizMomentsWide() } else { BizMomentsPhone() } }.bizAnchor("dock-moments")
    }
    /// 첫 쉼표 뒤에서 줄을 바꿔 두 줄로
    static func twoLines(_ s: String) -> String {
        guard !s.contains("\n"), let cut = [", ", ",", "，", "、", " — "].compactMap({ s.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }) else { return s }
        let head = s.distance(from: s.startIndex, to: cut.lowerBound)
        guard head >= 6, head <= s.count - 6 else { return s }
        return s[..<cut.upperBound].trimmingCharacters(in: .whitespaces) + "\n" + s[cut.upperBound...].trimmingCharacters(in: .whitespaces)
    }
    /// 다음 흰 섹션(연혁)으로 — 남색 → 흰색
    static func band(_ h: CGFloat) -> some View {
        LinearGradient(stops: [.init(color: navy, location: 0), .init(color: Color(ft: 0x182842), location: 0.22), .init(color: Color(ft: 0x707C92), location: 0.52), .init(color: Color(ft: 0xE2E6EC), location: 0.82), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
            .ftUnderRail().frame(height: h)
    }
}

/// 글자 안에서 파랗게 빛나는 제목 — 첫째는 끝 글자 아래, 둘째는 칸 오른쪽 끝이 밝다
struct BizMomentTitle: View {
    let text: String, size: CGFloat, second: Bool
    var body: some View {
        let word = Text(BZ.keep(text)).ft(size, .bold, .black, lh: 1.28, ls: -0.02 * size)
        word.opacity(0)
            .frame(maxWidth: second ? .infinity : nil, alignment: .leading)
            .overlay {
                Canvas { c, s in
                    let ink = Color(ft: 0x020913, 0.91), all = Path(CGRect(origin: .zero, size: s))
                    if second {
                        c.fill(all, with: .color(ink))
                        c.fill(all, with: .radialGradient(Gradient(stops: [.init(color: Color(ft: 0x5CA4D4), location: 0), .init(color: Color(ft: 0x1E79F1, 0.32), location: 0.7), .init(color: Color(ft: 0x0048FF, 0), location: 1)]),
                                                          center: CGPoint(x: s.width, y: s.height / 2), startRadius: 0, endRadius: hypot(s.width, s.height / 2)))
                    } else {
                        c.translateBy(x: s.width - 1.4 * size, y: s.height * 0.9)
                        c.scaleBy(x: 2.31, y: 1.29)
                        c.fill(Path(CGRect(x: -3000, y: -3000, width: 6000, height: 6000)), with: .radialGradient(Gradient(colors: [Color(ft: 0x2272EB), ink]), center: .zero, startRadius: 0, endRadius: size))
                    }
                }
                .mask(alignment: .leading) { word }
            }
            .accessibilityElement().accessibilityLabel(text).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 폰 배치

private struct BizMomentsPhone: View {
    @State private var open = false
    @State private var lit = false
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Moments
    private enum Cell { case blank, tile(Int), photo(Int) }
    private static let columns: [[Cell]] = [[.blank, .blank, .tile(2), .blank], [.tile(0), .photo(0), .photo(1), .tile(3)], [.tile(1), .photo(2), .photo(3), .tile(4)], [.blank, .tile(5), .blank, .blank]]
    private static let drop = Animation.timingCurve(0.5, 1, 0.89, 1, duration: 0.5)

    var body: some View {
        VStack(spacing: 0) {
            grid.background { Color.white.ftUnderRail() }
            closing.background { BizMomentsScene.navy.ftUnderRail() }.bizShade("moments")
            BizMomentsScene.band(160)
        }
    }

    private var grid: some View {
        let big = box.wide, ts: CGFloat = big ? 208 : 160, gap: CGFloat = big ? 12 : 8, off: CGFloat = big ? 40 : 32, top: CGFloat = big ? 136 : 100, px: CGFloat = big ? 48 : 20
        let on = open || still
        return ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { ci in
                VStack(spacing: gap) {
                    ForEach(0..<4, id: \.self) { ri in cell(Self.columns[ci][ri], ts, on).frame(width: ts, height: ts).clipShape(.rect(cornerRadius: big ? 29 : 24, style: .continuous)) }
                }
                .offset(x: box.w / 2 + CGFloat(ci - 2) * (ts + gap) + gap / 2, y: top + CGFloat(ci) * off)
            }
        }
        .offset(y: on ? 0 : -70).animation(Self.drop, value: on)
        .frame(width: box.w, height: top + 3 * off + 4 * ts + 3 * gap + 90, alignment: .topLeading)
        .clipped()
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
        .accessibilityHidden(true)
        .overlay(alignment: .top) {
            VStack(alignment: .leading, spacing: big ? 16 : 12) {
                BizMomentTitle(text: C.heading1.now, size: big ? 44 : 36, second: false)
                note(BizMomentsScene.twoLines(C.desc.now), big)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, px).background(.white)
            .overlay(alignment: .bottom) { LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 20).offset(y: 20) }
            .padding(.top, 60)
        }
        .overlay(alignment: .bottom) {
            VStack(alignment: .leading, spacing: big ? 16 : 12) {
                BizMomentTitle(text: C.heading2.now, size: big ? 44 : 36, second: true)
                note(C.desc2.now, big)
            }
            .padding(.horizontal, px).padding(.bottom, 40).background(.white)
            .overlay(alignment: .top) { LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 90).offset(y: -90) }
        }
        .bizSeen(0.88) { open = true }
    }
    private func note(_ s: String, _ big: Bool) -> some View { Text(BZ.keep(s)).ft(big ? 16 : 14, .regular, .ftInk3, lh: 1.6, ls: big ? -0.32 : -0.28).frame(maxWidth: .infinity, alignment: .leading) }

    @ViewBuilder private func cell(_ c: Cell, _ ts: CGFloat, _ on: Bool) -> some View {
        switch c {
        case .photo(let i): BizPicture(name: C.photos[i], side: ts * 1.8, placeholder: .ftFill)
        case .tile(let i): BizGlassTile(label: C.tiles[i].now, kind: i, k: ts / 238).opacity(on ? 1 : 0).animation(Self.drop, value: on)
        case .blank: Color(ft: 0xF2F4F7).opacity(on ? 1 : 0).animation(Self.drop, value: on)
        }
    }

    private var closing: some View {
        let on = lit || still, count = C.closing.reduce(0) { $0 + $1.now.split(separator: " ").count }
        return VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: .white, location: 0), .init(color: Color(ft: 0xF6ECEA), location: 0.18), .init(color: Color(ft: 0xB0A0AC), location: 0.38), .init(color: Color(ft: 0x344868), location: 0.64), .init(color: BizMomentsScene.navy, location: 1)], startPoint: .top, endPoint: .bottom)
                .ftUnderRail().frame(height: 240)
            VStack(alignment: .leading, spacing: 28) {
                BizMomentWords(size: 22, lh: 1.4) { i, word in
                    word.opacity(on ? 1 : 0.1).blur(radius: on ? 0 : 6).animation(.bizEase(0.6).delay(Double(i) * 0.12), value: on)
                }
                BizPill(C.closingCta.now, .white, size: 15) { nav.push("/biz/inquiry") }.bizRise(on, y: 16, .bizLift(0.6), delay: Double(count) * 0.12 + 0.2)
            }
            .frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            .padding(.horizontal, 30).padding(.top, 8).padding(.bottom, 360)
            .frame(minHeight: 600, alignment: .top)
            .background {
                ZStack {
                    BizPicture(name: C.hero, side: 1100).opacity(0.55)
                        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.48), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    LinearGradient(stops: [.init(color: BizMomentsScene.navy.opacity(0), location: 0.4), .init(color: BizMomentsScene.navy.opacity(0.35), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .ftUnderRail()
            }
            .bizSeen(0.25) { lit = true }
        }
    }
}

/// 맺음말 두 줄 — 낱말마다 모양을 입힌다
struct BizMomentWords<Word: View>: View {
    let size: CGFloat, lh: CGFloat
    var ls: CGFloat = -0.16
    @ViewBuilder let look: (Int, AnyView) -> Word
    var body: some View {
        let lines = BizCopy.Moments.closing.map(\.now)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { li, line in
                let before = lines.prefix(li).reduce(0) { $0 + $1.split(separator: " ").count }
                BizFlow(space: (" " as NSString).size(withAttributes: [.font: UIFont.ft(size, .bold), .kern: ls]).width) {
                    ForEach(Array(line.split(separator: " ").enumerated()), id: \.offset) { wi, w in look(before + wi, AnyView(Text(String(w)).ft(size, .bold, .white, lh: lh, ls: ls))) }
                }
            }
        }
        .accessibilityElement().accessibilityLabel(lines.joined(separator: " "))
    }
}

// MARK: - 유리 칸

/// 문구가 든 파스텔 유리 칸 여섯 가지(238 판을 k 배로)
struct BizGlassTile: View {
    let label: String, kind: Int, k: CGFloat
    private static let ink = Color.ftInk3, ink2 = Color.ftInk2

    var body: some View {
        ZStack(alignment: .topLeading) {
            back
            Group {
                switch kind {
                case 0: badge
                case 1: hall
                case 2: quote
                case 3: safe
                case 4: anywhere
                default: talk
                }
            }
        }
        .frame(width: 238 * k, height: 238 * k, alignment: .topLeading)
        .clipShape(.rect(cornerRadius: 33 * k, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 33 * k, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1) }
    }

    /// 칸마다 다른 파스텔 바탕(라벤더 · 분홍 · 하늘)
    private var back: some View {
        let base: [([(UInt32, CGFloat)], Double)] = [([(0xF7F9FD, 0), (0xEEF3FB, 1)], 180), ([(0xFBF3F6, 0), (0xF5F1F8, 0.55), (0xF3F4FB, 1)], 165), ([(0xF7F4FD, 0), (0xF2F1FB, 0.6), (0xF1F4FC, 1)], 170), ([(0xF4F3FD, 0), (0xEEF2FC, 1)], 180), ([(0xF0F7FD, 0), (0xF6F9FD, 1)], 180), ([(0xF3F6FB, 0), (0xF8FAFD, 1)], 180)]
        let glow: [(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat, color: UInt32, a: Double, end: CGFloat)?] = [(0.5, 1.08, 1.2, 0.7, 0xD6E4FA, 0.95, 0.6), (0.2, 0, 0.9, 0.7, 0xFAE2EA, 0.9, 0.7), (0.9, 0.1, 0.8, 0.8, 0xE8E0FC, 0.95, 0.7), nil, (0.2, 0, 0.9, 0.6, 0xD6ECFA, 0.95, 0.7), nil]
        let (stops, deg) = base[kind], ends = BZ.css(deg, 238, 238)
        return ZStack {
            LinearGradient(stops: stops.map { .init(color: Color(ft: $0.0), location: $0.1) }, startPoint: ends.0, endPoint: ends.1)
            if let g = glow[kind] { BizGlow(center: UnitPoint(x: g.x, y: g.y), rx: g.rx, ry: g.ry, stops: [.init(color: Color(ft: g.color, g.a), location: 0), .init(color: Color(ft: g.color, 0), location: g.end)]) }
        }
    }
    private func word(_ size: CGFloat, _ w: FTWeight, _ color: Color, lh: CGFloat = 1.5, ls: CGFloat = -0.02) -> some View { Text(label).ft(size * k, w, color, lh: lh, ls: ls * size * k).lineLimit(1).fixedSize() }
    private func icon(_ d: String, _ size: CGFloat, _ color: Color, line: CGFloat? = 1.8) -> some View { BizGlyph(d: d, box: 24, size: size * k, color: color, line: line) }

    private var badge: some View {
        ZStack(alignment: .top) {
            BizGlow(center: UnitPoint(x: 0.5, y: 0.4), rx: 0.707, ry: 0.707, stops: [.init(color: .white.opacity(0.9), location: 0), .init(color: Color(ft: 0xE2ECFA, 0.4), location: 0.6), .init(color: Color(ft: 0xE2ECFA, 0), location: 0.72)])
                .frame(width: 300 * k, height: 300 * k).clipShape(.circle).offset(y: 64 * k)
            ZStack {
                icon("M12 2.8l2.4 1.7 2.9-.1.9 2.8 2.3 1.8-.9 2.8.9 2.8-2.3 1.8-.9 2.8-2.9-.1L12 21.2l-2.4-1.7-2.9.1-.9-2.8-2.3-1.8.9-2.8-.9-2.8 2.3-1.8.9-2.8 2.9.1z", 26, .ftBlue)
                icon("M8.6 12.2l2.3 2.3 4.6-4.8", 26, .ftBlue)
            }
            .offset(y: 92 * k)
            word(22, .semibold, Self.ink2).offset(y: 134 * k)
            HStack(spacing: 6 * k) { ForEach(0..<3, id: \.self) { i in Circle().fill(i == 1 ? Color.ftBlue.opacity(0.55) : Color.ftHint.opacity(0.35)).frame(width: 5 * k, height: 5 * k) } }.offset(y: 170 * k)
        }
        .frame(width: 238 * k, height: 238 * k, alignment: .top)
    }
    private var hall: some View {
        ZStack(alignment: .topLeading) {
            word(30, .bold, Self.ink, lh: 1.2).offset(x: 28 * k, y: 150 * k)
            HStack(spacing: 3 * k) { ForEach(0..<5, id: \.self) { _ in icon("M12 3.2l2.6 5.6 6.1.7-4.5 4.2 1.2 6-5.4-3-5.4 3 1.2-6-4.5-4.2 6.1-.7z", 12, Self.ink.opacity(0.28), line: nil) } }.offset(x: 30 * k, y: 194 * k)
        }
    }
    private var quote: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 16 * k, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)).strokeBorder(.white.opacity(0.8), lineWidth: 1)
                .frame(width: 170 * k, height: 92 * k).rotationEffect(.degrees(-12)).offset(x: 52 * k, y: 96 * k)
            ZStack { icon("M7 3h7l4 4v14H7z", 24, Self.ink.opacity(0.55)); icon("M14 3v4h4M10 12h5M10 16h5", 24, Self.ink.opacity(0.55)) }.offset(x: 30 * k, y: 70 * k)
            Text("Freetiful").ft(13 * k, .medium, .ftHint, lh: 1.5).offset(x: 24 * k, y: 168 * k)
            word(20, .semibold, Self.ink2).offset(x: 24 * k, y: 190 * k)
        }
    }
    private var safe: some View {
        ZStack(alignment: .top) {
            Canvas { [k] c, _ in
                let on: Set<Int> = [1, 2, 5, 7, 8, 9, 12, 14, 18, 19, 21, 22, 27, 30]
                for i in 0..<64 {
                    let r = CGRect(x: (8 + CGFloat(i % 8) * 28) * k, y: (8 + CGFloat(i / 8) * 28) * k, width: 22 * k, height: 22 * k)
                    c.fill(Path(roundedRect: r, cornerRadius: 4 * k), with: .color(on.contains(i % 32) ? Color(ft: 0xC6CEF0, 0.55) : Color(ft: 0xDEE2F7, 0.35)))
                }
            }
            ZStack {
                icon("M12 2.5l7.5 3v6c0 4.6-3.2 8.4-7.5 10-4.3-1.6-7.5-5.4-7.5-10v-6z", 26, Self.ink2.opacity(0.9), line: nil)
                icon("M8.7 12l2.3 2.3 4.4-4.6", 26, .white, line: 1.9)
            }
            .offset(y: 74 * k)
            word(21, .semibold, Self.ink2).offset(y: 108 * k)
        }
        .frame(width: 238 * k, height: 238 * k, alignment: .top)
    }
    private var anywhere: some View {
        let sky = Color(ft: 0x6698C4)
        return ZStack(alignment: .topLeading) {
            word(32, .medium, sky, lh: 1.15, ls: -0.03).offset(x: 24 * k, y: 26 * k)
            HStack(spacing: 3 * k) {
                icon("M12 2a7 7 0 0 0-7 7c0 5.2 7 13 7 13s7-7.8 7-13a7 7 0 0 0-7-7zm0 9.5A2.5 2.5 0 1 1 12 6.5a2.5 2.5 0 0 1 0 5z", 12, sky, line: nil)
                Text("KR").ft(11 * k, .semibold, sky, lh: 1.2)
            }
            .padding(.horizontal, 9 * k).frame(height: 24 * k).background(.white.opacity(0.7), in: .capsule)
            .frame(width: 218 * k, alignment: .trailing).offset(y: 30 * k)
        }
    }
    private var talk: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 8 * k) {
                icon("M4 5.5A2.5 2.5 0 0 1 6.5 3h11A2.5 2.5 0 0 1 20 5.5v8a2.5 2.5 0 0 1-2.5 2.5H10l-4.5 4v-4A2.5 2.5 0 0 1 4 13.5z", 22, Self.ink2, line: nil)
                word(20, .semibold, Self.ink2)
            }
            .offset(x: 24 * k, y: 26 * k)
            HStack(spacing: 3 * k) { ForEach(0..<30, id: \.self) { i in RoundedRectangle(cornerRadius: 2 * k).fill(Color(ft: 0x7EA0D6, i < 19 ? 0.55 : 0.18)) } }
                .frame(width: 190 * k, height: 18 * k).offset(x: 24 * k, y: 70 * k)
        }
    }
}
