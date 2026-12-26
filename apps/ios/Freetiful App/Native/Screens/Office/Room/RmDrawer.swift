import SwiftUI

/// 채팅방 서랍 — 방 이름 아래 [엘리먼트](모아 보기 · 게시판 · 대화상대 · 나가기) | [노션](회사 판). 웹 chat/RoomDrawer
struct RmDrawerScreen: View {
    enum Tab: String, CaseIterable { case element = "엘리먼트", notion = "노션" }
    let roomId: String
    @State private var tab: Tab
    @State private var board: ObStore
    @State private var pictures: [OtMessage]?
    /// 나가는 동안 저장소에서 먼저 빠져도 화면이 비지 않게
    @State private var last: OtRoom?
    @State private var creating = false
    @Namespace private var line

    init(roomId: String, tab: String?) {
        self.roomId = roomId
        _tab = State(initialValue: tab == "notion" ? .notion : .element)
        _board = State(initialValue: ObStore(roomId))
    }
    private var store: OtStore { .shared }
    private var room: OtRoom? { store.room(roomId) ?? last }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                if let room {
                    head(room)
                    tabs
                    switch tab {
                    case .element: elements(room)
                    case .notion: ObBoardView(store: board)
                    }
                } else { waiting }
            }
            .padding(.bottom, tab == .notion ? 90 : 24)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .rmGray()
        .overlay(alignment: .bottom) {
            if tab == .notion, board.board != nil { ObFloating(store: board).frame(maxWidth: 640).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.ftSnappy, value: board.board != nil)
        .ftBar("", items: buttons)
        .ftSheet(isPresented: $creating, large: store.dm && store.v2) { OtNewChatSheet() }
        .onChange(of: store.room(roomId), initial: true) { _, next in if let next { last = next } }
        // 목록을 거치지 않고 바로 열렸으면(알림 등) 내 정보와 1:1 설정이 비어 있다
        .task { if !ChatOffice.shared.isMember { await ChatOffice.shared.refresh() } }
        .task {
            // 목록이 먼저 — 첫 목록을 받을 때 앞서 받은 방 정보를 비운다
            if store.rooms == nil { await store.refresh() }
            guard await store.loadDetail(roomId) else { ofToast("없어진 채팅방이에요"); OtStore.shared.close(roomId); return }
        }
        .task {
            let r = await OfficeAPI.call("media", ["room_id": roomId, "kind": "image", "video": true], timeout: 15)
            guard !r.cancelled else { return }
            withAnimation(.ftSnappy) { pictures = Array((r.j?.items.arr ?? []).map(OtMessage.init).filter { $0.attachmentURL != nil }.prefix(20)) }
        }
        .task(id: tab) {
            board.shown = tab == .notion
            if tab == .notion { await board.load() }
        }
    }

    /// 알림 · 즐겨찾기 · 설정. 듀오 기둥에서는 셋이 ← 에 닿아 앞의 둘은 ⋯ 로 모은다
    private var buttons: [FTBarItem] {
        guard let p = room?.prefs else { return [] }
        let bell = (p.muted ? "of-alarmOff" : "of-bell", p.muted ? "알림 켜기" : "알림 끄기"), star = (p.favorite ? "of-star" : "of-starLine", p.favorite ? "즐겨찾기 빼기" : "즐겨찾기")
        let settings = FTBarItem("settings", .icon("of-setting"), "채팅방 설정") { RmNav.push("/chat/office/\(roomId)/settings") }
        if FTLayout.shared.hasRail {
            return [settings, .more([FTMenuItem(bell.1, icon: bell.0) { toggle(muted: true) }, FTMenuItem(star.1, icon: star.0) { toggle(muted: false) }])]
        }
        return [FTBarItem("mute", .icon(bell.0), bell.1) { toggle(muted: true) }, FTBarItem("favorite", .icon(star.0), star.1) { toggle(muted: false) }, settings]
    }

    // MARK: 머리

    private func head(_ room: OtRoom) -> some View {
        VStack(spacing: 0) {
            OtRoomFace(room, 64)
            Text(room.title).ft(17, .bold, .ftInk, lh: 1.35).multilineTextAlignment(.center).lineLimit(2).padding(.top, 12)
            if let login = room.other?.login.ofNil { RmLogin(text: login, bg: .white).padding(.top, 6) }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 14)
    }
    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                let on = t == tab
                Button {
                    guard !on else { return }
                    FTHaptic.select()
                    withAnimation(.ftSnappy) { tab = t }
                } label: {
                    Text(t.rawValue).ft(15, on ? .bold : .medium, on ? .ftInk : .ftHint, ls: -0.2)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .overlay(alignment: .bottom) { if on { Capsule().fill(Color.ftInk).frame(width: 84, height: 2).matchedGeometryEffect(id: "line", in: line) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Color.ftDash.frame(height: 0.5) }
        .padding(.bottom, 12)
    }
    private var waiting: some View {
        VStack(spacing: 10) {
            FTSkeleton(64, 64, radius: 22).padding(.top, 8)
            FTSkeleton(120, 20, radius: 6).padding(.bottom, 20)
            ForEach([190.0, 92, 46, 220], id: \.self) { FTSkeleton(nil, $0, radius: 16) }
        }
        .padding(.horizontal, 16)
    }

    private func toggle(muted: Bool) {
        guard let p = room?.prefs else { return }
        Task {
            if muted {
                let next = !p.muted
                if await store.prefs(roomId: roomId, muted: next) { ofToast(next ? "채팅방 알림을 껐어요" : "채팅방 알림을 켰어요") }
            } else {
                let next = !p.favorite
                if await store.prefs(roomId: roomId, favorite: next) { ofToast(next ? "즐겨찾기에 넣었어요" : "즐겨찾기에서 뺐어요") }
            }
        }
    }

    // MARK: 엘리먼트

    @ViewBuilder private func elements(_ room: OtRoom) -> some View {
        VStack(spacing: 0) {
            RmLine("picture", Color(ft: 0x2FCB6E), "사진/동영상") { media("image") }
            strip
            RmLine("file", Color(ft: 0x9DA3AD), "파일") { media("file") }
            RmLine("link", Color(ft: 0x4A9DFF), "링크") { media("link") }
            RmLine("calendarCheck", Color(ft: 0x3B8BFF), "일정") {
                FTNav.shared.popToRoot()
                withAnimation(.ftSnappy) { ChatOffice.shared.open(["office": "schedule"]) }
            }
        }
        .padding(.vertical, 4).obCard(top: 0).ftRise(0, distance: 8)

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                RmLine("board", Color(ft: 0x9DA3AD), "게시판") { panel("free") }
                RmLine("loudspeaker", Color(ft: 0x3B8BFF), "공지") { notice(room) }
            }
            // 1:1 은 AI 가 읽지 않아 늘 비는 두 칸
            if !room.isDm {
                HStack(spacing: 0) {
                    RmLine("vote", Color(ft: 0xA970FF), "이슈") { panel("issues") }
                    RmLine("key", Color(ft: 0x2FCB6E), "계정정보") { panel("account") }
                }
            }
        }
        .padding(.vertical, 4).obCard().ftRise(0.03, distance: 8)

        VStack(spacing: 0) {
            RmLine("robot", Color(ft: 0x9DA3AD), "푸리링 정리", note: "beta") { OtSheets.summary(roomId: roomId) }
            if let d = room.detail, d.canAutoReply, !room.isDm { RmRule(); autoReply(d.autoReply) }
        }
        .padding(.vertical, 2).obCard().ftRise(0.06, distance: 8)

        RmPeopleCard(room: room).obCard().ftRise(0.09, distance: 8)

        VStack(spacing: 0) {
            RmLine(nil, .ftInk, store.dm ? "새 채팅" : "새 채팅방 만들기") { creating = true }
            if !room.isDefault {
                RmRule()
                RmLine(nil, .ftInk, room.isMemo ? "나와의 채팅 지우기" : "채팅방 나가기", danger: true) { if room.isMemo { remove(room) } else { RmLeave.ask(room) } }
            }
            // 1:1 은 한 사람이 둘의 대화를 지우지 못한다
            if room.detail?.canDelete == true, !room.isMemo, !room.isDm { RmLine(nil, .ftInk, "채팅방 지우기(모두에게서)", danger: true) { remove(room) } }
        }
        .padding(.vertical, 2).obCard().ftRise(0.12, distance: 8)

        foot(room)
    }

    /// 최근 사진 · 동영상 스무 장
    @ViewBuilder private var strip: some View {
        if pictures?.isEmpty != true {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) {
                    if let pictures {
                        ForEach(pictures) { m in
                            Button { FTHaptic.tap(); OtPreview.open(m, among: pictures) } label: {
                                RmThumb(m: m, side: 64, small: true).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).contentShape(Rectangle())
                                    .ftZoomSource("rm-\(m.id)", radius: 6)
                            }
                            .buttonStyle(FTPress(scale: 0.95)).accessibilityLabel(m.attachment?.name ?? "사진")
                        }
                    } else { ForEach(0..<5, id: \.self) { _ in FTSkeleton(64, 64, radius: 6) } }
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 64).padding(.bottom, 8)
        }
    }
    private func autoReply(_ on: Bool) -> some View {
        HStack(spacing: 8) {
            OfIcon("robot", 20, on ? Color(ft: 0x3B8BFF) : Color(ft: 0x9DA3AD))
            VStack(alignment: .leading, spacing: 1) {
                Text("자동응답").ft(15, .medium, .ftInk, ls: -0.2)
                Text("내 말투로 대신 답해요 · 내가 직접 쓰면 5분 쉬어요").ft(12, .regular, .ftHint, ls: -0.2)
            }
            Spacer(minLength: 0)
            FTToggle(isOn: Binding { on } set: { next in Task { await setAutoReply(next) } }).accessibilityLabel("자동응답")
        }
        .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 56)
    }
    private func setAutoReply(_ on: Bool) async {
        store.patchDetail(roomId) { $0.autoReply = on }
        let r = await OfficeAPI.call("room_update", ["room_id": roomId, "auto_reply": on], timeout: 15)
        guard r.j != nil else {
            store.patchDetail(roomId) { $0.autoReply = !on }
            if !r.cancelled { ofToast(r.fail?.say("바꾸지 못했어요") ?? "바꾸지 못했어요", error: true) }
            return
        }
        ofToast(on ? "자동응답을 켰어요" : "자동응답을 껐어요")
    }
    @ViewBuilder private func foot(_ room: OtRoom) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let at = room.detail?.firstAt.flatMap(OtFormat.date) { line(OtFormat.monthDay(at), "에 대화를 시작했어요") }
            if room.isDm { line(room.title, "님과의 1:1 채팅이에요.") }
            else if let name = room.createdByName { line(name, "님이 만든 채팅방이에요.") }
            else if room.isDefault { line("", "모든 사내 계정이 함께 있는 기본 채팅방이에요.") }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.top, 14)
    }
    private func line(_ strong: String, _ rest: String) -> some View {
        (Text(strong).font(.ft(12, .bold)).foregroundStyle(Color.ftInk3) + Text(rest).font(.ft(12, .regular)).foregroundStyle(Color.ftHint)).lineSpacing(5)
    }

    // MARK: 가는 곳

    private func media(_ kind: String) { RmNav.push("/chat/office/\(roomId)/media?kind=\(kind)") }
    private func panel(_ tab: String) { OtBoard.open(roomId: roomId, tab: tab) }
    /// 올려 둔 공지가 있으면 그 글로, 없으면 공지 글 모음
    private func notice(_ room: OtRoom) {
        guard let n = room.notice else { panel("notice"); return }
        OtStore.shared.open(roomId, .jump(id: n.id, at: n.createdAt))
    }
    private func remove(_ room: OtRoom) {
        Task {
            guard await FTDialog.ask("채팅방을 지울까요?", room.isMemo ? "나와의 채팅 글이 모두 사라져요." : "모든 대화상대에게서 이 방이 사라져요.\n되돌릴 수 없어요.", ok: "지우기"),
                  await store.delete(roomId: roomId) else { return }
            OtStore.shared.close(roomId)
        }
    }
}

