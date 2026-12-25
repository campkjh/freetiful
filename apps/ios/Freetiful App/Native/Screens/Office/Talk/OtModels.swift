import SwiftUI

/// 사내 톡방의 값 — 서버(POST /office-chat)가 주는 그대로 읽는다. 약속 = 웹 lib/office-chat/contract.ts
enum OtCategory: String, CaseIterable, Identifiable {
    case bug, feature, notice, free, meeting, account
    var id: String { rawValue }
    init(_ raw: String?) { self = raw.flatMap(OtCategory.init(rawValue:)) ?? .free }

    var label: String {
        switch self {
        case .bug: "버그제보"
        case .feature: "추가개발"
        case .notice: "공지"
        case .free: "자유"
        case .meeting: "미팅일정공유"
        case .account: "계정정보공유"
        }
    }
    var ink: UIColor {
        switch self {
        case .bug: UIColor(ft: 0xD22030)
        case .feature: UIColor(ft: 0x1B64DA)
        case .notice: UIColor(ft: 0xB86E00)
        case .free: UIColor(ft: 0x4E5968)
        case .meeting: UIColor(ft: 0x038A57)
        case .account: UIColor(ft: 0x6A45E8)
        }
    }
    var fill: UIColor {
        switch self {
        case .bug: UIColor(ft: 0xF04452, 0.12)
        case .feature: UIColor(ft: 0x3182F6, 0.12)
        case .notice: UIColor(ft: 0xFFB020, 0.16)
        case .free: UIColor(ft: 0x8B95A1, 0.14)
        case .meeting: UIColor(ft: 0x03B26C, 0.13)
        case .account: UIColor(ft: 0x7C5CFF, 0.13)
        }
    }
    var fg: Color { Color(uiColor: ink) }
    var bg: Color { Color(uiColor: fill) }
}

enum OtLimit {
    static let text = 4000
    /// 맞춤법 · 번역은 이만큼만 본다
    static let aiText = 2000
    static let fileBytes = 50 * 1024 * 1024
    static let roomName = 60
    /// 예약 — 1분 뒤부터 1년 안
    static let scheduleMin: TimeInterval = 60
    static let scheduleMax: TimeInterval = 366 * 86400
    static let filesAtOnce = 10
    static let reactions = ["❤️", "👍", "✅", "😝", "😮", "😢"]
    static let defaultRoom = "00000000-0000-0000-0000-0000000000c1"
}

struct OtMember: Identifiable, Hashable {
    var id: String
    var login: String
    var name: String
    init(id: String, login: String = "", name: String) { self.id = id; self.login = login; self.name = name }
    init(_ j: J) { id = j.id.str; login = j.login.s ?? j.login_id.str; name = j.name.s ?? j.nickname.str }
    /// 기본 얼굴 색을 정하는 씨앗 — 말풍선 · 목록 · 서랍이 같은 색이 되게
    var seed: String { login.isEmpty ? id : login }
    var dict: [String: Any] { ["id": id, "login": login, "name": name] }
}

struct OtAttachment: Hashable {
    enum Kind: String { case image, file, gif }
    var kind: Kind
    var path: String
    var name: String
    var size: Int
    var mime: String
    var w: Int?
    var h: Int?
    /// 동영상 길이(초)
    var dur: Double?
    /// GIF 만 — GIPHY 원본 주소
    var url: String?

    init(kind: Kind, path: String, name: String, size: Int, mime: String, w: Int? = nil, h: Int? = nil, dur: Double? = nil, url: String? = nil) {
        self.kind = kind; self.path = path; self.name = name; self.size = size; self.mime = mime
        self.w = w; self.h = h; self.dur = dur; self.url = url
    }
    init?(_ j: J) {
        guard j.isObject, let path = j.path.text else { return nil }
        self.init(kind: Kind(rawValue: j.kind.str) ?? .file, path: path, name: j.name.str, size: j.size.int, mime: j.mime.str,
                  w: j.w.i, h: j.h.i, dur: j.dur.d, url: j.url.text)
    }
    var dict: [String: Any] {
        var out: [String: Any] = ["kind": kind.rawValue, "path": path, "name": name, "size": size, "mime": mime]
        if let w { out["w"] = w }
        if let h { out["h"] = h }
        if let dur { out["dur"] = dur }
        if let url { out["url"] = url }
        return out
    }

