import Observation
import UIKit

/// 방 하나의 글 — 첫 목록(읽음 표시) · 3초마다 바뀐 것 · 옛 글 · 그 시각까지 이어 받기 · 보내는 중인 글 합치기.
/// 사내 톡방은 실시간 연결이 없어 되풀이해 묻는다. 규칙은 웹 chat/useRoomFeed.ts 그대로
@MainActor
@Observable
final class OtTalk {
    let roomId: String
    enum State { case loading, ready, notReady, gone, login }
    private(set) var state = State.loading
    private(set) var hasMore = false
    private(set) var v2 = true
    /// 방을 열 때 안 읽은, 나를 언급한 글
    private(set) var mentionHits: [OtMentionHit] = []
    /// 글이 하나도 없는 방인가(첫 목록을 받은 뒤)
    private(set) var isEmpty = false

    @ObservationIgnored private(set) var messages: [OtMessage] = []
    @ObservationIgnored private(set) var issues: [String: OtIssue] = [:]
    @ObservationIgnored private(set) var reads: [String: Date] = [:]
    /// 움직임 없이 놓을 글(첫 목록 · 옛 글). 여기 없는 것은 방금 온 것
    @ObservationIgnored private(set) var still: Set<String> = []
    /// 기기에 남긴 것을 보여 주는 중 — 첫 목록을 받으면 통째로 바뀐다
    @ObservationIgnored private(set) var fromCache = false

    /// 지금 이 방을 그리는 화면
    @ObservationIgnored weak var holder: OtRoomModel?
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onFresh: (([OtMessage]) -> Void)?
    @ObservationIgnored var onCommand: ((OtCommand) -> Void)?
    /// 옛 글을 끼우기 전에 글자 자리를 조금씩 미리 잰다(화면이 건다)
    @ObservationIgnored var warm: (([OtMessage]) async -> Void)?
    /// 방 화면이 뜨면 할 일
    @ObservationIgnored var waiting: [OtCommand] = []

    @ObservationIgnored private var cursor: String?
    @ObservationIgnored private var rev = ""
    @ObservationIgnored private var polling = false
    /// 목록을 통째로 바꾼 횟수 — 그 전에 떠난 옛 글 응답은 버린다(붙이면 사이가 빈다)
    @ObservationIgnored private var epoch = 0
    private struct Rewind { var at: String, floor: String, ids: Set<String> }
    /// 옛 글을 받는 동안 바뀐 것(공감 · AI)을 다음 폴이 다시 읽게
    @ObservationIgnored private var rewind: Rewind?
    @ObservationIgnored private var older = false
    /// 보내는 중 · 못 보낸 글의 원래 내용
    @ObservationIgnored private var outbox: [String: OtOutgoing] = [:]
    @ObservationIgnored private var line: Task<Void, Never>?
    /// 쓰던 글 — 방을 나갔다 와도 남는다(기기에는 적지 않는다)
    @ObservationIgnored var draft = ""
    /// 화면이 떠 있는 수
    @ObservationIgnored var screens = 0

    init(_ id: String) {
        roomId = id
        guard let hit = FTCache.shared.read(Self.cacheKey(id), user: true) else { return }
        messages = hit.j.messages.arr.map(OtMessage.init)
        issues = Dictionary(hit.j.issues.arr.map { let i = OtIssue($0); return (i.messageId, i) }, uniquingKeysWith: { _, b in b })
        still = Set(messages.map(\.key))
        fromCache = !messages.isEmpty
    }
    var me: String { OtStore.shared.me.id }
    var isIdle: Bool { screens == 0 && outbox.isEmpty }
    /// 첫 목록을 받았다
    var loaded: Bool { state != .loading }

    func flush() {
        guard let run = onCommand, !waiting.isEmpty else { return }
        let list = waiting
        waiting = []
        list.forEach(run)
    }

    // MARK: 합치기

