import AppKit
import UserNotifications

/// 새 글 알림(보낸 사람 · 방 이름 · 내용) — 누르면 그 방. 시스템 알림을 그대로 쓴다(방해 금지·집중 모드도 시스템 설정을 따른다).
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    enum State { case unknown, on, off, unavailable }

    static let shared = Notifier()
    var onOpen: ((String) -> Void)? { didSet { Popups.shared.onOpen = onOpen } }
    private(set) var state: State = .unknown { didSet { if state != oldValue { NotificationCenter.default.post(name: .deskChanged, object: nil) } } }
    private var asked = false
    private let center = UNUserNotificationCenter.current()

    func setUp() {
        center.delegate = self
        refresh()
    }

    /// 허용 상태 다시 읽기(시스템 설정에서 바꾸고 돌아왔을 때)
    func refresh() {
        center.getNotificationSettings { s in
            DispatchQueue.main.async {
                switch s.authorizationStatus {
                case .authorized, .provisional, .ephemeral: self.state = .on
                case .denied: self.state = .off
                case .notDetermined: if self.state != .unavailable { self.state = .unknown }
                @unknown default: self.state = .unknown
                }
            }
        }
    }

    /// 로그인한 뒤 한 번 — 시스템이 허용할지 묻는다(이미 답했으면 아무것도 안 뜬다)
    func ask() {
        guard !asked, Prefs.notify else { return }
        asked = true
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, e in
            DispatchQueue.main.async {
                if ok { self.state = .on } else if e != nil { self.state = .unavailable } else { self.state = .off }
                #if DEBUG
                Debug.log("알림 허용 답: \(ok) \(e?.localizedDescription ?? "")")
                #endif
            }
        }
    }

    func show(_ m: NewMessage) {
        guard Prefs.notify else { return }
        let c = UNMutableNotificationContent()
        let group = m.room != m.sender && !m.room.isEmpty
        c.title = m.sender.isEmpty ? m.room : m.sender
        if group { c.subtitle = m.room }
        let body = m.body.isEmpty ? "새 메시지가 왔어요" : m.body
        c.body = Prefs.notifyBody ? (m.count > 1 ? "\(body)  (외 \(m.count - 1)개)" : body) : "새 메시지가 왔어요"
        c.threadIdentifier = m.roomId
        c.userInfo = ["room": m.roomId]
        c.sound = Prefs.notifySound ? .default : nil
        // 시스템 알림을 아직 못 쓰면 직접 그린 판으로 — 사람이 껐으면(off) 아무것도 안 띄운다
        if state == .unknown || state == .unavailable { Popups.shared.show(room: m.roomId, title: c.title, sub: c.subtitle, body: c.body) }
        #if DEBUG
        Debug.log("알림(\(state)): \(c.title) · \(c.subtitle) · \(c.body)")
        #endif
        guard state == .on else { return }
        center.add(UNNotificationRequest(identifier: "\(m.roomId)/\(UUID().uuidString)", content: c, trigger: nil)) { e in
            #if DEBUG
            if let e { Debug.log("알림 못 띄움: \(e.localizedDescription)") }
            #endif
        }
    }

    /// 그 방을 읽었다 — 알림 센터에 남은 것도 거둔다
    func clear(_ room: String) {
        Popups.shared.clear(room)
        center.getDeliveredNotifications { list in
            let ids = list.filter { $0.request.content.threadIdentifier == room }.map(\.request.identifier)
            if !ids.isEmpty { self.center.removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }
    func clearAll() { Popups.shared.clearAll(); center.removeAllDeliveredNotifications() }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") { NSWorkspace.shared.open(u) }
    }

    // 프로그램이 앞에 있어도 띄운다 — 보고 있는 방인지는 띄우기 전에 이미 걸렀다
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list, .sound])
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let room = Clean.room(r.notification.request.content.userInfo["room"])
        DispatchQueue.main.async {
            if r.actionIdentifier == UNNotificationDefaultActionIdentifier, let room { self.onOpen?(room) }
            done()
        }
    }
}

extension Notification.Name {
    /// 알림 허용·새 버전·로그인 이름이 바뀜 → 설정 창 다시 그리기
    static let deskChanged = Notification.Name("deskChanged")
}
