import SwiftUI

// 워크스페이스 — 업무용 구글 드라이브의 시트를 직함별로 보고 고친다(웹 lib/office-chat/workspace.ts 와 같은 약속).
// (J 에 rows · date · d · text 라는 속성이 이미 있어, 서버 칸 이름이 같으면 j["rows"] 처럼 읽는다)
// 칸 번호는 0부터 · 줄 번호(r)는 구글 시트 왼쪽 숫자 그대로(1부터)

/// 칸 뜻(서버가 머리글로 짐작)
enum WsKind: String { case title, date, endDate = "end_date", time, status, owner, priority, notes, location, amount, text }

/// 칸 쓰임(서버가 실제로 쓰던 값을 보고 정한다) — 화면은 이것만 보고 무엇으로 고칠지 고른다
enum WsUse: Equatable {
    case check(on: String, off: String), choice([String]), day(String), phone, link, auto
    /// 머리글도 값도 없는 칸 — 그리지 않는다
    case skip
    init?(_ j: J) {
        switch j.use.str {
        case "check": self = .check(on: j.on.str, off: j.off.str)
        case "choice": self = .choice(j.options.strings)
        case "day": self = .day(j.fmt.str)
        case "phone": self = .phone
        case "link": self = .link
        case "auto": self = .auto
        case "none": self = .skip
        default: return nil
        }
    }
}

struct WsMe: Equatable {
    var role: String?
    var name = ""
    /// 연결 · 폴더 등록(CTO · 루트)
    var canSetup = false
    init() {}
    init(_ j: J) { role = j.exec_role.text; name = j.name.str; canSetup = j.can_setup.bool }
}
struct WsBridge: Equatable {
    var connected = false, email: String?, error: String?
    init() {}
    init(_ j: J) { connected = j.connected.bool; email = j.email.text; error = j.error.text }
}
struct WsRoleCard: Identifiable, Equatable {
    let role: String, names: [String], files: Int, canView: Bool
    var id: String { role }
    init(_ j: J) { role = j.role.str; names = j.names.strings; files = j.files.int; canView = j.can_view.bool }
}
struct WsHome: Equatable {
    let me: WsMe, bridge: WsBridge, roles: [WsRoleCard]
    init(_ j: J) { me = WsMe(j.me); bridge = WsBridge(j.bridge); roles = j.roles.arr.map(WsRoleCard.init) }
}

struct WsSource: Identifiable, Equatable {
    let id: String, role: String, kind: String, drive: String, title: String, url: String
    var isMedia: Bool { kind == "media" }
    init(_ j: J) { id = j.id.str; role = j.role.str; kind = j.kind.str; drive = j.drive_id.str; title = j.title.str; url = j.url.str }
}
struct WsFile: Identifiable, Equatable {
    let id: String, title: String, url: String, role: String, folder: String?, updated: Date?, fetched: Date?, error: String?
    init(_ j: J) {
        id = j.id.str; title = j.title.str; url = j.url.str; role = j.role.str; folder = j.folder.text
        updated = j.updated_at.date; fetched = j.fetched_at.date; error = j.error.text
    }
}
/// 할 일 줄의 체크 하나(대본 전달 …)
struct WsStep: Identifiable, Equatable {
    let c: Int, label: String, done: Bool
    var id: Int { c }
    init(_ j: J) { c = j.c.int; label = j.label.str; done = j.done.bool }
}
/// 다른 화면이 시트 한 줄을 가리킬 때
struct WsRef: Identifiable, Equatable {
    let file: String, fileTitle: String, role: String, sheet: String, r: Int, title: String, date: CalDay?, time: String?, status: String?, owner: String?
    let steps: [WsStep], place: String?
    var id: String { "\(file):\(sheet):\(r)" }
    init(_ j: J) {
        file = j.file_id.str; fileTitle = j.file_title.str; role = j.role.str; sheet = j.sheet.str; r = j.r.int; title = j.title.str
        date = CalDay(j["date"].s); time = j.time.text; status = j.status.text; owner = j.owner.text
        steps = j.steps.arr.map(WsStep.init); place = j.place.text
    }
}
struct WsRoleView: Equatable {
    let role: String, names: [String], sources: [WsSource], files: [WsFile], upcoming: [WsRef], assigned: [WsRef], overdue: [WsRef]
    /// 서버가 뒤에서 구글과 맞춰 보는 중
    let checking: Bool
    var albums: [WsSource] { sources.filter(\.isMedia) }
    init(_ j: J) {
        role = j.role.str; names = j.names.strings; sources = j.sources.arr.map(WsSource.init); files = j.files.arr.map(WsFile.init)
        upcoming = j.upcoming.arr.map(WsRef.init); assigned = j.assigned.arr.map(WsRef.init); overdue = j.overdue.arr.map(WsRef.init); checking = j.checking.bool
    }
}

