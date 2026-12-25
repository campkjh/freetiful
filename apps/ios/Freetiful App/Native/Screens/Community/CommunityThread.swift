import Observation
import SwiftUI

/// 글 하나의 댓글 묶음 — 피드의 댓글 시트와 상세가 같은 것을 쓴다.
/// 등록 · 좋아요 · 고정 · 지우기는 누르는 즉시 보이고, 서버가 거절하면 되돌린다
@MainActor
@Observable
final class CommunityThread {
    enum Sort: String { case popular, newest
        var title: String { self == .popular ? "인기순" : "최신순" }
    }

    let post: CommunityPost
    private(set) var comments: [CommunityComment]?
    private(set) var error: String?
    private(set) var sort = Sort.popular
    /// 정렬을 바꿔 다시 받는 동안(목록을 옅게)
    private(set) var reloading = false
    /// 상세에서 글 자체를 못 찾았을 때
    private(set) var missing = false

    var text = ""
    private(set) var target: CommunityComment?
    private(set) var editing: CommunityComment?
    private(set) var sending = false
    private var opened: Set<String> = []
    /// 잠깐 하늘색으로 깜빡일 줄(답글 대상 · 방금 쓴 댓글)
    private(set) var flash: String?
    /// 화면이 그리로 스크롤할 줄
    var focus: String?
    /// 입력칸 글을 대신 채울 때마다 바뀐다 — 커서를 글 끝에 세운다
    private(set) var filled = 0

    @ObservationIgnored private var busy: Set<String> = []
    @ObservationIgnored private var tracked = false
    @ObservationIgnored private var turn = 0

    init(post: CommunityPost) { self.post = post }

    /// 글 상세끼리는 같은 묶음을 이어 쓴다(펼친 듀오의 오른쪽 칸 ↔ 접은 화면의 상세) — 쓰던 댓글 · 정렬 · 펼친 답글이 남는다
    static func of(_ post: CommunityPost) -> CommunityThread {
        if let thread = alive[post.id]?.thread { return thread }
        let thread = CommunityThread(post: post)
        alive = alive.filter { $0.value.thread != nil }
        alive[post.id] = Weak(thread)
        return thread
    }
    private final class Weak { weak var thread: CommunityThread?; init(_ t: CommunityThread) { thread = t } }
    private static var alive: [String: Weak] = [:]

    var count: Int { comments.map(CommunityComment.count) ?? post.comments }
    /// 이 글에 나온 이름들(@이름 색칠에 쓴다 · 긴 것부터)
    var names: [String] {
        var all: Set<String> = [post.nickname]
        for c in comments ?? [] { all.insert(c.nickname); for r in c.replies { all.insert(r.nickname) } }
        return all.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    }

    // MARK: 받기

    /// 댓글만(피드의 댓글 시트)
    func load() async { await run { try await FTAPI.get("/community/posts/\(self.post.id)/comments", ["sort": self.sort.rawValue], fresh: true) } }
    /// 글 + 댓글(상세). 조회수는 처음 한 번만 센다
    func loadDetail() async {
        await run {
            let j = try await FTAPI.get("/community/posts/\(self.post.id)", ["sort": self.sort.rawValue, "track": self.tracked ? nil : "1"], fresh: true)
            self.tracked = true
            withAnimation(.ftSnappy) { _ = CommunityStore.shared.take(j.post, detail: true) }
            return j
        }
    }
    private func run(_ get: () async throws -> J) async {
        turn += 1
        let mine = turn
        do {
            let j = try await get()
            guard mine == turn else { return }
            let next = j.comments.arr.map(CommunityComment.init)
            withAnimation(comments == nil ? .easeOut(duration: 0.2) : .ftSnappy) { comments = next; error = nil; reloading = false }
        } catch {
            guard mine == turn else { return }
            reloading = false
            if (error as? FTAPI.Failure)?.status == 404 { missing = true }
            if comments == nil { self.error = error.ftMessage } else if let text = error.ftMessage { FTToast.show(text, error: true) }
        }
    }
    func change(sort next: Sort, detail: Bool) async {
        guard next != sort else { return }
        FTHaptic.select()
        sort = next
        withAnimation(.easeOut(duration: 0.18)) { reloading = true }
        if detail { await loadDetail() } else { await load() }
    }

    // MARK: 답글 펼치기