    /// 받은 글 끼우기 — 같은 client_id 의 보내던(못 보낸) 글은 서버 것으로 바뀐다
    private static func merge(_ prev: [OtMessage], _ incoming: [OtMessage]) -> [OtMessage] {
        guard !incoming.isEmpty else { return prev }
        var map = Dictionary(prev.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        let waiting = prev.filter { $0.pending || $0.failed }
        for m in incoming {
            if let c = m.clientId { for p in waiting where p.clientId == c && p.id != m.id { map[p.id] = nil } }
            if m.deleted { map[m.id] = nil } else { map[m.id] = m }
        }
        return map.values.sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id < $1.id }
    }
    private var firstSent: OtMessage? { messages.first { !$0.pending && !$0.failed } }
    /// 받을 옛 글이 남았을 때만 — 화면이 가진 가장 옛 글(그보다 옛 글의 변화는 받지 않는다)
    private var floor: String? { hasMore ? firstSent?.createdAt : nil }

    private func set(_ next: [OtMessage]) {
        messages = next
        let empty = loaded && next.isEmpty
        if isEmpty != empty { isEmpty = empty }
    }
    private func take(_ list: [J]) { for j in list { let i = OtIssue(j); issues[i.messageId] = i } }
    private func note(_ at: String?, _ list: [OtMessage]) {
        guard let at, let head = list.first?.createdAt else { return }
        let ids = Set(list.map(\.id))
        rewind = rewind.map { Rewind(at: min($0.at, at), floor: min($0.floor, head), ids: ids) } ?? Rewind(at: at, floor: head, ids: ids)
    }

    // MARK: 받기

    /// 방이 보이는 동안 3초마다. first = 방을 막 열었다(읽음 표시 · 안 읽은 언급)
    func poll(first: Bool = false) async {
        guard !polling else { return }
        polling = true
        defer { polling = false }
        var restart = first
        // 두 바퀴까지 — 밀린 변화가 너무 많으면 서버가 '처음부터 다시'를 준다
        for _ in 0..<2 {
            let initial = restart || cursor == nil
            var body: [String: Any] = ["room_id": roomId]
            let back = initial ? nil : rewind
            var covered = false
            if initial { body["mark_read"] = true }
            else {
                body["after"] = back.map { min($0.at, cursor!) } ?? cursor!
                body["can_reset"] = true
                if let floor { body["oldest"] = floor }
                covered = back.map { b in floor.map { $0 <= b.floor } ?? true || messages.contains { b.ids.contains($0.id) } } ?? false
            }
            let r = await OfficeAPI.call("list", body, timeout: 15)
            guard let j = r.j else {
                guard let f = r.fail else { return }
                if f.code == "NOT_READY" { finish(.notReady) } else if f.status == 404 || f.code == "NO_ROOM" { finish(.gone) } else if f.status == 401 { finish(.login) }
                return
            }
            if j.reset.bool { cursor = nil; rewind = nil; restart = true; continue }
            if let c = j.cursor.text { cursor = c }
            if initial || (back != nil && covered) { rewind = nil }
            if let on = j.features.v2.b, on != v2 { v2 = on }
            var moved = initial || state != .ready || !j.issues.arr.isEmpty
            for (id, at) in OtRoom.reads(j.reads) where reads[id].map({ $0 < at }) ?? true { reads[id] = at; moved = true }
            var incoming = j.messages.arr.map(OtMessage.init)
            for m in incoming where m.deleted { seenMention(m.id) }
            if initial {
                let add = j.mention_hits.arr.map { OtMentionHit(id: $0.id.str, at: $0.at.str) }.filter { h in !mentionHits.contains { $0.id == h.id } }
                if !add.isEmpty { mentionHits += add }
                epoch += 1
                hasMore = j.has_more.bool
                fromCache = false
                still.formUnion(incoming.map(\.key))
                state = .ready
                set(Self.merge(messages.filter { $0.pending || $0.failed }, incoming))
            } else {
                let known = Set(messages.map(\.key)), edge = floor
                if let edge { incoming = incoming.filter { known.contains($0.key) || $0.createdAt >= edge } }
                let news = incoming.filter { !$0.deleted && !known.contains($0.key) && $0.senderId != me }
                set(Self.merge(messages, incoming))
                if !news.isEmpty {
                    onFresh?(news)
                    Task { _ = await OfficeAPI.call("read", ["room_id": self.roomId], timeout: 6) }
                }
            }
            take(j.issues.arr)
            // 달라진 것이 없는 폴은 화면을 건드리지 않는다
            if moved || !incoming.isEmpty { onChange?() }
            if let last = messages.last(where: { !$0.pending && !$0.failed }), initial || !incoming.isEmpty { OtStore.shared.noteLast(last) }
            if initial || !incoming.isEmpty { save() }
            // 방 이름 · 공지 · 대화상대가 바뀌었다
            if let next = j.room_rev.text, next != rev { rev = next; Task { await self.loadDetail() } }
            else if initial, OtStore.shared.room(roomId)?.hasDetail != true { Task { await self.loadDetail() } }
            return
        }
    }
    private func finish(_ s: State) { if state != s { state = s; onChange?() } }

