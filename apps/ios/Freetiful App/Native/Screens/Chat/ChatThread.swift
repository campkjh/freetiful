import Observation
import SwiftUI
import UIKit

/// 대화방 하나 — 글 · 상대 · 거래 상태. 화면을 떠나도 최근 방은 남아 있어 다시 들어오면 바로 보인다
@MainActor
@Observable
final class ChatThread {
    enum Change {
        case reset, older, updated
        case added(mine: Bool)
        /// 올리는 중 — 그 줄만 가볍게
        case progress(String)
    }
    struct Partner: Equatable { var id = "", name = "", image: String? }

    let roomId: String
    private(set) var partner = Partner()
    /// 이 방에서 내가 사회자인가 — 아직 모르면 nil
    private(set) var iAmPro: Bool?
    private(set) var proId: String?
    var muted = false
    private(set) var match: J = .null
    private(set) var quote: J = .null
    private(set) var loading = true
    private(set) var errorCode: String?
    private(set) var hasMore = false
    private(set) var partnerTyping = false
    /// 글이 바뀔 때마다 오른다(SwiftUI 쪽이 따라 그리게)
    private(set) var revision = 0
    private(set) var suggestions: [String] = []
    private(set) var suggesting = false
    var suggestionUsed = false

    @ObservationIgnored private(set) var messages: [ChatMessage] = []
    @ObservationIgnored private(set) var loadingOlder = false
    /// 이어 받기가 실패하면 잠깐 쉰다(스크롤할 때마다 다시 묻지 않게)
    @ObservationIgnored private var olderPause = Date.distantPast
    /// 상대가 여기까지 읽었다(실시간으로 알게 된 것) — 다시 들어와도 남게 기억한다
    @ObservationIgnored private(set) var readUpTo: Date?
    @ObservationIgnored private var watchers: [ObjectIdentifier: (Change) -> Void] = [:]
    /// 이어 받은 글을 붙이기 전에 목록이 미리 재 두는 일
    @ObservationIgnored var warm: (([ChatMessage]) async -> Void)?
    @ObservationIgnored private var typingUntil = Date.distantPast
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    /// 쓰다 만 글 — 다른 화면에 다녀와도 남는다
    @ObservationIgnored var draft = ""
    /// 사진 여러 장을 고른 순서대로 올리기 위한 줄
    @ObservationIgnored var lastPost: Task<Void, Never>?

    init(_ roomId: String) {
        self.roomId = roomId
        seed()
        if let hit = FTCache.shared.read("chat.m.\(roomId)", user: true) {
            messages = hit.j.arr.compactMap(ChatMessage.init)
            loading = messages.isEmpty
        }
        let read = FTStore.double(readKey)
        if read > 0 { readUpTo = Date(timeIntervalSince1970: read) }
    }

    var me: String { ChatStore.shared.me }
    /// 한 기기에서 두 계정을 쓰면 같은 방이라도 '내 글' 이 다르다
    private var readKey: String { "chat.read.\(me).\(roomId)" }
    var isPro: Bool { iAmPro == true }
    var isBusy: Bool { messages.contains { $0.isPending } }
    var isPending: Bool { roomId.hasPrefix("pending-") }

    // MARK: 알림

    func watch(_ owner: AnyObject, _ run: @escaping (Change) -> Void) { watchers[ObjectIdentifier(owner)] = run }
    func unwatch(_ owner: AnyObject) { watchers[ObjectIdentifier(owner)] = nil }
    private func tell(_ change: Change) {
        switch change {
        case .progress: break
        case .older: revision += 1
        default: revision += 1; save()
        }
        watchers.values.forEach { $0(change) }
    }

