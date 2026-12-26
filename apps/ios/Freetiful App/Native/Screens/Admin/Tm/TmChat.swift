import SwiftUI

/// TM 상담 채팅(웹 /admin/tm/chat) — 맥은 웹과 같은 세 칸(TmChatDesk)
struct TmChatPage: View {
    let open: AdOpen
    init(_ open: AdOpen) { self.open = open }
    var body: some View { if AdLook.desk { TmChatDesk(open) } else { TmChatPhone(open) } }
}

/// 접으면 상담 목록 → 방, 펼치면 목록 | 방 | 도우미
private struct TmChatPhone: View {
    @State private var feed = TmFeed("chat")
    @State private var tab: String
    @State private var q: String
    @State private var searching = false
    /// 주소로 받은 상담(한 번만 연다)
    @State private var opening: Int
    @State private var side = false
    @State private var pane = "help"
    @State private var width: CGFloat = 0
    @Environment(\.adWide) private var wide
    @Environment(\.adTop) private var top
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen

    init(_ open: AdOpen) {
        _tab = State(initialValue: open["tab"] == "need" ? "need" : "all")
        _q = State(initialValue: open["q"])
        _opening = State(initialValue: Int(open["room"]) ?? 0)
    }

    /// 고른 상담과 다른 것이 아직 보이면(받는 중) 비워 둔다 — 앞 고객 방에 답장하지 않게
    private var room: J? {
        guard let got = feed.data?.room, got.isObject, feed.fresh || got.id.int == feed.ask.room else { return nil }
        return got
    }
    /// 세 칸을 다 둘 만큼 넓은가
    private var vast: Bool { width >= 1040 }

    var body: some View {
        TmPage("상담 채팅", feed, every: 2.5, chat: true) {
            Group { if wide { columns } else { list } }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .adBar("상담 채팅", items: [
                    FTBarItem("search", .icon("ic-HeaderSearch"), "찾기", dot: !q.isEmpty) { withAnimation(.ftSpring) { searching.toggle() } },
                    .more(TmAccount.menu()),
                ])
        }
        // 처음 연 상담을 붙들어 둔다 — 새 신청이 와서 맨 위가 바뀌어도 보던 상담이 그대로 있게
        .onChange(of: wide && feed.fresh && feed.ask.room == 0 ? feed.data?.room.id.int ?? 0 : 0, initial: true) { _, first in
            if first > 0 { feed.ask.room = first }
        }
        .onChange(of: wide, initial: true) { was, now in
            if now, opening > 0 { feed.ask.room = opening; opening = 0 }
            // 접으면 보던 상담은 방으로 밀어 연다
            if was, !now, feed.ask.room > 0 { let id = feed.ask.room; feed.ask.room = 0; side = false; push(id) }
        }
        .onChange(of: screen?.isVisible ?? true, initial: true) { _, on in
            guard on, !wide, opening > 0 else { return }
            let id = opening
            opening = 0
            DispatchQueue.main.async { push(id) }
        }
    }
    private func push(_ id: Int) { nav.push("/admin/tm/room/\(id)") }

    // MARK: 펼친 화면

