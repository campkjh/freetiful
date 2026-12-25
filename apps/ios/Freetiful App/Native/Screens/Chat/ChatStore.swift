import Observation
import SwiftUI
import UIKit

extension Notification.Name {
    /// 새 매칭 요청 · 응답이 왔다는 실시간 신호(userInfo = 서버가 준 값) — 요청 목록 · 대시보드가 바로 새로 받게
    static let ftMatchUpdated = Notification.Name("ftMatchUpdated")
}

/// 채팅의 한 곳 — 방 목록 · 실시간 연결 · 방마다의 대화. 목록과 대화방이 같은 것을 본다(웹 chat.store.ts 의 규칙 그대로)
@MainActor
@Observable
final class ChatStore {
    static let shared = ChatStore()

    private(set) var rooms: [ChatRoom] = [] { didSet { if rooms != oldValue { roomsChanged() } } }
    /// 서버 목록을 한 번이라도 받았다
    private(set) var loaded = false
    private(set) var failed = false
    private(set) var hasMore = false
    /// 상대가 치는 중인 방(목록의 점 세 개) — 신호가 끊겨도 8초 뒤 사라진다
    private(set) var typing: Set<String> = []
    /// 열려 있는 방 — 두 칸이면 목록의 고른 표시
    private(set) var openId: String?
    let flags = ChatFlags()

    @ObservationIgnored private(set) var socket: FTSocket?
    @ObservationIgnored private var threads: [String: ChatThread] = [:]
    @ObservationIgnored private var recent: [String] = []
    /// 지금 보이는 방 화면들 — 넘어가는 중이나 같은 방이 두 겹일 때는 둘. 마지막 것이 보고 있는 방
    @ObservationIgnored private var looking: [String] = []
    private var visibleId: String? { looking.last }
    /// 살아 있는 방 화면 수(가려진 것까지)
    @ObservationIgnored private var alive: [String: Int] = [:]
    /// 방마다 내가 본 마지막 글의 서버 시각 — 목록이 늦게 와도 '새 메시지'로 되돌리지 않는다
    @ObservationIgnored private var seen: [String: Date] = [:]
    /// 방금 기기에서 바꾼 방(늦게 온 옛 목록이 덮지 않게)
    @ObservationIgnored private var touched: [String: Date] = [:]
    @ObservationIgnored private var typingUntil: [String: Date] = [:]
    /// 방금 지운 방 — 지우기 전에 떠난 목록이 늦게 와서 되살리지 않게
    @ObservationIgnored private var gone: [String: Date] = [:]
    /// 방이 있던 사람에게 빈 목록이 오기 시작한 때
    @ObservationIgnored private var emptySince: Date?
    @ObservationIgnored private var fetchedAt = Date.distantPast
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var refreshWork: DispatchWorkItem?
    @ObservationIgnored private var readWork: DispatchWorkItem?
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private var booted = false

    var me: String { FTSession.shared.user?.id ?? "" }

    // MARK: 시작

