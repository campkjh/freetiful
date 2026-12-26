import SwiftUI

/// 줄 하나의 상세 — 앞뒤 줄로 넘기고, 처리해서 목록에서 빠져도 보던 줄은 그대로 보인다
struct CnRowDetail<Row: Identifiable, Content: View>: View where Row.ID == String {
    let list: AdList<Row>
    let title: String
    let missing: String
    let content: (Row, Binding<String>) -> Content
    @State private var at: String
    @State private var last = Last()
    @Environment(\.adPane) private var pane
    private final class Last { var row: Row? }

    init(_ id: String, list: AdList<Row>, title: String, missing: String, @ViewBuilder content: @escaping (Row, Binding<String>) -> Content) {
        _at = State(initialValue: id); self.list = list; self.title = title; self.missing = missing; self.content = content
    }
    var body: some View {
        Group {
            if let row = look() { content(row, $at) } else {
                AdDetail(title) { if list.loaded { FTEmpty(missing).frame(minHeight: 280) } else { AdDetailSkeleton() } }
            }
        }
        // 앞뒤로 넘기면 펼친 화면의 왼쪽 고른 표시도 따라간다
        .onChange(of: at) { _, id in pane?.mark(id) }
    }
    private func look() -> Row? {
        if let now = list[at] { last.row = now; return now }
        return last.row?.id == at ? last.row : nil
    }
}

/// 고치는 상세 — 바꾼 것이 있는데 나가려 하면 물어본다
struct CnEditDetail<Content: View, Foot: View>: View {
    let title: String
    var items: [FTBarItem]
    let dirty: Bool
    let content: Content
    let foot: Foot
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav

    init(_ title: String, items: [FTBarItem] = [], dirty: Bool, @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot) {
        self.title = title; self.items = items; self.dirty = dirty; self.content = content(); self.foot = foot()
    }

    /// 앞뒤 줄로 넘어가도 쓰던 것이 사라진다 — 나갈 때처럼 묻는다
    private var steps: [FTBarItem] { CnStep.asking(items, dirty) }

    var body: some View {
        if pane != nil {
            AdDetail(title, items: steps) { content } foot: { foot }.adUnsaved(dirty, ask: CnText.leave)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) { content }
                    .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 32).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .ftBottomBar { HStack(spacing: FT.buttonGap) { foot } }
            .background(Color.white.ignoresSafeArea())
            .ftBar(title, items: steps, onBack: {
                guard dirty else { return true }
                Task { if await CnText.leave() { nav.pop() } }
                return false
            })
        }
    }
}

/// 상세 맨 위 — 큰 글 한 줄 · 회색 한 줄 … 이름표
struct CnHero: View {
    let title: String
    var sub: String?
    var tag: AdTag?
    var body: some View { if AdLook.desk { desk } else { phone } }
    private var desk: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).ft(19, .bold, DA.ink, lh: 1.35, ls: -0.57)
                if let sub, !sub.isEmpty { Text(sub).ft(13, .regular, DA.mute, lh: 1.5) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            tag
        }
    }
    private var phone: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).ft(22, .bold, .ftInk, lh: 1.36)
                if let sub, !sub.isEmpty { Text(sub).ft(15, .medium, .ftSub, lh: 1.47) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            tag.padding(.top, 5)
        }
    }
}

extension AdList {
    /// 고친 뒤 조용히 다시 — 첫 쪽만 보고 있을 때. 많이 내려왔으면 맨 위로 튀지 않게 고친 줄 그대로 둔다
    func refresh(first limit: Int) async { if rows.count <= limit { await again() } }
}