    /// 방 정보. 없어진 방이면 상태가 바뀐다
    func loadDetail() async {
        if await OtStore.shared.loadDetail(roomId) == false { finish(.gone) }
        for (id, at) in OtStore.shared.room(roomId)?.detail?.reads ?? [:] where reads[id].map({ $0 < at }) ?? true { reads[id] = at }
        onChange?()
    }

    /// 옛 글 60개. 새로 붙은 것이 있으면 true
    @discardableResult
    func loadOlder() async -> Bool {
        guard hasMore, !older, let first = firstSent else { return false }
        older = true
        defer { older = false }
        let e = epoch
        guard let j = await OfficeAPI.call("list", ["room_id": roomId, "before": first.createdAt], timeout: 15).j else {
            // 끊긴 동안 스크롤할 때마다 되묻지 않게
            try? await Task.sleep(for: .seconds(2))
            return false
        }
        guard e == epoch else { return false }
        let list = j.messages.arr.map(OtMessage.init)
        await warm?(list)
        guard e == epoch else { return false }
        let have = Set(messages.map(\.id)), more = list.contains { !have.contains($0.id) }
        still.formUnion(list.map(\.key))
        hasMore = list.count >= 60 && more
        if messages.contains(where: { $0.id == first.id }) { set(Self.merge(messages, list)) }
        take(j.issues.arr)
        note(j.cursor.text, list)
        onChange?()
        return more
    }

    enum Reach { case ok, far, error, stale }
    /// 그 시각부터 지금 가진 가장 옛 글까지 이어 받기(검색 · 공지 · 날짜 · 캘린더 바로가기)
    func loadFrom(_ at: String, isCurrent: () -> Bool) async -> Reach {
        let e = epoch, first = firstSent
        if let first, first.createdAt <= at { return .ok }
        var before = first?.createdAt ?? FTDate.isoString(Date().addingTimeInterval(60)), anchor = first?.id
        guard let date = OtFormat.date(at) else { return .error }
        let from = FTDate.isoString(date.addingTimeInterval(-1))
        for _ in 0..<3 {
            let r = await OfficeAPI.call("list", ["room_id": roomId, "before": before, "from": from], timeout: 20)
            guard isCurrent() else { return .stale }
            guard let j = r.j, e == epoch else { return .error }
            let list = j.messages.arr.map(OtMessage.init)
            await warm?(list)
            guard isCurrent() else { return .stale }
            guard e == epoch else { return .error }
            still.formUnion(list.map(\.key))
            if anchor == nil || messages.contains(where: { $0.id == anchor }) { set(Self.merge(messages, list)) }
            take(j.issues.arr)
            note(j.cursor.text, list)
            onChange?()
            guard let head = list.first, j.reached.b == false else { return .ok }
            before = head.createdAt; anchor = head.id
        }
        hasMore = true
        return .far
    }

    func seenMention(_ id: String) { if mentionHits.contains(where: { $0.id == id }) { mentionHits.removeAll { $0.id == id } } }
    func addMentions(_ list: [OtMessage]) {
        let add = list.filter { m in OtMention.calls(m, me: me) && !mentionHits.contains { $0.id == m.id } }.map { OtMentionHit(id: $0.id, at: $0.createdAt) }
        if !add.isEmpty { mentionHits = (mentionHits + add).sorted { $0.at < $1.at } }
    }

    // MARK: 첫 그림 기억

    private static func cacheKey(_ id: String) -> String { "office.room." + id }
    static func dropCache(_ id: String) { FTCache.shared.remove(cacheKey(id), user: true) }
    /// 마지막 40개. 비밀번호가 들었을 만한 글은 같은 길이의 점으로 가려 남긴다
    private func save() {
        let list = messages.filter { !$0.pending && !$0.failed }.suffix(40).map { m -> [String: Any] in
            var x = m
            if OtRules.secretive(m) {
                x.body = String(m.body.map { $0.isWhitespace ? $0 : "•" })
                x.reply = nil
            }
            if let q = x.reply, OtRules.secretive(q.body) { x.reply?.body = "••••" }
            return x.dict
        }
        let cards = list.compactMap { ($0["id"] as? String).flatMap { issues[$0]?.dict } }
        FTCache.shared.write(Self.cacheKey(roomId), J(["messages": Array(list), "issues": cards] as [String: Any]), user: true)
    }

