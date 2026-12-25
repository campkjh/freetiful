import Observation
import SwiftUI

/// 목록 한 벌을 가리키는 값(카테고리 · 태그 · 정렬 · 검색어)
struct CommunityFilter: Hashable {
    var group = ""
    var tag = ""
    var popular = false
    var query = ""

    var isHome: Bool { group.isEmpty && tag.isEmpty && !popular && query.isEmpty }
    var params: FTAPI.Query {
        ["groupId": group.isEmpty ? nil : group, "tagId": tag.isEmpty ? nil : tag, "sort": popular ? "popular" : "latest", "q": query.isEmpty ? nil : query]
    }
}

/// 웨딩숲 글 보관함. 목록 · 상세 · 댓글 시트가 같은 글(CommunityPost)을 함께 본다.
/// 누른 것은 바로 보이고(낙관 반영), 서버가 거절하면 되돌린다
@MainActor
@Observable
final class CommunityStore {
    static let shared = CommunityStore()

    private(set) var groups: [CommunityGroup] = []
    private(set) var lists: [CommunityFilter: [CommunityPost]] = [:]
    private(set) var errors: [CommunityFilter: String] = [:]
    /// 내 댓글 단 글(글 번호 → 내 최신 댓글)
    private(set) var myComments: [String: String]?
    /// 계정이 바뀔 때마다 오른다 — 화면이 다시 받는다
    private(set) var generation = 0

    @ObservationIgnored private var pool: [String: CommunityPost] = [:]
    @ObservationIgnored private var at: [CommunityFilter: Date] = [:]
    @ObservationIgnored private var likes: [String: Bool] = [:]
    @ObservationIgnored private var liking: Set<String> = []
    @ObservationIgnored private var following: Set<String> = []
    private static let feedKey = "community.feed.v1"