struct WsRow: Identifiable, Equatable {
    let r: Int
    var cells: [String]
    /// 날짜 칸 = 'YYYY-MM-DD'(시각이 있으면 뒤에 'THH:mm')
    var d: [Int: String]
    var id: Int { r }
    init(_ j: J) {
        r = j.r.int; cells = j.cells.arr.map(\.str)
        d = Dictionary(j["d"].dict.compactMap { k, v in Int(k).flatMap { c in v.text.map { (c, $0) } } }, uniquingKeysWith: { a, _ in a })
    }
    init(r: Int, cells: [String], in sheet: WsSheet) {
        self.r = r; self.cells = cells; d = [:]
        for (c, k) in sheet.kinds where k == .date || k == .endDate { if let v = WsText.date(cells[safe: c]) { d[c] = v } }
    }
    func cell(_ c: Int) -> String { cells[safe: c] ?? "" }
    func trimmed(_ c: Int) -> String { cell(c).trimmingCharacters(in: .whitespacesAndNewlines) }
}
struct WsSheet: Identifiable, Equatable {
    let name: String, headers: [String], kinds: [Int: WsKind], uses: [Int: WsUse], formulas: Set<String>, statuses: [String], truncated: Bool, canEdit: Bool
    var rows: [WsRow]
    var id: String { name }
    init(_ j: J) {
        name = j.name.str; headers = j.headers.arr.map(\.str); rows = j["rows"].arr.map(WsRow.init); formulas = Set(j.formulas.strings)
        statuses = j.statuses.strings; truncated = j.truncated.bool; canEdit = j.can_edit.bool
        kinds = Dictionary(j.kinds.dict.compactMap { k, v in Int(k).flatMap { c in WsKind(rawValue: v.str).map { (c, $0) } } }, uniquingKeysWith: { a, _ in a })
        uses = Dictionary(j.uses.dict.compactMap { k, v in Int(k).flatMap { c in WsUse(v).map { (c, $0) } } }, uniquingKeysWith: { a, _ in a })
    }
    /// 그 뜻의 첫 칸
    func col(_ k: WsKind) -> Int? { kinds.filter { $0.value == k }.keys.min() }
    /// 칸 이름(머리글이 없으면 A열 · B열 …)
    func title(_ c: Int) -> String {
        if let h = headers[safe: c]?.trimmingCharacters(in: .whitespacesAndNewlines), !h.isEmpty { return h }
        var n = c + 1, s = ""
        while n > 0 { let m = (n - 1) % 26; s = String(UnicodeScalar(UInt8(65 + m))) + s; n = (n - 1) / 26 }
        return s + "열"
    }
}
struct WsFileView: Equatable {
    let file: WsFile
    var sheets: [WsSheet]
    /// 내 담당 줄만 받았다 — 받은 줄은 고칠 수 있지만 줄을 넣거나 지우지는 못한다
    let checking: Bool, limited: Bool
    init(_ j: J) { file = WsFile(j.file); sheets = j.sheets.arr.map(WsSheet.init); checking = j.checking.bool; limited = j.limited.bool }
}

/// 줄 하나의 대표 값(카드 제목 · 상태 · 날짜 …)
struct WsSummary {
    let titleCol: Int?, title: String, date: CalDay?, dateText: String, end: CalDay?, time: String?, status: String, owner: String, priority: String, used: Set<Int>
    init(_ s: WsSheet, _ row: WsRow) {
        let dc = s.col(.date), ec = s.col(.endDate), tmc = s.col(.time), sc = s.col(.status), oc = s.col(.owner), pc = s.col(.priority)
        let filled = row.cells.indices.filter { !row.trimmed($0).isEmpty }
        let plain = filled.first { ![.date, .endDate, .time, .status].contains(s.kinds[$0] ?? .text) }
        let col = s.col(.title).flatMap { row.trimmed($0).isEmpty ? nil : $0 } ?? plain ?? filled.first
        let iso = dc.flatMap { row.d[$0] }
        titleCol = col
        title = col.map(row.trimmed) ?? ""
        date = CalDay(iso); dateText = dc.map(row.trimmed) ?? ""; end = ec.flatMap { CalDay(row.d[$0]) }
        time = tmc != nil ? row.trimmed(tmc!).ofNil : iso.flatMap { $0.count > 10 ? String($0.dropFirst(11).prefix(5)) : nil }
        status = sc.map(row.trimmed) ?? ""; owner = oc.map(row.trimmed) ?? ""; priority = pc.map(row.trimmed) ?? ""
        used = Set([col, dc, ec, tmc, sc, oc, pc].compactMap { $0 })
    }
    var done: Bool { WsText.isDone(status) }
}

