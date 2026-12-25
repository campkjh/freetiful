import SwiftUI

/// 비즈 문의 접수 완료 — 웹 biz/complete. 원이 톡 튀고 체크가 그려진 뒤 물결이 두 번 퍼진다
struct BizCompleteScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var pop = false
    @State private var drawn = false
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let wide = BizWidth.wide
        GeometryReader { box in
            ScrollView {
                VStack(spacing: 0) {
                    badge(wide ? 96 : 84).padding(.bottom, wide ? 36 : 26)
                    Text(BizCompleteCopy.title.now).ft(wide ? 36 : 28, .bold, .ftInk, lh: 1.35, ls: wide ? -1.2 : -0.8).multilineTextAlignment(.center).bizSubRise(18, 0.26).accessibilityAddTraits(.isHeader)
                    Text(BizCompleteCopy.lead.now).ft(wide ? 18 : 16, .medium, .ftInk3, lh: 1.6).multilineTextAlignment(.center).padding(.top, 10).bizSubRise(18, 0.34)
                    steps.padding(.top, wide ? 36 : 28).bizSubRise(24, 0.44)
                    BizPairButtons(second: BizCompleteCopy.faq.now, first: BizCompleteCopy.home.now, onSecond: { nav.push("/biz/faq") }, onFirst: { BizHome.open(nav) })
                        .padding(.top, 28).bizSubRise(24, 0.54)
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 24).padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: box.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.white.ignoresSafeArea())
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(style: FTLayout.shared.hasRail ? .hidden : .clear, items: [.bizLanguage])
        .onAppear {
            guard !pop else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.58)) { pop = true }
            withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: 0.42).delay(0.32)) { drawn = true }
            withAnimation(.ftSlide(1.5).delay(0.55).repeatCount(2, autoreverses: false)) { ring = true }
        }
    }

    private func badge(_ side: CGFloat) -> some View {
        Circle().fill(Color.ftBlue)
            .overlay {
                BizCheck().trim(from: 0, to: drawn || still ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: side * 7.5 / 96, lineCap: .round, lineJoin: .round))
            }
            .scaleEffect(pop || still ? 1 : 0.01)
            .background { Circle().fill(Color.ftBlue).scaleEffect(ring ? 1.9 : 1).opacity(still || !pop || ring ? 0 : 0.32) }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }

    private var steps: some View {
        VStack(spacing: 0) {
            ForEach(Array(BizCompleteCopy.steps.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(i == 0 ? Color.ftBlue : .white)
                        if i == 0 { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }
                        else { Circle().strokeBorder(Color.ftLine, lineWidth: 1.5); Text("\(i + 1)").ft(14, .bold, .ftHint) }
                    }
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.title.now).ft(16, .bold, i == 0 ? .ftInk : .ftInk3, lh: 1.4)
                        Text(s.desc.now).ft(14, .medium, .ftHint, lh: 1.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        .padding(8)
        .background(Color.ftFillSoft, in: .rect(cornerRadius: 24, style: .continuous))
    }
}

/// 웹 접수 완료 체크(96 칸 안 29,49.5 → 42,62.5 → 67,36.5)
struct BizCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 96
        return Path { p in
            p.move(to: CGPoint(x: rect.minX + 29 * k, y: rect.minY + 49.5 * k))
            p.addLine(to: CGPoint(x: rect.minX + 42 * k, y: rect.minY + 62.5 * k))
            p.addLine(to: CGPoint(x: rect.minX + 67 * k, y: rect.minY + 36.5 * k))
        }
    }
}