    /// 동영상은 저장 꼴이 파일(kind file) 그대로다 — 종류를 모를 때만 이름 끝으로 안다
    var isVideo: Bool {
        guard kind == .file else { return false }
        let bare = mime.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        if bare.hasPrefix("video/") { return true }
        guard ["", "application/octet-stream", "binary/octet-stream"].contains(bare) else { return false }
        return ["mp4", "mov", "m4v", "webm", "3gp"].contains((name as NSString).pathExtension.lowercased())
    }
    /// 글 없이 보낸 것의 이름표 — 사진 · GIF · 동영상 · 파일 이름
    var label: String {
        switch kind {
        case .image: "사진"
        case .gif: "GIF"
        case .file: isVideo ? "동영상" : name
        }
    }
    var sizeLabel: String { OtFormat.fileSize(size) }
}

struct OtReply: Hashable {
    var id: String
    var senderId: String
    var senderName: String
    var body: String
    /// text · image · file · gif
    var kind: String
    var video: Bool
    var deleted: Bool
    init(id: String, senderId: String, senderName: String, body: String, kind: String, video: Bool, deleted: Bool = false) {
        self.id = id; self.senderId = senderId; self.senderName = senderName; self.body = body; self.kind = kind; self.video = video; self.deleted = deleted
    }
    init?(_ j: J) {
        guard j.isObject, let id = j.id.text else { return nil }
        self.init(id: id, senderId: j.sender_id.str, senderName: j.sender_name.str, body: j.body.str, kind: j.kind.s ?? "text", video: j.video.bool, deleted: j.deleted.bool)
    }
    var dict: [String: Any] {
        ["id": id, "sender_id": senderId, "sender_name": senderName, "body": body, "kind": kind, "video": video, "deleted": deleted]
    }
}

struct OtReaction: Hashable {
    var emoji: String
    var ids: [String]
}

struct OtMessage: Identifiable, Hashable {
    var id: String
    var roomId: String
    var senderId: String
    var senderLogin: String
    var senderName: String
    var body: String
    var category: OtCategory
    /// user · ai · rule · default
    var categorySource: String
    var attachment: OtAttachment?
    /// 서명 주소(1시간) — 그릴 때는 OtSigned.url(for:) 로
    var attachmentURL: String?
    var imageSummary: String?
    /// pending · done · failed · skipped
    var aiStatus: String
    var createdAt: String
    var clientId: String?
    var autoReply: Bool
    /// 많은 순
    var reactions: [OtReaction]
    var mentions: [String]
    var scheduledAt: String?
    var reply: OtReply?
    /// 서랍 '링크' 목록에서만
    var links: [String] = []
    /// 보내는 중 · 못 보냄 · 지워짐(폴에서만)
    var pending = false
    var failed = false
    var deleted = false
    /// 화면에 보이는 시각(예약 글은 예약 시각)
    var at: Date

    init(_ j: J) {
        id = j.id.str; roomId = j.room_id.str; senderId = j.sender_id.str; senderLogin = j.sender_login.str; senderName = j.sender_name.str
        body = j.body.str; category = OtCategory(j.category.s); categorySource = j.category_source.s ?? "default"
        attachment = OtAttachment(j.attachment); attachmentURL = j.attachment_url.text; imageSummary = j.image_summary.text
        aiStatus = j.ai_status.s ?? "skipped"; createdAt = j.created_at.str; clientId = j.client_id.text; autoReply = j.auto_reply.bool
        reactions = OtMessage.reactions(j.reactions); mentions = j.mentions.strings; scheduledAt = j.scheduled_at.text
        reply = OtReply(j.reply_to); links = j.links.strings; deleted = j.deleted.bool
        at = OtFormat.date(scheduledAt ?? createdAt) ?? Date()
    }
    /// 보내자마자 보이는 글
    init(local clientId: String, room: String, me: OtMember, body: String, category: OtCategory, picked: Bool, attachment: OtAttachment?, reply: OtReply?, mentions: [String]) {
        let now = Date()
        id = "local-" + clientId; roomId = room; senderId = me.id; senderLogin = me.login; senderName = me.name
        self.body = body; self.category = category; categorySource = picked ? "user" : "default"
        self.attachment = attachment; attachmentURL = attachment?.kind == .gif ? attachment?.url : nil; imageSummary = nil
        aiStatus = "pending"; createdAt = FTDate.isoString(now); self.clientId = clientId; autoReply = false
        reactions = []; self.mentions = mentions; scheduledAt = nil; self.reply = reply
        pending = true; at = now
    }