/// 캘린더 + › 구글 시트 일정 — 내가 줄을 넣을 수 있고 날짜 칸이 있는 시트
struct WsCalTarget: Identifiable, Equatable {
    struct Tab: Identifiable, Equatable { let name: String, rows: Int, head: String; var id: String { name } }
    let id: String, title: String, url: String, folder: String?, roles: [String], updated: Date?, tabs: [Tab]
    init(_ j: J) {
        id = j.file_id.str; title = j.title.str; url = j.url.str; folder = j.folder.text; roles = j.roles.strings; updated = j.updated_at.date
        tabs = j.sheets.arr.map { Tab(name: $0.name.str, rows: $0["rows"].int, head: $0.date_head.str) }
    }
}

// MARK: 사진첩

struct WsAlbum: Equatable {
    let images: Int, videos: Int, folders: Int, covers: [String], more: Bool, error: String?
    init(_ j: J) { images = j.images.int; videos = j.videos.int; folders = j.folders.int; covers = j.covers.strings; more = j.more.bool; error = j.error.text }
    init(images: Int, videos: Int, folders: Int, more: Bool) { self.images = images; self.videos = videos; self.folders = folders; self.more = more; covers = []; error = nil }
}
struct WsFolder: Identifiable, Hashable { let id: String, name: String, ft: String }
struct WsMedia: Identifiable, Equatable {
    let id: String, name: String, isVideo: Bool, size: Double, at: String?, dur: Double?, thumb: String?, view: String?, src: String, dl: String, tp: String
    init(_ j: J) {
        id = j.id.str; name = j.name.str; isVideo = j.kind.str == "video"; size = j.size.d ?? 0; at = j.at.text; dur = j.dur.d
        thumb = j.thumb.text; view = j.view.text; src = j.src.str; dl = j.dl.str; tp = j.tp.str
    }
}

// MARK: 말

enum WsText {
    static let roles = ["CEO", "COO", "CSO", "CTO", "CMO", "CPO", "CFO", "본부장"]