    private func save() {
        saveWork?.cancel()
        let user = me
        let work = DispatchWorkItem { [weak self] in
            guard let self, user == self.me else { return }   // 그사이 계정을 바꿨으면 새 사람 자리에 적지 않는다
            FTCache.shared.write("chat.m.\(self.roomId)", J(self.messages.filter { !$0.isPending }.suffix(40).map(\.json)), user: true)
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    // MARK: 받기

    /// 목록에서 아는 것을 먼저 채운다(이름 · 사진이 늦게 뜨지 않게)
    private func seed() {
        guard let room = ChatStore.shared.room(roomId) else { return }
        partner = Partner(id: room.userId, name: room.name, image: room.image)
        iAmPro = room.iAmPro; proId = room.proId; muted = room.muted
    }
    func hint(name: String?, image: String?) {
        if partner.name.isEmpty, let name { partner.name = name; partner.image = image ?? partner.image }
    }

    func open() {
        seed()
        Task { await loadInfo() }
        Task { await refresh() }
    }

    func loadInfo() async {
        guard let j = try? await FTAPI.get("/chat/rooms/\(roomId)", fresh: true), j.otherUser.isObject else { return }
        let other = j.otherUser
        let next = Partner(id: other["id"].str, name: other["name"].text ?? partner.name, image: other.profileImageUrl.text)
        if next != partner { partner = next }
        if iAmPro != j.iAmPro.bool { iAmPro = j.iAmPro.bool }
        if let pro = j.proProfileId.text, pro != proId { proId = pro }
        if muted != j.isMuted.bool { muted = j.isMuted.bool }
        match = j.matchRequest
        quote = j.latestQuotation
        revision += 1
        watchers.values.forEach { $0(.updated) }
    }

    func refresh() async {
        if let refreshing { await refreshing.value; return }
        let task = Task { await fetchLatest() }
        refreshing = task
        await task.value
        refreshing = nil
    }

    private func fetchLatest() async {
        let asked = Date()
        do {
            let j = try await FTAPI.get("/chat/rooms/\(roomId)/messages", ["limit": 50], fresh: true)
            let first = messages.isEmpty
            merge(j.rows.compactMap(ChatMessage.init), asked: asked, more: j.hasMore.bool)
            loading = false
            errorCode = nil
            tell(first ? .reset : .updated)
        } catch is CancellationError {
        } catch {
            loading = false
            if messages.isEmpty {
                let status = (error as? FTAPI.Failure)?.status ?? 0
                errorCode = status > 0 ? "\(status)" : (error.ftMessage ?? "알 수 없음")
                tell(.reset)
            }
        }
    }
    func retryLoad() {
        loading = true
        errorCode = nil
        Task { await loadInfo() }
        Task { await refresh() }
    }

    /// 위로 이어 받기. 받은 것이 있으면 true. smooth = 밀고 있는 중이라 끊기지 않는 것이 먼저
    @discardableResult
    func loadOlder(smooth: Bool = false) async -> Bool {
        guard hasMore, !loadingOlder, olderPause < Date(), let oldest = messages.first(where: { !$0.isPending }) else { return false }
        loadingOlder = true
        defer { loadingOlder = false }
        guard let j = try? await FTAPI.get("/chat/rooms/\(roomId)/messages", ["limit": 80, "cursor": FTDate.isoString(oldest.at)], fresh: true) else {
            olderPause = Date().addingTimeInterval(2)
            return false
        }
        let got = j.rows.compactMap(ChatMessage.init)
        if smooth { await warm?(got) }
        let known = Set(messages.map(\.id))
        let older = got.filter { !known.contains($0.id) }
        hasMore = j.hasMore.bool && !older.isEmpty
        guard !older.isEmpty else { return false }
        messages = older + messages
        tell(.older)
        return true
    }

    /// 서버가 준 최근 창을 있던 것과 합친다 — 보내는 중인 글 · 이어 받은 옛 글 · 방금 온 글은 지키고, 사라진 글은 뺀다
    private func merge(_ fetched: [ChatMessage], asked: Date, more: Bool) {
        guard !fetched.isEmpty else { if messages.isEmpty { hasMore = false }; return }
        let ids = Set(fetched.map(\.id)), keys = Set(fetched.map(\.key))
        let oldest = fetched[0].at
        let overlap = messages.contains { ids.contains($0.id) }
        let kept = messages.filter { m in
            if ids.contains(m.id) || keys.contains(m.key) { return false }
            if m.isPending { return true }
            // 겹치는 글이 없으면 사이가 비어 있고(위로 밀 때 다시 받는다), 서버에 더 옛 글이 없으면 지워진 글이다
            if m.at < oldest { return overlap && more }
            return m.at >= asked.addingTimeInterval(-60)
        }
        let old = Dictionary(messages.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let next = fetched.map { m -> ChatMessage in
            guard let was = old[m.key] else { return m }
            var m = m
            m.local = was.local
            return m
        }
        let hadOlder = messages.first.map { $0.at < oldest && !$0.isPending } ?? false
        if !(hadOlder && overlap) { hasMore = more }
        messages = Self.sorted(next + kept)
    }

    private static func sorted(_ list: [ChatMessage]) -> [ChatMessage] {
        list.enumerated().sorted { $0.element.at == $1.element.at ? $0.offset < $1.offset : $0.element.at < $1.element.at }.map(\.element)
    }

    func index(_ id: String) -> Int? { messages.lastIndex { $0.id == id || $0.key == id } }
    func message(_ id: String) -> ChatMessage? { index(id).map { messages[$0] } }

    // MARK: 실시간

    func receive(_ message: ChatMessage) {
        if message.senderId != me { partnerTyping = false; suggestionUsed = false }
        // 답장을 보냈으면 그 앞의 내 글은 읽은 것
        place(message, mine: message.senderId == me)
        if message.kind == .system { Task { await loadInfo() } }   // 견적 · 결제 · 확정 → 위 거래 카드도 새로
    }

    /// 서버 글을 제자리에 — 먼저 그린 글이 있으면 그 줄을 바꾼다
    func place(_ message: ChatMessage, mine: Bool) {
        if let i = messages.firstIndex(where: { $0.id == message.id || $0.key == message.key }) {
            var next = message
            next.key = messages[i].key
            next.local = messages[i].local
            if next.reactions.isEmpty { next.reactions = messages[i].reactions }
            if next.reply == nil { next.reply = messages[i].reply }
            messages[i] = next
            messages = Self.sorted(messages)
            tell(.updated)
        } else {
            messages = Self.sorted(messages + [message])
            tell(.added(mine: mine))
        }
    }

    /// 보내자마자 그리기 — 기기 시계가 늦어도 맨 아래에 놓이게
    func add(_ message: ChatMessage) {
        var m = message
        if let last = messages.last, last.at >= m.at { m.at = last.at.addingTimeInterval(0.001) }
        messages.append(m)
        tell(.added(mine: true))
    }

    func update(_ key: String, _ edit: (inout ChatMessage) -> Void) {
        guard let i = messages.lastIndex(where: { $0.key == key }) else { return }
        let was = messages[i].phase
        edit(&messages[i])
        if case .uploading = was, case .uploading = messages[i].phase { tell(.progress(key)) } else { tell(.updated) }
    }
    func removed(_ id: String) {
        guard let i = index(id) else { return }
        messages.remove(at: i)
        tell(.updated)
    }
    func edited(_ id: String, _ text: String) {
        guard let i = index(id), messages[i].content != text else { return }
        messages[i].content = text
        tell(.updated)
    }
    func reacted(_ id: String, by user: String, _ emoji: String, added: Bool) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        let mark = ChatMessage.Reaction(emoji: emoji, userId: user)
        let has = messages[i].reactions.contains(mark)
        guard has != added else { return }
        if added { messages[i].reactions.append(mark) } else { messages[i].reactions.removeAll { $0 == mark } }
        tell(.updated)
    }
    func partnerRead() {
        guard let last = messages.last(where: { $0.senderId == me && !$0.isPending }), (readUpTo ?? .distantPast) < last.at else { return }
        readUpTo = last.at
        FTStore.set(readKey, last.at.timeIntervalSince1970)
        tell(.updated)
    }
    func setPartnerTyping(_ on: Bool) {
        typingUntil = on ? Date().addingTimeInterval(8) : .distantPast
        if partnerTyping != on { partnerTyping = on; watchers.values.forEach { $0(.updated) } }
        guard on else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.1) { [weak self] in
            guard let self, self.partnerTyping, self.typingUntil <= Date() else { return }
            self.setPartnerTyping(false)
        }
    }
    func partnerChanged(_ user: String, name: String?, image: String??) {
        guard user == partner.id else { return }
        if let name { partner.name = name }
        if let image { partner.image = image }
        tell(.updated)
    }

    // MARK: 답장 추천

    /// 상대가 마지막으로 말했거나 아직 대화가 없을 때만
    var canSuggest: Bool {
        guard !loading, errorCode == nil else { return false }
        guard let last = messages.last(where: { !$0.isPending }) else { return !isBusy }
        return last.senderId != me && !isBusy
    }
    func loadSuggestions(refresh: Bool = false) async {
        guard !isPending, !suggesting else { return }
        suggesting = true
        defer { suggesting = false }
        guard let j = try? await FTAPI.get("/chat/rooms/\(roomId)/reply-suggestions", refresh ? ["refresh": 1] : [:], fresh: true) else { return }
        suggestions = Array(j.suggestions.arr.compactMap(\.text).prefix(4))
    }
}
