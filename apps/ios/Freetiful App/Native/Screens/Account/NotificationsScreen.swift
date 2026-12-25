import SwiftUI

/// 알림 — 웹 /notifications. 새 알림은 옅은 파랑 바탕으로 위에, 지난 알림은 아래. 같은 종류 · 같은 곳 · 같은 제목은 한 줄로 묶는다
struct NotificationsScreen: View {
    struct Item: Identifiable, Equatable {
        let id: String
        let type: String
        let title: String
        let text: String
        var isRead: Bool
        let date: Date?
        let link: String?

        init(_ j: J) {
            id = j.id.str
            let t = j.type.str
            type = NotificationsScreen.icons[t] == nil ? "system" : t
            title = j.title.str
            text = j.body.str
            isRead = j.isRead.bool
            date = j.createdAt.date
            link = Self.link(type, j["data"])
        }
        static func link(_ type: String, _ d: J) -> String? {
            for key in ["link", "url", "deepLink", "deeplink", "launchURL"] { if let v = d[key].text { return v } }
            for key in ["chatRoomId", "roomId", "chat_room_id", "room_id"] { if let v = d[key].text { return "/chat/\(v)" } }
            if d.quotationId.text != nil { return "/my/purchase-history" }
            if d.paymentId.text != nil { return "/my/payment-history" }
            if let pro = d.proProfileId.text { return d.reviewId.text != nil ? "/pros/\(pro)/reviews" : "/pros/\(pro)" }
            return ["chat": "/chat", "booking": "/main", "payment": "/my/payment-history", "review": "/my/purchase-history", "marketing": "/my", "system": "/my/announcements"][type]
        }
    }
    private struct Group: Identifiable { let id: String; var items: [Item]; var head: Item { items[0] } }

    static let icons = ["chat": "chat", "booking": "calendar-check", "payment": "coin", "review": "star", "system": "loudspeaker", "marketing": "gift"]
    private static let filters: [(id: String, label: String, title: String, icon: String, types: [String])] = [
        ("all", "전체", "알림", "list", []), ("chat", "채팅", "채팅 알림", "chat", ["chat"]), ("booking", "예약", "예약 알림", "calendar-check", ["booking"]),
        ("payment", "결제", "결제 알림", "coin", ["payment"]), ("review", "리뷰", "리뷰 알림", "star", ["review"]), ("notice", "공지 · 이벤트", "공지 · 이벤트", "loudspeaker", ["system", "marketing"]),
    ]

    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var session = FTSession.shared
    @State private var list = FTResource<[Item]>("notifications", user: true, fetch: { try await FTAPI.get("/notification", ["page": 1, "limit": 50], fresh: true) }, map: { j in
        j.rows.map(Item.init).filter { !$0.id.isEmpty }.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    })
    @State private var filter = "all"

    private var now: (id: String, label: String, title: String, icon: String, types: [String]) { Self.filters.first { $0.id == filter } ?? Self.filters[0] }
    private var shown: [Item] { (list.value ?? []).filter { now.types.isEmpty || now.types.contains($0.type) } }

    private static func groups(_ items: [Item]) -> [Group] {
        var out: [Group] = [], at: [String: Int] = [:]
        for n in items {
            let key = "\(n.isRead ? "r" : "u"):\(n.type)|\(n.link ?? "")|\(n.title)"
            if let i = at[key] { out[i].items.append(n) } else { at[key] = out.count; out.append(Group(id: key, items: [n])) }
        }
        return out
    }

