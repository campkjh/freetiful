import Network
import SwiftUI
import UIKit
import UserNotifications

/// 프로그램 전체 — 새 글 살피기 · 알림 · 뱃지 · 메뉴 막대 아이콘 · 인터넷 · 잠자기
@MainActor
final class MacDesk: NSObject, DeskHost {
    static let shared = MacDesk()
    /// 맥에서만 되는 일을 하는 묶음(Contents/PlugIns/DeskKit.bundle)
    private(set) var kit: DeskKitAPI?
    private(set) var quitting = false
    private var clock: Timer?
    private let net = NWPathMonitor()
    private var netUp = true
    private var base: [String: MacFresh.Was]?
    private var who = ""
    private var busy = false
    private var restored = false
    /// 로그인 전에 알림을 눌렀다
    private var tapped: String?

    func start() {
        if let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("DeskKit.bundle"), let b = Bundle(url: url) {
            do { try b.loadAndReturnError() } catch { NSLog("DeskKit 못 불러옴: \(error)") }
            if let c = b.principalClass as? NSObject.Type { kit = unsafeBitCast(c.init(), to: DeskKitAPI.self) }
        }
        kit?.start(self)
        if kit?.startedByLogin == true { kit?.hide() }
        MacNotifier.shared.start()
        OtStore.shared.boot()
        let center = NotificationCenter.default
        center.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.userChanged() } }
        center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.quitting = true } }
        clock = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        clock?.tolerance = 0.5
        net.pathUpdateHandler = { [weak self] p in
            let up = p.status == .satisfied
            DispatchQueue.main.async { MainActor.assumeIsolated { guard let self else { return }; let was = self.netUp; self.netUp = up; if up, !was { self.reload() } } }
        }
        net.start(queue: .global(qos: .utility))
        MacUpdater.shared.start()
        watch()
        userChanged()
    }

    private func userChanged() {
        let now = FTSession.shared.user?.id ?? ""
        if now != who { base = nil; restored = false }
        who = now
        if now.isEmpty { MacNotifier.shared.clearAll(); kit?.badge(0); MacWindows.closeRooms(); return }
        Task { await ChatOffice.shared.refresh(); tick() }
    }

    // MARK: 새 글

    /// 창을 닫아 둬도 5초마다 방 목록을 읽어 새 글을 알린다
    func tick() {
        guard !busy, !who.isEmpty, ChatOffice.shared.canChat else { return }
        busy = true
        Task {
            await OtStore.shared.refresh()
            busy = false
            guard let rooms = OtStore.shared.rooms, FTSession.shared.user?.id == who else { return }
            MacNotifier.shared.ask()
            for f in MacFresh.find(base, rooms, me: OtStore.shared.me.name) where f.room.id != OtStore.shared.openId { MacNotifier.shared.show(f) }
            base = MacFresh.base(rooms)
            restore()
        }
    }
    /// 지난번에 띄워 둔 톡방 창들 · 로그인 전에 누른 알림
    private func restore() {
        guard !restored else { return }
        restored = true
        for id in MacPrefs.openRooms where OtStore.shared.room(id) != nil { MacWindows.room(id) }
        if let t = tapped { tapped = nil; deskRoom(t) }
    }

    /// 뱃지 — 알림 끈 방은 나를 부른 글만 센다
    private func watch() {
        withObservationTracking {
            let n = (OtStore.shared.rooms ?? []).reduce(0) { $0 + max(0, $1.muted ? $1.mentionUnread : $1.unread) }
            kit?.badge(who.isEmpty ? 0 : n)
            _ = OtStore.shared.openId
        } onChange: { [weak self] in DispatchQueue.main.async { self?.watch(); if let id = OtStore.shared.openId { MacNotifier.shared.clear(id) } } }
    }

    func reload() {
        tick()
        Task { await ChatOffice.shared.refresh(); AdBadge.shared.recount() }
        NotificationCenter.default.post(name: .macReload, object: nil)
    }

    // MARK: DeskHost

    func deskRoom(_ id: String) {
        guard FTSession.shared.isLoggedIn else { tapped = id; MacWindows.main(); return }
        if MacWindows.all.contains(where: { ($0 as? MacPageScene)?.room == id }) { MacWindows.room(id); return }
        MacWindows.main { FTNav.shared.root?.pick("chat"); DispatchQueue.main.async { OtStore.shared.open(id) } }
    }
    func deskRow(_ step: Int) -> Bool {
        guard !MacWindows.isTyping, let hand = MacWindows.hand else { return false }
        hand.step(step)
        return true
    }
    func deskEscape() -> Bool {
        guard MacWindows.keyKind == "main", MacWindows.mainScene?.covered == false, MacBrief.shared.open else { return false }
        MacBrief.shared.close()
        return true
    }
    func deskDo(_ what: String) {
        switch what {
        case "main": MacWindows.main()
        case "settings": MacWindows.settings()
        case "update": MacWindows.settings(); MacUpdater.shared.install()
        case "mute": MacPrefs.notify.toggle(); if MacPrefs.notify { MacNotifier.shared.ask(again: true) }
        default: MacWindows.main { FTNav.shared.root?.place(what) }
        }
    }
    func deskMenu() -> [[String]] {
        var out: [[String]] = []
        if FTSession.shared.isLoggedIn {
            let me = ChatOffice.shared, n = me.unread
            for i in me.items(chatUnread: 0) {
                switch i.section {
                case .office: out.append([n > 0 ? "톡방  (안 읽은 글 \(n)개)" : "톡방", "chat", ""])
                case .schedule: out.append(["캘린더", "calendar", ""])
                case .workspace: out.append(["워크스페이스", "workspace", ""])
                case .chat: break
                }
            }
            if FTSession.shared.user?.isAdmin == true { out.append(["어드민", "/admin", ""]) }
        }
        if out.isEmpty { out.append(["프리티풀 어드민 열기", "main", ""]) }
        out.append(["", "", ""])
        out.append(["새 글 알림", "mute", MacPrefs.notify ? "1" : ""])
        out.append(["설정…", "settings", ""])
        if let v = MacUpdater.shared.waiting { out.append(["새 버전 \(v) 업데이트…", "update", ""]) }
        return out
    }
    func deskFocus() { MacFocus.shared.update(); MacNotifier.shared.refresh() }
    func deskWoke() { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.reload() } }
}