    /// 앱이 켜질 때 한 번. 어느 화면에 있든 실시간은 붙어 있어야 새 글 · 뱃지가 바로 온다
    func boot() {
        guard !booted else { return }
        booted = true
        let center = NotificationCenter.default
        center.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ChatStore.shared.reset(); ChatStore.shared.start() }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ChatStore.shared.wake() }
        }
        readCache()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { self.start() }
    }

    private func start() {
        guard FTSession.shared.isLoggedIn else { return }
        readCache()
        connect()
    }

    /// 사람이 바뀌면 앞 사람 것을 남기지 않는다
    private func reset() {
        socket?.disconnect()
        socket = nil
        refreshWork?.cancel(); readWork?.cancel(); saveWork?.cancel(); running?.cancel()
        running = nil
        threads = [:]; recent = []; seen = [:]; touched = [:]; typingUntil = [:]; gone = [:]; emptySince = nil
        rooms = []; typing = []; openId = nil; looking = []; alive = [:]
        loaded = false; failed = false; hasMore = false; fetchedAt = .distantPast
        flags.reload()
        FTBadges.shared.chat = 0
    }

    private func readCache() {
        guard FTSession.shared.isLoggedIn, rooms.isEmpty, let hit = FTCache.shared.read("chat.rooms", user: true) else { return }
        rooms = hit.j.arr.compactMap(ChatRoom.init)
    }

    private func wake() {
        guard FTSession.shared.isLoggedIn else { return }
        socket?.wake()
        if let id = visibleId { markRead(id); Task { await threads[id]?.refresh() } }
        Task { await loadRooms() }
    }

    // MARK: 목록

    func loadRooms(force: Bool = false) async {
        guard let user = FTSession.shared.user?.id else { return }
        if !force, loaded, Date().timeIntervalSince(fetchedAt) < 5 { return }
        if let running {
            await running.value
            if !force { return }
        }
        let task = Task { await fetch(user) }
        running = task
        await task.value
        if running == task { running = nil }
    }

    private func fetch(_ user: String) async {
        let asked = Date()
        do {
            let j = try await FTAPI.get("/chat/rooms", ["limit": 50, "withTotal": "false"], fresh: true)
            guard user == me else { return }
            apply(j.rows.compactMap(ChatRoom.init), more: j.hasMore.bool, asked: asked)
            fetchedAt = Date()
            failed = false
        } catch {
            guard user == me, !(error is CancellationError) else { return }
            failed = rooms.isEmpty
        }
    }

    /// 목록 끝 — 쉰 개보다 오래된 방 이어 받기
    @ObservationIgnored private var paging = false
    func loadMoreRooms() async {
        guard hasMore, !paging else { return }
        paging = true
        defer { paging = false }
        let page = rooms.count / 50 + 1, asked = Date()
        guard let j = try? await FTAPI.get("/chat/rooms", ["limit": 50, "page": page, "withTotal": "false"], fresh: true) else { return }
        let known = Set(rooms.map(\.id))
        rooms = sorted(rooms + j.rows.compactMap(ChatRoom.init).filter { !known.contains($0.id) && !isGone($0.id, asked) }.map(withReads))
        hasMore = j.hasMore.bool
    }

    private func isGone(_ id: String, _ asked: Date) -> Bool { gone[id].map { $0 >= asked } ?? false }

    /// 남은 방이 없다 — 기기에 적어 둔 목록도 비운다(다음에 켤 때 지운 방이 되살아나지 않게)
    private func forgetList() {
        saveWork?.cancel()
        FTCache.shared.remove("chat.rooms", user: true)
        FTStore.set("chat.had", "")
    }

    private func apply(_ got: [ChatRoom], more: Bool, asked: Date) {
        // 빈 응답인데 방이 있던 사람이면 믿지 않는다(서버가 잠깐 비워 보낸 것 — 목록이 통째로 사라지던 문제).
        // 1분 반 넘게 계속 비어 있으면 다른 기기에서 모두 지운 것
        if got.isEmpty, !rooms.isEmpty || FTStore.string("chat.had") == me {
            loaded = true
            let since = emptySince ?? asked
            emptySince = since
            guard Date().timeIntervalSince(since) > 90 else { return }
            forgetList()
        }
        if !got.isEmpty { emptySince = nil }
        let fresh = got.filter { !isGone($0.id, asked) }
        let old = Dictionary(rooms.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var next = fresh.map { room -> ChatRoom in
            guard let mine = old[room.id], let at = touched[room.id], at > asked.addingTimeInterval(-1.5), (mine.lastAt ?? .distantPast) > (room.lastAt ?? .distantPast) else { return withReads(room) }
            var kept = room
            kept.last = mine.last; kept.mine = mine.mine; kept.theirs = mine.theirs; kept.lastAt = mine.lastAt; kept.unread = mine.unread
            return withReads(kept)
        }
        if more, let oldest = fresh.last?.lastAt {
            let got = Set(fresh.map(\.id))
            next += rooms.filter { !got.contains($0.id) && ($0.lastAt ?? .distantPast) < oldest }
            if next.count == fresh.count { hasMore = true }
        } else { hasMore = false }
        rooms = sorted(next)
        loaded = true
        if !next.isEmpty { FTStore.set("chat.had", me) }
    }

    private func withReads(_ room: ChatRoom) -> ChatRoom {
        guard room.unread > 0 else { return room }
        let read = isReading(room.id) || (seen[room.id].map { $0 >= (room.lastAt ?? .distantFuture) } ?? false)
        guard read else { return room }
        var next = room
        next.unread = 0
        return next
    }
    private func sorted(_ list: [ChatRoom]) -> [ChatRoom] {
        list.enumerated().sorted { a, b in
            let x = a.element.lastAt ?? .distantPast, y = b.element.lastAt ?? .distantPast
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
    }

    private func roomsChanged() {
        FTBadges.shared.chat = rooms.reduce(0) { $0 + $1.unread }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.rooms.isEmpty else { return }
            FTCache.shared.write("chat.rooms", J(self.rooms.prefix(60).map(\.json)), user: true)
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func change(_ id: String, _ edit: (inout ChatRoom) -> Void) {
        guard let i = rooms.firstIndex(where: { $0.id == id }) else { return }
        var room = rooms[i]
        edit(&room)
        guard room != rooms[i] else { return }
        if room.lastAt != rooms[i].lastAt {
            var next = rooms
            next[i] = room
            rooms = sorted(next)
        } else { rooms[i] = room }
    }

    func room(_ id: String) -> ChatRoom? { rooms.first { $0.id == id } }

    // MARK: 알림 끄기 · 삭제

    func setMuted(_ id: String, _ muted: Bool) {
        change(id) { $0.muted = muted }
        threads[id]?.muted = muted
        FTToast.show(muted ? "이 채팅방 알림을 껐어요" : "이 채팅방 알림을 켰어요")
        let user = me
        Task {
            do { _ = try await FTAPI.patch("/chat/rooms/\(id)/mute", ["muted": muted]) } catch {
                guard user == me else { return }
                change(id) { $0.muted = !muted }
                threads[id]?.muted = !muted
                FTToast.show("알림 설정을 바꾸지 못했어요", error: true)
            }
        }
    }

    /// 내 목록에서만 사라진다(상대 방은 그대로)
    func delete(_ id: String) async throws {
        _ = try await FTAPI.delete("/chat/rooms/\(id)")
        gone[id] = Date()
        rooms.removeAll { $0.id == id }
        if rooms.isEmpty { forgetList() }
        threads[id] = nil
        FTCache.shared.remove("chat.m.\(id)", user: true)
    }

    // MARK: 방 열기 · 읽음

    func thread(_ id: String) -> ChatThread {
        recent.removeAll { $0 == id }
        recent.append(id)
        if let hit = threads[id] { return hit }
        let thread = ChatThread(id)
        threads[id] = thread
        // 오래 안 본 방은 비운다(밑에 깔려 있거나 보내는 중인 것이 있으면 남긴다)
        if recent.count > 12, let old = recent.first(where: { $0 != openId && $0 != id && alive[$0] == nil && threads[$0]?.isBusy != true }) {
            recent.removeAll { $0 == old }
            threads[old] = nil
        }
        return thread
    }

    func isReading(_ id: String) -> Bool { visibleId == id && UIApplication.shared.applicationState != .background }

    func opened(_ id: String) { alive[id, default: 0] += 1 }
    func closed(_ id: String) {
        let left = (alive[id] ?? 1) - 1
        alive[id] = left > 0 ? left : nil
        if left <= 0, openId == id { openId = nil }
    }

    /// 방이 화면에 보이기 시작했다
    func enter(_ id: String) {
        looking.append(id)
        openId = id
        socket?.emit("joinRoom", ["roomId": id])
        note(id)
        change(id) { $0.unread = 0 }
        Task { _ = try? await FTAPI.post("/chat/rooms/\(id)/read") }
    }
    func leave(_ id: String) {
        guard let at = looking.lastIndex(of: id) else { return }
        note(id)
        looking.remove(at: at)
        if !looking.contains(id) { socket?.emit("leaveRoom", ["roomId": id]) }
    }

    private func note(_ id: String, _ at: Date? = nil) {
        guard let at = at ?? room(id)?.lastAt else { return }
        seen[id] = max(seen[id] ?? .distantPast, at)
    }

    private func markRead(_ id: String) {
        guard isReading(id) else { return }
        note(id)
        if socket?.isConnected == true { socket?.emit("markRead", ["roomId": id]) }
        else { Task { _ = try? await FTAPI.post("/chat/rooms/\(id)/read") } }
        change(id) { $0.unread = 0 }
    }

    // MARK: 보낸 글을 목록에

    func sent(_ id: String, _ line: ChatRoom.Line, system: Bool) {
        touched[id] = Date()
        change(id) { room in
            room.last = line
            if !system { room.mine = line }
            room.lastAt = max(line.at ?? Date(), room.lastAt ?? .distantPast)
            room.unread = 0
        }
    }
    func refreshSoon(_ delay: Double = 0.25) {
        refreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in Task { await self?.loadRooms(force: true) } }
        refreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: 실시간

    /// 가짜 서버로 볼 때는 -mockSocket 이 있을 때만 붙는다(가짜 로그인으로 진짜 서버에 붙지 않게)
    private static var socketURL: String? {
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-mockSocket"), i + 1 < args.count { return args[i + 1] }
        #endif
        return FTAPI.isMock ? nil : FTAPI.directBase
    }

    private func connect() {
        if let socket { socket.connect(); return }
        guard let url = Self.socketURL else { return }
        let s = FTSocket(url: url, namespace: "/chat") { await FTTokenBox.shared.access }
        socket = s
        var again = false, settle: DispatchWorkItem?
        s.onConnect = { [weak self, weak s] in
            guard let self else { return }
            if let id = self.visibleId { s?.emit("joinRoom", ["roomId": id]) }
            // 처음 붙는 것이면 이미 열어 둔 방만 — 글을 받은 뒤 붙기까지의 틈에 온 글
            let first = !again
            again = true
            if first, self.visibleId == nil { return }
            // 끊겨 있던 사이의 글 — 붙자마자 또 끊기는 때가 있어 잠깐 버틴 뒤에만 새로 받는다
            settle?.cancel()
            let work = DispatchWorkItem { [weak self, weak s] in
                guard let self, s?.isConnected == true else { return }
                if let id = self.visibleId { Task { await self.threads[id]?.refresh() } }
                if !first { self.refreshSoon(0) }
            }
            settle = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }
        s.on("newMessage") { [weak self] in self?.received($0) }
        for event in ["roomUpdated", "unreadUpdate", "dashboardUpdated"] { s.on(event) { [weak self] _ in self?.refreshSoon(0.12) } }
        s.on("matchUpdated") { NotificationCenter.default.post(name: .ftMatchUpdated, object: nil, userInfo: ["data": $0]) }
        s.on("messageEdited") { [weak self] j in
            guard let id = j.id.text else { return }
            self?.each(j.roomId.text) { $0.edited(id, j.content.str) }
        }
        s.on("messageDeleted") { [weak self] j in
            guard let id = j.messageId.text else { return }
            self?.each(j.roomId.text) { $0.removed(id) }
        }
        s.on("reactionUpdate") { [weak self] j in
            self?.each(nil) { $0.reacted(j.messageId.str, by: j.userId.str, j.emoji.str, added: j.action.str == "added") }
        }
        s.on("userRead") { [weak self] j in
            guard let self, let user = j.userId.text, user != self.me, let id = j.roomId.text ?? self.visibleId else { return }
            self.threads[id]?.partnerRead()
        }
        s.on("userTyping") { [weak self] j in
            guard let self, j.userId.text != self.me, let id = j.roomId.text ?? self.visibleId else { return }
            self.threads[id]?.setPartnerTyping(j.isTyping.bool)
        }
        s.on("roomTyping") { [weak self] j in
            guard let self, j.userId.text != self.me, let id = j.roomId.text else { return }
            self.setTyping(id, j.isTyping.bool)
        }
        s.on("profileUpdated") { [weak self] in self?.profileChanged($0) }
        s.connect()
    }

    private func each(_ roomId: String?, _ run: (ChatThread) -> Void) {
        if let roomId { if let t = threads[roomId] { run(t) } } else { threads.values.forEach(run) }
    }

    private func received(_ j: J) {
        guard let id = j.roomId.text, let message = ChatMessage(j) else { return }
        let mine = message.senderId == me
        threads[id]?.receive(message)
        touched[id] = Date()
        if !mine {
            setTyping(id, false)
            if isReading(id) {
                note(id, message.at)
                readWork?.cancel()
                let work = DispatchWorkItem { [weak self] in self?.markRead(id) }
                readWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
            }
        }
        guard room(id) != nil else { refreshSoon(0.05); return }
        let line = ChatRoom.Line(id: message.id, senderId: message.senderId, type: j.type.text ?? "text", content: message.content, at: message.at)
        change(id) { room in
            let again = room.last?.id == message.id
            room.last = line
            if message.kind != .system { if mine { room.mine = line } else { room.theirs = line } }
            room.lastAt = message.at
            if mine || isReading(id) { room.unread = 0 } else if !again { room.unread += 1 }
        }
    }

    private func setTyping(_ id: String, _ on: Bool) {
        guard on else { typingUntil[id] = nil; if typing.contains(id) { typing.remove(id) }; return }
        typingUntil[id] = Date().addingTimeInterval(8)
        if !typing.contains(id) { typing.insert(id) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.1) { [weak self] in
            guard let self, let until = self.typingUntil[id], until <= Date() else { return }
            self.setTyping(id, false)
        }
    }

    private func profileChanged(_ j: J) {
        guard let user = j.userId.text else { return }
        for room in rooms where room.userId == user {
            change(room.id) { r in
                if let name = j.name.text { r.name = name }
                if j.profileImageUrl.exists { r.image = j.profileImageUrl.text }
            }
        }
        threads.values.forEach { $0.partnerChanged(user, name: j.name.text, image: j.profileImageUrl.exists ? .some(j.profileImageUrl.text) : nil) }
    }
}

/// 고정 · 보관 · 숨김 — 서버에 자리가 없어 이 기기에 사람마다 기억한다
@MainActor
@Observable
final class ChatFlags {
    private(set) var pinned: Set<String> = []
    private(set) var archived: Set<String> = []
    private(set) var hidden: Set<String> = []

    init() { reload() }

    private func key(_ name: String) -> String { "chat.\(name).\(FTSession.shared.user?.id ?? "")" }
    func reload() {
        pinned = Set(FTStore.list(key("pinned"))); archived = Set(FTStore.list(key("archived"))); hidden = Set(FTStore.list(key("hidden")))
    }
    func togglePin(_ id: String) { pinned.formSymmetricDifference([id]); FTStore.set(key("pinned"), Array(pinned)) }
    func toggleArchive(_ id: String) { archived.formSymmetricDifference([id]); FTStore.set(key("archived"), Array(archived)) }
    func toggleHide(_ id: String) { hidden.formSymmetricDifference([id]); FTStore.set(key("hidden"), Array(hidden)) }
}
