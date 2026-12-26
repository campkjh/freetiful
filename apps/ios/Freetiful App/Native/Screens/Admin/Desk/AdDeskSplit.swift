import SwiftUI

/// 목록이 아닌 화면(맥) — 웹 <Split controls chips> 와 같은 틀.
///   넓으면 [조절 칸 278 | 내용], 좁으면 위에 [거르기] 막대가 서고 누르면 조절 칸이 옆에 펼쳐진다.
///   filters 는 두 번 그린다: adFilterLook 이 .rail 이면 조절 칸(DAGroup 들), .set 이면 막대의 칩(DASetChip 들).
struct AdDeskSplit<Filters: View, Content: View>: View {
    let title: String
    var rail = "거르기"
    /// 막대 오른쪽 수(좁을 때)
    var count: (n: Int, unit: String)?
    var items: [FTBarItem] = []
    /// 바뀌면 맨 위로
    var key = ""
    /// 이 id 로 스르르
    var jump: String?
    /// 위 여백 없이(표 머리가 맨 위에 붙게)
    var flush = false
    var onBack: (() -> Bool)?
    var refresh: (() async -> Void)?
    @ViewBuilder let filters: () -> Filters
    @ViewBuilder let content: () -> Content

    @Environment(\.adTop) private var top
    @State private var width: CGFloat = 0
    @State private var open = false
    @State private var sets = 0
    private var wide: Bool { width >= 999 }
    private var hasRail: Bool { Filters.self != EmptyView.self }
    private var showsRail: Bool { hasRail && (wide || open) }
    private var viewWidth: CGFloat { max(200, width - (showsRail ? 278 : 0)) }
    private var gutter: CGFloat { viewWidth <= 620 ? 14 : 24 }

    var body: some View {
        VStack(spacing: 0) {
            if hasRail, !wide { bar }
            HStack(spacing: 0) {
                if showsRail { side.transition(.move(edge: .leading).combined(with: .opacity)) }
                view.frame(width: viewWidth, alignment: .top)
                Spacer(minLength: 0)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)   // 창을 줄여도 폭이 따라 줄게
        .clipped().background(Color.white)
        .animation(DA.ease, value: showsRail)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .adBar(title, items: items, onBack: onBack)
    }
    private var bar: some View {
        HStack(spacing: 6) {
            Button { open.toggle() } label: {
                HStack(spacing: 5) { Mo("filter", 16, DA.text); Text(rail).ft(13, open ? .semibold : .medium, open ? DA.ink : DA.text); if sets > 0 { Text("\(sets)").ft(13, .bold, .ftBlue).monospacedDigit() } }
            }
            .buttonStyle(DAChipStyle(on: open))
            HStack(spacing: 6) { filters().environment(\.adFilterLook, .set).environment(\.adRailOpen) { open = true } }
                .onPreferenceChange(DASetCount.self) { n in MainActor.assumeIsolated { sets = n } }
            Spacer(minLength: 8)
            if let count { HStack(spacing: 0) { Text(count.n.comma).ft(13, .semibold, DA.ink).monospacedDigit().contentTransition(.numericText()); Text(count.unit).ft(13, .regular, DA.mute) }.fixedSize() }
        }
        .padding(.horizontal, 16).frame(height: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
        .zIndex(1)
    }
    private var side: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) { filters().environment(\.adFilterLook, .rail) }
                .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 40).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never).frame(width: 278)
        .overlay(alignment: .trailing) { Rectangle().fill(DA.line).frame(width: 1) }
    }
    private var view: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .frame(width: viewWidth - gutter * 2, alignment: .leading)
                    .padding(.horizontal, gutter).padding(.top, flush ? 0 : viewWidth <= 620 ? 14 : 20).padding(.bottom, 116).id("위")
            }
            .environment(\.daWidth, viewWidth)
            .modifier(DAOrbSeat())
            .modifier(DARefresh(run: refresh))
            .onChange(of: top) { _, _ in withAnimation(DA.ease) { reader.scrollTo("위", anchor: .top) } }
            .onChange(of: key) { _, _ in withAnimation(DA.ease) { reader.scrollTo("위", anchor: .top) } }
            .onChange(of: jump) { _, id in if let id { withAnimation(DA.ease) { reader.scrollTo(id, anchor: .center) } } }
        }
    }
}
private struct DARefresh: ViewModifier {
    let run: (() async -> Void)?
    func body(content: Content) -> some View { if let run { content.ftRefresh { await run() } } else { content } }
}

