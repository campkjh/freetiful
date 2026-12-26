import SwiftUI

/// 사회자 랭킹 — 오른쪽 손잡이를 끌어 순서를 바꾼다. 저장하면 사회자 목록(추천순)에 이 순서가 나온다
struct MbRankingPage: View {
    struct Pro: Identifiable, Equatable {
        let id, name: String
        let photo: String?
        let rating: Double
        let reviews: Int
        let featured: Bool
        init?(_ j: J) {
            guard let id = j.proProfileId.text else { return nil }
            self.id = id; name = j.name.text ?? "이름 없음"; photo = j.image.text; rating = j.rating.d ?? 0; reviews = j.reviewCount.int; featured = j.isFeatured.bool
        }
    }
    @State private var list: [Pro] = []
    /// 서버에 저장된 순서
    @State private var saved: [Pro]?
    @State private var error: String?
    @State private var busy = false
    @State private var query = ""
    /// 고른 사회자(찾은 줄 · 방금 옮긴 줄)
    @State private var mark: String?
    @State private var showFeatured = true
    @State private var showRating = true
    @State private var preview = false
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav

    // 맥
    @State private var seek: String?
    @State private var hand = MbRankHand()

    private var dirty: Bool { saved.map { $0.map(\.id) != list.map(\.id) } ?? false }

