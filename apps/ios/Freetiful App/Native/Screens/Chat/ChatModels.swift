import SwiftUI

/// 방 목록 한 줄(GET /chat/rooms) — 실시간 신호로 마지막 말 · 안 읽음이 바뀌므로 값으로 들고 있다
struct ChatRoom: Identifiable, Equatable {
    struct Line: Equatable {
        var id: String
        var senderId: String
        var type: String
        var content: String
        var at: Date?

        init?(_ j: J) {
            guard j.isObject else { return nil }
            id = j.id.str; senderId = j.senderId.str; type = j.type.text ?? "text"; content = j.content.str; at = j.createdAt.date
        }
        init(id: String, senderId: String, type: String, content: String, at: Date?) {
            self.id = id; self.senderId = senderId; self.type = type; self.content = content; self.at = at
        }
        var preview: String { ChatText.preview(type: type, content: content) }
        var json: [String: Any] { ["id": id, "senderId": senderId, "type": type, "content": content, "createdAt": at.map(FTDate.isoString) ?? NSNull()] }
    }

    let id: String
    var userId: String
    var name: String
    var image: String?
    var category: String?
    var iAmPro: Bool
    var proId: String?
    var stage: String?
    var last: Line?
    var mine: Line?
    var theirs: Line?
    var lastAt: Date?
    var unread: Int
    var muted: Bool

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id
        let other = j.otherUser
        userId = other["id"].str; name = other["name"].text ?? "상대"; image = other.profileImageUrl.text; category = other.category.text
        iAmPro = j.iAmPro.bool; proId = j.proProfileId.text; stage = j.stage.text
        last = Line(j.lastMessage); mine = Line(j.myLastMessage); theirs = Line(j.otherLastMessage)
        lastAt = j.lastMessageAt.date; unread = j.unreadCount.int; muted = j.isMuted.bool
    }

    /// 이 방에서 상대의 역할 — 같은 사람도 방마다 고객이거나 사회자일 수 있다
    var role: String { iAmPro ? "고객" : (category ?? "사회자") }

    /// 기기에 기억할 모양(서버 응답과 같게)
    var json: [String: Any] {
        ["id": id, "otherUser": ["id": userId, "name": name, "profileImageUrl": image as Any? ?? NSNull(), "category": category as Any? ?? NSNull()],
         "iAmPro": iAmPro, "proProfileId": proId as Any? ?? NSNull(), "stage": stage as Any? ?? NSNull(),
         "lastMessage": last?.json as Any? ?? NSNull(), "myLastMessage": mine?.json as Any? ?? NSNull(), "otherLastMessage": theirs?.json as Any? ?? NSNull(),
         "lastMessageAt": lastAt.map(FTDate.isoString) as Any? ?? NSNull(), "unreadCount": unread, "isMuted": muted]
    }
}

/// 글 하나
struct ChatMessage: Identifiable {
    enum Kind { case text, image, sticker, video, file, voice, location, system }
    enum Phase: Equatable {
        case sent, sending, failed
        /// 사진 · 영상 · 파일을 올리는 중(0…1)
        case uploading(Double)
    }
    struct Reply: Equatable { let id: String; let content: String; let senderId: String; let type: String }
    struct Reaction: Equatable { let emoji: String; let userId: String }
    /// 아직 기기에만 있는 것(올리는 중 · 실패해서 다시 보낼 것)
    struct Local { var image: UIImage?; var data: Data?; var file: URL?; var name: String; var mime: String; var bytes: Int }

    var id: String
    /// 줄의 정체 — 먼저 그린 글이 서버 글로 바뀌어도 같은 줄로 남게 clientMessageId 를 쓴다
    var key: String
    var senderId: String
    var kind: Kind
    var content: String
    var at: Date
    var meta: J
    var reply: Reply?
    var reactions: [Reaction] = []
    var phase: Phase = .sent
    var local: Local?
    /// 상대가 읽었다(실시간으로 온 것만 — 서버는 지난 글의 읽음을 주지 않는다)
    var read = false

    init?(_ j: J) {
        guard let id = j.id.text, !j.isDeleted.bool, let at = j.createdAt.date else { return nil }
        self.id = id
        self.at = at
        senderId = j.senderId.text ?? j.sender["id"].str
        content = j.content.str
        meta = j.metadata
        key = meta.clientMessageId.text ?? id
        kind = Self.kind(j.type.str, content)
        let r = j.replyTo
        if let rid = r["id"].text { reply = Reply(id: rid, content: ChatText.reply(type: r.type.str, content: r.content.str), senderId: r.senderId.str, type: r.type.str) }
        reactions = j.reactions.arr.map { Reaction(emoji: $0.emoji.str, userId: $0.userId.str) }
    }

    /// 보내자마자 그리는 글
    init(key: String, senderId: String, kind: Kind, content: String, meta: [String: Any] = [:], reply: Reply? = nil, phase: Phase = .sending, local: Local? = nil) {
        id = key; self.key = key; self.senderId = senderId; self.kind = kind; self.content = content; at = Date()
        self.meta = J(meta); self.reply = reply; self.phase = phase; self.local = local
    }

    static func kind(_ type: String, _ content: String) -> Kind {
        switch type {
        case "image": content.contains("/images/chat-stickers/") ? .sticker : .image
        case "video": .video
        case "file": .file
        case "voice", "audio": .voice
        case "location": .location
        case "system": .system
        case "sticker": .sticker
        default: .text
        }
    }