/// 내용 한 묶음 — 제목 16/600 · 회색 덧글 · ⓘ · 오른쪽 것 (ad3-block)
struct DABlock<Content: View, Right: View>: View {
    let title: String
    var note: String?
    var help: String?
    let right: Right
    let content: Content
    init(_ title: String, note: String? = nil, help: String? = nil, @ViewBuilder right: () -> Right = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.note = note; self.help = help; self.right = right(); self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                Text(title).ft(16, .semibold, DA.ink, ls: -0.4).lineLimit(1)
                if let note { Text(note).ft(13, .medium, DA.mute).monospacedDigit().lineLimit(1) }
                if let help { AdHelp(help) }
                Spacer(minLength: 8)
                right
            }
            .frame(minHeight: 28)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 30)
    }
}

/// 두 칸 나란히(사이 36), 내용 폭이 760 아래면 위아래 — ad3-cols
struct DACols<A: View, B: View>: View {
    @Environment(\.daWidth) private var width
    var gap: CGFloat = 36
    @ViewBuilder let a: () -> A
    @ViewBuilder let b: () -> B
    var body: some View {
        if width > 760 { HStack(alignment: .top, spacing: gap) { a().frame(maxWidth: .infinity, alignment: .topLeading); b().frame(maxWidth: .infinity, alignment: .topLeading) } } else { a(); b() }
    }
}

/// 날마다 막대 — 연회색, 올린(고른) 막대만 파랑. 막대 위에 짧은 값 (ad3-vbars)
struct DABars: View {
    struct Bar: Identifiable, Equatable { let id: String; let label: String; var tip = ""; let v: Int }
    let bars: [Bar]
    /// 파랗게 보일 막대
    let active: Int?
    /// 막대 위 짧은 값
    let short: (Int) -> String
    /// 마우스를 올린 막대(벗어나면 nil)
    let hover: (Int?) -> Void
    var tap: (Int) -> Void = { _ in }
    @Environment(\.daWidth) private var room
    @State private var grown = false

    var body: some View {
        let most = CGFloat(max(1, bars.map(\.v).max() ?? 1)), step = max(1, Int((Double(bars.count) / 14).rounded(.up))), few = bars.count <= 16, tight = room <= 540
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(bars.enumerated()), id: \.element.id) { i, b in
                let on = i == active
                VStack(spacing: 9) {
                    GeometryReader { box in
                        let h = max(4, (box.size.height - 24) * max(0.03, CGFloat(b.v) / most))
                        VStack(spacing: 7) {
                            if few || on { Text(short(b.v)).ft(tight ? 10.5 : 12, .semibold, on ? Color(ft: 0x1B64DA) : DA.mute).monospacedDigit().fixedSize().frame(width: 10, height: 12) }
                            face(on).frame(width: min(38, box.size.width * 0.74), height: h).scaleEffect(y: grown ? 1 : 0.02, anchor: .bottom)
                                .animation(DA.ease.delay(Double(min(i, 30)) * 0.03), value: grown)
                        }
                        .frame(width: box.size.width, height: box.size.height, alignment: .bottom)
                    }
                    Text(b.label).ft(tight ? 10.5 : 12, on ? .semibold : .medium, on ? DA.ink : DA.sub).monospacedDigit().fixedSize().frame(width: 10, height: 16)
                        .opacity(i % step != 0 && !on || tight && few && i % 2 == 0 && !on ? 0 : 1)
                }
                .frame(maxWidth: .infinity).contentShape(Rectangle())
                .onHover { hover($0 ? i : nil) }.onTapGesture { tap(i) }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(b.tip) \(short(b.v))").accessibilityAddTraits(.isButton)
            }
        }
        .frame(height: tight ? 190 : 230)
        .onAppear { grown = true }
    }
    private func face(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DA.frame).overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(EllipticalGradient(colors: [Color(ft: 0x64A8FF), .ftBlue], center: .bottomLeading, startRadiusFraction: 0, endRadiusFraction: 0.86)).opacity(on ? 1 : 0)
        }
        .animation(.easeOut(duration: 0.3), value: on)
    }
}