/// 나가기 물어보기 — 서랍 · 설정이 같이 쓴다. reject = 초대 거부(다시 보이지 않음)
@MainActor
enum RmLeave {
    static func ask(_ room: OtRoom, reject: Bool = false) {
        Task {
            let title = reject ? "초대를 거부하고 나갈까요?" : room.isDm ? "1:1 채팅방을 나갈까요?" : "채팅방을 나갈까요?"
            let text = reject ? "이 방은 다시 보이지 않아요.\n새 글이 와도 알려 주지 않아요."
                : room.isDm ? "목록에서 사라져요.\n\(room.title)님이 새 메시지를 보내면 다시 보여요." : "목록에서 사라져요.\n새 글이 오면 다시 보여요."
            guard await FTDialog.ask(title, text, ok: "나가기"), await OtStore.shared.prefs(roomId: room.id, left: reject ? "reject" : "leave") else { return }
            OtStore.shared.close(room.id)
        }
    }
}

/// 대화상대 — 나 먼저, 그다음 가나다
private struct RmPeopleCard: View {
    let room: OtRoom
    var body: some View {
        let store = OtStore.shared, me = store.me.id
        let people = room.members.sorted { a, b in
            if (a.id == me) != (b.id == me) { return a.id == me }
            return a.name.compare(b.name, locale: Locale(identifier: "ko_KR")) == .orderedAscending
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) { Text("대화상대"); Text("\(people.count)").contentTransition(.numericText()) }
                .font(.ft(13, .bold)).foregroundStyle(Color.ftInk).padding(.horizontal, 14).padding(.bottom, 6)
            if store.canInvite, !room.isMemo, !room.isDm {
                Button { FTHaptic.tap(); RmNav.push("/chat/office/\(room.id)/invite") } label: {
                    HStack(spacing: 10) {
                        OfIcon("plus", 18, .ftBlue).frame(width: 38, height: 38).background(Color.ftBlueSoft, in: Circle())
                        Text("초대하기").ft(15, .semibold, .ftBlue, ls: -0.2)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).frame(height: 50)
                }
                .buttonStyle(FTRowPress())
            }
            ForEach(people) { m in row(m, me: m.id == me, profile: store.dm && !room.isDm && !room.isMemo && m.id != me) }
        }
        .padding(.top, 12).padding(.bottom, 6)
    }
    private func row(_ m: OtMember, me: Bool, profile: Bool) -> some View {
        HStack(spacing: 10) {
            Button { FTHaptic.tap(); OtProfile.show(m, roomId: room.id) } label: {
                HStack(spacing: 10) {
                    OtFace(m, 38)
                    if me { Text("나").ft(10, .bold, .white, ls: 0).frame(width: 16, height: 16).background(Color.ftMute, in: Circle()).padding(.trailing, -4) }
                    Text(m.name).ft(15, .regular, .ftInk, ls: -0.2).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14).frame(height: 50)
            }
            .buttonStyle(FTRowPress()).disabled(!profile).accessibilityLabel(profile ? "\(m.name) 프로필" : m.name)
            if me || room.isDm { RmLogin(text: m.login).padding(.trailing, 14) }
            else if !room.isMemo {
                Button { FTHaptic.tap(); OtStore.shared.open(room.id, .mention(m)) } label: {
                    OfIcon("userPlus", 16, .ftInk3).frame(width: 32, height: 28).ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .padding(.trailing, 14).frame(height: 50).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.92)).accessibilityLabel("\(m.name) 멘션")
            }
        }
    }
}

