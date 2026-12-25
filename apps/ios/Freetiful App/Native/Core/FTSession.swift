import Foundation
import Observation
import OneSignalFramework
import UIKit
import WebKit

/// 로그인한 사람. 모르는 값은 raw 에서 바로 읽는다(user.raw.referralCode.str)
struct FTUser: Equatable, Identifiable {
    let raw: J
    var id: String { raw.id.str }
    var name: String { raw.name.str }
    var email: String? { raw.email.text }
    var phone: String? { raw.phone.text }
    var role: String { raw.role.text ?? "general" }
    var image: String? { raw.profileImageUrl.text }
    var isPro: Bool { role == "pro" }
    var isPlanner: Bool { role == "planner" }

    /// 웹 lib/admin-access.ts · API admin.guard.ts 와 같은 기준 — 바꿀 땐 셋 다
    var isAdmin: Bool {
        role == "admin"
            || ["admin@freetiful.com", "freetiful2025@naver.com", "freetiful2025@admin.com"].contains((email ?? "").lowercased())
            || id == "a7c23078-a2cd-4643-87c0-c9292321bc3b"
    }

    init?(_ j: J) {
        guard j.id.text != nil else { return nil }
        raw = j
    }
    static func == (a: FTUser, b: FTUser) -> Bool { a.id == b.id && a.raw.jsonData == b.raw.jsonData }
}

/// 이 기기에 저장한 계정(마이 탭 두 번 누름 = 계정 전환) — 웹 accounts.store.ts 와 같은 뜻
struct FTSavedAccount: Codable, Identifiable, Equatable {
    var id: String
    var user: Data
    var tokens: FTTokens
    var addedAt: Date
    var lastUsedAt: Date
    var profile: FTUser? { FTUser(J.parse(user)) }
}

@MainActor
@Observable
final class FTSession {
    static let shared = FTSession()

    private(set) var user: FTUser?
    private(set) var accounts: [FTSavedAccount] = []
    var isLoggedIn: Bool { user != nil }
    /// 하단 탭 묶음을 고르는 값
    var role: String { user?.role ?? "guest" }

    @ObservationIgnored private let userKey = "ft.native.user"
    /// 가짜 서버로 볼 때 진짜 계정 목록에 섞이지 않게
    @ObservationIgnored private let accountsKey = FTAPI.isMock ? "accounts.mock" : "accounts"
    @ObservationIgnored private var profileAt: Date?
    @ObservationIgnored private var migrator: FTLegacyWebSession?

    private init() {
        accounts = FTKeychain.read([FTSavedAccount].self, accountsKey) ?? []
        if let data = UserDefaults.standard.data(forKey: userKey), FTKeychain.read(FTTokens.self, "tokens") != nil {
            user = FTUser(J.parse(data))
        }
        #if DEBUG
        // 가짜 서버로 로그인한 화면 보기: -mockAPI http://127.0.0.1:47930 -mockRole general|pro|planner|admin
        if FTAPI.isMock {
            let args = CommandLine.arguments
            let role = args.firstIndex(of: "-mockRole").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            if role == "keep" {
                // 지난번에 켰을 때 로그인한 그대로 — 껐다 켜도 로그인이 남는지 볼 때
            } else if let role, role != "guest" {
                if let me = FTUser(J(["id": "mock-\(role)", "name": ["pro": "박도윤", "planner": "이하린", "admin": "김정현"][role] ?? "한서윤",
                                 "email": "mock-\(role)@example.com", "phone": "01000000000", "role": role] as [String: Any])) { apply(me) }
                let tokens = FTTokens(access: "mock.\(role).a", refresh: "mock.\(role).r")
                Task { await FTTokenBox.shared.set(tokens) }
            } else {
                user = nil
                Task { await FTTokenBox.shared.set(nil) }
            }
        }
        #endif
    }

    // MARK: 시작

