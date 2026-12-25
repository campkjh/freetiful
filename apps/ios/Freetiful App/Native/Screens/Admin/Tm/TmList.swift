import SwiftUI

// 서버가 통째로 준 줄을 앱에서 거르는 목록과 상세 조각

extension AdList where Row == TmRow {
    /// 받은 자료에서 줄을 고른다 — 자료가 메모리에 있어 거르기를 바꿔도 바로 답한다
    static func local(_ feed: TmFeed, _ what: String, _ make: @escaping @MainActor (J) -> [TmRow]) -> Fetch {
        { _, _ in
            let rows = make(try await feed.ready(what))
            return AdPart(rows: rows, total: rows.count)
        }
    }
}
extension View {
    /// 새 자료가 오면 같은 거르기로 다시 고른다
    func tmFresh(_ feed: TmFeed, _ list: AdList<TmRow>) -> some View { onChange(of: feed.stamp) { _, _ in if feed.data != nil { Task { await list.again() } } } }
}

extension [J] {
    /// 결제 · 정산 한 줄 — 번호는 '시각-차례'라 다른 결제가 확정되면 차례가 밀린다. 그때는 같은 시각의 하나뿐인 줄이 그 줄이다
    func money(_ id: String) -> J? {
        if let hit = first(where: { $0.id.str == id }) { return hit }
        func at(_ id: String) -> Substring { id.prefix { $0 != "-" } }
        let same = filter { at($0.id.str) == at(id) }
        return at(id) != "0" && same.count == 1 ? same[0] : nil
    }
}

@MainActor
enum TmGo {
    /// 상담 방으로
    static func room(_ id: Int, _ nav: FTNavProxy) { nav.push("/admin/tm/room/\(id)") }
}

/// 고르면 바로 저장되는 칩 — 거르기가 아니라서 파랗게 켜지지 않는다
struct TmSetChip: View {
    let title: String
    let value: String
    let options: [(value: String, label: String)]
    let set: (String) -> Void
    init(_ title: String, _ value: String, _ options: [(String, String)], set: @escaping (String) -> Void) {
        self.title = title; self.value = value; self.options = options.map { (value: $0.0, label: $0.1) }; self.set = set
    }
    private var now: String { options.first { $0.value == value }?.label ?? title }
    var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { value }, set: { FTHaptic.select(); set($0) })) { ForEach(options, id: \.value) { Text($0.label).tag($0.value) } }
        } label: { AdChipLabel(text: now, arrow: true) }
        .accessibilityLabel(title).accessibilityValue(now)
    }
}

/// 작은 이름과 큰 값 — 두 칸씩
struct TmFacts: View {
    let items: [(String, String)]
    init(_ items: [(String, String)]) { self.items = items }
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 16) {
            ForEach(items, id: \.0) { x in
                VStack(alignment: .leading, spacing: 3) {
                    Text(x.0).ft(13, .medium, .ftSub)
                    Text(x.1).ft(18, .bold, .ftInk).monospacedDigit().lineLimit(2).minimumScaleFactor(0.75)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// 상세 안의 한 줄 — 제목 · 회색 줄 · 오른쪽 이름표. 누를 일이 있으면 꺾쇠가 붙는다
struct TmLine: View {
    let title: String
    var subs: [String] = []
    var tags: [AdTag] = []
    var action: (() -> Void)?
    init(_ title: String, _ subs: [String?] = [], tags: [AdTag] = [], action: (() -> Void)? = nil) {
        self.title = title; self.subs = subs.compactMap { $0 }.filter { !$0.isEmpty }; self.tags = tags; self.action = action
    }
    var body: some View {
        if let action { Button(action: action) { face }.buttonStyle(FTPress(scale: 0.985)) } else { face }
    }
    private var face: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).ft(15, .semibold, .ftInk, lh: 1.4)
                ForEach(Array(subs.enumerated()), id: \.offset) { _, s in Text(s).ft(13.5, .medium, .ftSub, lh: 1.4) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in tag }
            if action != nil { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftMute) }
        }
        .padding(.vertical, 9).contentShape(Rectangle())
    }
}
/// 줄이 없을 때의 짧은 글
struct TmNone: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(15, .medium, .ftHint) }
}
extension AdSec {
    /// 제목 옆 수(0 이면 감춘다)
    static func n(_ n: Int) -> String? { n > 0 ? "\(n)" : nil }
}