    var system: J { meta.system }
    var isQuote: Bool { kind == .system && system.kind.str == "quote" }
    var fileName: String { meta.fileName.text ?? local?.name ?? content }
    var duration: Double { meta.duration.d ?? 0 }
    var coordinate: (lat: Double, lng: Double)? {
        guard let lat = meta.latitude.d, let lng = meta.longitude.d, abs(lat) <= 90, abs(lng) <= 180, lat != 0 || lng != 0 else { return nil }
        return (lat, lng)
    }
    /// 예전 서버 디스크에 있다가 사라진 파일
    var isExpired: Bool { kind == .file && content.range(of: #"^/uploads/chat-.*\.[a-z0-9]+$"#, options: [.regularExpression, .caseInsensitive]) != nil }
    var isPending: Bool { phase != .sent }

    var json: [String: Any] {
        let type: String = switch kind {
        case .text: "text"; case .image, .sticker: "image"; case .video: "video"; case .file: "file"; case .voice: "voice"; case .location: "location"; case .system: "system"
        }
        var out: [String: Any] = ["id": id, "senderId": senderId, "type": type, "content": content, "createdAt": FTDate.isoString(at)]
        if let raw = meta.raw, JSONSerialization.isValidJSONObject(raw) { out["metadata"] = raw }
        if let reply { out["replyTo"] = ["id": reply.id, "content": reply.content, "senderId": reply.senderId, "type": "text"] }
        if !reactions.isEmpty { out["reactions"] = reactions.map { ["emoji": $0.emoji, "userId": $0.userId] } }
        return out
    }
}

/// 대화에 쓰는 글 다듬기
enum ChatText {
    /// 목록 미리보기 — 사진 · 영상은 주소 대신 말로
    static func preview(type: String, content: String) -> String {
        switch type {
        case "image": "사진을 보냈습니다"
        case "video": "동영상을 보냈습니다"
        case "file": "파일을 보냈습니다"
        case "audio", "voice": "음성 메시지를 보냈습니다"
        case "location": "위치를 공유했습니다"
        case "quotation", "quote": "견적서를 보냈습니다"
        default: content
        }
    }
    /// 답장에 붙는 원래 말
    static func reply(type: String, content: String) -> String {
        switch type {
        case "image": content.contains("/images/chat-stickers/") ? "이모티콘" : "사진"
        case "video": "동영상"
        case "voice", "audio": "음성 메시지"
        case "file": "파일"
        case "location": "위치"
        default: content
        }
    }

    /// 목록 시각 — 방금 / N분 전 / N시간 전(오늘) / 어제 / M월 D일 / YY.M.D
    static func time(_ date: Date?) -> String {
        guard let date else { return "" }
        let sec = Date().timeIntervalSince(date), cal = FTDate.calendar
        if sec < 60 { return "방금" }
        if sec < 3600 { return "\(Int(sec / 60))분 전" }
        if cal.isDateInToday(date) { return "\(Int(sec / 3600))시간 전" }
        if cal.isDateInYesterday(date) { return "어제" }
        if cal.component(.year, from: date) == cal.component(.year, from: Date()) { return FTDate.text(date, "M월 d일") }
        return FTDate.text(date, "yy.M.d")
    }

    private static let digits = CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "공영일이삼사오육륙칠팔구"))
    /// 휴대전화 번호가 든 말(숫자 · 한글 숫자) — 대화 아래에 직거래 주의를 붙인다
    static func hasPhone(_ raw: String) -> Bool {
        // 숫자로 읽을 글자가 열 개는 있어야 번호다 — 대부분의 말은 여기서 끝난다
        var left = 10
        for u in raw.unicodeScalars where digits.contains(u) { left -= 1; if left == 0 { break } }
        guard left == 0 else { return false }
        let text = raw.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? raw
        return text.range(of: #"(?:^|\D)(?:\+?82[\s.-]*|0)1[016789][\s.)-]*\d{3,4}[\s.-]*\d{4}(?!\d)"#, options: .regularExpression) != nil
            || text.range(of: #"[공영]\s*일\s*[공영일육칠팔구]\s*[-.]?\s*(?:[공영일이삼사오육륙칠팔구0-9]\s*[-.]?\s*){7,8}"#, options: .regularExpression) != nil
    }

    /// 말풍선 옆 시각 — 오후 8:43
    static func hour(_ date: Date) -> String { FTDate.text(date, "a h:mm") }

    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }
}

/// 진행 단계 태그(예약확정 · 견적전송 …)
enum ChatStage {
    static func colors(_ stage: String) -> (bg: Color, fg: Color) {
        switch stage {
        case "예약확정": (Color(ft: 0xE6F6EC), Color(ft: 0x1FA35B))
        case "견적수락": (.ftBlueSoft, .ftBlue)
        case "견적전송": (Color(ft: 0xFFF1E0), Color(ft: 0xE67700))
        case "매칭": (Color(ft: 0xF2EEFF), Color(ft: 0x7C4DFF))
        case "환불", "견적취소": (Color(ft: 0xFFEEEF), .ftRed)
        default: (.ftFill, .ftSub)
        }
    }
    static func title(quote: String?, matched: Bool) -> String {
        switch quote {
        case "paid": "예약확정"
        case "accepted": "견적수락"
        case "pending": "견적전송"
        case "refunded": "환불"
        case "cancelled": "견적취소"
        case "expired": "견적만료"
        default: matched ? "매칭" : "문의"
        }
    }
}