    /// 끝난 상태로 치는 말 — 서버 · 웹과 같게('미완료' · '완료 예정' 은 아님)
    static func isDone(_ s: String?) -> Bool {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !t.isEmpty else { return false }
        if ["true", "y", "yes", "o", "v", "끝", "완", "✓", "✔", "✔️", "✅", "☑", "☑️"].contains(t) { return true }
        if ["미완", "예정", "필요", "대기", "false", "불가", "못"].contains(where: t.contains) || t.hasSuffix("전") { return false }
        return ["완료", "종료", "취소", "보류", "중단", "done", "closed", "cancel", "complete", "finished"].contains(where: t.contains)
    }
    /// 오늘 · 내일 · 3일 뒤 · 2일 지남
    static func rel(_ d: CalDay, _ today: CalDay = .today) -> String {
        switch d - today { case 0: "오늘"; case 1: "내일"; case -1: "어제"; case let n where n > 0: "\(n)일 뒤"; case let n: "\(-n)일 지남" }
    }
    /// 방금 · 3분 전 · 2시간 전 · 3일 전 · 12.21
    static func ago(_ date: Date?) -> String? {
        guard let date else { return nil }
        let s = max(0, Int(Date().timeIntervalSince(date).rounded()))
        if s < 60 { return "방금" }
        if s < 3600 { return "\(s / 60)분 전" }
        if s < 86400 { return "\(s / 3600)시간 전" }
        return s < 86400 * 7 ? "\(s / 86400)일 전" : CalDay(date).dot
    }
    /// 'HH:MM' → 오후 2:00(다른 꼴은 그대로)
    static func time(_ t: String?) -> String? {
        guard let t = t?.ofNil else { return nil }
        guard let m = t.firstMatch(of: /^(\d{1,2}):(\d{2})/), let h = Int(m.1) else { return t }
        return "\(h < 12 ? "오전" : "오후") \(h % 12 == 0 ? 12 : h % 12):\(m.2)"
    }
    /// 시트에 보이는 날짜 글 → 'YYYY-MM-DD'(시각이 있으면 뒤에 'THH:mm')
    static func date(_ text: String?) -> String? {
        let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let m = t.firstMatch(of: /^(\d{4})\s*[.\-\/년]\s*(\d{1,2})\s*[.\-\/월]\s*(\d{1,2})(?:\s*[.일])?(?:\s*\([^)]*\))?(?:[\sT]+(?:(오전|오후)\s*)?(\d{1,2}):(\d{2}))?/), let mm = Int(m.2), let dd = Int(m.3) else { return nil }
        let day = "\(m.1)-\(String(format: "%02d-%02d", mm, dd))"
        guard let hs = m.5, var h = Int(hs), let mi = m.6 else { return day }
        if m.4 == "오후", h < 12 { h += 12 }
        if m.4 == "오전", h == 12 { h = 0 }
        return "\(day)T\(String(format: "%02d", h)):\(mi)"
    }
    /// 12월 26일 (토) 오후 1:00 · 짧게 12.26 (토) — 올해가 아니면 해까지
    static func day(_ iso: String, short: Bool = false, _ today: CalDay = .today) -> String {
        guard let d = CalDay(iso) else { return iso }
        let p = d.parts, w = CalDate.dow[d.dow], far = p.y != today.parts.y
        let t = iso.count > 10 ? " " + (time(String(iso.dropFirst(11).prefix(5))) ?? "") : ""
        return (short ? "\(far ? "\(p.y % 100)." : "")\(p.m).\(p.d) (\(w))" : "\(far ? "\(p.y)년 " : "")\(p.m)월 \(p.d)일 (\(w))") + t
    }
    /// 상태 색 — 끝남 초록 · 보류/취소 빨강 · 진행 파랑 · 대기/확인 주황 · 그 밖 회색
    static func tone(_ s: String) -> (fg: Color, bg: Color) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        func has(_ w: String...) -> Bool { w.contains(where: t.contains) }
        if has("완료", "끝", "종료", "확정", "done", "운영 중") { return (Color(ft: 0x03A66A), Color(ft: 0x03A66A, 0.12)) }
        if has("보류", "취소", "중단", "지연", "실패") { return (.ftRed, .ftRedSoft) }
        if has("진행", "협의", "모집", "검토", "doing", "progress") { return (.ftBlue, .ftBlueSoft) }
        if has("대기", "예정", "확인", "필요", "요청", "todo") { return (Color(ft: 0xE8830C), Color(ft: 0xE8830C, 0.12)) }
        return (.ftInk2, .ftFill)
    }
}

// MARK: - 전화 번호

struct WsPhone: Identifiable, Equatable {
    let who: String, no: String, tel: String
    var id: String { tel }
}
extension WsSheet {
    private static let phoneHead = /연락처|전화|휴대폰|핸드폰|직통번호|문의번호/
    private static let phone = try! NSRegularExpression(pattern: #"(?<!\d)\(?0\d{1,3}\)?[-.\s]*\d{3,4}[-.\s]*\d{4}(?!\d)|(?<!\d)1[5-9]\d{2}[-.\s]?\d{4}(?!\d)"#)
    /// 전화 걸 번호들 — 머리글이 연락처 · 전화인 칸만. 한 칸에 '신랑 010… / 신부 010…' 처럼 둘이 적힌 줄이 있어 하나씩 뗀다(웹 cells.ts phonesOf 와 같은 규칙)
    func phones(_ row: WsRow) -> [WsPhone] {
        var out: [WsPhone] = []
        for (c, head) in headers.enumerated() where head.filter({ !$0.isWhitespace }).contains(Self.phoneHead) {
            for part in row.cell(c).split(whereSeparator: { $0.isNewline || $0 == "/" }) {
                let line = String(part) as NSString
                var from = 0
                for m in Self.phone.matches(in: line as String, range: NSRange(location: 0, length: line.length)) {
                    let no = line.substring(with: m.range), tel = no.filter { ("0"..."9").contains($0) }
                    let who = line.substring(with: NSRange(location: from, length: m.range.location - from)).split { " :·,()-\t".contains($0) }.joined(separator: " ")
                    if !out.contains(where: { $0.tel == tel }) { out.append(WsPhone(who: who, no: no.trimmingCharacters(in: .whitespaces), tel: tel)) }
                    from = NSMaxRange(m.range)
                }
            }
        }
        return out
    }
}
