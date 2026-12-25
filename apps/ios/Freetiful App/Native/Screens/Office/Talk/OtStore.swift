import Observation
import SwiftUI
import UIKit

/// 다른 화면(서랍 · 정리 판 · 프로필 · 시트)이 방에 시키는 일 — OtStore.shared.tell(roomId, …)
enum OtCommand {
    /// 글 보내기(AI 정리 '채팅방에 보내기') — 입력창에 쓰던 글은 그대로 남는다
    case send(String)
    /// 그 글로 가기. at = 그 글의 시각(없으면 화면에 있는 글만)
    case jump(id: String, at: String?)
    /// 입력창에 '@이름 ' 넣기
    case mention(OtMember)
    case search, capture, days, schedule, scheduled
}

/// 사내 톡방의 한 곳 — 방 목록 · 사람 · 방마다의 글. 목록 · 방 · 서랍이 같은 것을 본다
@MainActor
@Observable
final class OtStore {
    static let shared = OtStore()

    /// nil = 아직 못 받음(뼈대를 그린다)
    private(set) var rooms: [OtRoom]?
    /// 사내 채팅을 쓰는 사람 모두(나 포함)
    private(set) var people: [OtMember] = []
    /// 방 · 답장 · 예약 · 책갈피를 쓸 수 있는 서버인가
    private(set) var v2 = true
    /// 1:1 대화가 켜져 있나
    private(set) var dm = false
    private(set) var notReady = false
    /// 방을 열어 받은 상세 · 아직 목록에 없는 방금 연 1:1
    private var details: [String: OtRoom] = [:]
    private var fresh: [String: OtRoom] = [:]
    /// 보고 있는 방 — 안 읽음 0
    private(set) var openId: String?
    /// 연 방(서랍 · 정리 판이 덮고 있어도) — 두 칸 목록의 고른 표시
    private(set) var shownId: String?

    @ObservationIgnored private var talks: [String: OtTalk] = [:]
    @ObservationIgnored private var recent: [String] = []
    @ObservationIgnored private var user = ""
    /// 보낸 차례 · 받아 쓴 차례 · 기기에서 바꾼 때 — 늦게 온 옛 목록이 덮지 않게
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var applied = 0
    @ObservationIgnored private var touched = 0
    @ObservationIgnored private var dmSeq = 0
    /// 이 폰의 알림 번호 — 보낼 때 실어 내 폰에는 내 글 알림이 안 울리게
    @ObservationIgnored private(set) var device: String?

    private static let cacheKey = "office.rooms"
    private init() {}

