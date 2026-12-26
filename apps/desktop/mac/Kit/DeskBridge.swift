import Foundation

// 프로그램(Mac Catalyst · UIKit) ↔ 보조 묶음(DeskKit.bundle · AppKit) 사이의 약속. 두 쪽 모두에 컴파일된다.
// UIKit 쪽에서는 AppKit 을 바로 못 쓰므로 맥에서만 되는 일을 이 묶음이 대신한다.

/// 묶음이 프로그램에 알리는 것
@objc(FTDeskHost) protocol DeskHost: NSObjectProtocol {
    /// 알림 판 · 메뉴 막대에서 톡방을 골랐다
    func deskRoom(_ id: String)
    /// 메뉴 막대 · 독 메뉴에서 고른 일(main · settings · mute · update · 칸 id)
    func deskDo(_ what: String)
    /// 메뉴 막대 메뉴에 넣을 줄 [이름, 할 일, 켜짐("1")] — 빈 이름은 가는 금
    func deskMenu() -> [[String]]
    /// 앞에 있는 프로그램 · 창이 바뀌었다
    func deskFocus()
    /// 잠자기에서 깨어났다
    func deskWoke()
    /// ↑(-1) ↓(1) 를 눌렀다 — 열린 상세 판이 앞뒤 줄로 옮겼으면 true(그 키는 거기서 끝)
    func deskRow(_ step: Int) -> Bool
    /// Esc — 떠 있는 작은 판(오늘 하루 요약)을 닫았으면 true
    func deskEscape() -> Bool
}

@objc(FTDeskKit) protocol DeskKitAPI: NSObjectProtocol {
    init()
    func start(_ host: DeskHost)

    /// 독 아이콘 숫자 · 메뉴 막대 숫자
    func badge(_ n: Int)
    func popup(room: String, title: String, sub: String, body: String, sound: Bool)
    /// nil = 모두
    func clearPopups(_ room: String?)

    var isActive: Bool { get }
    /// 이 UIWindow 가 든 창이 지금 앞 창인가
    func isKey(_ window: NSObject) -> Bool
    func float(_ window: NSObject, _ on: Bool)
    /// 도구 막대 높이에 선 우리 단추 — 그 자리의 누름은 도구 막대가 먼저 먹으므로 가로채 넘긴다(자리 = 창 왼쪽 위부터 · nil = 치움)
    func spot(_ window: NSObject, _ rect: CGRect, _ tap: (() -> Void)?)
    /// 모니터를 뽑아 화면 밖에 나가 있으면 가운데로
    func rescue(_ window: NSObject)
    /// 지금 Shift 를 누르고 있는가
    var shift: Bool { get }
    /// 받은 파일을 폴더에 넣는다(같은 이름이 있으면 (1) · 인터넷에서 받은 표시). nil = 못 넣음
    func keep(_ file: URL, name: String, folder: URL) -> URL?
    /// 파인더에서 보여 준다
    func reveal(_ file: URL)
    func front()
    func quit()
    /// 컴퓨터가 켜질 때 저절로 켜진 것인가
    var startedByLogin: Bool { get }
    func hide()

    /// 0 꺼짐 · 1 켜짐 · 2 맥 설정에서 허용을 기다림
    func loginItem() -> Int
    func setLoginItem(_ on: Bool) -> String?
    func openLoginSettings()

    /// 받은 새 판을 확인하고 바꿔 끼운다(뒤에서 부른다). nil = 됐다 → 곧 스스로 꺼졌다 켜진다
    func swap(zip: URL, work: URL, size: Int, sha256: String, version: String) -> String?
    /// 지금 자리에서 바꿔 끼울 수 있는가
    var canReplace: Bool { get }

    /// 개발 빌드의 시험 통로 — 배포 빌드에서는 아무 일도 안 한다
    func debug(_ command: String, _ window: NSObject?, _ dir: String, _ done: @escaping (String) -> Void)
}