    /// 앱이 켜질 때 한 번 — 옛 앱(웹뷰)에서 로그인해 둔 사람은 그대로 이어 준다
    func start() {
        guard !FTAPI.isMock else { return }
        if user != nil {
            Task { await refreshProfile() }
            return
        }
        // 누구인지는 모르는데 토큰만 남았으면 버린다 — 비회원 화면에 로그인한 요청이 섞이지 않게
        if FTKeychain.read(FTTokens.self, "tokens") != nil { Task { if self.user == nil { await FTTokenBox.shared.set(nil) } } }
        guard !Self.migrated else { return }
        let m = FTLegacyWebSession()
        migrator = m
        m.read { [weak self] result in
            guard let self else { return }
            self.migrator = nil
            // 웹이 안 떠서 못 읽었으면 다음에 켤 때 다시 — '옮겼다'고 찍어 버리면 로그인이 영영 사라진다.
            // 그 사이 앱에서 로그인했으면(migrated) 옛 것은 쓰지 않는다
            guard case .read(let found) = result, !Self.migrated else { return }
            UserDefaults.standard.set(true, forKey: "ft.native.migrated")
            guard self.user == nil, let found, let user = FTUser(found.user) else { return }
            Task {
                await self.signIn(user: user, tokens: found.tokens, quiet: true)
                await self.refreshProfile()
            }
        }
    }

    /// 옛 웹 로그인을 이미 옮겼는가(옮길 것이 없었어도 · 앱에서 새로 로그인했어도)
    static var migrated: Bool { UserDefaults.standard.bool(forKey: "ft.native.migrated") }

    // MARK: 로그인 · 로그아웃

    /// 로그인 응답({ user, tokens:{accessToken, refreshToken} } 또는 평평한 모양)으로 로그인
    @discardableResult
    func signIn(response j: J) async -> Bool {
        let box = j.tokens.isObject ? j.tokens : j
        guard let access = box.accessToken.text, let refresh = box.refreshToken.text, let user = FTUser(j.user) else { return false }
        await signIn(user: user, tokens: FTTokens(access: access, refresh: refresh))
        return true
    }

    func signIn(user next: FTUser, tokens: FTTokens, quiet: Bool = false) async {
        if !FTAPI.isMock { UserDefaults.standard.set(true, forKey: "ft.native.migrated") }
        let changed = user?.id != next.id
        await FTTokenBox.shared.set(tokens)
        if changed { FTCache.shared.clearUser() }
        apply(next)
        remember(tokens)
        OneSignal.login(next.id)
        FTPush.shared.flush()
        NotificationCenter.default.post(name: .ftSessionChanged, object: nil, userInfo: ["quiet": quiet])
    }

    func signOut(forget: Bool = true) async {
        let tokens = await FTTokenBox.shared.current
        let id = user?.id
        user = nil
        UserDefaults.standard.removeObject(forKey: userKey)
        await FTTokenBox.shared.set(nil)
        FTCache.shared.clearUser()
        if forget, let id { accounts.removeAll { $0.id == id }; saveAccounts() }
        OneSignal.logout()
        FTWebStore.clearAuth()
        NotificationCenter.default.post(name: .ftSessionChanged, object: nil)
        if let tokens { Task { await revoke(tokens) } }   // 답을 기다리지 않는다 — 인터넷이 느려도 로그아웃은 바로
    }

    /// 서버에서도 그 세션을 끊는다
    private func revoke(_ tokens: FTTokens) async {
        _ = try? await FTAPI.send("POST", "/auth/logout", body: ["refreshToken": tokens.refresh], auth: false, bearer: tokens.access)
    }

    /// 서버가 세션이 끝났다고 했을 때(다른 곳에서 로그아웃 · 오래됨)
    func expired() async {
        guard user != nil else { return }
        await signOut(forget: false)
        FTToast.show("로그인이 만료됐어요. 다시 로그인해 주세요")
        FTNav.shared.presentLogin()
    }