    // MARK: 보내기

    /// 글 · 파일 보내기 — 바로 보이고, 못 보내면 그 자리에 남아 다시 보낼 수 있다
    func send(_ out: OtOutgoing) {
        guard !out.text.isEmpty || out.attachment != nil || out.upload != nil else { return }
        let store = OtStore.shared, room = store.room(roomId)
        let others = (room?.members ?? []).filter { $0.id != me }
        let mentions = out.text.isEmpty || room?.isDm == true ? [:] : OtMention.fields(out.text, others: others, memberCount: room.map { $0.hasDetail ? $0.members.count : $0.memberCount }, isDm: false)
        let local = OtMessage(local: out.clientId, room: roomId, me: store.me, body: out.text, category: out.hasFile ? .free : out.category, picked: out.picked,
                              attachment: out.attachment ?? out.upload?.preview, reply: out.reply, mentions: mentions["mentions"] as? [String] ?? [])
        outbox[local.id] = out
        set(messages + [local])
        onChange?()
        var body: [String: Any] = ["room_id": roomId, "text": out.text, "category": out.hasFile ? "free" : out.category.rawValue,
                                   "category_source": out.picked && !out.hasFile ? "user" : "auto", "client_id": out.clientId]
        if v2, let reply = out.reply { body["reply_to_id"] = reply.id }
        if v2 { body.merge(mentions) { _, b in b } }
        if let device = store.device { body["device_onesignal_id"] = device }
        // 파일은 고른 차례대로 하나씩, 글은 기다리지 않고
        if out.upload == nil { Task { await self.deliver(local.id, out, body) } }
        else {
            let before = line
            line = Task { await before?.value; await self.deliver(local.id, out, body) }
        }
    }

    private func deliver(_ local: String, _ out: OtOutgoing, _ body: [String: Any]) async {
        guard outbox[local] != nil else { return }
        var body = body, file = out.attachment
        if let upload = out.upload {
            do { file = try await upload.run() } catch {
                fail(local, (error as? OtUpload.Failure)?.text ?? "파일을 올리지 못했어요")
                return
            }
            // 올리는 사이 [보내지 않기]를 눌렀다
            guard outbox[local] != nil else { return }
            // 못 보내 다시 보낼 때 또 올리지 않게
            outbox[local]?.attachment = file
        }
        if let file { body["attachment"] = file.dict }
        let r = await OfficeAPI.call("send", body, timeout: 15)
        guard let j = r.j, j.message.isObject else { fail(local, r.fail?.say("전송이 확인되지 않았어요") ?? "전송이 확인되지 않았어요"); return }
        let m = OtMessage(j.message)
        outbox[local] = nil
        still.insert(m.key)
        if let file, file.kind != .gif { OtRecentFiles.remember(m.attachment?.path == file.path ? m.attachment! : file) }
        if hasMore, let head = firstSent, m.createdAt < head.createdAt {
            // 서버가 이미 받아 둔 옛 글을 돌려줬다 — 끼우면 사이가 비므로 보내던 말풍선만 거둔다
            if j.duplicate.bool { ofToast("이미 보내진 글이에요 — 위쪽 원래 자리에 있어요") }
            set(messages.filter { !(($0.pending || $0.failed) && $0.clientId == m.clientId) })
        } else { set(Self.merge(messages, [m])) }
        onChange?()
        OtStore.shared.noteLast(m)
        save()
    }
    private func fail(_ local: String, _ text: String) {
        // 답은 못 받았지만 서버에는 들어가 그사이 받은 목록의 글로 바뀌었다
        guard let i = messages.firstIndex(where: { $0.id == local }) else { outbox[local] = nil; return }
        messages[i].pending = false; messages[i].failed = true
        onChange?()
        ofToast(text, error: true)
    }
    /// 다시 보내기 — 같은 번호로 보내 서버에 이미 들어갔으면 두 번 올라가지 않는다
    func retry(_ m: OtMessage) {
        guard let out = outbox[m.id] else { return }
        drop(m.id)
        send(out)
    }
    func discard(_ m: OtMessage) {
        outbox[m.id]?.upload?.cancel()
        drop(m.id)
    }
    private func drop(_ id: String) {
        outbox[id] = nil
        set(messages.filter { $0.id != id })
        onChange?()
    }
    /// 보내는 중인 파일(진행률 · 미리 보는 그림)
    func upload(_ m: OtMessage) -> OtUpload? { outbox[m.id]?.upload }

