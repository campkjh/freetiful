import Observation
import SwiftUI
import UIKit

enum ChatFilter: String, CaseIterable, Identifiable {
    case all = "전체", read = "읽음", unread = "안 읽음", hidden = "숨김", archived = "보관"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .all: "icon-toss-list"; case .read: "icon-toss-check-circle"; case .unread: "icon-toss-chat"; case .hidden: "icon-toss-eye-off"; case .archived: "icon-toss-folder"
        }
    }
    func title(pro: Bool) -> String {
        switch self {
        case .all: pro ? "고객 문의" : "채팅"; case .read: "읽은 대화"; case .unread: "안 읽은 대화"; case .hidden: "숨긴 대화"; case .archived: "보관한 대화"
        }
    }
    @MainActor
    func keeps(_ r: ChatRoom, _ flags: ChatFlags) -> Bool {
        if self == .hidden { return flags.hidden.contains(r.id) }
        if flags.hidden.contains(r.id) { return false }
        if self == .archived { return flags.archived.contains(r.id) }
        if flags.archived.contains(r.id) { return false }
        switch self { case .read: return r.unread == 0; case .unread: return r.unread > 0; default: return true }
    }
}

/// 대화 내용 검색 — 치기를 0.25초 멈추면 서버에서 찾는다
@MainActor
@Observable
final class ChatSearch {
    struct Hit: Equatable { let messageId: String; let snippet: String; let count: Int }
    var text = "" { didSet { if text != oldValue { changed() } } }
    private(set) var hits: [String: Hit] = [:]
    private(set) var busy = false
    @ObservationIgnored private var task: Task<Void, Never>?
    var term: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func changed() {
        task?.cancel()
        let q = term
        guard !q.isEmpty else { hits = [:]; busy = false; return }
        busy = true
        task = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let j = try? await FTAPI.get("/chat/search", ["q": q], fresh: true)
            guard !Task.isCancelled, q == term else { return }
            if let j {
                hits = Dictionary(j.rows.compactMap { r in r.roomId.text.map { ($0, Hit(messageId: r.messageId.str, snippet: r.snippet.str, count: r["count"].int)) } }, uniquingKeysWith: { a, _ in a })
            }
            busy = false
        }
    }
}