    var body: some View {
        if AdLook.desk { desk.task { await load() } } else { phone }
    }
    private var phone: some View {
        HStack(spacing: 0) {
            ranks.frame(maxWidth: wide ? 560 : .infinity)
            if wide {
                ScrollView { guest.padding(22).frame(maxWidth: .infinity, alignment: .leading) }
                    .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.trailing, 12).padding(.vertical, 10)
            }
        }
        .background(Color.adBack.ignoresSafeArea())
        .adBar("사회자 랭킹", items: items, onBack: {
            guard dirty else { return true }
            Task { if await MbText.leave() { nav.pop() } }
            return false
        })
        .ftSheet(isPresented: $preview, large: true) { FTSheet("손님 화면 미리보기") { guest } }
        .task { await load() }
    }

    private var items: [FTBarItem] {
        var menu = [FTMenuItem("추천 표시", symbol: "star", on: showFeatured) { withAnimation(.easeOut(duration: 0.18)) { showFeatured.toggle() } },
                    FTMenuItem("평점과 리뷰", symbol: "text.bubble", on: showRating) { withAnimation(.easeOut(duration: 0.18)) { showRating.toggle() } }]
        if !wide, !list.isEmpty { menu.insert(FTMenuItem("손님 화면 미리보기", symbol: "iphone") { preview = true }, at: 0) }
        if dirty { menu.append(FTMenuItem("되돌리기", symbol: "arrow.uturn.backward", separated: true) { withAnimation(.ftSpring) { list = saved ?? [] } }) }
        return [.more(menu)]
    }

    @ViewBuilder private var ranks: some View {
        ScrollViewReader { reader in
            Group {
                if saved == nil, let error { FTErrorView(message: error) { Task { await load() } }.frame(maxHeight: .infinity) }
                else if saved == nil { ScrollView { VStack(spacing: 0) { ForEach(0..<7, id: \.self) { _ in AdRowSkeleton() } }.modifier(AdPanel()).padding(FT.gutter) }.scrollDisabled(true) }
                else if list.isEmpty { FTEmpty("순서를 정할 사회자가 없어요", "승인된 사회자가 생기면 여기에 나와요").frame(maxWidth: .infinity, maxHeight: .infinity) }
                else { rows }
            }
            .adTopBar {
                VStack(spacing: 8) {
                    AdSearchBar("사회자 이름", $query)
                    HStack(spacing: 8) {
                        Text("\(list.count.comma)명").ft(14, .semibold, .ftSub)
                        if dirty { AdTag("아직 저장하지 않았어요", .orange).transition(.opacity) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 22).padding(.horizontal, FT.gutter + 6)
                }
                .padding(.top, 2).padding(.bottom, 6).animation(.easeOut(duration: 0.18), value: dirty)
            }
            .adBottomBar { bottom }
            .onChange(of: query) { _, q in
                mark = q.isEmpty ? nil : list.first { $0.name.contains(q) }?.id
                if let mark { withAnimation(.ftSlide()) { reader.scrollTo(mark, anchor: .center) } }
            }
        }
    }

    private var rows: some View {
        List {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                row(p, i)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8))
                    .listRowSeparator(.hidden)
                    .listRowBackground(mark == p.id ? Color.ftBlueSoft : .white)
            }
            .onMove { from, to in
                guard let first = from.first else { return }
                FTHaptic.tap()
                mark = list[first].id
                list.move(fromOffsets: from, toOffset: to)
            }
        }
        .environment(\.editMode, .constant(.active))
        .listStyle(.insetGrouped).scrollContentBackground(.hidden).contentMargins(.top, 6, for: .scrollContent)
        // 오른쪽 막대 자리에 닿으면 시스템이 여백을 잘못 재 모서리가 잘린다 → 1만큼 떼어 둔다
        .contentMargins(.horizontal, FT.gutter, for: .scrollContent).padding(.trailing, 1)
        .scrollDismissesKeyboard(.immediately)
        .ftRefresh { if !dirty { await load() } }
    }

    private func row(_ p: Pro, _ i: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(i + 1)").ft(i < 3 ? 18 : 15, .bold, i < 3 ? .ftBlue : .ftSub).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.7).frame(width: 30)
            FTAvatar(p.photo, seed: p.name, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(p.name).ft(16, .semibold, .ftInk).lineLimit(1)
                    if showFeatured, p.featured { AdTag("추천", .blue) }
                }
                if showRating { Text("평점 \(String(format: "%.1f", p.rating)) · 리뷰 \(p.reviews.comma)").ft(13, .medium, .ftSub).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 64).contentShape(Rectangle())
        .onTapGesture { FTHaptic.select(); withAnimation(.ftSnappy) { mark = mark == p.id ? nil : p.id } }
        .contextMenu {
            Button("한 칸 위로", systemImage: "arrow.up") { move(p.id, to: i - 1) }.disabled(i == 0)
            Button("한 칸 아래로", systemImage: "arrow.down") { move(p.id, to: i + 1) }.disabled(i == list.count - 1)
            Divider()
            jumps(p.id, i)
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(mark == p.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "한 칸 위로") { move(p.id, to: i - 1) }
        .accessibilityAction(named: "한 칸 아래로") { move(p.id, to: i + 1) }
    }
    @ViewBuilder private func jumps(_ id: String, _ i: Int) -> some View {
        Button("맨 위로 올리기", systemImage: "arrow.up.to.line") { move(id, to: 0) }.disabled(i == 0)
        Button("10위로 올리기", systemImage: "10.circle") { move(id, to: 9) }.disabled(i < 10)
        Button("맨 아래로 내리기", systemImage: "arrow.down.to.line") { move(id, to: list.count - 1) }.disabled(i == list.count - 1)
    }

    /// 고른 사회자 옮기기 · 저장
    @ViewBuilder private var bottom: some View {
        if saved != nil, !list.isEmpty {
            VStack(spacing: 10) {
                if let mark, let i = list.firstIndex(where: { $0.id == mark }) {
                    HStack(spacing: 2) {
                        Text("\(i + 1)위 \(list[i].name)").ft(15, .bold, .ftInk).lineLimit(1).monospacedDigit().contentTransition(.numericText()).padding(.leading, 16)
                        Spacer(minLength: 6)
                        step("한 칸 위로", "chevron.up", i > 0) { move(mark, to: i - 1) }
                        step("한 칸 아래로", "chevron.down", i < list.count - 1) { move(mark, to: i + 1) }
                        Menu { jumps(mark, i) } label: { Text("한 번에").ft(15, .semibold, .ftBlueDeep).padding(.horizontal, 14).frame(height: 44).contentShape(Rectangle()) }
                    }
                    .frame(height: 48).ftGlass(Capsule(), interactive: true)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if dirty { FTButton("순서 저장", loading: busy) { Task { await save() } }.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .padding(.horizontal, FT.gutter).padding(.bottom, 8)
            .animation(.ftSpring, value: mark == nil).animation(.ftSpring, value: dirty)
        }
    }
    private func step(_ name: String, _ symbol: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftInk2).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(FTPress()).disabled(!on).opacity(on ? 1 : 0.3).accessibilityLabel(name)
    }

    /// 손님이 보는 사회자 목록(추천순) 앞 여덟 명
    private var guest: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("사회자").ft(22, .bold, .ftInk)
            Text("추천순").ft(14, AdLook.desk ? .regular : .medium, AdLook.desk ? Color(ft: 0x8B95A1) : .ftSub).padding(.top, 4).padding(.bottom, 10)
            ForEach(list.prefix(8)) { p in
                HStack(alignment: .top, spacing: 14) {
                    Color.ftFill.frame(width: 84, height: 104).overlay { if let photo = p.photo { FTImage(photo, side: 104, anchor: UnitPoint(x: 0.5, y: 0.2)) } }.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.name).ft(17, .bold, .ftInk).lineLimit(1)
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 12)).foregroundStyle(Color(ft: 0xFFB800)).accessibilityHidden(true)
                            Text(String(format: "%.1f", p.rating)).ft(14, .medium, .ftInk3)
                            Text("(\(p.reviews.comma))").ft(14, .medium, .ftSub)
                        }
                    }
                    .padding(.top, 6)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12).transition(.opacity)
            }
        }
        .animation(.ftSpring, value: list)
    }

    // MARK: 맥 — [찾기 | 순위 줄 | 손님 화면 미리보기]

    private var desk: some View {
        AdDeskSplit(title: "사회자 랭킹", rail: "찾기", count: (list.count, "명"), items: [
            dirty ? FTBarItem("undo", .text("되돌리기"), "되돌리기", enabled: !busy) { withAnimation(DA.ease) { list = saved ?? [] } } : nil,
            FTBarItem("save", .text("순서 저장"), "순서 저장", enabled: dirty && !busy, strong: true) { Task { await save() } },
        ].compactMap { $0 }, jump: seek, onBack: {
            guard dirty else { return true }
            Task { if await MbText.leave() { nav.pop() } }
            return false
        }) {
            MbRankRail(list: list, query: $query, mark: mark, rating: $showRating, featured: $showFeatured) { id, to in move(id, to: to) }
        } content: {
            MbRankFrame { deskList } side: {
                if !list.isEmpty { DAPhone("손님 화면 미리보기", height: 548) { guest.padding(.horizontal, 20).padding(.vertical, 26) } }
            }
        }
        .onChange(of: query) { _, q in
            mark = q.isEmpty ? nil : list.first { $0.name.contains(q) }?.id
            seek = mark
        }
    }
    @ViewBuilder private var deskList: some View {
        if saved == nil, let error { FTErrorView(message: error) { Task { await load() } }.frame(maxWidth: .infinity, minHeight: 300) }
        else if saved == nil { VStack(spacing: 8) { ForEach(0..<7, id: \.self) { _ in FTSkeleton(nil, 60, radius: 14) } } }
        else if list.isEmpty { FTEmpty("순서를 정할 사회자가 없어요", "승인된 사회자가 생기면 여기에 나와요").frame(maxWidth: .infinity, minHeight: 300) }
        else {
            if dirty { AdTag("아직 저장하지 않았어요", .orange).frame(minHeight: 36, alignment: .leading).transition(.opacity) }
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                    let mine = hand.id == p.id
                    deskRow(p, i)
                        .offset(y: mine ? hand.y : hand.shift(i))
                        .animation(mine ? nil : .spring(response: 0.28, dampingFraction: 0.86), value: hand.to)
                        .zIndex(mine ? 1 : 0)
                        .id(p.id)
                }
            }
            .background { MbScrollFinder { hand.scroll = $0 } }
        }
    }
    private func deskRow(_ p: Pro, _ i: Int) -> some View {
        MbRankRow(on: mark == p.id, held: hand.id == p.id, first: i == 0) {
            MbGrip()
            Text("\(i + 1)").ft(15, .semibold, i < 3 ? .ftBlue : DA.mute).monospacedDigit().contentTransition(.numericText()).frame(width: 28)
            DAWho(p.name, showRating ? "평점 \(String(format: "%.1f", p.rating)) · 리뷰 \(p.reviews.comma)" : nil, photo: p.photo)
                .layoutPriority(1)
            if showFeatured, p.featured { AdTag("추천", .blue).small() }
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                DAIcon("arrow-up-2", "\(p.name) 한 칸 위로", size: 16, enabled: i > 0) { move(p.id, to: i - 1) }
                DAIcon("arrow-down-2", "\(p.name) 한 칸 아래로", size: 16, enabled: i < list.count - 1) { move(p.id, to: i + 1) }
            }
        }
        .onTapGesture { withAnimation(.easeOut(duration: 0.16)) { mark = mark == p.id ? nil : p.id } }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if i == 0 { hand.row = $0 } }
        .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { g in
                guard !busy else { return }
                if hand.id == nil { hand.start(p.id, i, count: list.count) }
                if hand.id == p.id { hand.drag(g.translation.height, at: g.location.y) }
            }
            .onEnded { _ in drop(p.id) })
    }
    /// 놓은 자리로 — 줄이 손에서 미끄러져 들어간다
    private func drop(_ id: String) {
        guard hand.id == id, let from = list.firstIndex(where: { $0.id == id }) else { return hand.stop() }
        let to = min(max(0, hand.to), list.count - 1)
        withAnimation(.ftSpring) {
            if from != to { mark = id; list.insert(list.remove(at: from), at: to) }
            hand.stop()
        }
    }

    // MARK: 일

    private func move(_ id: String, to: Int) {
        guard let from = list.firstIndex(where: { $0.id == id }), list.indices.contains(to), from != to else { return }
        FTHaptic.tap()
        withAnimation(.ftSpring) { mark = id; list.insert(list.remove(at: from), at: to) }
    }
    private func load() async {
        do {
            let got = try await AdAPI.get("/pro-ranking").data.arr.compactMap(Pro.init)
            // 받는 사이 옮긴 순서는 지킨다
            if !dirty { withAnimation(.easeOut(duration: 0.2)) { list = got } }
            saved = got; error = nil
        } catch { if let text = MbText.fail(error, "순서를 불러오지 못했어요") { self.error = text } }
    }
    private func save() async {
        guard dirty, !busy else { return }
        busy = true
        defer { busy = false }
        let sent = list
        do {
            _ = try await AdAPI.patch("/pro-ranking", ["orderedIds": sent.map(\.id)])
            saved = sent
            FTHaptic.success()
            FTToast.show("순서를 저장했어요")
        } catch { MbText.toast(error, "저장하지 못했어요") }
    }
}

