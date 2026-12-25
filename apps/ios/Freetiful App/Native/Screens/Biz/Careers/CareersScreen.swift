import SwiftUI

/// 채용(웹 /careers) — 첫 화면 · 문화 · 채용공고 · 복지 · 지원하기. 공고를 누르면 그 직무가 골라진 채 지원하기로 간다
struct CareersScreen: View {
    enum Spot: Hashable { case culture, positions, benefits, apply }

    @Environment(\.ftScreen) private var screen
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var position = ScrollPosition(edge: .top)
    @State private var small = false
    @State private var picked: CareersRole?
    /// 창 높이 — 자판이 올라와도 그대로
    @State private var tall: CGFloat = 760
    /// 상태 표시줄 높이 — 첫 화면은 그 밑까지 깔리므로 글이 머리줄에 닿지 않게 뺀다
    @State private var roof: CGFloat = 0
    @State private var tops = Tops()
    private final class Tops { var y: [Spot: CGFloat] = [:] }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                CareersHero(tall: tall, roof: roof, go: go)
                section(.culture, .white) { CareersValues() }
                section(.positions, .ftFillSoft) { CareersPositions { role in picked = role; go(.apply) } }
                section(.benefits, .white) { CareersBenefits() }
                section(.apply, .ftFillSoft) { CareersApply(picked: $picked) }
                CareersFooter()
            }
            .coordinateSpace(.named("careers"))
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 80 } action: { _, on in withAnimation(.ftSlide(0.7)) { small = on } }
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .top) { CareersHeader(small: small, go: go) }
        .background {
            Color.white.onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { roof = $0 }
            Color.white.ignoresSafeArea().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
        }
        .onChange(of: screen?.scrollToTop) { withAnimation(.ftOut(0.6)) { position.scrollTo(edge: .top) } }
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(CareersCopy.apply.now, style: .hidden)
    }

    private func section<Body: View>(_ spot: Spot, _ back: Color, @ViewBuilder _ content: () -> Body) -> some View {
        content()
            .padding(.horizontal, 24)
            .padding(.vertical, BizWidth.wide ? 112 : 88)
            .frame(maxWidth: 1100).frame(maxWidth: .infinity)
            .background(back)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("careers")).minY } action: { tops.y[spot] = $0 }
    }

    private func go(_ spot: Spot) {
        FTHaptic.tap()
        guard let y = tops.y[spot] else { return }
        if still { position.scrollTo(y: y) } else { withAnimation(.ftOut(0.8)) { position.scrollTo(y: y) } }
    }
}

/// 떠 있는 머리줄 — 80 넘게 내리면 유리 알약으로 줄어든다
private struct CareersHeader: View {
    let small: Bool
    let go: (CareersScreen.Spot) -> Void
    @Environment(\.ftNav) private var nav
    @State private var language = BizLanguage.shared