/// 첨부 그림 한 칸 — 사진은 파일 자리로 기억하고, 동영상은 첫 장면
struct RmThumb: View {
    let m: OtMessage
    let side: CGFloat
    var small = false
    @State private var image: UIImage?
    var body: some View {
        if m.isVideo { RmVideoThumb(m: m, small: small) } else {
            Color.ftFill
                // 넘친 그림이 옆 칸의 누르기를 가로채지 않게(잘라도 누르는 자리는 안 잘린다)
                .overlay { if let shown = image ?? hit { Image(uiImage: shown).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) } }
                .clipped()
                .task(id: m.id) {
                    guard hit == nil, let a = m.attachment else { return }
                    let got = await RmPicture.load(m, a, px: px)
                    withAnimation(.easeOut(duration: 0.18)) { image = got }
                }
        }
    }
    private var px: Int { Int(side * 4.5) }
    private var hit: UIImage? { m.attachment.flatMap { OtPictures.shared.cached($0.path, px: px) } }
}

/// 첨부 그림 받기 — 주소가 끝났으면 새로 받아서
enum RmPicture {
    static func load(_ m: OtMessage, _ a: OtAttachment, px: Int) async -> UIImage? {
        let got = await OtPictures.shared.load(a.path, px: px) { if let url = await OtSigned.url(a, m.attachmentURL) { return url }; return await OtSigned.renew(m) }
        if let got { return got }
        guard let fresh = await OtSigned.renew(m) else { return nil }
        return await OtPictures.shared.load(a.path, px: px) { fresh }
    }
}
