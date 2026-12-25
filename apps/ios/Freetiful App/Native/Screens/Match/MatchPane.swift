import SwiftUI
import UIKit

/// 펼친 듀오 두 칸의 오른쪽 — 아직 아무것도 안 골랐을 때 보일 것을 얹고, 지금 열려 있는 주소를 목록에 알린다(고른 줄을 옅게 칠하려고).
/// 공용 빈 칸(FTSplitEmpty)에는 탭마다 내용을 갈아 끼울 고리가 없어 그 위에 얹는다
@MainActor
@Observable
final class MatchPane {
    /// 오른쪽에 열려 있는 화면의 주소(두 칸이 아니거나 비었으면 nil)
    private(set) var path: String?
    @ObservationIgnored private weak var detail: FTNavController?
    @ObservationIgnored private weak var host: UIViewController?
    @ObservationIgnored private var aside: () -> AnyView = { AnyView(EmptyView()) }

    func attach(_ host: UIViewController?, _ aside: @escaping () -> AnyView) {
        self.host = host
        self.aside = aside
        var vc = host
        while let now = vc, !(now is FTTabPage) { vc = now.parent }
        let next = (vc as? FTTabPage)?.detail
        if let next, next !== detail {
            let before = next.onChange
            next.onChange = { [weak self] in before?(); self?.sync() }
        }
        detail = next
        sync()
    }

    private func sync() {
        let first = detail?.viewControllers.first
        let open = (first as? FTScreenController)?.path ?? (first as? FTWebController)?.path
        if open != path { path = open }
        guard let empty = first as? FTSplitEmptyController, empty.children.isEmpty else { return }
        let cover = UIHostingController(rootView: AnyView(aside().environment(\.ftNav, FTNavProxy(host)).tint(.ftBlue)))
        cover.view.frame = empty.view.bounds
        cover.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        empty.addChild(cover)
        empty.view.addSubview(cover.view)
        cover.didMove(toParent: empty)
    }
}

private struct MatchAside<Aside: View>: ViewModifier {
    let pane: MatchPane
    let aside: () -> Aside
    @Environment(\.ftNav) private var nav
    func body(content: Content) -> some View {
        content
            .onAppear(perform: attach)
            .onChange(of: FTLayout.shared.isWide) { attach() }
    }
    /// 칸이 나뉜 다음 차례에
    private func attach() { DispatchQueue.main.async { pane.attach(nav.host) { AnyView(aside()) } } }
}

extension View {
    /// 두 칸일 때 오른쪽 빈 칸에 보일 것
    func matchAside<Aside: View>(_ pane: MatchPane, @ViewBuilder _ aside: @escaping () -> Aside) -> some View { modifier(MatchAside(pane: pane, aside: aside)) }
}

/// 고객 매칭의 오른쪽 — 상태별 개수(누르면 그 상태만) + 다음 행동(웹 PC 판과 같은 요약)
struct MatchSummary: View {
    let store: MatchStore
    @Environment(\.ftNav) private var nav

    var body: some View {
        let cards = store.visible.flatMap(\.cards)
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(decorative: "co-DocumentColor").resizable().scaledToFit().frame(width: 20, height: 20)
                        Text("진행 현황").ft(15, .bold, .ftInk).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Text("\(cards.count)건").ft(12, .semibold, Color(ft: 0x4E5968), ls: 0).monospacedDigit().contentTransition(.numericText())
                            .padding(.horizontal, 9).padding(.vertical, 3).background(.white, in: Capsule())
                    }
                    VStack(spacing: 4) { ForEach(MatchStatus.allCases) { s in row(s, cards.count { $0.status == s }) } }
                        .sensoryFeedback(.selection, trigger: store.filter)
                }
                .padding(20)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text("아직 답이 없나요?").ft(15, .bold, .ftInk)
                    Text("사회자가 문의를 승인하면 채팅방이 열려요. 여러 명에게 함께 문의하면 더 빨리 답을 받을 수 있어요.").ft(14, .regular, .ftHint, lh: 1.55)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    FTButton("사회자 더 찾아보기") { nav.push("/pros") }.padding(.top, 16)
                    FTButton("채팅으로 이동", .secondary) { nav.tab("chat") }.padding(.top, 8)
                }
                .padding(20)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .frame(maxWidth: 380)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.white.ignoresSafeArea())
    }

    private func row(_ s: MatchStatus, _ count: Int) -> some View {
        let on = store.filter == s.rawValue
        return Button { withAnimation(.ftSnappy) { store.filter = on ? MatchStore.all : s.rawValue } } label: {
            HStack(spacing: 10) {
                Image(decorative: s.icon).resizable().scaledToFit().frame(width: 22, height: 22)
                Text(s.rawValue).ft(15, .medium, .ftInk)
                Spacer(minLength: 0)
                Text("\(count)").ft(15, .semibold, Color(ft: 0x4E5968)).monospacedDigit().contentTransition(.numericText())
            }
            .padding(.horizontal, 10).frame(height: 44)
            .background(on ? .white : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
