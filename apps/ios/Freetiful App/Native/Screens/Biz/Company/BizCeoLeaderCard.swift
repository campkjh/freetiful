import CoreText
import SwiftUI

/// 이사진 카드 한 장 — 파랑 · 어두운 유리 · 흰 유리, 셋 다 뒤 비단이 살짝 비친다
struct BizCeoLeaderCard: View {
    let name: String
    let role: String
    let code: String?
    let src: String
    let tone: String
    let cut: Bool
    let no: Int
    let width: CGFloat
    let big: Bool
    static let px = 1290

    private struct Tone {
        let ring: Color, number: Color, mid: Color, scrim: Color, shade: Color, ink: Color
        static let blue = Tone(ring: .white.opacity(0.3), number: .white.opacity(0.12), mid: Color(ft: 0x1B60D6, 0.48), scrim: Color(ft: 0x1458CE, 0.9), shade: Color(ft: 0x1446AA, 0.5), ink: .white)
        static let smoke = Tone(ring: .white.opacity(0.18), number: .white.opacity(0.11), mid: Color(ft: 0x11151F, 0.4), scrim: Color(ft: 0x0D1119, 0.86), shade: Color(ft: 0x081228, 0.55), ink: .white)
        static let frost = Tone(ring: .white.opacity(0.72), number: Color(ft: 0x1B64DA, 0.09), mid: Color(ft: 0xFAFBFD, 0.48), scrim: Color(ft: 0xFAFBFD, 0.9), shade: Color(ft: 0x1E468C, 0.36), ink: .ftInk)
    }

    var body: some View {
        let look = tone == "blue" ? Tone.blue : tone == "smoke" ? .smoke : .frost, height = width / 0.7
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            Canvas { ctx, size in glass(ctx, size) }
            photo(height)
            LinearGradient(stops: [.init(color: look.mid.opacity(0), location: 0.42), .init(color: look.mid, location: 0.64), .init(color: look.scrim, location: 0.84), .init(color: look.scrim, location: 1)], startPoint: .top, endPoint: .bottom)
            BizCeoNumber(no: no).stroke(look.number, lineWidth: 1).frame(width: 54, height: 68)
                .padding(.top, 18).padding(.trailing, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).ft(big ? 26 : 24, .bold, look.ink, lh: 1.3, ls: -0.5)
                (Text(code.map { "\($0) " } ?? "").font(.ft(big ? 16 : 15, .bold)).tracking(0.3) + Text(role == code ? "" : role)).ft(big ? 16 : 15, .medium, look.ink.opacity(0.92), lh: 1.45)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(look.ring, lineWidth: 1) }
        .overlay(alignment: .top) { look.ring.frame(height: 1).padding(.horizontal, 3).padding(.top, 1) }
        .background(alignment: .bottom) {
            // 카드 아래로만 비치는 그림자 — 카드가 반투명이라 몸 뒤에는 깔지 않는다
            RoundedRectangle(cornerRadius: 5).fill(look.shade).frame(width: width - 56, height: 60).blur(radius: 18).offset(y: 18)
                .mask(alignment: .bottom) { Rectangle().frame(width: width + 80, height: 80).offset(y: 80) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, [code, role == code ? nil : role].compactMap(\.self).joined(separator: " ")].joined(separator: ", "))
    }

    @ViewBuilder private func photo(_ height: CGFloat) -> some View {
        let picture = FTImage(src, side: CGFloat(Self.px) / 3, anchor: .top, placeholder: .clear).frame(width: width, height: height)
        if cut {
            picture.shadow(color: Color(ft: 0x061434, 0.28), radius: 14, y: 22)
        } else {
            // 회색 스튜디오 사진 — 가장자리를 녹여 유리 위에 앉힌다
            picture.opacity(0.95).mask {
                EllipticalGradient(stops: [.init(color: .black, location: 0.46), .init(color: .black.opacity(0.5), location: 0.7), .init(color: .clear, location: 0.94)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: width * 1.24, height: height * 1.48).position(x: width * 0.5, y: height * 0.4)
            }
        }
    }

    private func glass(_ ctx: GraphicsContext, _ size: CGSize) {
        let box = Path(CGRect(origin: .zero, size: size))
        func line(_ deg: Double, _ g: Gradient) {
            let dx = sin(deg * .pi / 180), dy = -cos(deg * .pi / 180), half = (abs(size.width * dx) + abs(size.height * dy)) / 2, mid = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.fill(box, with: .linearGradient(g, startPoint: CGPoint(x: mid.x - dx * half, y: mid.y - dy * half), endPoint: CGPoint(x: mid.x + dx * half, y: mid.y + dy * half)))
        }
        func glow(_ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ g: Gradient) {
            var c = ctx
            c.clip(to: box)
            c.translateBy(x: size.width / 2, y: size.height * cy)
            c.scaleBy(x: size.width * rx, y: size.height * ry)
            c.fill(Path(CGRect(x: -9, y: -9, width: 18, height: 18)), with: .radialGradient(g, center: .zero, startRadius: 0, endRadius: 1))
        }
        switch tone {
        case "blue":
            glow(0.24, 0.9, 0.58, Gradient(stops: [.init(color: Color(ft: 0x73AEFF, 0.5), location: 0), .init(color: Color(ft: 0x3182F6, 0.66), location: 0.54), .init(color: Color(ft: 0x1B64DA, 0.84), location: 1)]))
            line(128, Gradient(stops: [.init(color: .white.opacity(0.2), location: 0), .init(color: .white.opacity(0), location: 0.42)]))
        case "smoke":
            glow(0.26, 0.85, 0.55, Gradient(stops: [.init(color: Color(ft: 0x8496B6, 0.14), location: 0), .init(color: Color(ft: 0x2E3646, 0.4), location: 0.56), .init(color: Color(ft: 0x11151D, 0.72), location: 1)]))
            line(128, Gradient(stops: [.init(color: .white.opacity(0.12), location: 0), .init(color: .white.opacity(0), location: 0.42)]))
        default:
            line(165, Gradient(colors: [.white.opacity(0.54), .white.opacity(0.26)]))
        }
    }
}

/// 아주 옅은 선만 있는 큰 번호 — 시계 방향으로 누워 오른쪽 위에 선다(웹 vertical-rl · text-stroke)
private struct BizCeoNumber: Shape {
    let no: Int
    func path(in r: CGRect) -> Path {
        let font = UIFont.ft(54, .medium)
        // 90도 눕히고, 글자 높이 가운데를 칸 가운데에 맞춘다
        return Path(glyphs: String(format: "%02d", no), font: font, tracking: -54 * 0.02)
            .applying(CGAffineTransform(rotationAngle: .pi / 2).concatenating(CGAffineTransform(translationX: r.midX - font.capHeight / 2, y: r.minY)))
    }
}

extension Path {
    /// 글자 모양 그대로의 길 — 밑줄 자리가 y 0, 위가 음수
    init(glyphs s: String, font: UIFont, tracking: CGFloat = 0) {
        self.init()
        let font = font as CTFont, flip = CGAffineTransform(scaleX: 1, y: -1)
        var x: CGFloat = 0
        for var unit in s.utf16 {
            var glyph = CGGlyph(0), advance = CGSize.zero
            guard CTFontGetGlyphsForCharacters(font, &unit, &glyph, 1) else { continue }
            if let shape = CTFontCreatePathForGlyph(font, glyph, nil) { addPath(Path(shape), transform: flip.concatenating(CGAffineTransform(translationX: x, y: 0))) }
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
            x += advance.width + tracking
        }
    }
}
