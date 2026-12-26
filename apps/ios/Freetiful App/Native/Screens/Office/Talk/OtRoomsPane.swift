import SwiftUI

/// 사내 채팅 방 목록 — 채팅 탭 [사내 채팅] 칩(웹 office-chat/chat/ChatList)
struct OfficeRoomsPane: View {
    let query: [String: String]
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var searching = false
    @State private var text = ""
    @State private var scrolled = false
    @State private var creating = false
    /// 새 채팅 시트의 모양 — 누른 순간 정해 열린 채 바뀌지 않게
    @State private var pickPeople = false
    @State private var shown = false
    @FocusState private var typing: Bool

    private var store: OtStore { .shared }
    private var wide: Bool { FTLayout.shared.isWide }
    private var term: String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var list: [OtRoom] {
        let t = term
        return (store.rooms ?? []).filter { r in
            t.isEmpty || r.title.lowercased().contains(t) || (r.last?.body.lowercased().contains(t) ?? false) || (r.isDm && r.peer?.login.lowercased().contains(t) == true)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            OfficeChipBar()
            head
            if searching {
                FTSearchField("채팅방 이름, 메시지 검색", text: $text) { ftHideKeyboard() }
                    .focused($typing)
                    .padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.white.ignoresSafeArea())
        #if targetEnvironment(macCatalyst)
        // 새 글은 MacDesk 가 창을 닫아 둬도 살핀다
        .onReceive(NotificationCenter.default.publisher(for: .macNewChat)) { _ in newChat() }
        .onReceive(NotificationCenter.default.publisher(for: .macFindRoom)) { _ in DispatchQueue.main.async { typing = true } }
        #else
        .officeEvery(5, id: 0) { await store.refresh() }
        #endif
        .onAppear { if !shown { DispatchQueue.main.async { shown = true } } }
        .onChange(of: query, initial: true) { follow(query) }
        .ftSheet(isPresented: $creating, large: pickPeople) { OtNewChatSheet(dm: pickPeople) }
    }

    // MARK: 머리

    private func newChat() { pickPeople = store.dm && store.v2; creating = true }
    #if targetEnvironment(macCatalyst)
    /// 맥 — 이름은 창 제목에 있으니 늘 보이는 찾기 칸과 새 채팅만. Return = 맨 위 방 열기
    private var head: some View {
        HStack(spacing: 10) {
            FTSearchField("톡방 찾기", text: $text) { if !term.isEmpty, let first = list.first { text = ""; open(first) } }.focused($typing)
            Button { newChat() } label: { Image(systemName: "square.and.pencil").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.ftInk).frame(width: 40, height: 40).ftButtonGlass(.ftFill, in: Circle()) }
                .buttonStyle(FTPress(scale: 0.94)).accessibilityLabel("새 채팅").help("새 채팅  ⌘N")
        }
        .padding(.horizontal, 14).padding(.top, 2).padding(.bottom, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.ftLine).frame(height: 1).opacity(scrolled ? 1 : 0).animation(.easeOut(duration: 0.2), value: scrolled) }
        .zIndex(1)
    }
    #else
    private var head: some View {
        HStack(spacing: 0) {
            Text("사내 채팅").ft(22, .bold, .ftInk, ls: -0.5)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                icon(searching ? "검색 닫기" : "채팅방 검색") {
                    OfIcon(searching ? "close" : "search", 24).id(searching).transition(.scale(scale: 0.6).combined(with: .opacity))
                } action: { toggleSearch() }
                icon(store.dm && store.v2 ? "새 채팅" : "새 채팅방") {
                    OfIcon("chat", 24).overlay(alignment: .topTrailing) {
                        OfIcon("plus", 11).frame(width: 14, height: 14).background(.white, in: Circle()).offset(x: 5, y: -5)
                    }
                } action: { newChat() }
            }
            .padding(.trailing, -8)
        }
        .padding(.horizontal, 20).frame(height: 60)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.ftLine).frame(height: 1).opacity(scrolled && !searching ? 1 : 0).animation(.easeOut(duration: 0.2), value: scrolled) }
        .zIndex(1)
    }
    #endif
    private func icon(_ label: String, @ViewBuilder _ mark: () -> some View, action: @escaping () -> Void) -> some View {
        let view = mark()
        return Button { FTHaptic.tap(); action() } label: { view.frame(width: 42, height: 44).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel(label)
    }
    private func toggleSearch() {
        withAnimation(.ftOut(0.3)) { searching.toggle(); if !searching { text = ""; typing = false } }
        if searching { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { typing = true } }
    }

    // MARK: 목록

    @ViewBuilder
    private var content: some View {
        if store.notReady {
            ScrollView { OfNotReady(what: "사내 채팅") }
        } else if store.rooms == nil {
            skeleton
        } else if list.isEmpty {
            ScrollView {
                if term.isEmpty { OfEmpty("chat", "채팅방이 없어요", store.dm && store.v2 ? "오른쪽 위에서 새 채팅을 시작해 보세요" : "오른쪽 위에서 새 채팅방을 만들어 보세요") }
                else { OfEmpty("search", "찾는 채팅방이 없어요") }
            }
            .scrollDismissesKeyboard(.immediately).ftRefresh { await store.refresh() }
        } else { rows(list) }
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { i in
                HStack(spacing: 14) {
                    FTSkeleton(50, 50, radius: 19)
                    VStack(alignment: .leading, spacing: 8) { FTSkeleton(140 + CGFloat(i) * 24, 14, radius: 7); FTSkeleton(200 - CGFloat(i) * 18, 12, radius: 6) }
                    Spacer(minLength: 0)
                }
                .frame(height: 76)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
    }

    private func rows(_ list: [OtRoom]) -> some View {
        List {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, room in
                Button { open(room) } label: { OtRoomRow(room: room) }
                    .buttonStyle(FTRowPress())
                    #if targetEnvironment(macCatalyst)
                    .simultaneousGesture(TapGesture(count: 2).onEnded { MacWindows.room(room.id) })
                    #endif
                    .contextMenu { menu(room) }
                    .offset(y: shown ? 0 : 10).opacity(shown ? 1 : 0)
                    .animation(.ftOut(0.42).delay(Double(min(i, 12)) * 0.028), value: shown)
                    .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                    .listRowBackground(wide && store.shownId == room.id ? Color(ft: 0xEAF2FF) : .white)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if store.v2 {
                            if !room.isDefault { Button { leave(room) } label: { ChatLabel("나가기", "of-exit", .white, 22) }.tint(Color(ft: 0xE84B3C)) }
                            Button { set(room, muted: !room.muted) } label: { ChatLabel(room.muted ? "알림 켜기" : "알림 끄기", room.muted ? "of-bell" : "of-alarmOff", .white, 22) }.tint(Color(ft: 0xAFB2B9))
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        if store.v2 { Button { set(room, favorite: !room.favorite) } label: { ChatLabel(room.favorite ? "해제" : "즐겨찾기", room.favorite ? "of-starLine" : "of-star", .white, 22) }.tint(.ftBlue) }
                    }
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .ftRefresh { await store.refresh() }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 2 } action: { _, next in scrolled = next }
        .animation(.ftSpring, value: list.map(\.id))
    }

    @ViewBuilder
    private func menu(_ room: OtRoom) -> some View {
        #if targetEnvironment(macCatalyst)
        Button { MacWindows.room(room.id) } label: { Label("새 창으로 열기", systemImage: "macwindow.on.rectangle") }
        Divider()
        #endif
        if store.v2 {
            Button { set(room, favorite: !room.favorite) } label: { ChatLabel(room.favorite ? "즐겨찾기 해제" : "즐겨찾기 추가", room.favorite ? "of-star" : "of-starLine") }
            Button { set(room, muted: !room.muted) } label: { ChatLabel(room.muted ? "채팅방 알림 켜기" : "채팅방 알림 끄기", room.muted ? "of-bell" : "of-alarmOff") }
            if !room.isDefault { Button(role: .destructive) { leave(room) } label: { ChatLabel("채팅방 나가기", "of-exit", OtColor.red) } }
        } else {
            Text("방 설정은 준비 중이에요.")
        }
    }
    private func set(_ room: OtRoom, muted: Bool? = nil, favorite: Bool? = nil) {
        FTHaptic.select()
        Task { await store.prefs(roomId: room.id, muted: muted, favorite: favorite) }
    }
    private func leave(_ room: OtRoom) {
        Task {
            guard await FTDialog.ask(room.isDm ? "1:1 채팅방을 나갈까요?" : "채팅방을 나갈까요?", room.isDm ? "목록에서 사라져요.\n\(room.title)님이 새 메시지를 보내면 다시 보여요." : "목록에서 사라져요.\n새 글이 오면 다시 보여요.", ok: "나가기") else { return }
            if await store.prefs(roomId: room.id, left: "leave") { store.close(room.id) }
        }
    }
    private func open(_ room: OtRoom) {
        ftHideKeyboard()
        if wide, store.openId == room.id { return }
        store.open(room.id)
    }

    /// 알림 · 캘린더 '채팅에서 보기' — ?room=<방>&m=<글>. 한 번 쓴 주소는 비워 같은 알림을 또 눌러도 다시 간다
    private func follow(_ query: [String: String]) {
        let room = query["room"]?.ofNil, mid = query["m"]?.ofNil
        guard room != nil || mid != nil else { return }
        DispatchQueue.main.async {
            ChatOffice.shared.open(["office": "chat"])
            if let room { store.open(room) }
            guard let mid else { return }
            Task {
                let r = await OfficeAPI.call("locate", ["id": mid], timeout: 15)
                // 그새 다른 방을 열었거나 닫았으면 끌고 가지 않는다
                guard room == nil || store.shownId == room else { return }
                guard let j = r.j, let id = j.room_id.text else {
                    if room == nil { ofToast(r.fail?.say("원문을 찾지 못했어요") ?? "원문을 찾지 못했어요", error: true) }
                    return
                }
                store.tell(id, .jump(id: mid, at: j.at.text))
            }
        }
    }
}

/// 방 목록 한 줄 — 방 사진 · 이름 + 인원 · 표시 · 마지막 글 두 줄 · 시각 · 안 읽은 수
struct OtRoomRow: View {
    let room: OtRoom
    var body: some View {
        HStack(spacing: 14) {
            OtRoomFace(room, 50)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(room.title).ft(15.5, .bold, .ftInk, ls: -0.2).lineLimit(1)
                    if let n = room.countLabel { Text("\(n)").ft(14.5, .regular, Color(uiColor: OtColor.ink3)).fixedSize() }
                    if room.isMemo { Text("나").ft(11, .bold, Color(uiColor: OtColor.ink2)).padding(.horizontal, 5).padding(.vertical, 2).background(Color(uiColor: OtColor.bubble), in: RoundedRectangle(cornerRadius: 6)) }
                    if room.favorite { OfIcon("star", 13, .ftBlue).transition(.scale.combined(with: .opacity)) }
                    if room.muted { OfIcon("alarmOff", 13, Color(uiColor: OtColor.ink4)).transition(.scale.combined(with: .opacity)) }
                }
                Text(preview).ft(13.5, .regular, Color(uiColor: OtColor.ink3), lh: 18 / 13.5).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 7) {
                Text(room.last.flatMap { OtFormat.date($0.at) }.map { OtFormat.listTime($0) } ?? "").ft(12, .regular, Color(uiColor: OtColor.ink4)).fixedSize()
                HStack(spacing: 4) {
                    if room.unread > 0 {
                        if room.mentionUnread > 0 {
                            Text("@").ft(12.5, .bold, .white).frame(width: 20, height: 20).background(Color(uiColor: OtColor.blue), in: Circle())
                                .accessibilityLabel("나를 언급한 글 \(room.mentionUnread)개")
                        }
                        Text(room.unread > 300 ? "300+" : "\(room.unread)").ft(12, .bold, .white).contentTransition(.numericText())
                            .padding(.horizontal, 6).frame(minWidth: 20).frame(height: 20)
                            .background(Color(uiColor: room.muted ? OtColor.ink4 : OtColor.red), in: Capsule())
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .frame(height: 20)
            }
        }
        .padding(.horizontal, 20).frame(height: 76).contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(room.title), \(preview)" + (room.unread > 0 ? ", 안 읽음 \(room.unread)개" : "") + (room.mentionUnread > 0 ? ", 나를 언급한 글 \(room.mentionUnread)개" : ""))
    }

    private var preview: String {
        guard let last = room.last else { return room.isMemo ? "나에게 보낸 메시지가 여기에 모여요" : room.isDm ? "1:1 대화를 시작해 보세요" : "아직 대화가 없어요" }
        guard last.body.isEmpty else { return OtText.workspace(last.body)?.head ?? last.body }
        switch last.kind {
        case "image": return "사진을 보냈습니다."
        case "gif": return "GIF를 보냈습니다."
        case "file": return last.video ? "동영상을 보냈습니다." : "파일을 보냈습니다."
        default: return ""
        }
    }
}