    /// 답글이 셋을 넘으면 둘만 보이고 접어 둔다
    func shown(_ root: CommunityComment) -> [CommunityComment] { root.replies.count < 3 || opened.contains(root.id) ? root.replies : Array(root.replies.prefix(2)) }
    func isOpen(_ root: CommunityComment) -> Bool { opened.contains(root.id) }
    func toggle(_ root: CommunityComment) {
        FTHaptic.tap()
        withAnimation(.ftSpring) { if opened.contains(root.id) { opened.remove(root.id) } else { opened.insert(root.id) } }
    }

    // MARK: 쓰기

    var canSend: Bool { !CommunityText.trim(text).isEmpty && !sending }

    /// mention = 입력칸에 '@이름 '을 채운다(댓글 시트)
    func reply(to c: CommunityComment, mention: Bool) {
        guard CommunityStore.signedIn("로그인하면 답글을 남길 수 있어요", then: {}) else { return }
        FTHaptic.tap()
        withAnimation(.ftSnappy) { target = c; editing = nil }
        if mention { text = "@\(c.nickname) "; filled += 1 }
        blink(c.id, for: 2.1)
        focus = c.id
    }
    func edit(_ c: CommunityComment) {
        guard CommunityStore.signedIn("로그인하면 댓글을 고칠 수 있어요", then: {}) else { return }
        FTHaptic.tap()
        withAnimation(.ftSnappy) { editing = c; target = nil }
        text = c.content
        filled += 1
        focus = c.id
    }
    func cancelTarget() { withAnimation(.ftSnappy) { target = nil; editing = nil; text = "" } }

    /// 다 보냈으면 true
    @discardableResult
    func send(detail: Bool) async -> Bool {
        let content = CommunityText.trim(text)
        guard !content.isEmpty, !sending, CommunityStore.signedIn("로그인하면 댓글을 남길 수 있어요", then: {}) else { return false }
        let to = target, edit = editing, typed = text
        sending = true
        defer { sending = false }
        FTHaptic.tap()
        withAnimation(.ftSnappy) { text = ""; target = nil; editing = nil }
        do {
            if let edit {
                try await FTAPI.patch("/community/comments/\(edit.id)", ["content": content])
                if detail { await loadDetail() } else { await load() }
                blink(edit.id, for: 1.6)
            } else {
                var body: [String: Any] = ["content": content]
                if let to { body["parentId"] = to.id }
                let j = try await FTAPI.post("/community/posts/\(post.id)/comments", body.merging(CommunityMe.shared.persona) { $1 })
                post.change { $0.comments += 1 }
                if detail { await loadDetail() } else { await load() }
                if let id = j.id.text {
                    if let root = CommunityComment.rootId(comments ?? [], of: id) { opened.insert(root) }
                    blink(id, for: 2.1)
                    focus = id
                }
            }
            FTHaptic.success()
            return true
        } catch {
            // 쓴 글은 잃지 않는다
            withAnimation(.ftSnappy) { text = typed; target = to; editing = edit }
            if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) }
            return false
        }
    }
    private func blink(_ id: String, for seconds: Double) {
        flash = id
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if flash == id { withAnimation(.easeOut(duration: 0.2)) { flash = nil } }
        }
    }

    // MARK: 누르는 것

    func like(_ c: CommunityComment) {
        guard CommunityStore.signedIn("로그인하면 좋아요를 누를 수 있어요", then: {}), !busy.contains(c.id), !c.isDead else { return }
        busy.insert(c.id)
        let on = !c.liked
        if on { FTHaptic.tap() } else { FTHaptic.select() }
        set(c.id) { $0.liked = on; $0.likes = max(0, $0.likes + (on ? 1 : -1)) }
        Task {
            defer { busy.remove(c.id) }
            do {
                let j = try await FTAPI.post("/community/comments/\(c.id)/like")
                set(c.id) { $0.liked = j.liked.bool; $0.likes = j.likeCount.int }
            } catch {
                set(c.id) { $0.liked = c.liked; $0.likes = c.likes }
                if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) }
            }
        }
    }
    func pin(_ c: CommunityComment) {
        let on = !c.isPinned, before = comments
        FTHaptic.tap()
        withAnimation(.ftSpring) {
            guard var list = comments else { return }
            for i in list.indices { list[i].isPinned = on && list[i].id == c.id }
            if on, let i = list.firstIndex(where: { $0.id == c.id }) { list.insert(list.remove(at: i), at: 0) }
            comments = list
        }
        Task {
            do {
                let j = try await FTAPI.post("/community/posts/\(post.id)/pin", ["commentId": on ? c.id : NSNull()] as [String: Any])
                post.change { $0.pinned = j.pinnedCommentId.text }
                FTToast.show(on ? "댓글을 고정했어요" : "고정을 풀었어요")
            } catch {
                withAnimation(.ftSpring) { comments = before }
                if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) }
            }
        }
    }
    func remove(_ c: CommunityComment, detail: Bool) async {
        guard await FTDialog.ask("댓글을 삭제할까요?", "삭제한 댓글은 되돌릴 수 없어요.", ok: "삭제") else { return }
        do {
            try await FTAPI.delete("/community/comments/\(c.id)")
            FTHaptic.success()
            post.change { $0.comments = max(0, $0.comments - 1) }
            if editing?.id == c.id || target?.id == c.id { cancelTarget() }
            if detail { await loadDetail() } else { await load() }
        } catch { if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) } }
    }
    /// 차단한 사람의 댓글을 걷어 내고 다시 받는다
    func blocked(_ userId: String, detail: Bool) {
        CommunityStore.shared.drop { $0.userId == userId }
        Task { if detail { await loadDetail() } else { await load() } }
    }

    private func set(_ id: String, _ run: (inout CommunityComment) -> Void) {
        guard var list = comments else { return }
        CommunityComment.change(&list, id, run)
        withAnimation(.ftSnappy) { comments = list }
    }

    // MARK: 권한 · 길게 누르기

    func isMine(_ c: CommunityComment) -> Bool { c.postedByMe || (!c.userId.isEmpty && c.userId == FTSession.shared.user?.id) }
    var isAdmin: Bool { FTSession.shared.user?.isAdmin == true }
    func canPin(_ c: CommunityComment) -> Bool { c.parentId == nil && !c.isDead && (post.isMine || isAdmin) }

    func menu(_ c: CommunityComment, detail: Bool) -> [FTMenuItem] {
        guard !c.isDead else { return [] }
        var list = [FTMenuItem("답글 달기", symbol: "arrowshape.turn.up.left") { self.reply(to: c, mention: !detail) }, CommunityMenu.copy(c.content)]
        if detail, canPin(c) { list.append(FTMenuItem(c.isPinned ? "고정 해제" : "고정", symbol: c.isPinned ? "pin.slash" : "pin") { self.pin(c) }) }
        if isMine(c) || (detail && isAdmin) {
            list.append(FTMenuItem("수정", symbol: "pencil") { self.edit(c) })
            list.append(FTMenuItem("삭제", symbol: "trash", danger: true) { Task { await self.remove(c, detail: detail) } })
        }
        if !isMine(c) {
            let report = FTReport.items(.comment(c.id), userId: c.userId, name: c.nickname) { self.blocked(c.userId, detail: detail) }
            list += c.userId.isEmpty ? Array(report.prefix(1)) : report
        }
        return list
    }
}

