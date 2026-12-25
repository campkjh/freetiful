import SwiftUI

/// 비즈 탭 '기업소개' 칸
struct BizCompanyPage: View {
    @Environment(\.bizTab) private var tab
    @State private var scrolled = false
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            Color.ftFillSoft.frame(height: 900).overlay { Text("기업소개").ft(22, .bold, .ftInk) }
            BizPageFooter()
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, on in scrolled = on }
        .onChange(of: tab.toTop) { withAnimation(.ftOut(0.5)) { position.scrollTo(edge: .top) } }
        .safeAreaInset(edge: .top, spacing: 0) { BizHeader(scrolled: scrolled) { tab.select("home") } }
    }
}