    private var columns: some View {
        HStack(spacing: 0) {
            // 폭이 모자라면 도우미가 뜨는 동안 목록이 자리를 내준다
            if vast || !side { list.frame(width: 340).transition(.move(edge: .leading).combined(with: .opacity)) }
            Group {
                if let room {
                    VStack(spacing: 0) {
                        head(room)
                        TmRoomDesk(room: room, feed: feed, roomy: true, side: $side, pane: $pane)
                    }
                    .id(room.id.int)
                } else if feed.error != nil, feed.data == nil { TmFail(feed: feed, what: "상담을") }
                else if feed.data?.rooms.arr.isEmpty == true { FTEmpty("아직 들어온 상담이 없어요", "새 신청이 들어오면 여기에서 바로 답할 수 있어요") }
                else { TmRoomSkeleton() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.trailing, 12).padding(.leading, side && !vast ? 12 : 0).padding(.vertical, 10)
        }
    }
    private func head(_ room: J) -> some View {
        HStack(spacing: 8) {
            Text(room.name.str).ft(18, .bold, .ftInk).lineLimit(1)
            Spacer(minLength: 8)
            AdGlassButton(FTBarItem("side", .icon("lu-Sparkles"), side ? "도우미 닫기" : "멘트 도우미", strong: side) { withAnimation(.ftSpring) { side.toggle() } })
            AdGlassButton(.more(TmRoomMenu.items(room, feed) { next in pane = next; withAnimation(.ftSpring) { side = true } }))
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 8)
    }

    // MARK: 목록

    private var list: some View {
        let all = feed.data?.rooms.arr, k = TmText.flat(q)
        let rows = all?.filter { r in (tab != "need" || r.unread.int > 0) && (k.isEmpty || TmText.flat(r.name.str + r.lastText.str).contains(k)) }
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    Color.clear.frame(height: 0).id("위")
                    if feed.data != nil || !wide { TmFail(feed: feed, what: "상담을") }
                    if wide { TmNow() }
                    if let rows {
                        if rows.isEmpty { none } else {
                            LazyVStack(spacing: 0) { ForEach(rows.map { TmRow($0) }) { r in cell(r.j) } }.modifier(AdPanel())
                        }
                    } else if feed.error == nil {
                        VStack(spacing: 0) { ForEach(0..<7, id: \.self) { _ in AdRowSkeleton() } }.modifier(AdPanel())
                    }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.immediately)
            .ftRefresh { await feed.pull() }
            .adTopBar {
                VStack(spacing: 0) {
                    if searching || !q.isEmpty {
                        AdSearchBar("신청자 이름 · 마지막 말", $q, autofocus: searching) { withAnimation(.ftSpring) { searching = false } }
                            .padding(.top, 2).padding(.bottom, 6).transition(.move(edge: .top).combined(with: .opacity))
                    }
                    TmSegment($tab, [("all", "전체 \(all.map { $0.count.comma } ?? "")"), ("need", "답장 필요 \(all.map { $0.filter { $0.unread.int > 0 }.count.comma } ?? "")")])
                }
            }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
    }
    @ViewBuilder private var none: some View {
        Group {
            if tab == "need" { FTEmpty("답장할 상담이 없어요") } else if !q.isEmpty { FTEmpty("찾는 상담이 없어요") }
            else { FTEmpty("아직 들어온 상담이 없어요", "새 신청이 들어오면 여기에서 바로 답할 수 있어요") }
        }
        .frame(minHeight: 260)
    }
    private func cell(_ r: J) -> some View {
        let id = r.id.int, store = TmStore.shared
        let watching = store.online.contains { $0.room == id }
        return Button {
            if wide { withAnimation(.easeOut(duration: 0.18)) { feed.ask.room = id } } else { push(id) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(r.name.str).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1)
                    if watching { AdTag("보는 중", .orange) }
                    AdTag(tm: r.status)
                    Spacer(minLength: 4)
                    if r.unread.int > 0 {
                        Text("\(r.unread.int)").ft(12.5, .bold, .white, ls: 0).monospacedDigit().padding(.horizontal, 6).frame(minWidth: 21, minHeight: 21)
                            .background(Color(ft: 0xF0573B), in: Capsule()).accessibilityLabel("아직 답장 안 한 고객 말 \(r.unread.int)개")
                    }
                }
                Text(r.lastText.text?.replacingOccurrences(of: "\n", with: " ") ?? "아직 대화가 없어요").ft(14, .medium, .ftSub).lineLimit(1)
                Text("\(r.lastBy.text.map { "\($0) 답장" } ?? "답장 전") · \(TmText.ago(r.at))").ft(13, .medium, .ftHint).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(wide && id == feed.ask.room ? Color.ftBlueSoft.opacity(0.7) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
        .accessibilityAddTraits(wide && id == feed.ask.room ? .isSelected : [])
    }
}