    /// 앱이 켜질 때 한 번(주소 등록과 함께)
    func boot() {
        let center = NotificationCenter.default
        center.addObserver(forName: .didReceivePushId, object: nil, queue: .main) { note in
            let id = note.object as? String
            MainActor.assumeIsolated { OtStore.shared.device = id }
        }
        center.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { OtStore.shared.checkUser() }
        }
    }

    // MARK: 나

    var me: OtMember {
        let j = ChatOffice.shared.me
        return OtMember(id: j.id.str, login: j.login_id.str, name: j.nickname.str)
    }
    /// 사장 계정 — 남의 글 지우기 · 이슈 맡기기
    var isBoss: Bool { me.login.lowercased() == "master@aa.aa" }
    /// 사내 계정을 만들고 고칠 수 있나(서랍 '대화상대 초대')
    var canInvite: Bool { ChatOffice.shared.me.is_root.bool || ChatOffice.shared.me.perms.manage_staff.bool }

    /// 사람이 바뀌면 앞 사람 것을 남기지 않는다
    private func checkUser() {
        let now = FTSession.shared.user?.id ?? ""
        guard now != user else { return }
        user = now
        rooms = nil; people = []; details = [:]; fresh = [:]; talks = [:]; recent = []; openId = nil; shownId = nil; notReady = false
        touched += 1; applied = asked
        guard !now.isEmpty, let hit = FTCache.shared.read(Self.cacheKey, user: true) else { return }
        rooms = hit.j.rooms.arr.map(OtRoom.init); people = hit.j.members.arr.map(OtMember.init)
        v2 = hit.j.v2.b ?? true; dm = hit.j.dm.bool
    }

    // MARK: 방 목록

    /// 목록 새로 받기 — 목록 화면이 보이는 동안 5초마다
    func refresh() async {
        checkUser()
        guard !user.isEmpty else { return }
        asked += 1
        let mine = asked, mark = touched, who = user
        let r = await OfficeAPI.call("rooms", timeout: 15)
        guard who == user, mine > applied else { return }
        if let j = r.j {
            applied = mine
            // 받는 사이 기기에서 바꿨다 — 바꾼 것이 되돌아가 보이지 않게 다음 답을 쓴다
            guard mark == touched else { return }
            take(j)
        } else if r.fail?.code == "NOT_READY" { applied = mine; notReady = true; rooms = [] }
        else if !r.cancelled, rooms == nil { rooms = [] }
    }

    private func take(_ j: J) {
        notReady = false
        v2 = j.features.v2.b ?? true; dm = j.features.dm.bool
        let nextPeople = j.members.arr.map(OtMember.init)
        if nextPeople != people { people = nextPeople }
        var next = j.rooms.arr.map(OtRoom.init)
        for i in next.indices where next[i].id == openId { next[i].unread = 0; next[i].mentionUnread = 0 }
        for r in next {
            fresh[r.id] = nil
            if var d = details[r.id] { d.take(summary: r); if d != details[r.id] { details[r.id] = d } }
        }
        if next != rooms { withAnimation(rooms == nil ? nil : .ftSnappy) { rooms = next } }
        publish()
        save()
    }
    /// 칩 · 탭의 안 읽은 수
    private func publish() {
        let n = (rooms ?? []).reduce(0) { $0 + $1.unread }
        if ChatOffice.shared.unread != n { ChatOffice.shared.unread = n }
    }
    private func save() {
        // 비밀번호가 든 미리글은 기기에 남기지 않는다
        let list = (rooms ?? []).map { r -> [String: Any] in
            var x = r
            if let last = x.last, OtRules.secretive(last.body) { x.last?.body = String(repeating: "•", count: min(24, last.body.count)) }
            return x.dict
        }
        FTCache.shared.write(Self.cacheKey, J(["rooms": list, "members": people.map(\.dict), "v2": v2, "dm": dm] as [String: Any]), user: true)
    }

    /// 방 하나 — 열어 본 방이면 상세까지
    func room(_ id: String) -> OtRoom? { details[id] ?? rooms?.first { $0.id == id } ?? fresh[id] }
    /// 다른 방의 안 읽은 수(알림 끈 방 빼고) — 방 머리의 ‹ 옆
    func otherUnread(_ id: String) -> Int { (rooms ?? []).reduce(0) { $0 + ($1.id == id || $1.muted ? 0 : $1.unread) } }
    /// 나와 1:1 이 이미 있는 사람(새 채팅의 '대화 중')
    var dmPeers: Set<String> { Set((rooms ?? []).compactMap { $0.isDm ? $0.peer?.id : nil }) }

    private func edit(_ id: String, _ change: (inout OtRoom) -> Void) {
        touched += 1
        if let i = rooms?.firstIndex(where: { $0.id == id }) { change(&rooms![i]) }
        if var d = details[id] { change(&d); details[id] = d }
        if var f = fresh[id] { change(&f); fresh[id] = f }
    }
    /// 즐겨찾기 먼저, 그다음 마지막 글이 새것인 순
    private func sort() {
        rooms?.sort { a, b in
            if a.favorite != b.favorite { return a.favorite }
            return (a.last?.at ?? a.createdAt) > (b.last?.at ?? b.createdAt)
        }
    }

    // MARK: 방 정보

    /// 방 정보 새로 받기(대화상대 · 공지 · 내 설정). 없어진 방이면 false
    @discardableResult
    func loadDetail(_ id: String) async -> Bool {
        let who = user, mark = touched
        let r = await OfficeAPI.call("room", ["room_id": id], timeout: 15)
        guard who == user else { return true }
        if let j = r.j, j.room.isObject {
            var next = OtRoom(j.room)
            // 받는 사이 기기에서 바꾼 내 설정은 지킨다
            if mark != touched, let now = details[id]?.detail?.prefs { next.detail?.prefs = now; next.favorite = now.favorite; next.muted = now.muted }
            if id == openId { next.unread = 0; next.mentionUnread = 0 }
            if details[id] != next { details[id] = next }
            return true
        }
        return r.fail?.status != 404
    }

    /// 내 설정 바꾸기 — 화면을 먼저 바꾸고 서버에 남긴다. left = "leave"(나가기) · "reject"(초대 거부)
    @discardableResult
    func prefs(roomId: String, muted: Bool? = nil, favorite: Bool? = nil, inputLocked: Bool? = nil, wallpaper: String? = nil, left: String? = nil) async -> Bool {
        var body: [String: Any] = ["room_id": roomId]
        if let muted { body["muted"] = muted }
        if let favorite { body["favorite"] = favorite }
        if let inputLocked { body["input_locked"] = inputLocked }
        if let wallpaper { body["wallpaper"] = wallpaper }
        if let left { body["left"] = left }
        let before = room(roomId), list = rooms
        withAnimation(.ftSnappy) {
            if left != nil { touched += 1; rooms?.removeAll { $0.id == roomId } }
            else {
                edit(roomId) { r in
                    if let muted { r.muted = muted; r.detail?.prefs.muted = muted }
                    if let favorite { r.favorite = favorite; r.detail?.prefs.favorite = favorite }
                    if let inputLocked { r.detail?.prefs.inputLocked = inputLocked }
                    if let wallpaper { r.detail?.prefs.wallpaper = wallpaper }
                }
                sort()
            }
        }
        let r = await OfficeAPI.call("prefs", body, timeout: 15)
        touched += 1
        if let j = r.j {
            if left == nil, j.prefs.isObject, details[roomId]?.detail != nil { details[roomId]?.detail?.prefs = OtPrefs(j.prefs) }
            if left != nil { forget(roomId) }
            await refresh()
            return true
        }
        withAnimation(.ftSnappy) {
            if left != nil { rooms = list } else if let before { edit(roomId) { $0 = before }; sort() }
        }
        if !r.cancelled { ofToast(r.fail?.say("바꾸지 못했어요") ?? "바꾸지 못했어요", error: true) }
        return false
    }

    /// 방 이름 바꾸기(단체방)
    func rename(roomId: String, name: String) async -> Bool {
        let r = await OfficeAPI.call("room_update", ["room_id": roomId, "name": name], timeout: 15)
        guard r.j != nil else { ofToast(r.fail?.say("이름을 바꾸지 못했어요") ?? "이름을 바꾸지 못했어요", error: true); return false }
        edit(roomId) { $0.name = name }
        await reload(roomId)
        return true
    }
    /// 방을 모두에게서 지우기
    func delete(roomId: String) async -> Bool {
        let r = await OfficeAPI.call("room_delete", ["room_id": roomId], timeout: 15)
        guard r.j != nil else { ofToast(r.fail?.say("지우지 못했어요") ?? "지우지 못했어요", error: true); return false }
        touched += 1
        withAnimation(.ftSnappy) { rooms?.removeAll { $0.id == roomId } }
        forget(roomId)
        await refresh()
        return true
    }
    /// 방 정보 · 목록을 함께 새로
    func reload(_ roomId: String) async {
        async let a: Bool = loadDetail(roomId)
        async let b: Void = refresh()
        _ = await (a, b)
    }
    /// 책갈피처럼 방 정보 한 칸만 바뀐 것
    func patchDetail(_ roomId: String, _ change: (inout OtRoom.Detail) -> Void) {
        guard var d = details[roomId]?.detail else { return }
        change(&d)
        touched += 1
        details[roomId]?.detail = d
    }

    /// 새 단체방 → 방 번호. 못 만들면 알림을 띄우고 nil
    func createRoom(name: String) async -> String? {
        let r = await OfficeAPI.call("room_create", ["name": name], timeout: 15)
        guard let id = r.j?.room_id.text else { ofToast(r.fail?.say("채팅방을 만들지 못했어요") ?? "채팅방을 만들지 못했어요", error: true); return nil }
        await refresh()
        return id
    }

    /// 1:1 방(없으면 만든다) → 방 번호. 못 열면 알림을 띄우고 nil. 마지막에 누른 것만 산다
    func openDm(memberId: String) async -> String? {
        dmSeq += 1
        let seq = dmSeq
        let r = await OfficeAPI.call("dm_open", ["member_id": memberId], timeout: 15)
        guard seq == dmSeq, !r.cancelled else { return nil }
        guard let id = r.j?.room_id.text else {
            let f = r.fail
            if f?.code == "NOT_READY_DM" { dm = false }
            ofToast(f?.offline == true ? "연결이 불안정해요 — 잠시 뒤 다시 해 주세요"
                : f?.code == "SELF" ? "나와는 1:1 채팅을 할 수 없어요"
                : f?.code == "NO_MEMBER" ? "사내 채팅을 쓰지 않는 계정이에요"
                : f?.code == "NOT_READY_DM" ? "1:1 채팅은 준비 중이에요"
                : f?.say("1:1 채팅방을 열지 못했어요") ?? "1:1 채팅방을 열지 못했어요", error: true)
            return nil
        }
        if room(id) == nil, let peer = people.first(where: { $0.id == memberId }) { fresh[id] = OtRoom(dm: id, peer: peer) }
        Task { await refresh() }
        return id
    }

    // MARK: 방 열기 · 시키기

    // 방 주소 = /chat/office/<방>, 그 위에 쌓이는 서랍 · 정리 판 = /chat/office/<방>/…
    private static let base = "/chat/office/"
    private typealias Spot = (nav: UINavigationController, at: Int)
    private static func path(_ v: UIViewController) -> String { (v as? FTScreenController)?.path.split(separator: "?").first.map(String.init) ?? "" }
    /// 아래쪽부터 찾은 첫 자리(두 칸이면 오른쪽 칸도)
    private static func spot(_ hit: (String) -> Bool) -> Spot? {
        guard let root = FTNav.shared.root else { return nil }
        for nav in [root.main, root.tabs.page?.detail].compactMap({ $0 }) {
            if let at = nav.viewControllers.firstIndex(where: { hit(path($0)) }) { return (nav, at) }
        }
        return nil
    }

    /// 방 열기 · 방에 시키기 — 떠 있으면 그 위의 화면 · 시트만 걷고, 다른 방을 보던 중이면 그 자리를 바꾼다(뒤로 = 목록)
    func open(_ roomId: String, _ command: OtCommand? = nil) {
        if let command { talk(roomId).waiting.append(command) }
        shownId = roomId
        guard let root = FTNav.shared.root, let sheet = root.presentedViewController, !sheet.isBeingDismissed else { show(roomId); return }
        root.dismiss(animated: true) { self.show(roomId) }
    }
    func tell(_ roomId: String, _ command: OtCommand) { open(roomId, command) }

    private func show(_ roomId: String) {
        let here = Self.base + roomId, main = FTNav.shared.root?.main
        if let s = Self.spot({ $0 == here }) {
            if s.nav !== main { main?.popToRootViewController(animated: true) }
            if s.at < s.nav.viewControllers.count - 1 { s.nav.popToViewController(s.nav.viewControllers[s.at], animated: true) }
            talk(roomId).flush()
            return
        }
        // 두 칸이면 오른쪽이 통째로 바뀐다. 한 칸이면 보이는 화면만 남기고 보던 방을 걷은 뒤 그것을 새 방으로
        guard let s = Self.spot({ $0.hasPrefix(Self.base) }), s.nav === main else { FTNav.shared.push(here); return }
        var stack = s.nav.viewControllers
        if s.at < stack.count - 1 { stack.removeSubrange(s.at..<(stack.count - 1)); s.nav.setViewControllers(stack, animated: false) }
        FTNav.shared.push(here, from: stack.last, replace: true)
    }
    /// 방 화면 닫기(나갔거나 지워진 방) — 방과 그 위 화면을 걷는다. 두 칸이면 오른쪽을 비운다
    func close(_ roomId: String) {
        let here = Self.base + roomId
        guard let root = FTNav.shared.root, let s = Self.spot({ $0 == here || $0.hasPrefix(here + "/") }) else { return }
        if s.at > 0 { s.nav.popToViewController(s.nav.viewControllers[s.at - 1], animated: true) } else { root.tabs.page?.clearDetail(); root.screenChanged() }
    }

    /// 그 방의 글 — 최근에 본 방 여섯은 들고 있어 다시 열면 바로 보인다
    func talk(_ id: String) -> OtTalk {
        recent.removeAll { $0 == id }
        recent.append(id)
        if let t = talks[id] { return t }
        let t = OtTalk(id)
        talks[id] = t
        for old in recent.dropLast(6) where talks[old]?.isIdle == true { talks[old] = nil }
        recent.removeAll { talks[$0] == nil }
        return t
    }
    private func forget(_ id: String) { details[id] = nil; fresh[id] = nil; talks[id] = nil; recent.removeAll { $0 == id }; OtTalk.dropCache(id) }

    /// 방을 보고 있다 / 떠났다
    func look(_ id: String?) {
        guard openId != id else { return }
        openId = id
        if let id { shownId = id }
        guard let id, let i = rooms?.firstIndex(where: { $0.id == id }), rooms![i].unread > 0 || rooms![i].mentionUnread > 0 else { return }
        touched += 1
        withAnimation(.ftSnappy) { rooms![i].unread = 0; rooms![i].mentionUnread = 0 }
        publish()
    }
    func leave(_ id: String) {
        if openId == id { openId = nil }
        DispatchQueue.main.async { [self] in if shownId == id, openId != id, Self.spot({ $0 == Self.base + id }) == nil { shownId = nil } }
    }
    /// 방금 보낸 · 받은 글을 목록에도 바로
    func noteLast(_ m: OtMessage) {
        guard let i = rooms?.firstIndex(where: { $0.id == m.roomId }), (rooms![i].last?.at ?? "") <= m.createdAt else { return }
        touched += 1
        withAnimation(.ftSnappy) {
            rooms![i].last = OtRoom.Last(body: String(m.body.prefix(200)), kind: m.kindName, video: m.isVideo, senderName: m.senderName, at: m.createdAt)
            sort()
        }
    }
}
