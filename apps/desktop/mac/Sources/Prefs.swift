import AppKit
import ServiceManagement

/// 설정(이 컴퓨터에만) — 로그인 정보는 여기 없다(웹 저장소에 그대로)
enum Prefs {
    private static let d = UserDefaults.standard

    static func setUp() {
        d.register(defaults: ["notify": true, "notifySound": true, "notifyBody": true, "autoCheck": true, "zoom": 1.0])
    }

    static var notify: Bool { get { d.bool(forKey: "notify") } set { d.set(newValue, forKey: "notify") } }
    static var notifySound: Bool { get { d.bool(forKey: "notifySound") } set { d.set(newValue, forKey: "notifySound") } }
    /// 알림에 글 내용을 보일까(끄면 "새 메시지가 왔어요")
    static var notifyBody: Bool { get { d.bool(forKey: "notifyBody") } set { d.set(newValue, forKey: "notifyBody") } }
    static var autoCheck: Bool { get { d.bool(forKey: "autoCheck") } set { d.set(newValue, forKey: "autoCheck") } }
    static var zoom: Double { get { min(1.6, max(0.7, d.double(forKey: "zoom"))) } set { d.set(newValue, forKey: "zoom") } }

    // 다시 켜면 그대로
    static var section: Section { get { Section(rawValue: d.string(forKey: "section") ?? "") ?? .talk } set { d.set(newValue.rawValue, forKey: "section") } }
    static var openRooms: [String] {
        get { (d.stringArray(forKey: "openRooms") ?? []).compactMap { Clean.room($0) } }
        set { d.set(Array(newValue.prefix(12)), forKey: "openRooms") }
    }
    static var pinnedRooms: Set<String> {
        get { Set((d.stringArray(forKey: "pinnedRooms") ?? []).compactMap { Clean.room($0) }) }
        set { d.set(Array(newValue.prefix(60)), forKey: "pinnedRooms") }
    }
    static var skippedUpdate: String { get { d.string(forKey: "skippedUpdate") ?? "" } set { d.set(newValue, forKey: "skippedUpdate") } }
}

/// 컴퓨터를 켤 때 자동 시작 — 처음엔 꺼 둔다(설정에서 켠다)
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    /// 켰는데 시스템이 허락을 기다리는 중
    static var waiting: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return on ? "자동 시작을 켜지 못했어요. 프로그램을 '응용 프로그램' 폴더로 옮긴 뒤 다시 켜 주세요." : "자동 시작을 끄지 못했어요. 시스템 설정 › 일반 › 로그인 항목에서 꺼 주세요."
        }
    }
}