    /// 토큰이 새로 돌았다 — 저장한 계정 · 떠 있는 웹 화면에도 알려 준다.
    /// 저장한 계정은 옛 토큰으로 찾는다(그 사이 계정을 바꿨어도 남의 칸에 적히지 않게)
    func tokensRotated(_ old: FTTokens, to next: FTTokens) async {
        let current = await FTTokenBox.shared.current == next
        if let i = accounts.firstIndex(where: { $0.tokens.refresh == old.refresh }) {
            accounts[i].tokens = next
            saveAccounts()
        } else if current {
            remember(next)
        } else {
            Task { await revoke(next) }   // 로그아웃한 뒤에 온 답 — 아무도 쓰지 않는다
        }
        if current { FTWebStore.broadcast(user: user, tokens: next) }
    }

    /// 내 정보 새로 받기. `fresh` 초 안에 받았으면 건너뛴다
    func refreshProfile(fresh: TimeInterval = 0) async {
        guard let me = user else { return }
        if fresh > 0, let profileAt, Date().timeIntervalSince(profileAt) < fresh { return }
        guard let j = try? await FTAPI.get("/users/profile", fresh: true) else { return }
        let box = j.data.isObject ? j.data : j
        guard var dict = box.raw as? [String: Any], let id = box.id.text, user?.id == me.id else { return }
        // 다른 계정에 합쳐진 계정(어드민 · 비회원 합치기) — 서버는 본 계정으로 답한다. 앱도 본 계정으로 이어 간다
        if id != me.id {
            guard let merged = FTUser(box), let tokens = await FTTokenBox.shared.current, user?.id == me.id else { return }
            accounts.removeAll { $0.id == me.id }
            await signIn(user: merged, tokens: tokens, quiet: true)
            return
        }
        profileAt = Date()
        // 사회자는 대표 사진이 내 사진 — 새로 받을 때까지 지금 사진을 둔다(깜빡이지 않게)
        let isPro = box.proProfile.status.text != nil
        if isPro, let photo = user?.image { dict["profileImageUrl"] = photo }
        guard let next = FTUser(J(dict)) else { return }
        apply(next)
        // 신청이 승인되는 등 회원 종류가 바뀌었으면 탭 묶음부터 새로
        if next.role != me.role { NotificationCenter.default.post(name: .ftSessionChanged, object: nil, userInfo: ["quiet": true]) }
        guard isPro, let mine = try? await FTAPI.get("/pro/profile"), user?.id == me.id else { return }
        let photos = mine.images.arr
        let photo = (photos.first { $0.isPrimary.bool } ?? photos.first)?.imageUrl.text ?? mine.user.profileImageUrl.text
        if let photo, photo != user?.image { update(["profileImageUrl": photo]) }
    }

    /// 프로필을 고친 뒤 화면에 바로 반영
    func update(_ changes: [String: Any?]) {
        guard let user, var dict = user.raw.raw as? [String: Any] else { return }
        for (key, value) in changes { dict[key] = value ?? NSNull() }
        if let next = FTUser(J(dict)) { apply(next) }
    }

    private func apply(_ next: FTUser) {
        user = next
        if let data = next.raw.jsonData { UserDefaults.standard.set(data, forKey: userKey) }
    }

    // MARK: 저장한 계정(최대 8)

    private func remember(_ tokens: FTTokens) {
        guard let user, let data = user.raw.jsonData else { return }
        let now = Date()
        if let i = accounts.firstIndex(where: { $0.id == user.id }) {
            accounts[i].user = data; accounts[i].tokens = tokens; accounts[i].lastUsedAt = now
        } else {
            accounts.append(FTSavedAccount(id: user.id, user: data, tokens: tokens, addedAt: now, lastUsedAt: now))
            if accounts.count > 8, let old = accounts.filter({ $0.id != user.id }).min(by: { $0.lastUsedAt < $1.lastUsedAt }) {
                accounts.removeAll { $0.id == old.id }
            }
        }
        saveAccounts()
    }