    // MARK: 글마다의 일

    private func patch(_ id: String, _ change: (inout OtMessage) -> Void) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[i])
        onChange?()
    }
    func react(_ m: OtMessage, _ emoji: String) {
        guard v2, !m.pending, !m.failed else { return }
        FTHaptic.tap()
        let me = me
        patch(m.id) { $0.reactions = OtReact.toggle($0.reactions, emoji, me) }
        Task {
            let r = await OfficeAPI.call("react", ["id": m.id, "emoji": emoji], timeout: 15)
            if let j = r.j { self.patch(m.id) { $0.reactions = OtMessage.reactions(j.reactions) } }
            else { self.patch(m.id) { $0.reactions = OtReact.toggle($0.reactions, emoji, me) }; ofToast(r.fail?.say("공감하지 못했어요") ?? "공감하지 못했어요", error: true) }
        }
    }
    func bookmark(_ m: OtMessage) async {
        let on = OtStore.shared.room(roomId)?.prefs.bookmarks.contains(m.id) != true
        let r = await OfficeAPI.call("bookmark", ["room_id": roomId, "id": m.id, "on": on], timeout: 15)
        guard let j = r.j else { ofToast(r.fail?.say("책갈피를 바꾸지 못했어요") ?? "책갈피를 바꾸지 못했어요", error: true); return }
        OtStore.shared.patchDetail(roomId) { $0.prefs.bookmarks = j.bookmarks.strings }
        onChange?()
        ofToast(on ? "책갈피를 설정했어요" : "책갈피를 해제했어요")
    }
    /// 공지로 올리기(nil = 내리기)
    func notice(_ m: OtMessage?) async {
        let r = await OfficeAPI.call("room_update", ["room_id": roomId, "notice_message_id": m?.id as Any? ?? NSNull()], timeout: 15)
        guard r.j != nil else { ofToast(r.fail?.say("공지를 바꾸지 못했어요") ?? "공지를 바꾸지 못했어요", error: true); return }
        ofToast(m == nil ? "공지를 내렸어요" : "공지로 올렸어요")
        await loadDetail()
    }
    func memo(_ m: OtMessage) async {
        let r = await OfficeAPI.call("memo", ["id": m.id], timeout: 15)
        guard r.j != nil else { ofToast(r.fail?.say("보내지 못했어요") ?? "보내지 못했어요", error: true); return }
        ofToast("나와의 채팅에 보냈어요")
        await OtStore.shared.refresh()
    }
    func remove(_ m: OtMessage) async {
        let r = await OfficeAPI.call("delete", ["id": m.id], timeout: 15)
        guard r.j != nil else { ofToast(r.fail?.say("지우지 못했어요") ?? "지우지 못했어요", error: true); return }
        drop(m.id)
        save()
        if OtStore.shared.room(roomId)?.notice?.id == m.id { await loadDetail() }
        await OtStore.shared.refresh()
    }
    func reanalyze(_ m: OtMessage) async {
        let r = await OfficeAPI.call("reanalyze", ["id": m.id], timeout: 15)
        ofToast(r.j != nil ? "AI 가 다시 볼게요" : r.fail?.say("다시 분석하지 못했어요") ?? "다시 분석하지 못했어요", error: r.j == nil)
    }
}

/// 보낼 것 하나
struct OtOutgoing {
    var text = ""
    /// 이미 올라가 있는 것 — GIF · 최근에 보낸 파일 · 사내 파일함
    var attachment: OtAttachment?
    /// 이제 올릴 것
    var upload: OtUpload?
    var reply: OtReply?
    var category = OtCategory.free
    /// 사람이 고른 분류인가(아니면 서버 AI 가 정한다)
    var picked = false
    var clientId = UUID().uuidString.lowercased()
    var hasFile: Bool { attachment != nil || upload != nil }
}
