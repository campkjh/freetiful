import Observation
import SwiftUI
import UIKit

/// 방 화면 하나의 상태 — 분류 · 답장 · 검색 · 캡처 고르기 · 판 · 그 글로 가기. 글 자체는 OtTalk 이 갖는다
@MainActor
@Observable
final class OtRoomModel {
    enum Panel: Equatable { case gif, spell(String), translate(String) }

    let id: String
    @ObservationIgnored let talk: OtTalk
    @ObservationIgnored weak var stage: OtRoomController?
    @ObservationIgnored private var store: OtStore { .shared }

    // 검색
    private(set) var searching = false
    private(set) var term = ""
    private(set) var hits: [OtMentionHit] = []
    private(set) var hitIndex = 0
    private(set) var searchBusy = false
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    /// 캡처할 글(줄 열쇠) — nil 이면 고르는 중이 아니다
    private(set) var picked: Set<String>?
    private(set) var shooting = false
    private(set) var panel: Panel?
    private(set) var reply: OtMessage?
    // 분류 — 고른 것 > AI(그 글 그대로일 때) > 규칙
    private(set) var category = OtCategory.free
    private(set) var chosen: OtCategory?
    private(set) var byAI = false
    @ObservationIgnored private var guess: (text: String, value: OtCategory, ai: Bool)?
    @ObservationIgnored private var guessTask: Task<Void, Never>?
    /// '@' 뒤에 치는 이름의 후보
    private(set) var mentions: [OtMention.Pick] = []
    /// 맨 아래에 있지 않은 동안 온 마지막 글
    private(set) var fresh: OtMessage?
    private(set) var away = false
    var noticeHidden = false

    @ObservationIgnored private var jumpSeq = 0
    /// 첫 목록 전에 누른 바로가기
    @ObservationIgnored private var deferred: (() -> Void)?
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var closing = false
    @ObservationIgnored private var on = false

    init(_ id: String) {
        self.id = id
        talk = OtStore.shared.talk(id)
    }

    var room: OtRoom? { store.room(id) }
    var isDm: Bool { room?.isDm == true }
    var isMemo: Bool { room?.isMemo == true }
    /// AI 가 읽지 않는 방
    var quiet: Bool { isDm || isMemo }
    var locked: Bool { room?.prefs.inputLocked == true }
    var others: [OtMember] { let me = store.me.id; return (room?.members ?? []).filter { $0.id != me } }
    /// 말풍선 얼굴을 누르면 프로필이 열리는 방(1:1 이 켜진 단체방)
    var opensProfile: Bool { store.dm && talk.v2 && !quiet }

    // MARK: 화면

    /// 화면이 만들어졌다 — 밀려 들어오는 사이에 첫 목록을 받는다
    func start() {
        hook()
        Task { await poll() }
    }
    private func hook() {
        talk.holder = self
        talk.onChange = { [weak self] in self?.changed() }
        talk.onFresh = { [weak self] in self?.arrived($0) }
        talk.onCommand = { [weak self] in self?.run($0) }
    }
    func visible(_ next: Bool) {
        guard on != next else { return }
        on = next
        if next {
            store.look(id)
            talk.screens += 1
            hook()
            changed()
            DispatchQueue.main.async { [self] in talk.flush() }
        } else {
            store.leave(id)
            talk.screens -= 1
        }
    }
    /// 내가 누구인지 안다(물어봤다) — 그 전에는 글을 그리지 않는다. 모르는 채 그리면 내 글이 남의 글처럼 왼쪽에 선다
    var knowsMe: Bool { ChatOffice.shared.isMember || meAsked }
    @ObservationIgnored private var meAsked = false
    @ObservationIgnored private var meAsking = false
    /// 알림으로 막 켠 앱처럼 채팅 목록을 거치지 않고 방부터 열렸을 때
    private func learnMe() async {
        guard !ChatOffice.shared.isMember else { return }
        if !meAsking {
            meAsking = true
            Task {
                await ChatOffice.shared.refresh()
                meAsked = true; meAsking = false
                changed()
            }
        }
        // 기억해 둔 나가 있으면 바로, 없으면 답이 올 때까지
        while !knowsMe, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
        stage?.changed()
    }
    func poll() async {
        await learnMe()
        let first = !opened
        await talk.poll(first: first)
        if talk.loaded { opened = true }
        if on { store.look(id) }
    }
    func closed() {
        visible(false)
        guessTask?.cancel(); searchTask?.cancel()
        // 같은 방을 새 화면이 이미 이어받았으면 그대로 둔다
        guard talk.holder === self else { return }
        talk.onChange = nil; talk.onFresh = nil; talk.onCommand = nil
    }