    static func reactions(_ j: J) -> [OtReaction] {
        j.dict.compactMap { key, ids in
            let list = ids.strings
            return list.isEmpty ? nil : OtReaction(emoji: key, ids: list)
        }
        // 많은 순, 같으면 저장 차례(jsonb = 짧은 열쇠부터 글자 차례)
        .sorted { a, b in
            if a.ids.count != b.ids.count { return a.ids.count > b.ids.count }
            let x = a.emoji.utf8.count, y = b.emoji.utf8.count
            return x != y ? x < y : a.emoji.utf8.lexicographicallyPrecedes(b.emoji.utf8)
        }
    }

    /// 목록 열쇠 — 보내는 중이던 글이 서버 것으로 바뀌어도 같은 줄이다
    var key: String { clientId ?? id }
    @MainActor var isMine: Bool { senderId == OtStore.shared.me.id }
    /// 글, 없으면 첨부 이름표
    var quote: String { body.isEmpty ? attachment?.label ?? "" : body }
    /// text · image · file · gif
    var kindName: String { attachment?.kind.rawValue ?? "text" }
    var isVideo: Bool { attachment?.isVideo == true }
    /// 크게 보기로 여는 첨부(사진 · GIF · 동영상). 나머지 파일은 미리보기
    var isViewable: Bool { attachmentURL != nil && (attachment?.kind == .image || attachment?.kind == .gif || isVideo) }
    var seed: String { senderLogin.isEmpty ? senderId : senderLogin }
    /// 이 글에 답장할 때 달리는 원문
    var replyRef: OtReply { OtReply(id: id, senderId: senderId, senderName: senderName, body: String(quote.prefix(120)), kind: kindName, video: isVideo) }

    var dict: [String: Any] {
        var out: [String: Any] = [
            "id": id, "room_id": roomId, "sender_id": senderId, "sender_login": senderLogin, "sender_name": senderName, "body": body,
            "category": category.rawValue, "category_source": categorySource, "ai_status": aiStatus, "created_at": createdAt, "auto_reply": autoReply,
            "reactions": Dictionary(reactions.map { ($0.emoji, $0.ids) }, uniquingKeysWith: { a, _ in a }), "mentions": mentions,
        ]
        if let attachment { out["attachment"] = attachment.dict }
        if let attachmentURL { out["attachment_url"] = attachmentURL }
        if let imageSummary { out["image_summary"] = imageSummary }
        if let clientId { out["client_id"] = clientId }
        if let scheduledAt { out["scheduled_at"] = scheduledAt }
        if let reply { out["reply_to"] = reply.dict }
        return out
    }
}

/// AI 가 버그제보 · 추가개발 글에서 뽑은 이슈 카드
struct OtIssue: Identifiable, Hashable {
    var id: String
    var messageId: String
    var category: OtCategory
    var title: String
    var explanation: String
    var features: [String]
    var prompt: String
    /// new · submitted · dismissed
    var status: String
    var devStatus: String?
    var submittedBy: String?
    var submittedAt: String?
    var createdAt: String
    var ai: Bool
    init(_ j: J) {
        id = j.id.str; messageId = j.message_id.str; category = OtCategory(j.category.s); title = j.title.str; explanation = j.explanation.str
        features = j.features.strings; prompt = j.prompt.str; status = j.status.s ?? "new"; devStatus = j.dev_inbox_status.text
        submittedBy = j.submitted_by_login.text; submittedAt = j.submitted_at.text; createdAt = j.created_at.str; ai = j.ai.bool
    }
    var dict: [String: Any] {
        ["id": id, "message_id": messageId, "category": category.rawValue, "title": title, "explanation": explanation, "features": features, "prompt": prompt,
         "status": status, "dev_inbox_status": devStatus as Any? ?? NSNull(), "submitted_by_login": submittedBy as Any? ?? NSNull(),
         "submitted_at": submittedAt as Any? ?? NSNull(), "created_at": createdAt, "ai": ai]
    }
}

