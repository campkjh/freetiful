import SwiftUI

/// 고객 매칭(탭 뿌리) — 웹 (main)/inquiries. 보낸 문의를 행사별로 묶고 사회자마다 진행 상태를 보여 준다
struct MatchScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var store = MatchStore()
    @State private var pane = MatchPane()
    @State private var canceling: MatchCard?
    @State private var scrolled = false
    /// 처음 들어온 순간에만 칸마다 차례로 들어온다
    @State private var entering = true
    private static let all = MatchStore.all
    private var filter: String { store.filter }

    var body: some View {
        let every = store.visible
        let shown = filter == Self.all ? every : every.filter { $0.cards.contains { $0.status.rawValue == filter } }
        ScrollView {
            LazyVStack(spacing: 0) { content(every, shown) }.padding(.bottom, 28)
        }
        .refreshable { await store.load(force: true, loud: true) }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, next in scrolled = next }
        .safeAreaInset(edge: .top, spacing: 0) {
            MatchHead(scrolled: scrolled) {
                MatchTitleMenu(items: items(every), selection: $store.filter).matchEnter(x: 0, y: 14, on: entering)
            } trailing: {
                if !(screen?.barInRail ?? false) { MatchHeadButton(icon: "ic-HeaderSearch", label: "사회자 검색") { nav.push("/search") } }
            }
        }
        .background(Color.white.ignoresSafeArea())
        .ftSheet(item: $canceling) { card in cancelSheet(card) }
        .ftBar(style: .hidden, items: [.search { nav.push("/search") }])
        .matchAside(pane) { MatchSummary(store: store) }
        // 보는 동안 사회자가 답하면 저절로 바뀐다
        .matchRefresh { force in await store.load(force: force) }
        .task(id: store.loaded) {
            guard store.loaded else { return }
            try? await Task.sleep(for: .seconds(1.2))
            entering = false
        }
    }

    private func items(_ list: [MatchRequest]) -> [MatchTitleMenu<String>.Item] {
        let cards = list.flatMap(\.cards)
        return [.init(id: Self.all, label: "전체", title: "매칭", icon: "icon-toss-list", count: cards.count)]
            + MatchStatus.allCases.map { s in .init(id: s.rawValue, label: s.rawValue, title: s.rawValue, icon: s.icon, count: cards.filter { $0.status == s }.count) }
    }

    @ViewBuilder
    private func content(_ every: [MatchRequest], _ shown: [MatchRequest]) -> some View {
        if !store.loaded {
            if let error = store.error {
                FTErrorView(message: error) { Task { await store.load(force: true, loud: true) } }.frame(minHeight: 420)
            } else { MatchSkeleton() }
        } else if every.isEmpty {
            if store.loadingMore { MatchSkeleton() } else { MatchEmpty() }
        } else if shown.isEmpty {
            Text("\(filter) 상태인 문의가 없어요").ft(14, .regular, .ftHint).padding(.vertical, 96).transition(.opacity)
        } else {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                // 거르면 사회자 줄만 추린다 — '몇 명에게 문의' · 진행 문구는 그 행사 전체 기준(한 명만 거절했는데 '모두 어려워요'가 되지 않게)
                MatchSection(request: item, cards: filter == Self.all ? item.cards : item.cards.filter { $0.status.rawValue == filter }, opening: store.opening, open: pane.path, last: i == shown.count - 1 && !store.hasMore, onProfile: profile, onChat: chat, onCancel: { canceling = $0 })
                    .matchEnter(0.12 + Double(min(i, 5)) * 0.06, on: entering)
                    .transition(.opacity)
            }
            if store.hasMore {
                ProgressView().tint(.ftMute).frame(maxWidth: .infinity).frame(height: 48).opacity(store.loadingMore ? 1 : 0)
                    .onAppear { Task { await store.more() } }
                    .id("more-\(store.requests.count)")
            }
        }
    }

    /// 사진 · 이름 — 요청중이거나 아직 방이 없으면 사회자 상세, 방이 있으면 그 대화
    private func profile(_ card: MatchCard) {
        FTHaptic.tap()
        if card.status == .pending || card.roomId == nil, let id = card.proId {
            nav.push("/pros/\(id)", zoom: "match-\(card.id)", seed: FTPro.feed.value?.first { $0.id == id })
        } else if let room = card.roomId { nav.push("/chat/\(room)") }
    }
    private func chat(_ card: MatchCard) {
        FTHaptic.tap()
        Task { if let room = await store.room(for: card) { nav.push("/chat/\(room)") } }
    }

    private func cancelSheet(_ card: MatchCard) -> some View {
        FTSheet("\(card.name) 사회자에게 보낸\n요청을 취소할까요?", desc: "취소하면 사회자의 새 요청 목록에서 빠져요.", footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary) { canceling = nil }
                FTButton("요청 취소") {
                    canceling = nil
                    Task { await store.cancel(card) }
                }
            }
        })
    }
}