    private func changed() {
        stage?.changed()
        if talk.state == .gone, !closing {
            closing = true
            ofToast("없어졌거나 나간 채팅방이에요")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [self] in store.close(id) }
        }
        if locked, panel != nil { close(panel: false) }
        if let reply, !talk.messages.contains(where: { $0.id == reply.id }) { self.reply = nil }
        guard talk.loaded, !talk.fromCache, let run = deferred else { return }
        deferred = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: run)
    }
    private func arrived(_ list: [OtMessage]) {
        guard stage?.nearBottom != true, let last = list.last else { return }
        fresh = last
        talk.addMentions(list)
    }
    func scrolled(_ gap: CGFloat) {
        if away != (gap > 420) { away = gap > 420 }
        if gap < 120, fresh != nil { fresh = nil }
    }

    /// 다른 화면이 시킨 일
    private func run(_ c: OtCommand) {
        switch c {
        case .send(let text): post(OtOutgoing(text: text, category: .free, picked: true))
        case .jump(let id, let at): jump(id, at: at)
        case .mention(let m): stage?.insert(mention: m.name, replacing: false)
        case .search: openSearch()
        case .capture: startCapture([])
        case .days: OtRoomSheets.days(self)
        case .schedule: OtSchedule.open(self)
        case .scheduled: OtSchedule.list(self)
        }
    }

    // MARK: 입력

    /// 글이 바뀔 때마다. query = 커서 앞에 치고 있는 '@이름'
    func typed(_ text: String, query: String?) {
        talk.draft = text
        sort(text)
        let next = locked || panel != nil || isDm ? [] : query.map { OtMention.candidates(others, query: $0, memberCount: isMemo ? 1 : room?.members.count ?? 0) } ?? []
        if next != mentions { mentions = next }
    }
    private func sort(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hit = guess.flatMap { $0.text == clean ? $0 : nil }
        let value = chosen ?? hit?.value ?? OtRules.category(clean), ai = chosen == nil && hit?.ai == true
        if category != value { category = value }
        if byAI != ai { byAI = ai }
        guessTask?.cancel()
        // 나와의 채팅 · 1:1 은 치는 글도 AI 로 보내지 않는다
        guard chosen == nil, hit == nil, !quiet, clean.utf16.count >= 6 else { return }
        guessTask = Task { [weak self, id] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            let r = await OfficeAPI.call("suggest", ["text": clean, "room_id": id], timeout: 6)
            guard let self, !Task.isCancelled, let j = r.j else { return }
            self.guess = (clean, OtCategory(j.category.s), j.source.s == "ai")
            self.sort(self.talk.draft)
        }
    }
    func choose(_ c: OtCategory?) {
        chosen = c
        FTHaptic.select()
        sort(talk.draft)
    }

    func startReply(_ m: OtMessage) {
        guard talk.v2, !locked else { return }
        reply = m
        stage?.focus()
    }
    func cancelReply() { reply = nil }

    /// 입력창 보내기 — 답장 · 고른 분류까지 비운다
    func submit(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !locked else { return }
        let out = OtOutgoing(text: clean, reply: reply?.replyRef, category: category, picked: chosen != nil)
        reply = nil; chosen = nil; guess = nil
        post(out)
    }
    func send(gif: OtAttachment) {
        guard !locked else { return }
        let out = OtOutgoing(attachment: gif, reply: reply?.replyRef)
        reply = nil
        post(out)
    }
    /// 파일 · 사진 — 쓰던 글과 답장은 남긴다. 한 번에 열 개까지
    func send(files: [OtUpload]) {
        guard !locked else { return }
        for f in files.prefix(OtLimit.filesAtOnce) {
            if f.size > OtLimit.fileBytes { ofToast("50MB 까지 올릴 수 있어요", error: true) } else { post(OtOutgoing(upload: f)) }
        }
    }
    /// 이미 올라가 있는 파일 다시 보내기
    func resend(_ list: [OtAttachment]) { for a in list { post(OtOutgoing(attachment: a)) } }
    private func post(_ out: OtOutgoing) {
        cancelJump()
        fresh = nil
        stage?.sending = true
        talk.send(out)
    }

    // MARK: 판

    func open(panel p: Panel) {
        guard !locked else { return }
        switch p {
        case .spell(let t), .translate(let t):
            let spell = p == .spell(t)
            guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { ofToast(spell ? "검사할 글을 먼저 적어 주세요" : "번역할 글을 먼저 적어 주세요"); return }
            // 서버는 2000자까지만 본다 — 잘린 결과를 넣으면 뒤가 지워지므로 처음부터 막는다
            guard t.utf16.count <= OtLimit.aiText else { ofToast("\(OtLimit.aiText)자까지 \(spell ? "검사" : "번역")할 수 있어요"); return }
        case .gif: break
        }
        mentions = []
        panel = p
        stage?.panelChanged(focus: false)
    }
    func close(panel focus: Bool) {
        guard panel != nil else { return }
        panel = nil
        stage?.panelChanged(focus: focus)
    }

    // MARK: 그 글로 가기

    func cancelJump() { jumpSeq += 1; deferred = nil }
    func jump(_ target: String, at: String? = nil) {
        jumpSeq += 1
        let mine = jumpSeq
        guard talk.loaded, !talk.fromCache else { deferred = { [weak self] in self?.jump(target, at: at) }; return }
        if stage?.reveal(target) == true { return }
        guard let iso = at?.ofNil ?? talk.messages.first(where: { $0.id == target })?.createdAt else { ofToast("원문을 찾지 못했어요"); return }
        Task {
            let r = await talk.loadFrom(iso) { self.jumpSeq == mine }
            guard mine == jumpSeq, r != .stale else { return }
            if let text = failText(r, "글이라") { ofToast(text) } else if stage?.reveal(target) != true { ofToast("원문을 찾지 못했어요") }
        }
    }
    /// 날짜로 이동 — 그날 글이 이미 있으면 그 글로, 아니면 받은 뒤 그 날짜 알약을 위로
    func jump(day: String, first iso: String) {
        jumpSeq += 1
        let mine = jumpSeq
        guard talk.loaded, !talk.fromCache else { deferred = { [weak self] in self?.jump(day: day, first: iso) }; return }
        if let hit = talk.messages.first(where: { !$0.pending && OtFormat.dayKey($0.at) == day }) { jump(hit.id); return }
        Task {
            let r = await talk.loadFrom(iso) { self.jumpSeq == mine }
            guard mine == jumpSeq, r != .stale else { return }
            if let text = failText(r, "날짜라") { ofToast(text); return }
            let index = OtFormat.date(iso).map(OtFormat.dayIndex) ?? 0
            if stage?.reveal("d-\(index)") != true { ofToast("그날 대화를 찾지 못했어요") }
        }
    }
    private func failText(_ r: OtTalk.Reach, _ what: String) -> String? {
        switch r {
        case .far: "너무 오래전 \(what) 불러오지 못했어요"
        case .error: "불러오지 못했어요 — 잠시 뒤 다시 해 주세요"
        default: nil
        }
    }
    func toBottom() { cancelJump(); fresh = nil; stage?.toBottom() }
    /// '나를 언급한 메시지' — 가장 오래된 것부터
    func nextMention() {
        guard let h = talk.mentionHits.first else { return }
        talk.seenMention(h.id)
        jump(h.id, at: h.at)
    }
    /// 공지 띠 · + 판 '공지'
    func goNotice() {
        if let n = room?.notice { jump(n.id, at: n.createdAt) } else { OtBoard.open(roomId: id, tab: "notice") }
    }

    // MARK: 검색

    func openSearch() {
        guard !searching else { return }
        if picked != nil { endCapture() }
        close(panel: false)
        mentions = []
        withAnimation(.ftOut(0.28)) { searching = true }
        stage?.searchChanged()
    }
    func closeSearch() {
        guard searching else { return }
        searchTask?.cancel()
        withAnimation(.ftOut(0.28)) { searching = false }
        term = ""; hits = []; hitIndex = 0; searchBusy = false
        stage?.searchChanged()
    }
    func search(_ text: String) {
        term = text
        hitIndex = 0
        searchTask?.cancel()
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        stage?.mark(q)
        guard !q.isEmpty else { hits = []; searchBusy = false; return }
        // 묻기 전 잠깐도 찾는 중 — 아직 모르는데 '결과 없음' 이 스치지 않게
        searchBusy = true
        searchTask = Task { [weak self, id] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, let self else { return }
            let r = await OfficeAPI.call("search", ["room_id": id, "q": text], timeout: 15)
            guard !Task.isCancelled, self.searching else { return }
            self.searchBusy = false
            self.hits = (r.j?.hits.arr ?? []).map { OtMentionHit(id: $0.id.str, at: $0.at.str) }
            self.hitIndex = 0
            if let h = self.hits.first { self.jump(h.id, at: h.at) }
        }
    }
    /// 1 = 더 옛 결과, -1 = 더 새 결과. 끝에서 멈춘다
    func step(_ d: Int) {
        let next = hitIndex + d
        guard hits.indices.contains(next) else { return }
        FTHaptic.select()
        hitIndex = next
        jump(hits[next].id, at: hits[next].at)
    }

    // MARK: 캡처

    func startCapture(_ keys: Set<String>) {
        if searching { closeSearch() }
        close(panel: false)
        withAnimation(.ftOut(0.28)) { picked = keys }
        stage?.captureChanged()
    }
    func endCapture() {
        withAnimation(.ftOut(0.28)) { picked = nil }
        stage?.captureChanged()
    }
    func toggle(_ m: OtMessage) {
        guard picked != nil, !m.pending else { return }
        FTHaptic.select()
        if picked!.contains(m.key) { picked!.remove(m.key) } else { picked!.insert(m.key) }
        stage?.captureChanged()
    }
    func shoot() {
        guard let picked, !picked.isEmpty, !shooting else { return }
        shooting = true
        Task {
            let image = await stage?.picture(of: talk.messages.filter { picked.contains($0.key) })
            shooting = false
            guard let image else { ofToast("캡처하지 못했어요", error: true); return }
            endCapture()
            OtRoomSheets.capture(image)
        }
    }

    // MARK: 말풍선

    func unlock() {
        Task {
            guard await FTDialog.ask("입력창 잠금을 풀까요?", "채팅방 설정에서 언제든 다시 잠글 수 있어요.", ok: "잠금 풀기") else { return }
            if await store.prefs(roomId: id, inputLocked: false) { ofToast("입력창 잠금을 풀었어요") }
        }
    }
    func openDrawer() {
        guard room?.hasDetail == true else { ofToast("채팅방 정보를 불러오는 중이에요"); return }
        stage?.view.endEditing(true)
        OtDrawer.open(roomId: id)
    }
    func openProfile(_ m: OtMessage) {
        guard opensProfile else { return }
        // 나간 사람이면 글에 적힌 이름으로
        let who = room?.members.first { $0.id == m.senderId } ?? OtMember(id: m.senderId, login: m.senderLogin, name: m.senderName.ofNil ?? m.senderLogin)
        stage?.view.endEditing(true)
        OtProfile.show(who, roomId: id)
    }
    /// 첨부 열기 — 사진 · GIF · 동영상은 크게, 그 밖의 파일은 미리보기
    func open(_ m: OtMessage) {
        guard !m.pending, let a = m.attachment else { return }
        stage?.view.endEditing(true)
        if m.isVideo || a.kind == .file { FTHaptic.tap(); OtPreview.open(m) } else if m.isViewable { OtViewer.open(m, in: self) }
    }
}