/// 글을 대신 채운 뒤(@이름 · 고치기) 커서를 끝에 세운다 — 키보드가 뜨며 첫 글자 뒤로 가 버리는 것을 막는다
@MainActor
enum CommunityCaret {
    static func toEnd(_ selection: Binding<TextSelection?>, _ thread: CommunityThread) {
        Task {
            for wait in [0.05, 0.35] {
                try? await Task.sleep(for: .seconds(wait))
                selection.wrappedValue = TextSelection(insertionPoint: thread.text.endIndex)
            }
        }
    }
}

/// 댓글 글자 — '@이름'은 색을 넣고, 이모지는 조금 크게
enum CommunityMention {
    static func text(_ s: String, names: [String], size: CGFloat, tint: Color, emoji: CGFloat = 1) -> AttributedString {
        var out = AttributedString(s)
        out.font = .ft(size)
        let escaped = names.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        if s.contains("@"), let re = try? NSRegularExpression(pattern: (escaped.isEmpty ? "" : "@(?:\(escaped))|") + "@[^\\s@]{1,30}") {
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
                if let r = Range(m.range, in: s), let a = Range(r, in: out) { out[a].foregroundColor = tint }
            }
        }
        if emoji != 1 {
            for i in s.indices where isEmoji(s[i]) {
                if let a = Range(i..<s.index(after: i), in: out) { out[a].font = .ft(size * emoji) }
            }
        }
        return out
    }
    private static func isEmoji(_ c: Character) -> Bool {
        guard let first = c.unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && c.unicodeScalars.count > 1)
    }
}