    var body: some View {
        let wide = BizWidth.wide, rail = FTLayout.shared.hasRail
        HStack(spacing: 0) {
            if !rail {
                Button { nav.pop() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ftInk).frame(width: 40, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(bt("뒤로", "Back", "戻る", "返回"))
            }
            Button { FTHaptic.tap(); BizHome.open(nav) } label: {
                Image("web-logo-prettyful").resizable().scaledToFit().frame(width: small ? 92 : 112).frame(height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(bt("프리티풀 비즈 홈", "Freetiful Biz home", "Freetiful Biz ホーム", "Freetiful Biz 首页"))
            Spacer(minLength: 8)
            if wide {
                HStack(spacing: small ? 0 : 4) {
                    word(CareersCopy.menuCulture) { go(.culture) }
                    word(CareersCopy.menuPositions) { go(.positions) }
                    word(CareersCopy.menuBenefits) { go(.benefits) }
                    word(CareersCopy.apply) { go(.apply) }
                    word(CareersCopy.about) { BizHome.open(nav) }
                }
                Spacer(minLength: 8)
            }
            Menu {
                Picker("", selection: $language.now) { ForEach(BizLang.allCases, id: \.self) { Text($0.label).tag($0) } }
            } label: {
                HStack(spacing: 6) {
                    FTIcon("lu-Globe", 15, .ftInk2)
                    Text(language.now.short).ft(12, .bold, .ftInk2).fixedSize()
                }
                .padding(.horizontal, 12).frame(height: 42).contentShape(.rect)
            }
            .accessibilityLabel("Language")
            Button { go(.apply) } label: {
                Text(CareersCopy.apply.now).ft(small ? 12 : 13, .bold, .white).padding(.horizontal, small ? 15 : 19).frame(height: small ? 30 : 36)
                    .background(Color.ftBlue, in: Capsule()).fixedSize()
            }
            .buttonStyle(FTPress(scale: 0.95))
        }
        .padding(.leading, rail ? (small ? 18 : 24) : (small ? 6 : 10)).padding(.trailing, small ? 11 : 20)
        .frame(height: small ? 52 : 60)
        .background { if small { Color.clear.ftGlass(Capsule(), tint: .white.opacity(0.7)).shadow(color: .black.opacity(0.08), radius: 14, y: 8).transition(.opacity) } }
        .frame(maxWidth: small ? 720 : 1200)
        .padding(.horizontal, small ? 14 : 0).padding(.top, small ? 6 : 0)
    }

    private func word(_ text: BizText, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text.now).ft(small ? 12 : 13, .medium, .ftSub).fixedSize().padding(.horizontal, small ? 9 : 13).frame(height: 40).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct CareersHero: View {
    let tall: CGFloat
    let roof: CGFloat
    let go: (CareersScreen.Spot) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let size: CGFloat = BizWidth.wide ? 60 : BizWidth.roomy ? 52 : 40
        let lines = CareersCopy.title.now.split(separator: "\n").map(String.init)
        VStack(spacing: 0) {
            Text("JOIN FREETIFUL").ft(11, .medium, .ftMute).bizSubRise(40).padding(.bottom, 20)
            VStack(spacing: 0) {
                Text(lines[0]).ft(size, .bold, .ftInk, lh: 1.2, ls: -0.025 * size)
                Text(lines.dropFirst().joined(separator: "\n")).font(.ft(size, .bold)).tracking(-0.025 * size).lineSpacing(size * 0.02)
                    .foregroundStyle(LinearGradient(colors: [Color(ft: 0x7C3AED), Color(ft: 0x3B82F6)], startPoint: .leading, endPoint: .trailing))
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            .bizSubRise(40, 0.2)
            Text(CareersCopy.lead.now).ft(15, .regular, .ftHint, lh: 1.5).frame(maxWidth: 480).padding(.top, 24).bizSubRise(40, 0.4)
            BizPairButtons(second: CareersCopy.seeCulture.now, first: CareersCopy.seePositions.now, onSecond: { go(.culture) }, onFirst: { go(.positions) })
                .frame(maxWidth: 420).padding(.top, 40).bizSubRise(40, 0.6)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
        .padding(.top, roof + 72).padding(.bottom, 88)
        .frame(maxWidth: .infinity)
        .frame(minHeight: max(560, tall))
        .overlay(alignment: .bottom) {
            Image(systemName: "chevron.down").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.ftMute)
                .phaseAnimator([0.0, -6.0]) { v, y in v.offset(y: still ? 0 : y) } animation: { $0 == 0 ? .easeIn(duration: 0.5) : .easeOut(duration: 0.5) }
                .padding(.bottom, 48).accessibilityHidden(true)
        }
        .background {
            ZStack {
                LinearGradient(colors: [Color(ft: 0xF7F5FF), .white, Color(ft: 0xF7FBFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(ft: 0xEDE9FE, 0.45), Color(ft: 0xEDE9FE, 0)], center: UnitPoint(x: 0.5, y: 0.5), startRadius: 0, endRadius: 380)
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
            }
            .ftUnderRail()
        }
    }
}

private struct CareersFooter: View {
    @Environment(\.ftNav) private var nav
    var body: some View {
        let layout = BizWidth.roomy ? AnyLayout(HStackLayout(alignment: .center, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                (Text("Freetiful ").font(.ft(16, .bold)).foregroundStyle(Color.ftInk) + Text("Careers").font(.ft(12)).foregroundStyle(Color.ftHint))
                Text("\(CareersCopy.company.now) | \(CareersCopy.address.now)").ft(11, .regular, .ftHint, lh: 1.5)
                Text("Copyright © Freetiful. All rights reserved.").ft(10, .regular, .ftMute, lh: 1.5)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 16) {
                link(CareersCopy.about) { BizHome.open(nav) }
                link(CareersCopy.home) { nav.tab("home") }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 48)
        .frame(maxWidth: 1000).frame(maxWidth: .infinity)
        .background(Color.white)
        .overlay(alignment: .top) { Color.ftFill.frame(height: 1) }
    }
    private func link(_ text: BizText, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: { Text(text.now).ft(12, .regular, .ftHint).padding(.vertical, 12).contentShape(.rect) }.buttonStyle(.plain)
    }
}