    /// 지금 계정을 목록에 넣어 둔다 — 계정 전환 창을 열 때 · 다른 계정을 더하기 전
    func rememberCurrent() async {
        guard let tokens = await FTTokenBox.shared.current else { return }
        remember(tokens)
    }

    func forget(_ id: String) {
        accounts.removeAll { $0.id == id }
        saveAccounts()
    }

    func importAccounts(_ list: [FTSavedAccount]) {
        for a in list where !accounts.contains(where: { $0.id == a.id }) { accounts.append(a) }
        saveAccounts()
    }

    private func saveAccounts() { FTKeychain.write(accounts, accountsKey) }

    /// 이 기기에서 빼기 — 목록에서 지우고 그 계정의 서버 세션도 끊는다
    func remove(_ account: FTSavedAccount) {
        forget(account.id)
        guard var req = FTAPI.url("/auth/logout").map({ URLRequest(url: $0) }) else { return }
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(account.tokens.access)", forHTTPHeaderField: "Authorization")
        req.httpBody = J(["refreshToken": account.tokens.refresh]).jsonData
        let request = req
        Task { _ = try? await FTAPI.raw(request) }
    }

    enum Alive { case ok(FTUser, FTTokens), expired, offline }

    /// 저장한 토큰이 아직 쓸 만한지 — 프로필을 물어보고, 죽었으면 갱신 토큰으로 한 번만(지금 로그인은 건드리지 않는다)
    func alive(_ account: FTSavedAccount) async -> Alive {
        func profile(_ access: String) async -> (user: J?, status: Int) {
            guard let url = FTAPI.url("/users/profile") else { return (nil, 0) }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
            guard let (data, status) = try? await FTAPI.raw(req) else { return (nil, 0) }
            guard (200..<300).contains(status) else { return (nil, status) }
            let j = J.parse(data)
            return (j.data.isObject ? j.data : j, status)
        }
        guard let saved = account.profile else { return .expired }
        let first = await profile(account.tokens.access)
        if (200..<300).contains(first.status) { return .ok(first.user.flatMap(FTUser.init) ?? saved, account.tokens) }
        guard first.status == 401 else { return .offline }
        do {
            let j = try await FTAPI.send("POST", "/auth/refresh", body: ["refreshToken": account.tokens.refresh], timeout: 30, auth: false, bearer: account.tokens.access)
            let box = j.tokens.isObject ? j.tokens : j
            guard let access = box.accessToken.text else { return .expired }
            let tokens = FTTokens(access: access, refresh: box.refreshToken.text ?? account.tokens.refresh)
            if let i = accounts.firstIndex(where: { $0.id == account.id }) { accounts[i].tokens = tokens; saveAccounts() }
            let again = await profile(access)
            if again.status == 401 { return .expired }   // 갱신은 됐는데 막혔으면 정지 · 탈퇴한 계정
            return .ok(again.user.flatMap(FTUser.init) ?? saved, tokens)
        } catch {
            let status = (error as? FTAPI.Failure)?.status ?? 0
            return [400, 401, 403].contains(status) ? .expired : .offline
        }
    }

    enum SwitchResult { case ok, current, expired, offline }

    /// 저장한 계정으로 바꾸기 — 먼저 살아 있는지 확인하고, 죽었으면 목록에서 뺀다
    func switchTo(_ account: FTSavedAccount) async -> SwitchResult {
        guard account.id != user?.id else { return .current }
        switch await alive(account) {
        case .expired: forget(account.id); return .expired
        case .offline: return .offline
        case .ok(let next, let tokens):
            if next.id != account.id { forget(account.id) }   // 다른 계정에 합쳐진 계정
            await signIn(user: next, tokens: tokens)
            return .ok
        }
    }
}

extension Notification.Name {
    /// 로그인 · 로그아웃 · 계정 전환 — 화면들이 다시 불러온다
    static let ftSessionChanged = Notification.Name("ftSessionChanged")
}