/// 순위 · 최근 줄 50 — 앞의 다섯 줄만 보이고 나머지는 펼친다 (ad3-tops)
struct DATopRows: View {
    let rows: [AdTopRow]
    var first = 5
    var unit = "개"
    /// 비율 막대 0~1 (row.id → 값)
    var bar: (AdTopRow) -> Double? = { _ in nil }
    /// 순위 다음 그림(들어온 곳) · 제목 옆 회색 글(비율) · 오른쪽 아래 글을 초록으로
    var lead: (AdTopRow) -> AnyView? = { _ in nil }
    var beside: (AdTopRow) -> String? = { _ in nil }
    var good: (AdTopRow) -> Bool = { _ in false }
    @State private var all = false
    @Environment(\.ftNav) private var nav
    var body: some View {
        VStack(spacing: 0) {
            ForEach(all ? rows : Array(rows.prefix(first))) { row in
                DAHoverRow(tap: row.path.map { path in { nav.push(path) } }) { line(row) }
            }
            if rows.count > first {
                DAWide(all ? "접기" : "\(rows.count - first)\(unit) 더 보기") { withAnimation(DA.ease) { all.toggle() } }.padding(.top, 8)
            }
        }
    }
    private func line(_ row: AdTopRow) -> some View {
        HStack(spacing: 12) {
            if let no = row.no { Text("\(no)").ft(14, .semibold, no <= 3 ? .ftBlue : DA.mute).monospacedDigit().frame(width: 18) }
            if let icon = lead(row) { icon }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) { Text(row.title).ft(14, .medium, DA.ink).lineLimit(1).frame(minHeight: 20.3); if let note = beside(row) { Text(note).ft(12.5, .regular, DA.mute).monospacedDigit().fixedSize() }; ForEach(Array(row.tags.enumerated()), id: \.offset) { _, tag in tag.small().fixedSize() } }
                if let sub = row.sub { Text(sub).ft(12.5, .regular, DA.mute).lineLimit(1).frame(minHeight: 18.1) }
                if let part = bar(row) {
                    GeometryReader { box in Capsule().fill(DA.frame).overlay(alignment: .leading) { Capsule().fill(Color(ft: 0x7DB4FF)).frame(width: box.size.width * max(0.01, min(1, part))) } }.frame(height: 4).padding(.top, 5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                if let right = row.right { Text(right).ft(14, .semibold, DA.ink).monospacedDigit().frame(minHeight: 20.3) }
                if let sub = row.rightSub { Text(sub).ft(12, .medium, good(row) ? AdTone.green.fg : DA.mute).monospacedDigit().frame(minHeight: 17.4) }
            }
            .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 7).frame(minHeight: 50)
    }
}
/// 마우스를 올리면 옅은 바탕이 깔리는 줄(양옆으로 10 나간다)
struct DAHoverRow<Content: View>: View {
    let tap: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @State private var over = false
    var body: some View {
        Button { tap?() } label: {
            content().padding(.horizontal, 10).background(over && tap != nil ? Color(ft: 0xF7F7F9) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(DAPress(scale: 0.99)).disabled(tap == nil).onHover { over = $0 }.padding(.horizontal, -10)
    }
}
