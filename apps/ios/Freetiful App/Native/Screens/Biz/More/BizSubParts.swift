import SwiftUI

// 비즈 하위 화면(자주 묻는 질문 · 연혁 · 고객사 · 완료 · 채용)이 같이 쓰는 틀 — 큰 제목 단계 · 떠오름 · 버튼 두 개가 화면마다 같다.

/// 화면 폭 단계 — 웹의 sm(640) · lg(1024)에 해당. 펼친 듀오 가로가 웹 PC 배치다
@MainActor
enum BizWidth {
    static var wide: Bool { FTLayout.shared.width >= 760 }
    static var roomy: Bool { FTLayout.shared.width >= 600 }
    static func pick<T>(_ phone: T, _ wide: T) -> T { self.wide ? wide : phone }
    /// 본문 좌우 여백(웹 px-5 sm:px-8)
    static var gutter: CGFloat { roomy ? 32 : 20 }
}

/// 한 화면: 본문 + 바닥('더 알아보기'). 큰 제목이 밀려 올라가면 머리줄이 제목을 이어받는다
struct BizSubPage<Content: View>: View {
    let title: String
    /// 바닥 카드에서 뺄 지금 화면
    var current: String
    /// 머리줄 아래 붙는 것이 있으면 위 칸까지 흰 바탕
    @ViewBuilder var content: () -> Content
    @Environment(\.ftScreen) private var screen
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                content()
                BizPageFooter(current: current)
            }
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: screen?.scrollToTop) { withAnimation(.ftOut(0.5)) { position.scrollTo(edge: .top) } }
        .background(Color.white.ignoresSafeArea())
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(title, style: FTLayout.shared.hasRail ? .hidden : .clear, items: [.bizLanguage])
    }
}

extension FTBarItem {
    /// 머리줄 언어 메뉴 — 비즈 네 언어
    @MainActor static var bizLanguage: FTBarItem {
        let now = BizLanguage.shared.now
        return FTBarItem("biz-lang", .icon("lu-Globe"), bt("언어", "Language", "言語", "语言"),
                         menu: BizLang.allCases.map { lang in FTMenuItem(lang.label, on: lang == now) { BizLanguage.shared.now = lang } })
    }
}

/// 파란 작은 라벨 → 큰 제목 → 설명(웹 하위 화면 공통 단계 34/60)
struct BizSubHead: View {
    let eyebrow: String?
    let title: String
    var lead: String?
    var leadWidth: CGFloat = 560
    var body: some View {
        let wide = BizWidth.wide
        VStack(alignment: .leading, spacing: 0) {
            if let eyebrow { Text(eyebrow).ft(wide ? 18 : 15, .semibold, .ftBlue, lh: 1.5, ls: -0.2).bizSubRise(20) }
            Text(title).ft(wide ? 60 : 34, .bold, .ftInk, lh: 1.3, ls: wide ? -2 : -1)
                .minimumScaleFactor(0.8)
                .bizSubRise(28, 0.08).padding(.top, eyebrow == nil ? 0 : wide ? 12 : 10).accessibilityAddTraits(.isHeader)
            if let lead {
                Text(lead).ft(wide ? 20 : 17, .medium, .ftInk3, lh: 1.6, ls: -0.3).frame(maxWidth: wide ? leadWidth : .infinity, alignment: .leading)
                    .bizSubRise(24, 0.16).padding(.top, wide ? 20 : 16)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, BizWidth.roomy ? 32 : 24)
        .padding(.top, FTLayout.shared.hasRail ? (wide ? 64 : 36) : 16)
        .padding(.bottom, wide ? 48 : 32)
    }
}

/// 구역 머리 — 작은 라벨 + 28/44 제목 + 설명
struct BizSectionHead: View {
    let eyebrow: String
    let title: String
    var desc: String?
    var body: some View {
        let wide = BizWidth.wide
        VStack(alignment: .leading, spacing: 0) {
            Text(eyebrow).ft(wide ? 17 : 15, .semibold, .ftBlue, lh: 1.5, ls: -0.2).bizSubRise(20)
            Text(title).ft(wide ? 44 : 28, .bold, .ftInk, lh: 1.35, ls: wide ? -1.5 : -0.8).bizSubRise(28, 0.06).padding(.top, wide ? 10 : 6).accessibilityAddTraits(.isHeader)
            if let desc { Text(desc).ft(wide ? 19 : 16, .medium, .ftInk3, lh: 1.65).frame(maxWidth: wide ? 600 : .infinity, alignment: .leading).bizSubRise(24, 0.12).padding(.top, 14) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 보조 | 주 나란히. 둘이 한 줄에 못 들어가면(긴 언어 · 좁은 폭) 주 버튼부터 위아래로
struct BizPairButtons: View {
    let second: String
    let first: String
    let onSecond: () -> Void
    let onFirst: () -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: FT.buttonGap) { two }
            VStack(spacing: FT.buttonGap) { one; two2 }
        }
    }
    @ViewBuilder private var two: some View { two2; one }
    private var one: some View { FTButton(first, action: onFirst) }
    private var two2: some View { FTButton(second, .secondary, action: onSecond) }
}

// MARK: - 떠오르기

private struct BizSubRise: ViewModifier {
    let y: CGFloat
    let delay: Double
    let ratio: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let on = shown || still
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : y)
            .onScrollVisibilityChange(threshold: ratio) { visible in
                guard visible, !shown else { return }
                withAnimation(.ftSlide(0.9).delay(delay)) { shown = true }
            }
    }
}
extension View {
    /// 화면에 조금 들어오면 아래에서 천천히 떠오른다 — 한 번만(웹 FadeUp: 0.9초 감속)
    func bizSubRise(_ y: CGFloat = 36, _ delay: Double = 0, ratio: Double = 0.18) -> some View { modifier(BizSubRise(y: y, delay: delay, ratio: ratio)) }
}

/// 0 → 목표값 세어 올리기(1.4초 감속) — 보이면 한 번
struct BizSubCount: View {
    let target: Int
    var suffix = ""
    let size: CGFloat
    var tracking: CGFloat = -0.8
    @State private var value = 0.0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Number(value: still ? Double(target) : value, suffix: suffix)
            .font(.ft(size, .bold)).tracking(tracking).foregroundStyle(Color.ftInk).monospacedDigit().lineLimit(1)
            .onScrollVisibilityChange(threshold: 0.4) { visible in
                guard visible, value == 0 else { return }
                withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 1.4)) { value = Double(target) }
            }
            .accessibilityLabel("\(target.formatted())\(suffix)")
    }
    private struct Number: View, Animatable {
        var value: Double
        let suffix: String
        nonisolated var animatableData: Double { get { value } set { value = newValue } }
        var body: some View { Text(Int(value.rounded()).formatted() + suffix) }
    }
}
