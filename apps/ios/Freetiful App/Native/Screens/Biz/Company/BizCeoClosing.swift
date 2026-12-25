import SwiftUI

/// ⑥ 맺음(웹 CeoClosing) — 흰색에서 남색으로 물든 뒤 연회장 사진 위로 인사말 마지막 문장이 낱말마다 밝아지고, 다 밝아지면 문의하기가 떠오른다
struct BizCeoClosing: View {
    @Environment(\.ceoBox) private var box
    @Environment(\.bizTab) private var tab
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var follow = BizCeoFollow(0.15)
    @State private var on = false

    var body: some View {
        let words = BizCeoSplit.phrases(BizCeoCopy.tagline.now, BizLanguage.shared.now), d = 1 / (CGFloat(max(1, words.count)) + 0.6)
        let size: CGFloat = box.wide ? 52 : box.roomy ? 44 : 30, lit = on || still
        VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: .white, location: 0), .init(color: Color(ft: 0xF6ECEA), location: 0.18), .init(color: Color(ft: 0xB0A0AC), location: 0.4), .init(color: Color(ft: 0x344868), location: 0.66), .init(color: Self.navy, location: 1)], startPoint: .top, endPoint: .bottom)
                .ftUnderRail().frame(height: 220)
            VStack(alignment: .leading, spacing: 0) {
                BizCeoBalance {
                    BizCeoSplit.text(words).ft(size, .bold, .white, lh: box.wide ? 1.3 : box.roomy ? 1.34 : 1.38, ls: -0.03 * size)
                        .modifier(BizCeoGlow(read: { [follow, still] in still ? 1 : follow.now }) { cur, i in
                            let q = CX.smooth(CX.seg(cur, CGFloat(i) * d, (CGFloat(i) + 1.6) * d))
                            return BizCeoLook(alpha: 0.12 + 0.88 * q, blur: 6 * (1 - q))
                        })
                }
                .frame(maxWidth: 15 * size, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { [h = box.h] in CX.clamp((0.83 * h - $0.frame(in: .scrollView(axis: .vertical)).minY) / (0.53 * h)) } action: { follow.aim($0, at: still) }

                VStack(alignment: .leading, spacing: 20) {
                    Button { FTHaptic.tap(); nav.push("/biz/inquiry") } label: {
                        HStack(spacing: 10) {
                            Text(BizCeoCopy.ask.now).ft(16, .semibold, Color(ft: 0x1C1F25), ls: -0.32)
                            Path { p in p.move(to: CGPoint(x: 3.1, y: 7)); p.addLine(to: CGPoint(x: 10.9, y: 7)); p.move(to: CGPoint(x: 7.7, y: 3.7)); p.addLine(to: CGPoint(x: 10.9, y: 7)); p.addLine(to: CGPoint(x: 7.7, y: 10.3)) }
                                .stroke(.white, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14)
                                .frame(width: 32, height: 32).background(Color(ft: 0x1C1F25), in: Circle())
                        }
                        .padding(.leading, 22).padding(.trailing, 10).frame(height: 52)
                        .background(.white, in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 15, y: 10)
                    }
                    .buttonStyle(FTPress(scale: 0.97))
                    FTFlow(gap: 8, lineGap: 8) {
                        ForEach(BizCeoCopy.links, id: \.href) { l in
                            Button { FTHaptic.tap(); if l.href == "/biz/news" { tab.select("news") } else { nav.push(l.href) } } label: {
                                Text(l.label.now).ft(14, .semibold, .white.opacity(0.86)).padding(.horizontal, 16).frame(height: 40)
                                    .background(.white.opacity(0.08), in: Capsule()).overlay { Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1) }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(FTPress())
                        }
                    }
                }
                .opacity(lit ? 1 : 0).offset(y: lit ? 0 : 16)
                .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.6), value: on)
                .allowsHitTesting(lit)
                .padding(.top, 40)
            }
            .frame(width: box.column, alignment: .leading)
            .padding(.top, box.wide ? 90 : 40).padding(.bottom, box.wide ? 200 : 140)
            .frame(maxWidth: .infinity)
            .background {
                FTImage(BizCeoCopy.closingPhoto, side: 760, placeholder: .clear).opacity(0.5).ftUnderRail()
                LinearGradient(stops: [.init(color: Self.navy, location: 0), .init(color: Self.navy.opacity(0.35), location: 0.4), .init(color: Self.navy.opacity(0.55), location: 0.75), .init(color: Self.navy, location: 1)], startPoint: .top, endPoint: .bottom).ftUnderRail()
            }
            .clipShape(BizCeoSlit())
            .background { BizCeoLit(follow: follow, on: $on) }
        }
        .background(Self.navy)
    }

    private static let navy = Color(ft: 0x020E20)
}

/// 문장이 다 밝아지면 켜고, 되돌아가면 조금 여유를 두고 끈다
private struct BizCeoLit: View {
    let follow: BizCeoFollow
    @Binding var on: Bool
    var body: some View { Color.clear.onChange(of: follow.now > (on ? 0.8 : 0.96)) { on = $1 } }
}