// MARK: - 행사 한 칸

private struct MatchSection: View {
    let request: MatchRequest
    let cards: [MatchCard]
    let opening: String?
    /// 두 칸에서 오른쪽에 열려 있는 주소
    let open: String?
    let last: Bool
    let onProfile: (MatchCard) -> Void
    let onChat: (MatchCard) -> Void
    let onCancel: (MatchCard) -> Void
    @Environment(\.ftNav) private var nav

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hero = request.hero { heroView(hero).padding(.bottom, 12) }
            Text(request.title).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1)
            HStack(spacing: 0) {
                Text("\(request.created) 신청 · ")
                Text("\(request.cards.count)").contentTransition(.numericText())
                Text("명에게 문의")
            }
            .ft(14, .regular, .ftHint)
            .accessibilityElement(children: .combine)
            .padding(.top, 5)
            MatchLine(icon: "ic-PinLocation", text: request.place).padding(.top, 10)
            if !request.tags.isEmpty { MatchTags(tags: request.tags).padding(.top, 8) }
            VStack(spacing: 0) {
                ForEach(cards) { card in
                    MatchProRow(card: card, busy: opening == card.id, on: isOpen(card), last: card.id == cards.last?.id,
                                onProfile: { onProfile(card) }, onChat: { onChat(card) }, onCancel: { onCancel(card) })
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            .background(Color.ftFillSoft)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 14)
        }
        .padding(.horizontal, FT.gutter)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(Color.ftFill).frame(height: 1) } }
    }

    private func isOpen(_ card: MatchCard) -> Bool {
        guard let open else { return false }
        return card.roomId.map { open == "/chat/\($0)" } ?? false || card.status == .pending && card.proId.map { open == "/pros/\($0)" } ?? false
    }

    private func heroView(_ hero: MatchRequest.Hero) -> some View {
        VStack(spacing: 0) {
            if !hero.deck.isEmpty { MatchDeck(cards: hero.deck).padding(.bottom, 8) }
            MatchRolling(lines: hero.lines)
            Text(hero.sub).ft(14, .regular, .ftHint).multilineTextAlignment(.center).padding(.top, 3)
            if hero.allDeclined { MatchQuickButton(height: 42, radius: 11, side: 18).padding(.top, 12) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// '프리티풀 퀵매칭' — 연파랑 면 · 파랑 굵은 글자
struct MatchQuickButton: View {
    var height: CGFloat = 46
    var radius: CGFloat = 12
    var side: CGFloat = 20
    @Environment(\.ftNav) private var nav
    var body: some View {
        Button { FTHaptic.tap(); nav.push("/quick-match") } label: {
            Text("프리티풀 퀵매칭").ft(16, .bold, .ftBlue, ls: -0.3).padding(.horizontal, side).frame(height: height)
                .ftButtonGlass(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(FTPress())
    }
}

/// 문의한 사회자 한 줄 — 사진 · 이름 · 상태 | 요청 취소 · 채팅
private struct MatchProRow: View {
    let card: MatchCard
    let busy: Bool
    var on = false
    let last: Bool
    let onProfile: () -> Void
    let onChat: () -> Void
    let onCancel: () -> Void

    private var cancelable: Bool { card.status == .pending && card.deliveryId != nil }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onProfile) {
                HStack(spacing: 10) {
                    FTAvatar(card.image, seed: card.name, size: 36).ftZoomSource("match-\(card.id)", radius: 18)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(card.name).ft(15, .bold, .ftInk2).lineLimit(1)
                            MatchBadge(text: card.status.rawValue, fg: card.status.fg, bg: card.status.bg)
                        }
                        if let reason = card.reason { Text("거절 사유 · \(reason)").ft(14, .regular, .ftInk, lh: 1.45).lineLimit(2).multilineTextAlignment(.leading) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12).padding(.leading, 14).padding(.trailing, 8)
                .frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(FTRowPress(color: .ftFill))
            .accessibilityLabel("\(card.name) 사회자 · \(card.status.rawValue)\(card.reason.map { " · 거절 사유 \($0)" } ?? "")")
            if cancelable {
                Button { FTHaptic.tap(); onCancel() } label: {
                    Text("요청 취소").ft(13.5, .semibold, .ftSub).padding(.horizontal, 12).frame(height: 36).ftButtonGlass(.white, in: Capsule())
                }
                .buttonStyle(FTPress(scale: 0.95))
                .padding(.trailing, 8)
            }
            if card.status != .declined {
                Button(action: onChat) {
                    ZStack {
                        if busy { ProgressView().controlSize(.small).tint(.ftBlue) } else { FTIcon("ic-ChatBubble", 20, .ftBlue) }
                    }
                    .frame(width: 40, height: 40).ftButtonGlass(.white, in: Circle())
                }
                .buttonStyle(FTPress(scale: 0.9))
                .disabled(busy)
                .padding(.trailing, 12)
                .accessibilityLabel("\(card.name) 사회자와 채팅")
            }
        }
        .background(on ? Color(ft: 0xEAF3FF) : .ftFillSoft)
        .animation(.easeOut(duration: 0.18), value: on)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(.white).frame(height: 1) } }
        .contentShape(Rectangle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu {
            Button { onProfile() } label: { Label(card.status == .pending || card.roomId == nil ? "프로필 보기" : "대화 열기", systemImage: card.status == .pending || card.roomId == nil ? "person" : "bubble") }
            if card.status != .declined, card.status == .pending || card.roomId == nil { Button { onChat() } label: { Label("채팅", systemImage: "bubble") } }
            if cancelable { Button(role: .destructive) { onCancel() } label: { Label("요청 취소", systemImage: "xmark") } }
        }
    }
}

// MARK: - 처음 · 빈 화면

private struct MatchSkeleton: View {
    var body: some View {
        VStack(spacing: 28) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    FTSkeleton(92, 16, radius: 4)
                    FTSkeleton(150, 14, radius: 4)
                    FTSkeleton(nil, 16, radius: 4).padding(.trailing, 90)
                    FTSkeleton(nil, 60, radius: 16)
                }
            }
        }
        .padding(.horizontal, FT.gutter)
        .padding(.top, 24)
    }
}