    var body: some View {
        let rail = FTLayout.shared.hasRail
        let fresh = Self.groups(shown.filter { !$0.isRead }), old = Self.groups(shown.filter(\.isRead))
        ScrollViewReader { proxy in
            List {
                title.padding(.horizontal, 20).padding(.top, rail ? 20 : 2).padding(.bottom, 14).column().plainRow().id("top")
                ForEach(Array(fresh.enumerated()), id: \.element.id) { i, g in row(g, i) }
                if !old.isEmpty {
                    if !fresh.isEmpty { Text("지난 알림").ft(17, .bold, .ftInk).padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 8).column().plainRow() }
                    ForEach(Array(old.enumerated()), id: \.element.id) { i, g in row(g, fresh.count + i) }
                }
                if !session.isLoggedIn { empty("로그인하면 알림을 볼 수 있어요", "채팅 · 견적 · 예약 소식을 놓치지 않게 알려 드려요", login: true).plainRow() }
                else if list.value == nil, list.error != nil { FTErrorView(message: "알림을 불러오지 못했어요") { Task { await list.load(force: true) } }.frame(height: 380).plainRow() }
                else if list.value == nil { skeleton.column().plainRow() }
                else if shown.isEmpty { empty(filter == "all" ? "새로운 알림이 없어요" : "\(now.title)이 없어요", "새 소식이 오면 여기에서 알려 드릴게요").plainRow() }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .refreshable { await list.load(force: true); FTBadges.shared.refresh() }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("알림", style: rail ? .hidden : .clear, items: [FTBarItem("settings", .icon("icon-toss-setting-mono"), "알림 설정") { nav.push("/my/notifications") }])
        .task { if session.isLoggedIn { await list.load() } }
        .onChange(of: screen?.isVisible) { _, on in if on == true, session.isLoggedIn { Task { await list.load(fresh: 10) } } }
        .onDisappear { FTBadges.shared.refresh() }
    }

    // MARK: 제목 ⌄

    private var title: some View {
        let hasUnread = (list.value ?? []).contains { !$0.isRead }, hasAny = !(list.value ?? []).isEmpty
        return Menu {
            Picker("", selection: $filter.animation(.ftOut(0.3))) {
                ForEach(Self.filters, id: \.id) { f in Label { Text(f.label) } icon: { Image("icon-toss-" + f.icon) }.tag(f.id) }
            }
            .pickerStyle(.inline)
            Section {
                Button { readAll() } label: { Label { Text("모두 읽음") } icon: { Image("icon-toss-check-circle") } }.disabled(!hasUnread)
                Button(role: .destructive) { deleteAll() } label: { Label("전체 삭제", systemImage: "trash") }.disabled(!hasAny)
            }
        } label: {
            HStack(spacing: 5) {
                Text(now.title).ft(26, .bold, .ftInk, ls: -0.5).contentTransition(.opacity)
                Image(systemName: "chevron.down").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ftHint).padding(.top, 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
        .myTitleIn()
        .accessibilityLabel("\(now.title), 골라 보기")
    }

    // MARK: 줄

    private func row(_ g: Group, _ i: Int) -> some View {
        let n = g.head
        // 듀오 기둥 옆에서는 색 띠가 기둥 앞에서 뚝 끊겨 보인다 — 둥근 칸으로
        let boxed = FTLayout.shared.hasRail
        return Button { tap(g) } label: {
            HStack(alignment: .top, spacing: 12) {
                FTIcon("icon-toss-" + (Self.icons[n.type] ?? "loudspeaker"), 24).frame(width: 40, height: 40)
                    .background(n.isRead ? Color.ftFill : .white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(n.title).ft(17, .semibold, .ftInk2, lh: 1.4).lineLimit(2).multilineTextAlignment(.leading)
                        if g.items.count > 1 {
                            Text("\(g.items.count)건").ft(14, .semibold, .ftBlueDeep).fixedSize().padding(.horizontal, 6).padding(.vertical, 1).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                    if !n.text.isEmpty { Text(n.text).ft(16, .regular, n.isRead ? .ftSub : .ftInk3, lh: 1.5).lineLimit(3).multilineTextAlignment(.leading) }
                    Text(FTDate.relative(n.date)).ft(13, .regular, .ftMute)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, boxed ? 12 : 20).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(NoticePress(unread: !n.isRead, radius: boxed ? 18 : 0))
        .padding(.horizontal, boxed ? 8 : 0).padding(.vertical, boxed ? 2 : 0)
        .column()
        .mySlide(i, from: 0.12, step: 0.04)
        .plainRow(n.isRead || boxed ? .white : Color(ft: 0xF2F6FC))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { delete(g) } label: { Text("삭제") }.tint(.ftRed)
        }
        .contextMenu {
            if !n.isRead { Button { read(g) } label: { Label("읽음으로 표시", systemImage: "checkmark.circle") } }
            Button(role: .destructive) { delete(g) } label: { Label("삭제", systemImage: "trash") }
        }
    }

    private func empty(_ title: String, _ message: String, login: Bool = false) -> some View {
        VStack(spacing: 0) {
            FTIcon("icon-toss-alarm", 36).frame(width: 64, height: 64).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Text(title).ft(17, .bold, .ftInk2).padding(.top, 16)
            Text(message).ft(14, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 6)
            if login { FTPill(title: "로그인하기", height: 40) { nav.login() }.padding(.top, 18) }
        }
        .frame(maxWidth: .infinity).padding(.top, 110).padding(.bottom, 60)
        .mySlide(0, from: 0.1)
    }
    private var skeleton: some View {
        VStack(spacing: 28) {
            ForEach(0..<6, id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    FTSkeleton(40, 40, radius: 12)
                    VStack(alignment: .leading, spacing: 8) { FTSkeleton(i % 2 == 0 ? 170 : 130, 17); FTSkeleton(nil, 15); FTSkeleton(60, 12) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 14)
    }

    // MARK: 하는 일

    private func tap(_ g: Group) {
        FTHaptic.tap()
        read(g)
        if let link = g.head.link { nav.push(link) }
    }
    private func read(_ g: Group) {
        let ids = Set(g.items.filter { !$0.isRead }.map(\.id))
        guard !ids.isEmpty else { return }
        // 눌러서 넘어가는 동안 줄이 튀지 않게 조금 뒤에 옮긴다
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.ftOut(0.35)) { list.mutate { items in for i in items.indices where ids.contains(items[i].id) { items[i].isRead = true } } }
        }
        Task {
            for id in ids { _ = try? await FTAPI.post("/notification/\(id)/read") }
            FTBadges.shared.refresh()
        }
    }
    private func readAll() {
        FTHaptic.success()
        withAnimation(.ftOut(0.35)) { list.mutate { items in for i in items.indices { items[i].isRead = true } } }
        Task { _ = try? await FTAPI.post("/notification/read-all"); FTBadges.shared.refresh() }
    }
    private func delete(_ g: Group) {
        let ids = Set(g.items.map(\.id))
        withAnimation(.ftOut(0.3)) { list.mutate { $0.removeAll { ids.contains($0.id) } } }
        Task {
            for id in ids { _ = try? await FTAPI.delete("/notification/\(id)") }
            FTBadges.shared.refresh()
        }
    }
    private func deleteAll() {
        Task {
            guard await nav.confirm("알림을 모두 지울까요?", "지운 알림은 다시 볼 수 없어요.", ok: "모두 지우기") else { return }
            let before = list.value ?? []
            withAnimation(.ftOut(0.3)) { list.set([]) }
            do { try await FTAPI.delete("/notification"); FTHaptic.success() } catch {
                list.set(before)
                FTToast.show(error.ftMessage ?? "지우지 못했어요. 잠시 뒤 다시 해 주세요", error: true)
            }
            FTBadges.shared.refresh()
        }
    }
}

private struct NoticePress: ButtonStyle {
    let unread: Bool
    let radius: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .background(unread ? Color(ft: down ? 0xE8EFF9 : 0xF2F6FC) : down ? .ftFillSoft : .white, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .animation(.easeOut(duration: down ? 0.05 : 0.25), value: down)
    }
}

private extension View {
    /// 넓은 화면에서도 제목 · 줄 · 뼈대가 한 기둥에 선다
    func column() -> some View { frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity) }
    /// List 의 기본 여백 · 구분선 없이
    func plainRow(_ color: Color = .white) -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(color)
    }
}
