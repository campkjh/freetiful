import SwiftUI

/// 머리의 밑줄 메뉴 — 원라인 사규세팅과 같다(261226 사장). 글자만 늘어놓고 고른 것 밑에 2짜리 밑줄, 고른 것이 줄 가운데로 온다.
/// 프로필 수정 · 어드민 화면 머리가 함께 쓴다
struct FTUnderTabs<ID: Hashable>: View {
    let items: [(id: ID, title: String)]
    let now: ID
    var size: CGFloat = 18
    var height: CGFloat = 56
    /// 첫 글자의 왼쪽 자리
    var inset: CGFloat = 20
    let pick: (ID) -> Void
    @State private var at = ScrollPosition(idType: ID.self)
    @Namespace private var line

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(items, id: \.id) { item in
                    let on = item.id == now
                    Button { pick(item.id) } label: {
                        ZStack {
                            Text(item.title).ft(size, .semibold, .ftInk).opacity(on ? 1 : 0)   // 굵기가 바뀌어도 자리는 그대로
                            Text(item.title).ft(size, .medium, .ftHint).opacity(on ? 0 : 1)
                        }
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 1).frame(height: height)
                        .overlay(alignment: .bottom) { if on { Capsule().fill(Color.ftInk).frame(height: 2).matchedGeometryEffect(id: "line", in: line) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .scrollTargetLayout()
            .padding(.leading, inset).padding(.trailing, 28)
            .animation(.ftUnder, value: now)
        }
        .scrollPosition($at)
        .onAppear { if now != items.first?.id { at.scrollTo(id: now, anchor: .center) } }
        .onChange(of: now) { _, next in withAnimation(.ftUnder) { at.scrollTo(id: next, anchor: .center) } }
        .mask { HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: min(12, inset))
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28)
        } }
    }
}
extension Animation {
    /// 웹 cubic-bezier(.22, .8, .2, 1) — 머리 제목 ↔ 메뉴 · 밑줄
    static let ftUnder = Animation.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.32)
}

/// 내용이 밑으로 지나가는 머리의 유리 — 바탕색이 도는 옅은 유리 + 아래 선
struct FTHeadGlass: View {
    var ground = Color(ft: 0xF4F6FA)
    var body: some View {
        Rectangle().fill(.ultraThinMaterial).overlay(ground.opacity(0.7))
            .overlay(alignment: .bottom) { Color(ft: 0xE6E9EE).frame(height: 1) }
            .ignoresSafeArea(edges: [.top, .horizontal])
    }
}
