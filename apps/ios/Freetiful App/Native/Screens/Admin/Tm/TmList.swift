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
    /// 상담 방으로 — 맥은 상담 채팅 화면에서 그 상담을 고른 채로(웹 ?room=)
    static func room(_ id: Int, _ nav: FTNavProxy) { nav.push(AdLook.desk ? "/admin/tm/chat?room=\(id)" : "/admin/tm/room/\(id)") }
}

/// 고르면 바로 저장되는 칩 — 거르기가 아니라서 파랗게 켜지지 않는다
struct TmSetChip: View {
    let title: String
    let value: String
    let options: [(value: String, label: String)]
    let set: (String) -> Void
    /// 맥 — 조절 칸 묶음의 ⓘ, 막대에 늘 보이는 글(없으면 막대에는 안 보인다)
    var help: String?
    var chip: String?
    init(_ title: String, _ value: String, _ options: [(String, String)], help: String? = nil, chip: String? = nil, set: @escaping (String) -> Void) {
        self.title = title; self.value = value; self.options = options.map { (value: $0.0, label: $0.1) }; self.help = help; self.chip = chip; self.set = set
    }
    private var now: String { options.first { $0.value == value }?.label ?? title }
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if AdLook.desk, look == .rail { DAGroup(title, help: help) { DASeg(items: options, value: Binding(get: { value }, set: set)) } }
        else if AdLook.desk, look == .set { if let chip { DASetChip(chip) } }
        else { phone }
    }
    private var phone: some View {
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
        if AdLook.desk { desk } else { phone }
    }
    /// 옅은 회색 칸 두 줄(ad3-tm-kv)
    private var desk: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.0) { x in
                VStack(alignment: .leading, spacing: 2) {
                    Text(x.0).ft(12.5, .regular, DA.mute, lh: 1.45)
                    Text(x.1).ft(15, .semibold, DA.ink, lh: 1.45).monospacedDigit().lineLimit(2)
                }
                .padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(ft: 0xF8F8FA), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }
    private var phone: some View {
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
    @State private var over = false
    var body: some View {
        if AdLook.desk { desk } else if let action { Button(action: action) { face }.buttonStyle(FTPress(scale: 0.985)) } else { face }
    }
    @ViewBuilder private var desk: some View {
        if let action { Button(action: action) { line }.buttonStyle(.plain).onHover { over = $0 }.padding(.horizontal, -8) } else { line.padding(.horizontal, -8) }
    }
    /// 웹 ad3-tm-lines 한 줄 — 꺾쇠 없이, 누를 수 있으면 올렸을 때 옅은 바탕
    private var line: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).ft(14, .semibold, DA.ink, lh: 1.45)
                ForEach(Array(subs.enumerated()), id: \.offset) { _, s in Text(s).ft(12.5, .regular, DA.mute, lh: 1.45) }
            }
            .monospacedDigit().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if !tags.isEmpty { HStack(spacing: 5) { ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in tag.small() } }.fixedSize() }
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .background(over ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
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
    var body: some View {
        if AdLook.desk { Text(text).ft(15, .semibold, DA.ink, lh: 1.45).frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 26) } else { Text(text).ft(15, .medium, .ftHint) }
    }
}
/// 줄들 — 맥은 줄 사이에 아주 옅은 금(ad3-tm-lines)
struct TmLines<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        #if targetEnvironment(macCatalyst)
        Group(subviews: content) { subs in
            VStack(spacing: 0) {
                ForEach(Array(subs.enumerated()), id: \.element.id) { i, sub in sub.overlay(alignment: .top) { if i > 0 { DA.hair.frame(height: 1).allowsHitTesting(false) } } }
            }
        }
        #else
        VStack(spacing: 0) { content }
        #endif
    }
}
/// 상세 맨 위 묶음 — 맥은 사이에 금을 긋지 않게 하나로 묶는다(아이폰은 하나하나 그대로)
struct TmHead<Content: View>: View {
    let content: Content
    /// 아래 여백을 줄인다(회색 칸으로 끝날 때)
    var tight: CGFloat
    init(tight: CGFloat = 0, @ViewBuilder _ content: () -> Content) { self.tight = tight; self.content = content() }
    @ViewBuilder var body: some View {
        if AdLook.desk { VStack(alignment: .leading, spacing: 18) { content }.padding(.bottom, -tight) } else { content }
    }
}
/// 맥 상세의 큰 이름 — 19 굵게 · 회색 한 줄 · 오른쪽 이름표(ad3-hero)
struct TmHero<Sub: View>: View {
    let title: String
    var tag: AdTag?
    let sub: Sub
    init(_ title: String, tag: AdTag? = nil, @ViewBuilder sub: () -> Sub) { self.title = title; self.tag = tag; self.sub = sub() }
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) { Text(title).ft(19, .bold, DA.ink, lh: 1.35, ls: -0.57); sub }.frame(maxWidth: .infinity, alignment: .leading)
            if let tag { tag }
        }
    }
}
/// 상세의 큰 금액 — 맥은 회색 한 줄 아래 26, 이름표는 오른쪽 가운데
struct TmMoney: View {
    let sub: String
    let amount: Int
    let tag: AdTag
    var body: some View {
        if AdLook.desk {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(sub).ft(13, .regular, DA.mute, lh: 1.45).padding(.top, 2)
                    Text(AdText.won(amount)).ft(26, .bold, DA.ink, lh: 1.3, ls: -0.9).monospacedDigit().contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                tag
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(sub).ft(15, .medium, .ftSub)
                AdMoneyHero(amount: amount, tag: tag)
            }
        }
    }
}
/// 막대의 '걸린 칩'으로는 보이지 않는 조절(순서처럼) — 조절 칸에만
struct TmQuiet<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    @Environment(\.adFilterLook) private var look
    var body: some View { if !(AdLook.desk && look == .set) { content } }
}
/// 순서 고르기 — 맥 막대에도 지금 순서가 늘 보인다(웹 사회자 현황처럼). 아이폰은 원래 칩 그대로
struct TmSortChip: View {
    @Binding var value: String
    let options: [(String, String)]
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if AdLook.desk, look == .set { DASetChip(options.first { $0.0 == value }?.1 ?? "") } else { AdMenuChip("순서", $value, options, always: true) }
    }
}
extension AdSec {
    /// 제목 옆 수(0 이면 감춘다)
    static func n(_ n: Int) -> String? { n > 0 ? "\(n)" : nil }
}

/// 화면 위의 숫자들 — 아이폰은 흰 카드, 맥은 상자 없이 흐르게. 못 받았으면 그 알림이 먼저
struct TmStats: View {
    let feed: TmFeed
    let what: String
    let stats: [AdStat]
    var columns = 2
    /// 맥 — 흐르지 않고 칸을 맞춰서
    var grid = false
    init(_ feed: TmFeed, _ what: String, _ stats: [AdStat], columns: Int = 2, grid: Bool = false) { self.feed = feed; self.what = what; self.stats = stats; self.columns = columns; self.grid = grid }
    var body: some View {
        if AdLook.desk { VStack(alignment: .leading, spacing: 0) { TmFail(feed: feed, what: what); if grid { AdStats(stats).gridded().padding(.bottom, 10) } else { AdStats(stats) } }.frame(maxWidth: .infinity, alignment: .leading) } else {
            VStack(spacing: 12) { TmFail(feed: feed, what: what); AdCard { AdStats(stats, columns: columns) } }
        }
    }
}
