import Observation
import SwiftUI
import UIKit

/// 대화방 화면 하나의 상태 — 검색 · 공지 · 답장 추천 · 열기/닫기
@MainActor
@Observable
final class ChatRoomModel {
    struct Notice: Equatable { let id: String; let name: String; let text: String }
    struct Hit: Equatable { let id: String; let at: String }

    private(set) var thread: ChatThread
    private(set) var notice: Notice?
    private(set) var searching = false
    private(set) var term = ""
    private(set) var hits: [Hit] = []
    private(set) var hitIndex = 0
    private(set) var searchBusy = false
    var inputEmpty = true
    var recording = false
    /// 답장 · 고치기 머리글이 떠 있다
    var composing = false
    /// '@' 뒤에 치고 있는 말 — 상대 이름 후보
    var mention = false

    @ObservationIgnored var nav: FTNavProxy?
    @ObservationIgnored weak var stage: ChatRoomController?
    @ObservationIgnored private let query: [String: String]
    @ObservationIgnored private let pendingPro: String?
    @ObservationIgnored private var opened = false
    /// 저장소에 '열림'으로 센 방(닫을 때 같은 방을 뺀다)
    @ObservationIgnored private var counted: String?
    @ObservationIgnored private var shown = false
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var suggestTask: Task<Void, Never>?
    @ObservationIgnored private var suggestKey: String?

    init(_ c: FTRoutes.Context) {
        let id = c["id"]
        query = c.query
        pendingPro = id.hasPrefix("pending-") ? String(id.dropFirst("pending-".count)) : nil
        thread = pendingPro == nil ? ChatStore.shared.thread(id) : ChatThread(id)
        thread.hint(name: c.query["name"], image: c.query["img"])
        readNotice()
    }

    // MARK: 열기 · 보임

    func open() {
        guard !opened else { return }
        opened = true
        watch()
        guard let pendingPro else { count(); thread.open(); startFromQuery(); return }
        // 아직 방이 없다 — 만들고 진짜 방으로 바꿔 끼운다
        Task {
            do {
                let j = try await FTAPI.post("/chat/rooms", ["proProfileId": pendingPro])
                guard let id = j.id.text ?? j.room.id.text else { throw FTAPI.Failure(status: 500, message: "채팅방을 열지 못했어요", body: j) }
                let next = ChatStore.shared.thread(id)
                next.hint(name: query["name"], image: query["img"])
                thread.unwatch(self)
                thread = next
                watch()
                readNotice()
                stage?.swap()
                count()
                next.open()
                if shown { ChatStore.shared.enter(id); settle() }
                ChatStore.shared.refreshSoon()
            } catch {
                guard let text = error.ftMessage else { return }
                FTToast.show(text, error: true)
                leave()
            }
        }
    }
    private func watch() {
        thread.watch(self) { [weak self] change in
            guard let self else { return }
            self.stage?.changed(change)
            self.planSuggestions()
        }
        planSuggestions()
    }

    func visible(_ on: Bool) {
        guard on != shown else { return }
        shown = on
        guard !thread.isPending else { return }
        if on { ChatStore.shared.enter(thread.roomId); settle(); if opened { Task { await thread.refresh() } } } else {
            ChatStore.shared.leave(thread.roomId)
            // 접고 펼 때는 잠깐 사라졌다 돌아온다 — 정말 나갔을 때만 듣던 음성을 멈춘다
            let playing = ChatVoicePlayer.shared.key
            Task {
                try? await Task.sleep(for: .milliseconds(400))
                if !shown, ChatVoicePlayer.shared.key == playing { ChatVoicePlayer.shared.stop() }
            }
        }
    }
    func closed() {
        if shown { visible(false) }
        thread.unwatch(self)
        if let counted { ChatStore.shared.closed(counted) }
        counted = nil
    }
    private func count() {
        guard counted == nil else { return }
        counted = thread.roomId
        ChatStore.shared.opened(thread.roomId)
    }

