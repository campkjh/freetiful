import Observation
import SwiftUI

// 웨딩숲 자료 — 서버(apps/api/src/community) 응답 모양 그대로

struct CommunityTag: Identifiable, Hashable {
    let id: String
    let name: String
    init(_ j: J) { id = j.id.str; name = j.name.str }
}

/// 대분류(아이콘 · 태그 · 소분류) 또는 소분류
struct CommunityGroup: Identifiable, Hashable {
    let id: String
    let name: String
    let slug: String
    let icon: String?
    let tags: [CommunityTag]
    let children: [CommunityGroup]

    init(_ j: J) {
        id = j.id.str; name = j.name.str; slug = j.slug.str; icon = j.icon.text
        tags = j.tags.arr.map(CommunityTag.init)
        children = j.children.arr.map(CommunityGroup.init)
    }
    /// 이모지 그림(없으면 문서)
    var emoji: String { "icon-community-cat-\(icon ?? "doc")" }

    /// 웹 orderCommunityGroups — '자유'를 맨 앞으로
    static func list(_ j: J) -> [CommunityGroup] {
        let all = j.groups.arr.map(CommunityGroup.init)
        return all.filter { $0.name == "자유" } + all.filter { $0.name != "자유" }
    }
}

struct CommunityBadge: Hashable {
    let label: String
    let tone: String
    init(_ j: J) { label = j.label.str; tone = j.tone.str }

    var colors: (bg: Color, fg: Color) {
        switch tone {
        case "orange": (Color(ft: 0xFFF1E0), Color(ft: 0xFF8A00))
        case "red": (Color(ft: 0xFFEEEF), .ftRed)
        case "purple": (Color(ft: 0xF2EEFF), Color(ft: 0x7C4DFF))
        case "green": (Color(ft: 0xE6F7EE), Color(ft: 0x03A94D))
        case "amber": (Color(ft: 0xFFF6DB), Color(ft: 0xD99A00))
        case "teal": (Color(ft: 0xE4F6F5), Color(ft: 0x0A9D96))
        default: (.ftBlueSoft, .ftBlue)
        }
    }
}

struct CommunityLiker: Identifiable, Hashable {
    let id: String
    let name: String
    let avatar: String?
    init(id: String, name: String, avatar: String?) { self.id = id; self.name = name; self.avatar = avatar }
    init(_ j: J) { id = j.userId.str; name = j.nickname.str; avatar = j.avatar.text }
}

struct CommunityPoll: Equatable {
    struct Option: Identifiable, Equatable {
        let id: String
        let text: String
        var votes: Int
    }
    var options: [Option]
    var total: Int
    var mine: String?

    init?(_ j: J) {
        guard j.isObject else { return nil }
        options = j.options.arr.map { Option(id: $0.id.str, text: $0["text"].str, votes: $0.votes.int) }
        total = j.totalVotes.int
        mine = j.myOptionId.text
        if options.isEmpty { return nil }
    }
    /// 고르기 · 옮기기(1인 1표)
    func voting(_ id: String) -> CommunityPoll {
        var next = self
        for i in next.options.indices {
            if next.options[i].id == id { next.options[i].votes += 1 }
            if next.options[i].id == mine { next.options[i].votes -= 1 }
        }
        next.total += mine == nil ? 1 : 0
        next.mine = id
        return next
    }
    func percent(_ votes: Int) -> Int { total > 0 ? Int((Double(votes) / Double(total) * 100).rounded()) : 0 }
}

struct CommunityQuiz: Equatable {
    struct Question: Identifiable, Equatable {
        let id: String
        let text: String
        /// 내가 고른 답 · 정답(푼 뒤에만 온다)
        let mine: Bool?
        let correct: Bool?
        let o: Int
        let x: Int
        func percent(_ value: Bool) -> Int { o + x > 0 ? Int((Double(value ? o : x) / Double(o + x) * 100).rounded()) : 0 }
    }
    let questions: [Question]
    let solved: Int
    let correct: Int
    let people: Int

    init?(_ j: J) {
        guard j.isObject else { return nil }
        questions = j.questions.arr.map { Question(id: $0.id.str, text: $0["text"].str, mine: $0.myAnswer.b, correct: $0.correctAnswer.b, o: $0.oCount.int, x: $0.xCount.int) }
        solved = j.solvedCount.int; correct = j.correctCount.int; people = j.participantCount.int
        if questions.isEmpty { return nil }
    }
}

/// 글 하나. 목록 · 상세 · 댓글 시트가 같은 것을 본다 — 상세에서 누른 좋아요가 목록에도 그대로
@MainActor
@Observable
@dynamicMemberLookup
final class CommunityPost: Identifiable {
    struct Values: Equatable {
        var userId: String
        var nickname: String
        var avatar: String?
        var role: String?
        var bio: String?
        var badges: [CommunityBadge]
        var followers: Int
        var following: Bool
        var isMine: Bool
        var isEdited: Bool
        var groupName: String
        var title: String
        var content: String
        var type: String
        var poll: CommunityPoll?
        var quiz: CommunityQuiz?
        var liked: Bool
        var likers: [CommunityLiker]
        var likes: Int
        var comments: Int
        var views: Int
        var isBlinded: Bool
        var createdAt: Date?
        var images: [String]
        var tags: [CommunityTag]
        /// 상세에서만 온다
        var pinned: String?
        var rewardLocked = false

