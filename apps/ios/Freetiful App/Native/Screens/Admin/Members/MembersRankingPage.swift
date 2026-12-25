import SwiftUI

/// 사회자 랭킹 — 오른쪽 손잡이를 끌어 순서를 바꾼다. 저장하면 사회자 목록(추천순)에 이 순서가 나온다
struct MbRankingPage: View {
    private struct Pro: Identifiable, Equatable {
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

    private var dirty: Bool { saved.map { $0.map(\.id) != list.map(\.id) } ?? false }

    var body: some View {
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
                else if saved == nil { VStack(spacing: 0) { ForEach(0..<7, id: \.self) { _ in AdRowSkeleton() } }.modifier(AdPanel()).padding(FT.gutter).frame(maxHeight: .infinity, alignment: .top) }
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
        .refreshable { if !dirty { await load() } }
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
            Text("추천순").ft(14, .medium, .ftSub).padding(.top, 4).padding(.bottom, 10)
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