/// 옛 앱(웹뷰)의 로그인 = https://freetiful.com 의 localStorage. 숨은 웹뷰로 한 번 읽어 온다
@MainActor
final class FTLegacyWebSession: NSObject, WKNavigationDelegate {
    struct Found { let user: J; let tokens: FTTokens }
    /// read = 웹 저장소를 열어 봤다(로그인이 없었으면 nil) · failed = 열지도 못했다
    enum Result { case read(Found?), failed }
    private var web: WKWebView?
    private var done: ((Result) -> Void)?

    func read(_ done: @escaping (Result) -> Void) {
        self.done = done
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), configuration: config)
        web.navigationDelegate = self
        self.web = web
        web.loadHTMLString("<!doctype html><title>.</title>", baseURL: URL(string: FTAPI.webBase + "/"))
        // 업데이트하고 처음 켤 때는 웹이 늦게 뜨기도 한다 — 화면은 기다리지 않으니 넉넉히
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.finish(.failed) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let js = "(function(){try{return JSON.stringify({a:localStorage.getItem('prettyful-auth'),l:localStorage.getItem('freetiful-accounts-v1')})}catch(e){return ''}})()"
        webView.evaluateJavaScript(js) { [weak self] value, _ in
            guard let text = value as? String, !text.isEmpty else { self?.finish(.failed); return }
            let j = J.parse(text)
            let saved = J.parse(j.l.str).state.accounts.arr.compactMap { a -> FTSavedAccount? in
                guard let id = a.id.text, let data = a.user.jsonData, let access = a.accessToken.text, let refresh = a.refreshToken.text else { return nil }
                return FTSavedAccount(id: id, user: data, tokens: FTTokens(access: access, refresh: refresh), addedAt: a.addedAt.date ?? Date(), lastUsedAt: a.lastUsedAt.date ?? Date())
            }
            if !saved.isEmpty { FTSession.shared.importAccounts(saved) }
            let state = J.parse(j.a.str).state
            guard state.user.id.text != nil, let access = state.accessToken.text, let refresh = state.refreshToken.text else { self?.finish(.read(nil)); return }
            self?.finish(.read(Found(user: state.user, tokens: FTTokens(access: access, refresh: refresh))))
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failed) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(.failed) }

    private func finish(_ found: Result) {
        guard let done else { return }
        self.done = nil
        web?.navigationDelegate = nil
        web = nil
        done(found)
    }
}

/// OneSignal 기기 번호 → 서버(/push/onesignal/register). 로그인 전이면 들고 있다가 로그인하면 보낸다
@MainActor
final class FTPush {
    static let shared = FTPush()
    private var pending: String?
    private var sent: String?

    func start() {
        NotificationCenter.default.addObserver(forName: .didReceivePushId, object: nil, queue: .main) { [weak self] note in
            guard let id = note.object as? String, !id.isEmpty else { return }
            MainActor.assumeIsolated {
                self?.pending = id
                self?.flush()
            }
        }
    }

    /// 알림 권한 묻기(아직 안 물었을 때만 창이 뜬다)
    func ask() async -> Bool {
        let ok = await withCheckedContinuation { done in
            OneSignal.Notifications.requestPermission({ done.resume(returning: $0) }, fallbackToSettings: false)
        }
        if ok { flush() }
        return ok
    }

    func flush() {
        guard let user = FTSession.shared.user, !FTAPI.isMock else { return }
        guard let id = pending else {
            #if !targetEnvironment(simulator)
            OneSignalManager.shared.deliverCurrentPushId()
            #endif
            return
        }
        let mark = user.id + id
        guard sent != mark else { return }
        sent = mark
        OneSignal.login(user.id)
        Task {
            do { try await FTAPI.post("/push/onesignal/register", ["playerId": id, "platform": "iOS"]) }
            catch { self.sent = nil }
        }
    }
}
