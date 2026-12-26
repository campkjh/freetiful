import SwiftUI

// TM 상담 — 로그인 토큰과 읽기 · 바꾸기 한곳(웹 _components/tm/store.tsx 와 같은 규칙).
//  · 우리 관리자면 로그인 없이 — 서버가 갖고 있는 연결(shared)을 함께 쓴다. 아직 연결 전이거나 끊겼을 때만 연결 카드.
//  · 내 TM 계정으로 따로 들어가면 그 토큰은 키체인에만. 끊기면(tm_auth) 지우고 함께 쓰는 연결로. 어드민 계정이 바뀌거나 로그아웃해도 지운다.
//  · 화면이 보일 때만 몇 초마다 새로 받고, 바뀐 게 없으면 서버가 { same } 만 준다.
//  · 바꾸는 요청이 떠나면 그 전에 떠난 읽기 응답은 버린다(옛 화면이 새 화면을 덮지 않게).

struct TmMe: Equatable {
    var email = "", seat = "", label = "", name = ""
    var must = false, admin = false
    init(_ j: J) { email = j.email.str; seat = j.seat.str; label = j.label.str; name = j.name.str; must = j.must.bool; admin = j.admin.bool }
}
struct TmSeat: Equatable, Identifiable { let id: String; let label: String }
struct TmOnline: Equatable { let who: String; let room: Int }

@MainActor @Observable
final class TmStore {
    static let shared = TmStore()

    /// 서버가 갖고 있는 연결을 쓴다는 표시 — 진짜 토큰이 아니다
    static let common = "freetiful-shared"
    private(set) var token = ""
    /// 함께 쓰는 연결로 보고 있다
    var isCommon: Bool { token == Self.common }
    /// 스스로 [다른 TM 계정으로]를 눌러 로그인 카드를 연 상태 — 되돌아갈 길을 보여 준다
    private(set) var switching = false
    private(set) var me: TmMe?
    private(set) var seats: [TmSeat] = []
    /// 지금 근무 중인 자리
    private(set) var duty: [String] = []
    /// 나 말고 지금 들어와 있는 사람과 보고 있는 상담
    private(set) var online: [TmOnline] = []
    /// 로그인이 끊긴 까닭(로그인 카드에 보인다)
    private(set) var why = ""

    /// 앞에 받은 화면 — 다시 들어오면 바로 보여 주고 새 값으로 갈아 끼운다
    @ObservationIgnored private var cache: [String: J] = [:]
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private var count: Int?
    /// 이 토큰으로 로그인한 어드민
    @ObservationIgnored private var owner = ""
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var beating: Task<Void, Never>?
    @ObservationIgnored private var room = 0

    private struct Pass: Codable { let token: String; let owner: String }
    private static let key = "tm"

    private var start: String { FTSession.shared.user?.isAdmin == true ? Self.common : "" }

