import SwiftUI

/// 상담 방 — 상담 정보 띠 · 대화 · 입력 막대
struct TmRoomPane: View {
    let room: J
    let feed: TmFeed
    let box: TmBox
    /// 도우미 열기(오른쪽 칸이 떠 있으면 nil)
    var help: (() -> Void)?
    @State private var position = ScrollPosition(edge: .bottom)
    /// 맨 아래를 보고 있나 — 위를 읽는 중이면 새 말이 와도 그대로 둔다
    @State private var stick = true
    @Environment(\.ftScreen) private var screen
    @Environment(\.adActive) private var active

    private struct Tail: Equatable { let last: String; let waits: [TmWait] }

    var body: some View {
        let id = room.id.int, desk = TmDesk.shared, msgs = room.msgs.arr, waits = desk.pending(room)
        ScrollView {
            VStack(spacing: 0) {
                TmLog(msgs: msgs, sending: waits, onBack: { desk.back($0); box.focus() }, onDrop: { w in withAnimation(.ftSpring) { desk.drop(w.id) } })
                if !room.closed.isObject {
                    HStack(spacing: 4) {
                        Text("답변 도착 알림").ft(12.5, .medium, .ftHint)
                        AdHelp("고객이 5분 동안 답이 없으면 ‘답변 도착’ 알림이 나가요. 고객이 답장할 때까지 한 번만 가요.")
                    }
                    .padding(.top, 20)
                }
            }
            .padding(.horizontal, FT.gutter).padding(.top, 8).padding(.bottom, 14)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(stick ? .bottom : .top, for: .sizeChanges)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - 80 } action: { _, now in stick = now }
        .onChange(of: Tail(last: msgs.last?.id.str ?? "", waits: waits)) { _, _ in if stick { withAnimation(.ftSlide(0.3)) { position.scrollTo(edge: .bottom) } } }
        .adTopBar(.white) { TmRoomStrip(room: room) }
        .adBottomBar { foot }
        .task(id: active && screen?.isVisible ?? true && FTActive.shared.phase != .background ? id : 0) {
            guard active, screen?.isVisible ?? true else { return }
            TmStore.shared.watch(id)
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            TmStore.shared.unwatch(id)
        }
    }

    @ViewBuilder private var foot: some View {
        let id = room.id.int, desk = TmDesk.shared
        if room.closed.isObject {
            VStack(alignment: .leading, spacing: 4) {
                Text("상담이 종료된 고객이에요 · \(TmText.when(room.closed.at))\(room.closed.by.text.map { " · \($0)" } ?? "")").ft(15, .semibold, .ftInk2, lh: 1.4)
                Text("이 대화방은 더 쓸 수 없어요. 고객이 신청 폼을 새로 내면 새 상담으로 들어와요.").ft(14, .medium, .ftSub, lh: 1.5)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .otGlass(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, FT.gutter).padding(.bottom, 8)
        } else {
            TmInputBar(text: Binding(get: { desk.drafts[id] ?? "" }, set: { desk.drafts[id] = $0 }), box: box, help: help) {
                stick = true
                desk.send(room, feed)
            }
        }
    }
}

/// 위에 떠 있는 띠 — 상태 · 전화 · 신청 정보를 옆으로 밀어 본다. 다른 직원이 보고 있으면 그 아래 알림
private struct TmRoomStrip: View {
    let room: J
    var body: some View {
        let store = TmStore.shared, id = room.id.int
        let others = store.online.filter { $0.room == id }.map { store.label($0.who) }
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    AdTag(tm: room.status)
                    if let phone = room.phone.text {
                        Button { FTNav.shared.openExternal("tel:" + FTPhone.digits(phone)) } label: { cell("연락처", phone, tone: .ftBlueDeep) }.buttonStyle(FTPress())
                    }
                    ForEach(Array(room.info.arr.enumerated()), id: \.offset) { _, x in
                        cell(x.label.str + (x.auto.bool ? " · 대화에서" : ""), x.value.text ?? "미정", tone: x.value.text == nil ? .ftMute : .ftInk2, badge: x.badge.text)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
            }
            .otGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
            if !others.isEmpty {
                AdNote("\(others.joined(separator: ", "))님도 지금 이 대화를 보고 있어요. 답장이 겹치지 않게 확인해 주세요.", .orange)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, FT.gutter).padding(.top, 4).padding(.bottom, 8)
        .animation(.ftSpring, value: others)
    }
    private func cell(_ name: String, _ value: String, tone: Color, badge: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).ft(12, .medium, .ftSub)
            HStack(spacing: 5) { Text(value).ft(15, .semibold, tone); if let badge { Text(badge).ft(12, .bold, .ftBlueDeep) } }
        }
        .lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }
}