/// 채팅 탭 — 웹 (main)/chat. 제목 '채팅 ⌄' 로 읽음 · 안 읽음을 고르고, 돋보기로 이름과 대화 내용을 찾는다
struct ChatListScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @Environment(\.scenePhase) private var phase
    @State private var store = ChatStore.shared
    @State private var office = ChatOffice.shared
    @State private var filter = ChatFilter.all
    @State private var searching = false
    @State private var search = ChatSearch()
    @State private var peek: ChatRoom?
    @State private var deleting: ChatRoom?
    @State private var slow = false
    @State private var scrolled = false
    @State private var entrance = ChatEntrance()
    @FocusState private var typing: Bool

    private var wide: Bool { FTLayout.shared.isWide }
    private var isPro: Bool { FTSession.shared.user?.isPro ?? false }
    private var loggedIn: Bool { FTSession.shared.isLoggedIn }

    private var rooms: [ChatRoom] {
        let q = search.term, flags = store.flags
        let list = store.rooms.filter { r in
            guard filter.keeps(r, flags) else { return false }
            guard !q.isEmpty else { return true }
            return r.name.localizedCaseInsensitiveContains(q) || (r.last?.preview.localizedCaseInsensitiveContains(q) ?? false) || search.hits[r.id] != nil
        }
        return list.enumerated().sorted { a, b in
            let x = (flags.pinned.contains(a.element.id), a.element.unread > 0), y = (flags.pinned.contains(b.element.id), b.element.unread > 0)
            if x.0 != y.0 { return x.0 }
            if x.1 != y.1 { return x.1 }
            return a.offset < b.offset
        }.map(\.element)
    }

    var body: some View {
        let chips = office.items(chatUnread: store.rooms.reduce(0) { $0 + $1.unread })
        Group {
            if office.section != .chat, office.isMember {
                ChatOfficePane(section: office.section, query: office.query)
            } else {
                // 위아래로 쌓는다 — 목록 위에 얹으면(safeAreaInset) 결과가 바뀔 때 검색칸이 새로 붙어 키보드가 닫힌다
                VStack(spacing: 0) {
                    header(chips).zIndex(1)
                    content.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(Color.white.ignoresSafeArea())
        .onAppear { entrance.begin(); dressEmpty() }
        .onChange(of: wide) { dressEmpty() }
        .onChange(of: store.openId) { dressEmpty() }
        .ftSheet(item: $peek) { ChatPeekSheet(room: $0) }
        .ftSheet(item: $deleting) { ChatDeleteSheet(room: $0) }
        .ftBar(style: .hidden, items: wide || office.section != .chat ? [] : [searchItem])
        .task(id: screen?.isVisible) { await live() }
        .onChange(of: phase) { _, next in if next == .active { Task { await store.loadRooms(); await office.refresh() } } }
        .onChange(of: screen?.isVisible) { _, next in entrance.moved(visible: next == true) }
    }

    /// 두 칸의 오른쪽이 비면 채팅의 빈 모습으로(칸이 바뀐 다음에)
    private func dressEmpty() { DispatchQueue.main.async { ChatSplitEmpty.dress(nav.host) } }

    /// 보이는 동안 — 실시간이 끊겨 있어도 15초마다 한 번은 새로
    private func live() async {
        guard screen?.isVisible != false, loggedIn else { return }
        if store.rooms.isEmpty, !store.loaded {
            Task { try? await Task.sleep(for: .seconds(8)); if !store.loaded, store.rooms.isEmpty { withAnimation { slow = true } } }
        }
        Task { await office.refresh() }
        await store.loadRooms()
        var tick = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, phase == .active else { continue }
            await store.loadRooms(force: true)
            tick += 1
            if tick % 3 == 0 { await office.refreshUnread() }
        }
    }

    // MARK: 머리

    private var searchItem: FTBarItem {
        FTBarItem("search", searching ? .symbol("xmark") : .icon("ic-HeaderSearch"), searching ? "검색 닫기" : "검색") { toggleSearch() }
    }
    private func toggleSearch() {
        withAnimation(.ftOut(searching ? 0.28 : 0.42)) {
            searching.toggle()
            if !searching { search.text = ""; typing = false }
        }
        if searching { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { typing = true } }
    }

    private func header(_ chips: [ChatOffice.Item]) -> some View {
        VStack(spacing: 0) {
            if !chips.isEmpty { ChatSectionChips(items: chips, selection: Binding { office.section } set: { office.pick($0) }).padding(.top, 8).padding(.bottom, 2) }
            HStack(spacing: 0) {
                ChatFilterMenu(filter: $filter, isPro: isPro, rooms: store.rooms, flags: store.flags)
                    .offset(y: entrance.shown ? 0 : 14).opacity(entrance.shown ? 1 : 0).animation(entrance.shown ? .ftOut(0.5) : nil, value: entrance.shown)
                Spacer(minLength: 8)
                if !wide, !(screen?.barInRail ?? false) {
                    Button { FTHaptic.tap(); toggleSearch() } label: {
                        FTIcon(searching ? "ic-HeaderClose" : "ic-HeaderSearch", 26).contentTransition(.opacity).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.9))
                    .accessibilityLabel(searching ? "검색 닫기" : "검색")
                    .padding(.trailing, 6)
                }
            }
            .padding(.leading, FT.gutter)
            .frame(height: 56)
            .padding(.top, chips.isEmpty ? 8 : 0)
            if searching || wide {
                FTSearchField("이름 또는 대화 내용 검색", text: $search.text) { ftHideKeyboard() }
                    .focused($typing)
                    .padding(.horizontal, FT.gutter).padding(.bottom, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(Color.white.ignoresSafeArea(edges: [.top, .horizontal]))
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 24).offset(y: 24).allowsHitTesting(false).opacity(scrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: scrolled)
        }
    }

    // MARK: 목록

    @ViewBuilder
    private var content: some View {
        let list = rooms
        if !loggedIn {
            centered { ChatEmptyList(title: "로그인 후 채팅을 시작하세요", button: "사회자 찾아보기") { nav.push("/pros") } }
        } else if store.rooms.isEmpty, !store.loaded {
            if slow || store.failed {
                centered { VStack(spacing: 16) {
                    Text("채팅방을 불러오지 못했어요").ft(15, .bold, Color(ft: 0x2B313D))
                    FTPill(title: "다시 시도", fg: .white, bg: .ftBlue, height: 44) { slow = false; Task { await store.loadRooms(force: true) } }
                } }
            } else { ChatListSkeleton() }
        } else if list.isEmpty {
            centered { empty }
        } else {
            rows(list)
        }
    }

    private func centered<V: View>(@ViewBuilder _ view: () -> V) -> some View {
        let inner = view()
        return GeometryReader { box in
            ScrollView { inner.frame(maxWidth: .infinity, minHeight: box.size.height) }
                .scrollBounceBehavior(.always)
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await store.loadRooms(force: true) }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if search.busy {
            Text("대화 내용에서 찾는 중…").ft(15, .medium, .ftHint)
        } else if !search.term.isEmpty {
            VStack(spacing: 16) {
                Image("co-EmptySearch").resizable().scaledToFit().frame(width: 64, height: 64)
                Text("검색 결과가 없습니다").ft(16, .bold, Color(ft: 0x2B313D))
            }
        } else if filter == .archived {
            ChatEmptyList(title: "보관된 채팅이 없습니다")
        } else {
            ChatEmptyList(title: "이어가던 대화를 다시 시작해 볼까요?", message: "마음에 드는 사회자에게 문의하면 여기에서 대화할 수 있어요.",
                          button: filter == .all ? "사회자 찾아보기" : nil) { nav.push("/pros") }
        }
    }

    private func rows(_ list: [ChatRoom]) -> some View {
        List {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, room in
                row(room)
                    .modifier(ChatSlideIn(on: entrance.shown, index: i))
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(rowColor(room))
                    .overlay(alignment: .bottom) { if i < list.count - 1 { Rectangle().fill(Color(ft: 0xF5F6F8)).frame(height: 1) } }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button { deleting = room } label: { ChatLabel("채팅 삭제", "icon-chat-kr-trash", .white, 22) }.tint(Color(ft: 0xE84B3C))
                        Button { store.setMuted(room.id, !room.muted) } label: { ChatLabel(room.muted ? "알림 켜기" : "알림 끄기", room.muted ? "icon-chat-kr-bell" : "icon-chat-kr-bell-off", .white, 22) }.tint(Color(ft: 0xAFB2B9))
                    }
                    .onAppear { if i == list.count - 1, search.term.isEmpty { Task { await store.loadMoreRooms() } } }
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await store.loadRooms(force: true); await office.refresh() }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, next in scrolled = next }
        .animation(.ftSpring, value: list.map(\.id))
    }

    private func rowColor(_ room: ChatRoom) -> Color {
        guard wide else { return .white }
        if store.openId == room.id { return Color(ft: 0xEAF2FF) }
        return room.unread > 0 ? Color(ft: 0xF5F9FF) : .white
    }

    private func row(_ room: ChatRoom) -> some View {
        let hit = search.term.isEmpty ? nil : search.hits[room.id]
        return Button { open(room, hit) } label: {
            ChatListRow(room: room, typing: store.typing.contains(room.id), pinned: store.flags.pinned.contains(room.id), term: search.term, hit: hit)
        }
        .buttonStyle(FTRowPress())
        .contextMenu { menu(room) }
        .overlay(alignment: .topTrailing) {
            Menu { menu(room) } label: {
                Image(systemName: "ellipsis").rotationEffect(.degrees(90)).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ftMute)
                    .frame(width: 40, height: 48).contentShape(Rectangle())
            }
            .accessibilityLabel("\(room.name)님 채팅방 메뉴")
            .padding(.top, 5).padding(.trailing, 2)
        }
    }

    @ViewBuilder
    private func menu(_ room: ChatRoom) -> some View {
        let flags = store.flags
        let pinned = flags.pinned.contains(room.id), archived = flags.archived.contains(room.id), hidden = flags.hidden.contains(room.id)
        Button { peek = room } label: { ChatLabel("미리보기", "icon-toss-eye") }
        Button { withAnimation(.ftSpring) { flags.togglePin(room.id) } } label: { ChatLabel(pinned ? "고정 해제" : "상단 고정", "icon-toss-pin") }
        Button { withAnimation(.ftSpring) { flags.toggleArchive(room.id); settle() } } label: { ChatLabel(archived ? "보관 해제" : "채팅 보관", "icon-toss-folder") }
        Button { withAnimation(.ftSpring) { flags.toggleHide(room.id) } } label: { ChatLabel(hidden ? "숨김 해제" : "채팅 숨기기", hidden ? "icon-toss-eye" : "icon-toss-eye-off") }
        Button(role: .destructive) { deleting = room } label: { ChatLabel("채팅 삭제", "icon-toss-bin") }
    }
    /// 보관함이 비면 원래 목록으로
    private func settle() { if filter == .archived, store.flags.archived.isEmpty { filter = .all } }

    private func open(_ room: ChatRoom, _ hit: ChatSearch.Hit?) {
        ftHideKeyboard()
        if hit == nil, ChatRoomModel.isBeside(room.id) { return }   // 오른쪽에 이미 열려 있다
        nav.push(FTRoutes.path("/chat/\(room.id)", hit.map { ["q": search.term, "m": $0.messageId] } ?? [:]))
    }
}