        init(_ j: J) {
            userId = j.userId.str; nickname = j.nickname.str; avatar = j.avatar.text; role = j.authorRole.text; bio = j.authorBio.text
            badges = j.authorBadges.arr.map(CommunityBadge.init)
            followers = j.authorFollowerCount.int; following = j.authorIsFollowing.bool
            isMine = j.isMine.bool; isEdited = j.isEdited.bool
            groupName = j.groupName.str; title = j.title.str; content = j.content.str; type = j.type.str
            poll = CommunityPoll(j.poll); quiz = CommunityQuiz(j.quiz)
            liked = j.myReaction.text != nil; likers = j.likers.arr.map(CommunityLiker.init)
            likes = j.likeCount.int; comments = j.commentCount.int; views = j.viewCount.int
            isBlinded = j.isBlinded.bool; createdAt = j.createdAt.date
            images = j.imageUrls.strings; tags = j.tags.arr.map(CommunityTag.init)
            pinned = j.pinnedCommentId.text; rewardLocked = j.missionLocked.bool
        }

        /// 토스처럼 제목 없이 본문만 — 본문 첫 줄이 곧 제목. 제목을 따로 쓴 글은 본문 앞에 붙인다
        var body: String {
            guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
            return content.hasPrefix(title) ? content : "\(title)\n\n\(content)"
        }
        var isLong: Bool { let b = body; return b.count > 220 || b.split(separator: "\n", omittingEmptySubsequences: false).count > 8 }
    }

    nonisolated let id: String
    private(set) var v: Values
    /// 블라인드 사진을 눌러 걷었는가(앱을 켜 둔 동안)
    var revealed = false

    init(id: String, _ v: Values) { self.id = id; self.v = v }
    subscript<T>(dynamicMember key: KeyPath<Values, T>) -> T { v[keyPath: key] }

    var hidden: Bool { v.isBlinded && !revealed }
    var path: String { "/community/\(id)" }
    var zoomId: String { "post-\(id)" }

    func change(_ run: (inout Values) -> Void) {
        var next = v
        run(&next)
        if next != v { v = next }
    }
}

struct CommunityComment: Identifiable, Equatable {
    let id: String
    let userId: String
    let parentId: String?
    let nickname: String
    let avatar: String?
    let role: String?
    let badges: [CommunityBadge]
    let content: String
    let createdAt: Date?
    var likes: Int
    var liked: Bool
    let postedByMe: Bool
    let isPostAuthor: Bool
    let isEdited: Bool
    let isActive: Bool
    let isBlocked: Bool
    var isPinned: Bool
    var replies: [CommunityComment]

    init(_ j: J) {
        id = j.id.str; userId = j.userId.str; parentId = j.parentId.text; nickname = j.nickname.str; avatar = j.avatar.text
        role = j.authorRole.text; badges = j.authorBadges.arr.map(CommunityBadge.init)
        content = j.content.str; createdAt = j.createdAt.date
        likes = j.likeCount.int; liked = j.likedByMe.bool
        postedByMe = j.postedByMe.bool; isPostAuthor = j.isPostAuthor.bool; isEdited = j.isEdited.bool
        isActive = j.isActive.b ?? true; isBlocked = j.isBlocked.bool; isPinned = j.isPinned.bool
        replies = j.replies.arr.map(CommunityComment.init)
    }
    /// 지워졌거나 차단한 사람 것 — 흐린 글씨, 누를 것이 없다
    var isDead: Bool { !isActive || isBlocked }

    static func count(_ list: [CommunityComment]) -> Int { list.reduce(0) { $0 + 1 + count($1.replies) } }
    /// 그 댓글(답글 포함) 하나만 바꾼다
    static func change(_ list: inout [CommunityComment], _ id: String, _ run: (inout CommunityComment) -> Void) {
        for i in list.indices {
            if list[i].id == id { run(&list[i]); return }
            change(&list[i].replies, id, run)
        }
    }
    static func rootId(_ list: [CommunityComment], of id: String) -> String? {
        list.first { $0.id == id || $0.replies.contains { $0.id == id } }?.id
    }
}

enum CommunityText {
    /// 웹 formatCount — 1만부터 'N.N만'
    static func count(_ n: Int) -> String {
        guard n >= 10000 else { return String(n) }
        let v = (Double(n) / 1000).rounded() / 10
        return (v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)) + "만"
    }
    /// '3분 전' → '3분'(토스식 메타 줄)
    static func time(_ date: Date?) -> String {
        let t = FTDate.relative(date)
        return t.hasSuffix(" 전") ? String(t.dropLast(2)) : t
    }
    /// 받침에 맞춘 '로/으로'(ㄹ 받침은 '로')
    static func ro(_ word: String) -> String {
        guard let c = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(c) else { return "(으)로" }
        let jong = (c - 0xAC00) % 28
        return jong == 0 || jong == 8 ? "로" : "으로"
    }
    static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
}