/// 왼쪽 — 찾기 · 고른 사회자 옮기기 · 줄에 보일 것(맥)
private struct MbRankRail: View {
    let list: [MbRankingPage.Pro]
    @Binding var query: String
    let mark: String?
    @Binding var rating: Bool
    @Binding var featured: Bool
    let move: (String, Int) -> Void
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if look == .rail {
            DAGroup("찾기") { DASearch("사회자 이름", $query) }
            if let mark, let i = list.firstIndex(where: { $0.id == mark }) {
                DAGroup(list[i].name, help: "고른 사회자를 한 번에 옮겨요.") {
                    VStack(spacing: 6) {
                        DAWide("맨 위로 올리기") { move(mark, 0) }.disabled(i == 0).opacity(i == 0 ? 0.5 : 1)
                        DAWide("10위로 올리기") { move(mark, 9) }.disabled(i < 10).opacity(i < 10 ? 0.5 : 1)
                        DAWide("맨 아래로 내리기") { move(mark, list.count - 1) }.disabled(i == list.count - 1).opacity(i == list.count - 1 ? 0.5 : 1)
                    }
                }
            }
            DAGroup("줄에 보일 것") {
                VStack(alignment: .leading, spacing: 0) { DACheckRow(title: "추천 표시", on: featured) { featured.toggle() }; DACheckRow(title: "평점과 리뷰", on: rating) { rating.toggle() } }.padding(.top, -3)
            }
        } else if !query.isEmpty { DASetChip("‘\(query)’") { query = "" } }
    }
}
/// 넓으면 [줄 | 휴대폰 304], 좁으면 위아래
private struct MbRankFrame<A: View, B: View>: View {
    @Environment(\.daWidth) private var width
    @ViewBuilder let a: () -> A
    @ViewBuilder let side: () -> B
    var body: some View {
        if width > 860 { HStack(alignment: .top, spacing: 34) { VStack(alignment: .leading, spacing: 0, content: a).frame(maxWidth: .infinity, alignment: .leading); side().frame(width: 304) } }
        else { VStack(alignment: .leading, spacing: 34) { VStack(alignment: .leading, spacing: 0, content: a); side().frame(maxWidth: .infinity) } }
    }
}
private struct MbRankRow<Content: View>: View {
    let on: Bool
    let held: Bool
    let first: Bool
    @ViewBuilder let content: () -> Content
    @State private var hover = false
    var body: some View {
        HStack(spacing: 12, content: content).padding(.leading, 4).padding(.trailing, 6).frame(minHeight: 62)
            .background(on ? Color(ft: 0xF4F4F7) : hover || held ? Color(ft: 0xFAFAFB) : .white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(held ? 0.12 : 0), radius: 14, y: 6)
            .overlay(alignment: .top) { if !first, !held { Rectangle().fill(DA.hair).frame(height: 1).padding(.horizontal, 8) } }
            .contentShape(Rectangle()).onHover { hover = $0 }
    }
}
/// 끄는 손잡이 — 점 여섯
private struct MbGrip: View {
    var body: some View {
        Canvas { c, size in
            for x in 0..<2 { for y in 0..<3 { c.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 4.5 + CGFloat(x) * 6, y: size.height / 2 - 7.5 + CGFloat(y) * 6, width: 3, height: 3)), with: .color(DA.off)) } }
        }
        .frame(width: 18, height: 18).accessibilityHidden(true)
    }
}