    /// 화면 → 그 화면이 보여 주는 방
    private static let hosts = NSMapTable<UIViewController, NSString>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    /// 두 칸의 오른쪽 맨 위가 이 방인가
    static func isBeside(_ id: String) -> Bool {
        (FTNav.shared.root?.tabs.page?.detail?.topViewController).map { hosts.object(forKey: $0) as String? == id } ?? false
    }
    /// 알림을 눌러 같은 방을 또 연 때 — 밑에 깔린 같은 방과 그 사진 모아보기를 걷어 낸다(뒤로 갔는데 또 그 방이 나오지 않게)
    private func settle() {
        guard let me = nav?.host else { return }
        let id = thread.roomId
        Self.hosts.setObject(id as NSString, forKey: me)
        guard let stack = me.navigationController, stack.topViewController === me else { return }
        let rest = stack.viewControllers.filter { vc in
            vc === me || (Self.hosts.object(forKey: vc) as String? != id && (vc as? FTScreenController)?.path != "/chat/\(id)/photos")
        }
        if rest.count < stack.viewControllers.count { stack.setViewControllers(rest, animated: false) }
    }

    // MARK: 상대 · 견적

    func openPartner() {
        if thread.iAmPro == false {
            let id = thread.proId ?? thread.partner.id
            guard !id.isEmpty else { return }
            nav?.push("/pros/\(id)")
        } else if thread.isPro { showRequest() }
    }
    func showRequest() {
        FTDialog.present(large: true) { [thread] _ in ChatRequestSheet(partner: thread.partner, deal: ChatDeal(match: thread.match, quote: thread.quote)) }
    }
    func showLatestQuote() {
        guard let last = thread.messages.last(where: \.isQuote) else { return }
        stage?.jump(to: last.key, flash: false)
    }
    func writeQuote() { FTDialog.present(large: true) { [thread] close in ChatQuoteSheet(thread: thread) { close(nil) } } }

    // MARK: ⋮

    var menu: [FTMenuItem] {
        [FTMenuItem("대화 내용 검색", icon: "icon-toss-search") { [weak self] in self?.startSearch() },
         FTMenuItem(thread.muted ? "알림 켜기" : "알림 끄기", icon: thread.muted ? "icon-toss-alarm" : "icon-toss-alarm-off") { [weak self] in
             guard let self, !self.thread.isPending else { return }
             ChatStore.shared.setMuted(self.thread.roomId, !self.thread.muted)
         },
         FTMenuItem("사진 모아보기", icon: "icon-toss-picture") { [weak self] in
             guard let self, !self.thread.isPending else { return }
             self.nav?.push("/chat/\(self.thread.roomId)/photos")
         },
         thread.isPro
             ? FTMenuItem("고객 정보 보기", icon: "icon-toss-user") { [weak self] in self?.showRequest() }
             : FTMenuItem("프로필 보기", icon: "icon-toss-user") { [weak self] in self?.openPartner() },
         FTMenuItem("대화 삭제", icon: "icon-toss-bin", danger: true, separated: true) { [weak self] in self?.askDelete() }]
    }
    /// 기다린 뒤 닫기 — 그새 손으로 나갔으면 다른 화면을 닫지 않게
    private func leave() { if nav?.host?.navigationController != nil { nav?.pop() } }

    private func askDelete() {
        let id = thread.roomId
        guard !thread.isPending else { nav?.pop(); return }
        Task {
            guard await FTDialog.ask("대화 내용을 삭제하시겠습니까?", "삭제하면 내 채팅 목록에서만 사라지고 상대방의 채팅방은 유지됩니다.", ok: "대화 삭제") else { return }
            do {
                try await ChatStore.shared.delete(id)
                FTToast.show("대화가 삭제되었습니다")
                leave()
            } catch { if error.ftMessage != nil { FTToast.show("대화 삭제에 실패했습니다", error: true) } }
        }
    }

    // MARK: 공지(이 기기에 기억)

