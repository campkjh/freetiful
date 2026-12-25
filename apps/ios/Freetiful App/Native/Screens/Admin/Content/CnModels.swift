import SwiftUI

// 커뮤니티 관리 자료 — 서버 응답(admin-community.service.ts) 모양 그대로

struct CnAuthor: Equatable {
    let id: String?
    let isOperator: Bool
    var nickname: String
    let realName: String?
    let role: String?
    let avatar: String?
    init?(_ j: J) {
        guard j.isObject else { return nil }
        id = j.id.text; isOperator = j.isOperator.bool; nickname = j.nickname.str; realName = j.realName.text; role = j.role.text; avatar = j.avatar.text
    }
    /// 운영 프로필은 운영 콘텐츠에서 바꾼다
    var canRename: Bool { id != nil && !isOperator && role != "operator" }
    var real: String? { realName == nickname ? nil : realName }
    /// 실제 이름 · 역할
    var sub: String { CnText.join([real, CnText.role(role)]) }
    var badge: String? { isOperator ? "운영팀" : role == "pro" ? "사회자" : nil }
    mutating func rename(_ user: String, _ name: String) { if id == user { nickname = name } }
}

struct CnGroup: Identifiable {
    let id: String
    let name: String
    let children: [(id: String, name: String)]
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.name.str; children = j.children.arr.map { ($0.id.str, $0.name.str) }
    }
}

struct CnPostRow: Identifiable {
    let id: String
    let title: String
    let excerpt: String
    let type: String
    var isActive: Bool
    let createdAt: Date?
    let group: String?
    var author: CnAuthor?
    let image: String?
    let imageCount: Int
    let likes: Int
    let comments: Int
    let views: Int
    var reports: Int
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; title = j.title.str; excerpt = j.excerpt.str; type = j.type.str; isActive = j.isActive.bool; createdAt = j.createdAt.date
        group = j.group.name.text; author = CnAuthor(j.author); image = j.images[0].text; imageCount = j.imageCount.int
        likes = j.likeCount.int; comments = j.commentCount.int; views = j.viewCount.int; reports = j.reportCount.int
    }
}

struct CnCommentRow: Identifiable {
    let id: String
    let content: String
    let isReply: Bool
    var isActive: Bool
    let createdAt: Date?
    let postId: String
    let postTitle: String
    var postActive: Bool
    var author: CnAuthor?
    let likes: Int
    var reports: Int
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; content = j.content.str; isReply = j.isReply.bool; isActive = j.isActive.bool; createdAt = j.createdAt.date
        postId = j.post.id.str; postTitle = j.post.title.str; postActive = j.post.isActive.bool
        author = CnAuthor(j.author); likes = j.likeCount.int; reports = j.reportCount.int
    }
}

/// 신고 한 건 — 상태는 서버 값(접수 · 처리 · 기각)
struct CnReport: Identifiable {
    let id: String
    let isComment: Bool
    let reason: String
    let detail: String?
    var status: String
    let createdAt: Date?
    let reporter: String
    let postId: String?
    let postTitle: String?
    let commentId: String?
    let commentText: String?
    var author: CnAuthor?
    /// nil = 지워져서 모름
    var targetActive: Bool?
    let pending: Int
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; isComment = j.targetType.str == "comment"; reason = j.reason.str; detail = j.detail.text; status = j.status.str
        createdAt = j.createdAt.date; reporter = j.reporter.str; postId = j.post.id.text; postTitle = j.post.title.text
        commentId = j.comment.id.text ?? j.commentId.text; commentText = j.comment.content.text
        author = CnAuthor(j.targetAuthor); targetActive = j.targetActive.b; pending = j.sameTargetPending.int
    }
    static let states: [String: (String, AdTone)] = ["접수": ("처리 대기", .red), "처리": ("숨겼어요", .gray), "기각": ("그대로 뒀어요", .gray)]
    var stateName: String { Self.states[status]?.0 ?? status }
    var waiting: Bool { status == "접수" }
    var what: String { isComment ? "댓글" : "글" }
    var target: String { (isComment ? commentId : postId) ?? id }
    var text: String { isComment ? commentText ?? "지워진 댓글" : postTitle ?? "지워진 글" }
    /// 숨길 것이 남아 있나
    var canHide: Bool { author != nil && targetActive != false }
    func same(_ x: CnReport) -> Bool { isComment == x.isComment && target == x.target }
}

/// 닉네임이 어떻게 정해졌나
enum CnNickSource: String, CaseIterable {
    case custom, admin, auto, name
    var title: String { switch self { case .auto: "자동 닉네임"; case .custom: "직접 정함"; case .admin: "관리자가 바꿈"; case .name: "실명 표시" } }
    var tone: AdTone { switch self { case .custom: .blue; case .admin: .orange; default: .gray } }
    /// 자동이 아닌 이름 — 원래 이름으로 되돌릴 수 있다
    var own: Bool { self == .custom || self == .admin }
}
struct CnMember: Identifiable {
    let id: String
    var nickname: String
    let autoNickname: String
    var source: CnNickSource
    let realName: String?
    let role: String
    let avatar: String?
    let posts: Int
    let comments: Int
    let lastActiveAt: Date?
    let changedAt: Date?
    init?(_ j: J) {
        guard let id = j.userId.text else { return nil }
        self.id = id; nickname = j.nickname.str; autoNickname = j.autoNickname.str; source = CnNickSource(rawValue: j.source.str) ?? .auto
        realName = j.realName.text; role = j.role.str; avatar = j.avatar.text; posts = j.posts.int; comments = j.comments.int
        lastActiveAt = j.lastActiveAt.date; changedAt = j.changedAt.date
    }
}

/// 글 상세(GET /admin/community/posts/:id)
struct CnPost {
    struct Comment: Identifiable {
        let id: String
        let isReply: Bool
        let content: String
        var isActive: Bool
        let createdAt: Date?
        var author: CnAuthor?
        let likes: Int
        let reports: Int
    }
    let id: String
    let title: String
    let content: String
    let type: String
    var isActive: Bool
    let createdAt: Date?
    let group: String
    var author: CnAuthor?
    let images: [String]
    let likes: Int
    let views: Int
    let poll: [CnBars.Bar]
    var comments: [Comment]
    let reports: [CnReport]
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; title = j.title.str; content = j.content.str; type = j.type.str; isActive = j.isActive.bool; createdAt = j.createdAt.date
        group = CnText.join([j.group.parentName.text, j.group.name.text]); author = CnAuthor(j.author); images = j.images.strings
        likes = j.likeCount.int; views = j.viewCount.int
        poll = j.poll.arr.map { CnBars.Bar(id: $0.id.str, label: $0["text"].str, value: $0.votes.int, unit: "표") }
        comments = j.comments.arr.map { Comment(id: $0.id.str, isReply: $0.parentId.text != nil, content: $0.content.str, isActive: $0.isActive.bool, createdAt: $0.createdAt.date, author: CnAuthor($0.author), likes: $0.likeCount.int, reports: $0.reportCount.int) }
        reports = j.reports.arr.compactMap(CnReport.init)
    }
}