    private init() {
        if let hit = FTCache.shared.read("community.groups.v1") { groups = CommunityGroup.list(hit.j) }
        restore()
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reset() }
        }
    }
    /// 앱을 새로 켠 직후 — 기기에 남긴 마지막 목록부터(같은 계정 · 3일 안)
    private func restore() {
        guard let hit = FTCache.shared.read(Self.feedKey, user: true, maxAge: 86400 * 3) else { return }
        lists[CommunityFilter()] = hit.j.posts.arr.map { take($0) }
    }
    /// 계정이 바뀜 — 글은 그대로 두고 '나'에 딸린 것만 지운 뒤 다시 받는다(로그인하고 돌아왔을 때 목록이 번쩍이지 않게)
    private func reset() {
        for p in pool.values { p.change { $0.liked = false; $0.following = false; $0.isMine = false; $0.poll?.mine = nil } }
        lists = lists.filter { $0.key.isHome }
        errors = [:]; at = [:]; likes = [:]; myComments = nil
        if lists.isEmpty { restore() }
        generation += 1
    }

    // MARK: 불러오기

    @discardableResult
    func take(_ j: J, detail: Bool = false) -> CommunityPost {
        let id = j.id.str
        var next = CommunityPost.Values(j)
        guard let old = pool[id] else {
            let post = CommunityPost(id: id, next)
            pool[id] = post
            return post
        }
        old.change { v in
            if !detail { next.pinned = v.pinned; next.rewardLocked = v.rewardLocked }
            // 좋아요를 누르고 답을 기다리는 중이면 화면에 보이는 쪽을 지킨다
            if liking.contains(id) { next.liked = v.liked; next.likes = v.likes; next.likers = v.likers }
            v = next
        }
        return old
    }
    func post(_ id: String) -> CommunityPost? { pool[id] }

    func loadGroups() async {
        guard let j = try? await FTAPI.get("/community/groups") else { return }
        let next = CommunityGroup.list(j)
        if !next.isEmpty, next != groups { groups = next }
        FTCache.shared.write("community.groups.v1", j)
    }

    func load(_ f: CommunityFilter, fresh: TimeInterval = 0) async {
        if fresh > 0, lists[f] != nil, let last = at[f], Date().timeIntervalSince(last) < fresh { return }
        let turn = generation
        do {
            let j = try await FTAPI.get("/community/posts", f.params, fresh: true)
            guard turn == generation else { return }
            let next = j.posts.arr.map { take($0) }
            // 지난 검색 결과는 쌓아 두지 않는다
            if !f.query.isEmpty { for k in lists.keys where !k.query.isEmpty && k != f { lists[k] = nil; at[k] = nil } }
            if lists[f]?.map(\.id) != next.map(\.id) { lists[f] = next }
            at[f] = Date()
            errors[f] = nil
            if f.isHome { FTCache.shared.write(Self.feedKey, j, user: true) }
        } catch {
            guard turn == generation, let message = error.ftMessage else { return }
            errors[f] = message
        }
    }
    /// 목록 · 분류를 한꺼번에
    func refresh(_ f: CommunityFilter) async {
        async let a: Void = load(f)
        async let b: Void = loadGroups()
        _ = await (a, b)
    }
    func loadMyComments(force: Bool = false) async {
        guard FTSession.shared.isLoggedIn else { return }
        guard force || myComments == nil else { return }
        let turn = generation
        let j = try? await FTAPI.get("/community/me/comments", fresh: true)
        guard turn == generation else { return }
        var map: [String: String] = [:]
        // 최신순이라 첫 것이 가장 최근 댓글
        for c in j?.comments.arr ?? [] where map[c.postId.str] == nil { map[c.postId.str] = c.content.str }
        myComments = map
    }

    func group(_ id: String) -> CommunityGroup? { groups.first { $0.id == id } ?? groups.lazy.flatMap(\.children).first { $0.id == id } }
    func major(of id: String) -> CommunityGroup? { groups.first { $0.id == id || $0.children.contains { $0.id == id } } }

    /// 지운 글 · 차단한 사람 글을 모든 목록에서 뺀다
    func drop(_ test: (CommunityPost) -> Bool) {
        for (k, list) in lists where list.contains(where: test) { lists[k] = list.filter { !test($0) } }
    }

    // MARK: 누르는 것

    /// 로그인해야 하는 일 — 안내하고 로그인 창을 띄운다. 로그인하면 이어서 한다
    static func signedIn(_ text: String, then: @escaping () -> Void) -> Bool {
        if FTSession.shared.isLoggedIn { return true }
        FTToast.show(text)
        FTNav.shared.presentLogin(then: then)
        return false
    }

    func like(_ post: CommunityPost, on want: Bool? = nil) {
        let text = "로그인하면 좋아요를 누를 수 있어요"
        guard Self.signedIn(text, then: { self.like(post, on: true) }), let user = FTSession.shared.user else { return }
        let on = want ?? !post.liked
        guard on != post.liked else { return }
        let before = post.v
        let me = CommunityLiker(id: user.id, name: CommunityMe.shared.myName, avatar: CommunityMe.shared.myAvatar)
        if on { FTHaptic.tap() } else { FTHaptic.select() }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.62)) {
            post.change { v in
                v.liked = on
                v.likes = max(0, v.likes + (on ? 1 : -1))
                v.likers.removeAll { $0.id == me.id }
                if on { v.likers = Array(([me] + v.likers).prefix(5)) }
            }
        }
        likes[post.id] = on
        guard !liking.contains(post.id) else { return }
        liking.insert(post.id)
        Task {
            var truth = before
            // 답을 기다리는 사이 또 누르면 마지막 것만 한 번 더 보낸다
            while let next = likes.removeValue(forKey: post.id) {
                do {
                    let j = try await FTAPI.post("/community/posts/\(post.id)/like", ["type": next ? "heart" : NSNull()] as [String: Any])
                    truth.liked = j.myReaction.text != nil
                    truth.likes = j.total.i ?? truth.likes
                    if j.likers.isArray { truth.likers = j.likers.arr.map(CommunityLiker.init) }
                } catch {
                    if likes[post.id] == nil, let message = error.ftMessage { FTHaptic.error(); FTToast.show(message, error: true) }
                }
            }
            liking.remove(post.id)
            withAnimation(.ftSnappy) { post.change { v in v.liked = truth.liked; v.likes = truth.likes; v.likers = truth.likers } }
        }
    }

    /// 팔로우 — 같은 작성자의 모든 글에 바로 반영
    func follow(_ post: CommunityPost, on want: Bool? = nil) {
        guard Self.signedIn("로그인하면 팔로우할 수 있어요", then: { self.follow(post, on: true) }) else { return }
        let target = post.userId, next = want ?? !post.following
        guard !target.isEmpty, next != post.following, !following.contains(target) else { return }
        following.insert(target)
        FTHaptic.tap()
        let before = (post.following, post.followers)
        func set(_ on: Bool, _ count: Int) {
            withAnimation(.ftSnappy) { for p in pool.values where p.userId == target { p.change { $0.following = on; $0.followers = count } } }
        }
        set(next, max(0, post.followers + (next ? 1 : -1)))
        Task {
            defer { following.remove(target) }
            do {
                let j = try await FTAPI.post("/community/follows", ["userId": target])
                set(j.following.bool, j.followerCount.int)
            } catch {
                set(before.0, before.1)
                if let message = error.ftMessage { FTHaptic.error(); FTToast.show(message, error: true) }
            }
        }
    }

    func vote(_ post: CommunityPost, _ option: String) {
        guard Self.signedIn("로그인하면 투표할 수 있어요", then: { self.vote(post, option) }), let before = post.poll, before.mine != option, !liking.contains("v" + post.id) else { return }
        liking.insert("v" + post.id)
        FTHaptic.select()
        post.change { $0.poll = before.voting(option) }
        Task {
            defer { liking.remove("v" + post.id) }
            do {
                let j = try await FTAPI.post("/community/posts/\(post.id)/vote", ["optionId": option])
                if let fresh = CommunityPoll(j.poll) { post.change { $0.poll = fresh } }
            } catch {
                post.change { $0.poll = before }
                if let message = error.ftMessage { FTHaptic.error(); FTToast.show(message, error: true) }
            }
        }
    }

    /// OX 퀴즈 답 — 정답은 서버만 안다(한 번 고르면 못 바꾼다)
    func answer(_ post: CommunityPost, _ question: String, _ value: Bool) async {
        guard Self.signedIn("로그인하면 퀴즈를 풀 수 있어요", then: { Task { await self.answer(post, question, value) } }) else { return }
        FTHaptic.tap()
        do {
            let j = try await FTAPI.post("/community/posts/\(post.id)/quiz", ["questionId": question, "answer": value] as [String: Any])
            guard let quiz = CommunityQuiz(j.quiz) else { return }
            let right = quiz.questions.first { $0.id == question }.map { $0.mine == $0.correct } ?? false
            if right { FTHaptic.success() } else { FTHaptic.warn() }
            withAnimation(.ftSpring) { post.change { $0.quiz = quiz } }
        } catch {
            if let message = error.ftMessage { FTHaptic.error(); FTToast.show(message, error: true) }
        }
    }

    func share(_ post: CommunityPost) { FTNav.shared.share(text: post.title, path: post.path) }
    func copyLink(_ post: CommunityPost) {
        UIPasteboard.general.url = URL(string: FTAPI.webBase + post.path)
        FTHaptic.success()
        FTToast.show("링크를 복사했어요")
    }
}