    private var noticeKey: String { "chat.notice.\(thread.roomId)" }
    private func readNotice() {
        let j = J.parse(FTStore.string(noticeKey) ?? "")
        notice = j.id.text.map { Notice(id: $0, name: j["name"].str, text: j["text"].str) }
    }
    func pin(_ m: ChatMessage) {
        guard m.kind == .text else { FTToast.show("텍스트 메시지만 공지로 등록할 수 있습니다", error: true); return }
        let next = Notice(id: m.id, name: m.senderId == thread.me ? "나" : partnerName, text: m.content)
        notice = next
        if let data = J(["id": next.id, "name": next.name, "text": next.text]).jsonData { FTStore.set(noticeKey, String(decoding: data, as: UTF8.self)) }
        FTToast.show("공지로 등록되었습니다")
    }
    func unpin() {
        notice = nil
        FTStore.set(noticeKey, "")
        FTToast.show("공지 해제됨")
    }
    var partnerName: String { thread.partner.name.isEmpty ? "상대방" : thread.partner.name }

    // MARK: 답장 추천

    private var lastKey: String { thread.messages.last { !$0.isPending }?.id ?? "none" }
    /// 상대가 마지막으로 말했거나 아직 대화가 없을 때만
    var showsSuggestions: Bool {
        _ = thread.revision
        return !searching && inputEmpty && !recording && !composing && !thread.suggestionUsed && !thread.suggestions.isEmpty && thread.canSuggest
    }
    private func planSuggestions() {
        guard thread.canSuggest else { suggestTask?.cancel(); suggestKey = nil; return }
        let key = lastKey
        guard key != suggestKey else { return }
        suggestKey = key
        thread.suggestionUsed = false
        suggestTask?.cancel()
        suggestTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await thread.loadSuggestions()
        }
    }
    func reSuggest() { Task { await thread.loadSuggestions(refresh: true) } }

    // MARK: 대화 검색

    private func startFromQuery() {
        guard let q = query["q"]?.trimmingCharacters(in: .whitespaces), !q.isEmpty else { return }
        searching = true
        stage?.beginSearch(q, focus: false)
        search(q, target: query["m"])
    }
    func startSearch() {
        searching = true
        stage?.beginSearch("", focus: true)
    }
    func endSearch() {
        searchTask?.cancel()
        searching = false; term = ""; hits = []; hitIndex = 0; searchBusy = false
        stage?.endSearch()
        stage?.mark(term: "", current: nil)
    }
    /// 치기를 멈추면(0.28초) 서버에서 찾아 가장 최근 것으로 간다
    func search(_ text: String, target: String? = nil) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q != term || target != nil else { return }
        term = q
        searchTask?.cancel()
        guard !q.isEmpty, !thread.isPending else { hits = []; hitIndex = 0; searchBusy = false; stage?.mark(term: "", current: nil); return }
        searchBusy = true
        stage?.mark(term: q, current: hits.first?.id)
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            let j = try? await FTAPI.get("/chat/rooms/\(thread.roomId)/search", ["q": q], fresh: true)
            guard !Task.isCancelled else { return }
            searchBusy = false
            hits = (j ?? .null).rows.compactMap { r in r.id.text.map { Hit(id: $0, at: r.createdAt.str) } }
            hitIndex = target.flatMap { t in hits.firstIndex { $0.id == t } } ?? 0
            await go()
        }
    }
    /// 1 = 더 옛 대화, -1 = 더 최근 대화
    func step(_ way: Int) {
        let next = hitIndex + way
        guard hits.indices.contains(next) else { return }
        FTHaptic.select()
        hitIndex = next
        searchTask?.cancel()
        searchTask = Task { await go() }
    }
    private func go() async {
        guard hits.indices.contains(hitIndex) else { stage?.mark(term: term, current: nil); return }
        let hit = hits[hitIndex]
        stage?.mark(term: term, current: hit.id)
        // 첫 로딩이 끝나야 어디까지 받았는지 안다
        for _ in 0..<60 where thread.loading { try? await Task.sleep(for: .milliseconds(100)); if Task.isCancelled { return } }
        for _ in 0..<12 where thread.message(hit.id) == nil && thread.hasMore {
            while thread.loadingOlder { try? await Task.sleep(for: .milliseconds(60)); if Task.isCancelled { return } }
            if thread.message(hit.id) != nil { break }
            guard await thread.loadOlder(), !Task.isCancelled else { break }
        }
        guard !Task.isCancelled else { return }
        guard thread.message(hit.id) != nil else { FTToast.show("이 메시지는 불러오지 못했어요"); return }
        stage?.jump(to: hit.id)
    }
}