/// 방 목록 두 장을 견줘 '새 글'을 찾는다(윈도우 프로그램의 rooms-diff.ts 와 같은 규칙)
///  · 처음 읽은 목록은 알리지 않는다 — 켤 때마다 밀린 글이 우르르 뜨지 않게
///  · 알림 끈 방은 나를 부른 글이 늘었을 때만 · 내가 쓴 글(다른 기기)은 안 알린다
enum MacFresh {
    struct Was { let unread, mention: Int; let at: String }
    struct Found { let room: OtRoom; let count: Int }
    static func base(_ rooms: [OtRoom]) -> [String: Was] {
        Dictionary(rooms.map { ($0.id, Was(unread: $0.unread, mention: $0.mentionUnread, at: $0.last?.at ?? "")) }) { a, _ in a }
    }
    static func find(_ base: [String: Was]?, _ rooms: [OtRoom], me: String) -> [Found] {
        guard let base else { return [] }
        return rooms.compactMap { r in
            guard let last = r.last, r.unread > 0, !r.isMemo else { return nil }
            let was = base[r.id]
            if let was, !was.at.isEmpty, (J(last.at).date ?? .distantPast) <= (J(was.at).date ?? .distantPast) { return nil }
            if !me.isEmpty, last.senderName == me, r.unread <= (was?.unread ?? 0) { return nil }
            if r.muted, r.mentionUnread <= (was?.mention ?? 0) { return nil }
            return Found(room: r, count: max(1, r.unread - (was?.unread ?? 0)))
        }
    }
}

/// 새 글 알림 — 시스템 알림을 쓰고, 시스템이 받아 주지 않으면 직접 그린 판으로
@MainActor
final class MacNotifier: NSObject, UNUserNotificationCenterDelegate {
    enum State { case unknown, on, off, unavailable }
    static let shared = MacNotifier()
    private(set) var state = State.unknown
    private var asked = false
    private var center: UNUserNotificationCenter { .current() }

    func start() { center.delegate = self; refresh() }
    func refresh() {
        center.getNotificationSettings { s in
            let status = s.authorizationStatus
            DispatchQueue.main.async { MainActor.assumeIsolated {
                switch status {
                case .authorized, .provisional, .ephemeral: self.state = .on
                case .denied: self.state = .off
                default: if self.state != .unavailable { self.state = .unknown }
                }
            } }
        }
    }
    /// 로그인한 뒤 한 번 — 시스템이 허용할지 묻는다(이미 답했으면 아무것도 안 뜬다)
    func ask(again: Bool = false) {
        guard !asked || again, MacPrefs.notify else { return }
        asked = true
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, e in
            DispatchQueue.main.async { MainActor.assumeIsolated { self.state = ok ? .on : e != nil ? .unavailable : .off } }
        }
    }
    func show(_ f: MacFresh.Found) {
        guard MacPrefs.notify else { return }
        let r = f.room, sender = r.last?.senderName ?? "", raw = r.last?.body ?? ""
        let body = raw.isEmpty || OtRules.secretive(raw) || !MacPrefs.preview ? "새 메시지가 왔어요" : f.count > 1 ? "\(raw)  (외 \(f.count - 1)개)" : raw
        let title = sender.isEmpty ? r.title : sender, sub = r.title != sender ? r.title : ""
        #if DEBUG
        MacDebug.log("알림(\(state)) \(title) / \(sub) / \(body)")
        #endif
        // 사람이 껐으면(off) 아무것도 안 띄운다
        if state == .unknown || state == .unavailable { MacDesk.shared.kit?.popup(room: r.id, title: title, sub: sender.isEmpty ? "" : sub, body: body, sound: MacPrefs.sound) }
        guard state == .on else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        if !sender.isEmpty, !sub.isEmpty { c.subtitle = sub }
        c.body = body
        c.threadIdentifier = r.id
        c.userInfo = ["room": r.id]
        c.sound = MacPrefs.sound ? .default : nil
        center.add(UNNotificationRequest(identifier: "\(r.id)/\(UUID().uuidString)", content: c, trigger: nil))
    }
    /// 그 방을 읽었다 — 알림 센터에 남은 것도 거둔다
    func clear(_ room: String) {
        MacDesk.shared.kit?.clearPopups(room)
        let center = center
        center.getDeliveredNotifications { list in
            let ids = list.filter { $0.request.content.threadIdentifier == room }.map(\.request.identifier)
            if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }
    func clearAll() { MacDesk.shared.kit?.clearPopups(nil); center.removeAllDeliveredNotifications() }
    func openSystemSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Bundle.main.bundleIdentifier ?? "")") { UIApplication.shared.open(u) }
    }

    // 프로그램이 앞에 있어도 띄운다 — 보고 있는 방인지는 띄우기 전에 이미 걸렀다
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner, .list, .sound]) }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let room = r.actionIdentifier == UNNotificationDefaultActionIdentifier ? r.notification.request.content.userInfo["room"] as? String : nil
        DispatchQueue.main.async { MainActor.assumeIsolated { if let room { MacDesk.shared.kit?.front(); MacDesk.shared.deskRoom(room) } }; done() }
    }
}