/// 제목 '채팅 ⌄' — 개수와 함께 고른다
struct ChatFilterMenu: View {
    @Binding var filter: ChatFilter
    let isPro: Bool
    let rooms: [ChatRoom]
    let flags: ChatFlags

    var body: some View {
        Menu {
            Picker("대화 고르기", selection: $filter.animation(.ftSnappy)) {
                // 보관한 방은 따로 볼 자리가 있어야 되돌릴 수 있다 — 있을 때만 줄이 생긴다
                ForEach(ChatFilter.allCases.filter { $0 != .archived || !flags.archived.isEmpty || filter == .archived }) { f in
                    ChatLabel("\(f.rawValue) \(rooms.filter { f.keeps($0, flags) }.count)", f.icon).tag(f)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(filter.title(pro: isPro)).ft(20, .bold, .ftInk, ls: -0.4)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.ftHint)
            }
            .frame(height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("\(filter.title(pro: isPro)), 대화 고르기")
    }
}

/// 탭에 들어올 때 등장 — 처음과, 다른 탭에 30초 넘게 있다 돌아왔을 때만(방에서 뒤로 온 때는 그대로)
@MainActor
@Observable
final class ChatEntrance {
    private(set) var shown = false
    @ObservationIgnored private var leftAt: Date?

    func begin() { if !shown { DispatchQueue.main.async { self.shown = true } } }
    func moved(visible: Bool) {
        if !visible { leftAt = FTNav.shared.root?.tabs.selected == "chat" ? nil : Date(); return }
        if let leftAt, Date().timeIntervalSince(leftAt) > 30, shown { shown = false; begin() } else { begin() }
        leftAt = nil
    }
}

private struct ChatSlideIn: ViewModifier {
    let on: Bool
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        let show = on || still || index > 11
        content
            .offset(x: show ? 0 : 22)
            .opacity(show ? 1 : 0)
            .animation(on ? .ftOut(0.5).delay(0.18 + Double(min(index, 11)) * 0.05) : nil, value: on)
    }
}