struct OtPrefs: Hashable {
    var muted = false
    var favorite = false
    var inputLocked = false
    var wallpaper: String?
    var bookmarks: [String] = []
    init() {}
    init(_ j: J) {
        muted = j.muted.bool; favorite = j.favorite.bool; inputLocked = j.input_locked.bool; wallpaper = j.wallpaper.text; bookmarks = j.bookmarks.strings
    }
    var dict: [String: Any] {
        ["muted": muted, "favorite": favorite, "input_locked": inputLocked, "wallpaper": wallpaper as Any? ?? NSNull(), "bookmarks": bookmarks]
    }
}

/// 방 배경화면 — 값은 화면이 칠한다(서버는 이름만 안다)
enum OtWallpaper: String, CaseIterable, Identifiable {
    case `default`, slate, forest, plum, sand, ocean
    var id: String { rawValue }
    init(_ raw: String?) { self = raw.flatMap(OtWallpaper.init(rawValue:)) ?? .default }
    var ui: UIColor {
        switch self {
        case .default: UIColor(ft: 0xFFFFFF)
        case .slate: UIColor(ft: 0xE9EEF4)
        case .forest: UIColor(ft: 0xE6F1EA)
        case .plum: UIColor(ft: 0xF1E9F4)
        case .sand: UIColor(ft: 0xF6F0E4)
        case .ocean: UIColor(ft: 0xE4F0F6)
        }
    }
    var color: Color { Color(uiColor: ui) }
    var label: String {
        switch self {
        case .default: "기본"
        case .slate: "슬레이트"
        case .forest: "숲"
        case .plum: "자두"
        case .sand: "모래"
        case .ocean: "바다"
        }
    }
}

/// 방 하나 — 목록 요약 + (방을 열면) 상세
struct OtRoom: Identifiable, Hashable {
    struct Last: Hashable {
        var body: String
        /// text · image · file · gif
        var kind: String
        var video: Bool
        var senderName: String
        var at: String
    }
    struct Detail: Hashable {
        var notice: OtMessage?
        var members: [OtMember] = []
        /// 사람 id → 마지막으로 읽은 시각
        var reads: [String: Date] = [:]
        var prefs = OtPrefs()
        var dataBytes = 0
        var firstAt: String?
        var canDelete = false
        var canRename = false
        var autoReply = false
        var canAutoReply = false
    }
    var id: String
    /// 서버가 준 이름 — 화면에는 title
    var name: String
    var isDefault = false
    var isMemo = false
    var isDm = false
    var peer: OtMember?
    var memberCount = 0
    var last: Last?
    var unread = 0
    var mentionUnread = 0
    var favorite = false
    var muted = false
    var createdAt = ""
    var createdByName: String?
    /// 방 정보(이름 · 공지)가 바뀐 표시
    var rev = ""
    var detail: Detail?

    init(_ j: J) {
        id = j.id.str; name = j.name.str; isDefault = j.is_default.bool; isMemo = j.is_memo.bool; isDm = j.is_dm.bool && !j.is_memo.bool
        peer = j.dm_peer.isObject ? OtMember(j.dm_peer) : nil; memberCount = j.member_count.int
        if j.last.isObject { last = Last(body: j.last.body.str, kind: j.last.kind.s ?? "text", video: j.last.video.bool, senderName: j.last.sender_name.str, at: j.last.at.str) }
        unread = max(0, j.unread.int); mentionUnread = max(0, j.mention_unread.int); favorite = j.favorite.bool; muted = j.muted.bool
        createdAt = j.created_at.str; createdByName = j.created_by_name.text; rev = j.rev.str
        guard j.members.isArray else { return }
        detail = Detail(notice: j.notice.isObject ? OtMessage(j.notice) : nil, members: j.members.arr.map(OtMember.init),
                        reads: OtRoom.reads(j.reads), prefs: OtPrefs(j.prefs), dataBytes: j.data_bytes.int, firstAt: j.first_at.text,
                        canDelete: j.can_delete.bool, canRename: j.can_rename.bool, autoReply: j.auto_reply.bool, canAutoReply: j.can_auto_reply.bool)
    }
    /// 아직 목록에 없는 1:1 — 방을 열자마자 상대 이름이 보이게
    init(dm id: String, peer: OtMember) {
        self.id = id; name = peer.name; isDm = true; self.peer = peer; memberCount = 2
    }
    static func reads(_ j: J) -> [String: Date] { j.dict.compactMapValues { $0.s.flatMap(OtFormat.date) } }