    private init() {
        token = start
        owner = FTSession.shared.user?.id ?? ""
        if let pass = FTKeychain.read(Pass.self, Self.key) {
            if pass.owner == FTSession.shared.user?.id { token = pass.token; owner = pass.owner } else { FTKeychain.write(Pass?.none, Self.key) }
        }
        // 토큰이 새로 돌기만 해도 오는 신호라 사람이 바뀌었는지 보고 지운다
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.owner != FTSession.shared.user?.id ?? "" else { return }
                self.drop()
                self.join()
            }
        }
    }

    /// 접속 표시를 할 수 있는 상태
    private var can: Bool { !token.isEmpty && me?.seat.isEmpty == false && me?.must == false }
    func label(_ seat: String) -> String { seats.first { $0.id == seat }?.label ?? seat }

    // MARK: 보내기

    static func code(_ error: Error) -> String { (error as? FTAPI.Failure)?.body.code.str ?? "" }
    /// 서버가 준 까닭이 우리말이면 그대로, 아니면 우리 말로
    static func fail(_ error: Error, _ fallback: String) -> String {
        guard let e = error as? FTAPI.Failure else { return fallback }
        let said = e.status == 0 ? e.message : e.body.message.str
        return said.range(of: "[가-힣]", options: .regularExpression) != nil ? said : fallback
    }

    func send(_ body: [String: Any], _ path: String = "/admin/tm") async throws -> J {
        guard let url = FTAPI.url(path) else { throw FTAPI.Failure(status: 0, message: "주소가 올바르지 않아요", body: .null) }
        let mine = token
        // 저장은 서버가 읽고 저장하느라 20초까지 걸릴 수 있다
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        req.httpMethod = "POST"
        req.setValue("ios", forHTTPHeaderField: "x-platform")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !mine.isEmpty { req.setValue(mine, forHTTPHeaderField: "x-tm-token") }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do { return try await FTAPI.run(req) } catch {
            if Self.code(error) == "tm_auth", token == mine, !mine.isEmpty {
                if mine == Self.common { drop(Self.fail(error, "")) } else { drop(); join() }   // 내 토큰이 끊기면 함께 쓰는 연결로
            }
            throw error
        }
    }

    // MARK: 로그인

    /// share = 우리 관리자 모두가 로그인 없이 쓰게 연결한다
    func login(_ email: String, _ password: String, share: Bool) async throws {
        let user = FTSession.shared.user?.id ?? ""
        let r = try await send(["email": email, "password": password, "share": share], "/admin/tm/login")
        guard user == FTSession.shared.user?.id ?? "" else { throw CancellationError() }
        drop()
        let me = TmMe(r.me)
        self.me = me
        seats = [TmSeat(id: me.seat, label: me.label)]
        owner = user
        if r.shared.bool { token = Self.common } else {
            token = r.token.str
            FTKeychain.write(Pass(token: token, owner: owner), Self.key)
        }
        if share, !r.shared.bool { FTToast.show(me.admin ? "이 기기에서만 로그인했어요" : "TM 관리자 자리가 아니라 이 기기에서만 로그인했어요") }
    }
    /// 다른 TM 계정으로 들어가려고 — 로그인 카드를 연다
    func signOut() {
        off()
        drop()
        switching = true
    }
    /// 함께 쓰는 연결로
    func join() {
        why = ""
        switching = false
        owner = FTSession.shared.user?.id ?? ""
        token = start
    }
    /// 새 비밀번호를 정했다 — 토큰은 그대로라 바로 이어서 쓴다
    func passed() { me?.must = false }

    private func drop(_ reason: String = "") {
        FTKeychain.write(Pass?.none, Self.key)
        cache = [:]; order = []; count = nil; room = 0
        me = nil; seats = []; duty = []; online = []
        why = reason
        token = ""; owner = ""; switching = false
        TmDesk.shared.clear()
    }

    // MARK: 받은 화면

    func cached(_ key: String) -> J? { cache[key] }
    func keep(_ key: String, _ res: J) {
        cache[key] = res
        order.removeAll { $0 == key }
        order.append(key)
        if order.count > 40 { cache[order.removeFirst()] = nil }
        let me = TmMe(res.me), seats = res.seats.arr.map { TmSeat(id: $0.id.str, label: $0.label.str) }, duty = res.duty.strings
        if me != self.me { self.me = me }
        if seats != self.seats { self.seats = seats }
        if duty != self.duty { self.duty = duty }
        let now = res.latest.count.int
        if let count, now > count { FTToast.show("새 신청이 들어왔어요 · \(res.latest.name.str)") }
        count = now
    }

    // MARK: 접속 표시 — TM 화면이 보이는 동안 3초마다. 나가면 바로 끈다

    func enter() {
        viewers += 1
        guard beating == nil else { return }
        beating = Task { [weak self] in
            while !Task.isCancelled {
                await self?.beat()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }
    func leave() {
        viewers -= 1
        // 화면을 옮기는 사이(앞 화면이 먼저 꺼진다)에는 끄지 않는다
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard viewers == 0, beating != nil else { return }
            beating?.cancel()
            beating = nil
            off()
        }
    }
    /// 지금 보고 있는 상담(없으면 0) — 다른 상담원에게 '보는 중'으로 보인다
    func watch(_ id: Int) {
        guard room != id else { return }
        room = id
        if beating != nil { Task { await beat() } }
    }
    func unwatch(_ id: Int) { if room == id { watch(0) } }
    private func beat() async {
        guard can, let seat = me?.seat, let r = try? await send(["action": "ping", "who": seat, "room": room]), !Task.isCancelled else { return }
        let next = r.online.arr.map { TmOnline(who: $0.who.str, room: $0.room.int) }
        if next != online { online = next }
    }
    private func off() {
        guard can, let seat = me?.seat else { return }
        // 앱을 뒤로 보내는 순간에도 이 한 번은 나가게
        let task = UIApplication.shared.beginBackgroundTask()
        let body: [String: Any] = ["action": "ping", "who": seat, "off": true]
        Task {
            _ = try? await send(body)
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}

/// 화면 하나 읽기 — ask 가 바뀌면 새로 받고, 보이는 동안 몇 초마다 바뀐 게 있나 묻는다(.tmLive).
/// data 는 다음 것이 올 때까지 앞의 것을 보여 준다. fresh = 지금 ask 의 것이 맞는지
@MainActor @Observable
final class TmFeed {
    struct Ask: Equatable {
        var view: String
        var room = 0
        var open = "", kind = ""
        var key: String { "\(view)|\(room)|\(open)|\(kind)" }
        var body: [String: Any] {
            var b: [String: Any] = ["view": view]
            if room > 0 { b["room"] = room }
            if !open.isEmpty { b["open"] = open }
            if !kind.isEmpty { b["kind"] = kind }
            return b
        }
    }
    var ask: Ask { didSet { if ask != oldValue { show(ask) } } }
    private(set) var data: J?
    private(set) var key = ""
    /// 새 자료가 올 때마다 1씩 — 목록이 다시 거르는 신호
    private(set) var stamp = 0
    private(set) var error: Error?
    private(set) var acting = 0
    var fresh: Bool { key == ask.key }
    var busy: Bool { acting > 0 }

    @ObservationIgnored private var owner = ""
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var misses = 0
    @ObservationIgnored private var run: (turn: Int, key: String, task: Task<Void, Never>)?
    private var store: TmStore { .shared }

    init(_ view: String, open: String = "", kind: String = "") { ask = Ask(view: view, open: open, kind: kind) }

    /// 받아 둔 것이 있으면 먼저 보여 준다. TM 계정이 바뀌었으면 앞 계정 것을 비운다
    func settle() {
        if owner != store.token {
            owner = store.token
            turn += 1; misses = 0
            data = nil; key = ""; error = nil; stamp += 1
        }
        if !fresh { show(ask) }
    }
    private func show(_ q: Ask) {
        error = nil; misses = 0
        guard let hit = store.cached(q.key) else { return }
        set(q.key, hit)
    }
    private func set(_ k: String, _ res: J) {
        key = k
        data = res.data.exists ? res.data : nil
        stamp += 1
    }
    private func put(_ q: Ask, _ res: J) {
        store.keep(q.key, res)
        if q.key == ask.key { set(q.key, res) }
    }

    /// 같은 것을 받는 중이면 그것을 기다린다 — 화면이 바뀌어도 떠난 요청은 끝까지 받아 둔다
    func pull() async {
        guard !store.token.isEmpty else { return }
        let q = ask
        if let run, run.turn == turn, run.key == q.key { return await run.task.value }
        turn += 1
        let my = turn
        let task = Task { await self.fetch(q, my) }
        run = (my, q.key, task)
        await task.value
        if run?.turn == my { run = nil }
    }
    private func fetch(_ q: Ask, _ my: Int) async {
        var body = q.body
        body["action"] = "load"
        if let seen = store.cached(q.key)?.seen.text { body["seen"] = seen }
        do {
            let r = try await store.send(body)
            guard my == turn else { return }
            misses = 0
            if error != nil { error = nil }
            if !r.same.bool { put(q, r) } else if key != q.key, let hit = store.cached(q.key) { set(q.key, hit) }
        } catch {
            guard my == turn, !(error is CancellationError), TmStore.code(error) != "tm_auth" else { return }
            misses += 1
            // 잠깐 끊긴 건 다음 번에 저절로 낫는다 — 보던 게 있으면 세 번 이어 안 될 때만 알린다
            if key != q.key || misses >= 3 { self.error = error }
        }
    }

    /// 받은 자료 — 아직이면 받아서 준다(목록 틀이 부른다)
    func ready(_ what: String) async throws -> J {
        if !fresh || data == nil { await pull() }
        if fresh, let data { return data }
        if TmStore.shared.token.isEmpty { throw CancellationError() }
        let text = error.map { TmStore.fail($0, "\(what) 불러오지 못했어요") } ?? "\(what) 불러오지 못했어요"
        throw FTAPI.Failure(status: (error as? FTAPI.Failure)?.status ?? 0, message: text, body: .null)
    }

    /// 바꾸기 — 성공하면 답, 실패하면 nil(까닭은 이미 알림으로 보였다). 저절로 다시 보내지 않는다
    @discardableResult
    func act(_ body: [String: Any], ok: String? = nil, quiet: ((Error) -> Void)? = nil) async -> J? {
        let q = ask, mine = store.token
        turn += 1
        acting += 1
        defer { acting -= 1 }
        do {
            let r = try await store.send(body.merging(["then": q.body]) { $1 })
            guard mine == store.token else { return nil }
            turn += 1
            if r.fresh.isObject { put(q, r.fresh) } else { Task { await pull() } }
            if let said = r.notice.text { FTToast.show(said) } else if let ok { FTToast.show(ok) }
            return r
        } catch {
            turn += 1
            let code = TmStore.code(error)
            if let quiet { quiet(error) } else if code != "tm_auth", !(error is CancellationError) {
                FTToast.show(TmStore.fail(error, "바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요"), error: true)
            }
            // 그사이 바뀌었거나 됐는지 모르는 때 — 지금 값으로 맞춘다
            if code != "tm_auth", code != "bad" { Task { await pull() } }
            return nil
        }
    }
}

private struct TmLive: ViewModifier {
    let feed: TmFeed
    let every: Double
    let on: Bool
    @Environment(\.adActive) private var active
    @Environment(\.ftScreen) private var screen
    private struct Key: Equatable { let on: Bool; let token: String; let must: Bool; let ask: TmFeed.Ask }

    func body(content: Content) -> some View {
        let token = TmStore.shared.token
        let live = on && active && !token.isEmpty && screen?.isVisible ?? true && FTActive.shared.phase != .background
        content.task(id: Key(on: live, token: token, must: TmStore.shared.me?.must == true, ask: feed.ask)) {
            feed.settle()
            // 첫 자료는 화면이 다 밀려 들어오기 전에 미리 부른다
            guard live else { if on, active, feed.data == nil { await feed.pull() }; return }
            while !Task.isCancelled {
                await feed.pull()
                try? await Task.sleep(for: .seconds(every))
            }
        }
    }
}
private struct TmPresence: ViewModifier {
    @Environment(\.adActive) private var active
    @Environment(\.ftScreen) private var screen
    func body(content: Content) -> some View {
        let on = active && screen?.isVisible ?? true && FTActive.shared.phase != .background
        content.task(id: on) {
            guard on else { return }
            TmStore.shared.enter()
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            TmStore.shared.leave()
        }
    }
}
extension View {
    /// 보이는 동안만 이 화면의 자료를 새로 받는다(기본 6초 · 채팅 2.5초)
    func tmLive(_ feed: TmFeed, every: Double = 6, on: Bool = true) -> some View { modifier(TmLive(feed: feed, every: every, on: on)) }
    /// 보이는 동안 '지금 접속'에 나를 올린다
    func tmPresence() -> some View { modifier(TmPresence()) }
}