/// 보낸 문의가 없을 때 — 인기 사회자 카드 덱 + 퀵매칭 권유(화면 가운데쯤)
private struct MatchEmpty: View {
    @State private var deck: [MatchDeck.Card] = []
    var body: some View {
        VStack(spacing: 0) {
            // 사진이 오기 전후로 글이 튀지 않게 자리는 미리
            ZStack { if !deck.isEmpty { MatchDeck(cards: deck).transition(.opacity) } }.frame(height: 118)
            Text("프리티풀 퀵매칭을 사용해보세요").ft(19, .bold, .ftInk, ls: -0.4).padding(.top, 20).ftRise(0.12)
            Text("조건만 고르면 딱 맞는 사회자를 바로 찾아 드려요").ft(15, .regular, .ftHint, lh: 1.6).multilineTextAlignment(.center).padding(.top, 5).ftRise(0.2)
            MatchQuickButton().padding(.top, 20).ftRise(0.28)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical) { h, _ in max(420, h - 180) }
        .task {
            if deck.isEmpty, let list = FTPro.feed.value { set(list) }
            await FTPro.feed.load(fresh: 600)
            if deck.isEmpty { withAnimation(.easeOut(duration: 0.3)) { set(FTPro.feed.value ?? []) } }
        }
    }
    private func set(_ list: [FTPro]) {
        deck = list.filter { !$0.avatar.isEmpty }.prefix(7).map { .init(id: $0.id, name: $0.name, image: $0.avatar) }
    }
}