    // 방을 아직 못 받았으면 빈 값
    var members: [OtMember] { detail?.members ?? [] }
    var prefs: OtPrefs { detail?.prefs ?? { var p = OtPrefs(); p.favorite = favorite; p.muted = muted; return p }() }
    var notice: OtMessage? { detail?.notice }
    var hasDetail: Bool { detail != nil }

    /// 1:1 상대(보는 사람 기준)
    @MainActor var other: OtMember? {
        guard isDm else { return nil }
        let me = OtStore.shared.me.id
        return members.first { !$0.id.isEmpty && $0.id != me } ?? (peer?.id == me ? nil : peer)
    }
    /// 화면 이름 — 1:1 이면 상대 이름
    @MainActor var title: String {
        guard isDm else { return name }
        return other?.name.ofNil ?? name.ofNil ?? "알 수 없음"
    }
    /// 이름 옆 인원 — 1:1 · 나와의 채팅 · 두 명 이하 방은 없다
    var countLabel: Int? { isMemo || isDm || memberCount <= 2 ? nil : memberCount }
    /// 방 머리의 인원(대화상대를 받았으면 그 수)
    var shownCount: Int { hasDetail ? members.count : memberCount }
    var subtitle: String { isMemo ? "나만 보는 채팅방" : isDm ? "1:1 채팅" : "대화상대 \(memberCount)명" }
    /// 방 사진에 나올 사람
    @MainActor var faces: [OtMember] {
        let store = OtStore.shared
        if isMemo { return [store.me] }
        if isDm { return [other ?? OtMember(id: id, name: title)] }
        let group = (members.isEmpty ? store.people : members).filter { $0.id != store.me.id }
        return group.isEmpty ? [OtMember(id: id, name: name)] : group
    }

    /// 요약 값만 새것으로(상세는 그대로)
    mutating func take(summary s: OtRoom) {
        let keep = detail
        self = s
        detail = s.detail ?? keep
        if s.detail == nil { detail?.prefs.muted = s.muted; detail?.prefs.favorite = s.favorite }
    }
    var dict: [String: Any] {
        var out: [String: Any] = ["id": id, "name": name, "is_default": isDefault, "is_memo": isMemo, "is_dm": isDm, "member_count": memberCount, "unread": unread,
                                  "mention_unread": mentionUnread, "favorite": favorite, "muted": muted, "created_at": createdAt, "rev": rev]
        if let peer { out["dm_peer"] = peer.dict }
        if let createdByName { out["created_by_name"] = createdByName }
        if let last { out["last"] = ["body": last.body, "kind": last.kind, "video": last.video, "sender_name": last.senderName, "at": last.at] }
        return out
    }
}

/// GIPHY 한 장
struct OtGif: Identifiable, Hashable {
    var id: String
    var preview: String
    var url: String
    var width: Int
    var height: Int
    init(_ j: J) { id = j.id.str; preview = j.preview.str; url = j.url.str; width = j.width.int; height = j.height.int }
    /// 세로 ÷ 가로 — 너무 길거나 납작한 것은 잘라 보인다
    var ratio: CGFloat { max(0.45, min(1.8, CGFloat(max(height, 1)) / CGFloat(max(width, 1)))) }
    var attachment: OtAttachment { OtAttachment(kind: .gif, path: "giphy:" + id, name: "GIF", size: 0, mime: "image/gif", w: width, h: height, url: url) }
}

/// 방을 열 때 서버가 알려 준 '안 읽은, 나를 언급한 글'
struct OtMentionHit: Hashable, Identifiable {
    var id: String
    var at: String
}