/// 끌고 있는 줄 — 손을 따라 움직이고, 지나는 줄은 비켜 주고, 위아래 끝에 가면 목록이 따라 흐른다(맥)
@MainActor @Observable
private final class MbRankHand {
    private(set) var id: String?
    private(set) var y: CGFloat = 0
    private(set) var to = 0
    @ObservationIgnored var row: CGFloat = 62
    @ObservationIgnored weak var scroll: UIScrollView?
    @ObservationIgnored private var from = 0
    @ObservationIgnored private var count = 0
    @ObservationIgnored private var moved: CGFloat = 0
    @ObservationIgnored private var flowed: CGFloat = 0
    @ObservationIgnored private var at: CGFloat = 0
    @ObservationIgnored private var flow: Task<Void, Never>?

    func start(_ id: String, _ from: Int, count: Int) {
        self.id = id; self.from = from; to = from; self.count = count; moved = 0; flowed = 0; y = 0
        flow = Task { [weak self] in
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(16)); guard let self, self.id != nil else { return }; self.pull() }
        }
    }
    func drag(_ dy: CGFloat, at: CGFloat) { moved = dy; self.at = at; place() }
    func stop() { flow?.cancel(); flow = nil; id = nil; y = 0; to = 0 }
    /// 끌던 줄이 지나간 줄은 한 칸 비킨다
    func shift(_ i: Int) -> CGFloat {
        guard id != nil else { return 0 }
        return i > from && i <= to ? -row : i < from && i >= to ? row : 0
    }
    private func place() {
        y = moved + flowed
        let next = min(max(0, from + Int((y / max(1, row)).rounded())), max(0, count - 1))
        if next != to { to = next }
    }
    private func pull() {
        guard let s = scroll else { return }
        let f = s.convert(s.bounds, to: nil), edge: CGFloat = 56
        let v = at < f.minY + edge ? -(f.minY + edge - at) / 5 : at > f.maxY - edge ? (at - f.maxY + edge) / 5 : 0
        guard v != 0 else { return }
        let old = s.contentOffset.y, next = min(max(-s.adjustedContentInset.top, old + min(14, max(-14, v))), max(-s.adjustedContentInset.top, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height))
        guard next != old else { return }
        s.contentOffset.y = next
        flowed += next - old
        place()
    }
}
/// 이 뷰를 담은 스크롤 칸을 찾아 준다
private struct MbScrollFinder: UIViewRepresentable {
    let found: (UIScrollView) -> Void
    func makeUIView(context: Context) -> Finder { Finder() }
    func updateUIView(_ v: Finder, context: Context) { v.found = found }
    final class Finder: UIView {
        var found: ((UIScrollView) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            var up = superview
            while let v = up, !(v is UIScrollView) { up = v.superview }
            if window != nil, let s = up as? UIScrollView { found?(s) }
        }
    }
}