@MainActor
enum TmRoomMenu {
    static func items(_ room: J, _ feed: TmFeed, side: @escaping (String) -> Void) -> [FTMenuItem] {
        var out = [FTMenuItem("상담 정보", symbol: "list.bullet.rectangle") { side("info") }, FTMenuItem("기록", symbol: "clock") { side("log") }]
        if !room.closed.isObject { out.append(FTMenuItem("상담 종료", symbol: "xmark.circle", danger: true, separated: true) { end(room, feed) }) }
        return out
    }
    static func end(_ room: J, _ feed: TmFeed) {
        Task {
            guard await FTDialog.ask("\(room.name.str)님 상담을 종료할까요?", "종료하면 이 대화방은 고객도 상담원도 더 쓸 수 없고, 안 읽은 표시도 사라져요. 고객이 다시 상담하려면 신청 폼을 새로 내야 해요.", ok: "종료하기") else { return }
            await feed.act(["action": "close", "room": room.id.int], ok: "상담을 종료했어요")
        }
    }
}

/// 방 하나와 도우미 — 좁으면 도우미가 유리 시트로, 넓으면 오른쪽 칸으로
struct TmRoomDesk: View {
    let room: J
    let feed: TmFeed
    /// 오른쪽 칸을 둘 만큼 넓은가
    let roomy: Bool
    @Binding var side: Bool
    @Binding var pane: String
    @State private var box = TmBox()
    @State private var typing = false
    @State private var detent = PresentationDetent.medium

    var body: some View {
        HStack(spacing: 0) {
            TmRoomPane(room: room, feed: feed, box: box, help: roomy && side ? nil : { pane = "help"; withAnimation(.ftSpring) { side = true } })
                .frame(maxWidth: .infinity)
            if roomy, side {
                TmSide(room: room, feed: feed, pane: $pane, put: put)
                    .frame(width: 320)
                    .background(Color.adBack)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .sheet(isPresented: Binding(get: { side && !roomy }, set: { if !$0 { side = false } }), onDismiss: { detent = .medium; if typing { typing = false; box.focus() } }) {
            TmSide(room: room, feed: feed, pane: $pane, put: put) { side = false }
                .ignoresSafeArea(.container, edges: detent == .medium ? .horizontal : [])   // 듀오: 시계 아래에서 시작하는 동안은 기둥 폭까지 쓴다
                .presentationDetents([.medium, .large], selection: $detent)
                .presentationDragIndicator(.visible)
                .modifier(TmSheetSkin())
                .environment(\.colorScheme, .light).tint(.ftBlue)
        }
    }
    private func put(_ make: (String) -> String) {
        let id = room.id.int
        FTHaptic.tap()
        TmDesk.shared.drafts[id] = make(TmDesk.shared.drafts[id] ?? "")
        // 시트가 다 내려간 다음에 자판을 올린다
        if roomy { box.focus() } else { typing = true; side = false }
    }
}
/// iOS 26 은 시스템 유리 시트 그대로, 그 전은 옅은 회색 바탕
private struct TmSheetSkin: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content } else { content.presentationBackground(Color.adBack) }
    }
}

/// 따로 연 상담 방(/admin/tm/room/:id) — 접은 화면의 목록에서 · 고객 화면에서
struct TmRoomScreen: View {
    let id: Int
    init(_ id: Int) { self.id = id }
    /// 맥은 목록까지 있는 상담 채팅에서 그 상담을 고른 채로
    var body: some View { if AdLook.desk { TmChatDesk(room: id) } else { TmRoomPhone(id) } }
}
private struct TmRoomPhone: View {
    let id: Int
    @State private var feed: TmFeed
    @State private var side = false
    @State private var pane = "help"
    @State private var width: CGFloat = 0
    init(_ id: Int) {
        self.id = id
        let feed = TmFeed("chat")
        feed.ask.room = id
        _feed = State(initialValue: feed)
    }
    var body: some View {
        // 없는 번호를 열면 서버가 맨 위 상담을 준다 — 다른 고객 방에 답장하지 않게 번호가 맞을 때만 그린다
        let room = feed.data.flatMap { $0.room.id.int == id ? $0.room : nil }
        TmPage("상담", feed, every: 2.5, chat: true) {
            Group {
                if let room {
                    TmRoomDesk(room: room, feed: feed, roomy: width >= 760, side: $side, pane: $pane)
                } else if feed.data != nil, feed.fresh {
                    FTEmpty("이 상담을 찾지 못했어요").frame(maxHeight: .infinity)
                } else if feed.error != nil {
                    TmFail(feed: feed, what: "상담을").frame(maxHeight: .infinity)
                } else { TmRoomSkeleton() }
            }
            .background(Color.white.ignoresSafeArea())
            .adBar(room?.name.str ?? "상담", items: room.map { r in
                [.more(TmRoomMenu.items(r, feed) { pane = $0; withAnimation(.ftSpring) { side = true } })]
            } ?? [])
        }
        .background(Color.adBack.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
struct TmRoomSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FTSkeleton(nil, 56, radius: 20)
            FTSkeleton(220, 42, radius: 20)
            FTSkeleton(170, 42, radius: 20)
            HStack { Spacer(); FTSkeleton(200, 42, radius: 20) }
            Spacer()
        }
        .padding(FT.gutter)
    }
}
