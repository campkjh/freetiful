import SwiftUI

/// 운영 글 한 편 쓰기 · 고치기의 값과 저장
@MainActor @Observable
final class CnOpForm {
    struct Fields: Equatable {
        var profileId = ""
        var groupId = ""
        var title = ""
        var content = ""
        var images: [String] = []
    }
    enum Mode: String, CaseIterable {
        case publish, schedule, draft
        var title: String { switch self { case .publish: "지금 바로"; case .schedule: "시각을 정해서"; case .draft: "임시저장만" } }
        var button: String { switch self { case .publish: "게시하기"; case .schedule: "예약하기"; case .draft: "임시저장" } }
    }
    static let maxPhotos = 5

    /// nil = 새 글
    let id: String?
    private let from: String
    /// 서버에 있는 글
    private(set) var post: CnOpPost?
    private(set) var saved: Fields?
    private(set) var error: String?
    private(set) var groups: [CnGroup] = []
    private(set) var busy = false
    private(set) var uploading = false
    /// 새 글을 올렸다 — 다음 화면으로 넘어가는 동안 나갈 때 묻지 않는다
    private var sent = false
    var form = Fields()
    var mode = Mode.publish
    var when = CnOpForm.nextSlot()
    var reason = ""

    init(id: String?, profile: String) { self.id = id; from = profile }

    /// 예약 첫 값 — 다음 정각에서 한 시간 뒤
    static func nextSlot() -> Date { Date(timeIntervalSince1970: (Date().timeIntervalSince1970 / 3600).rounded(.down) * 3600 + 7200) }
    private static func minute(_ d: Date?) -> Int? { d.map { Int($0.timeIntervalSince1970 / 60) } }
    private static let done = ["save": "저장했어요", "publish": "게시했어요", "schedule": "예약했어요", "unschedule": "예약을 취소했어요", "private": "비공개로 바꿨어요"]

    var isNew: Bool { id == nil }
    var ready: Bool { isNew || saved != nil }
    var dirty: Bool { isNew ? !sent && !(form.title.isEmpty && form.content.isEmpty && form.images.isEmpty) : saved != nil && form != saved }
    /// 아직 안 올라간 글(임시저장 · 예약)
    var waiting: Bool { post?.waiting ?? false }
    /// 게시한 글은 쓴 프로필을 바꿀 수 없다
    var locksProfile: Bool { post != nil && !waiting }
    var past: Bool { (Self.minute(when) ?? 0) * 60 <= Int(Date().timeIntervalSince1970) }
    /// 예약해 둔 시각 그대로인가
    var sameTime: Bool { post?.status == "scheduled" && Self.minute(when) == Self.minute(post?.publishAt) }
    var profile: CnProfile? { CnProfiles.shared[form.profileId] }
    var group: (major: String, name: String)? { groups.lazy.compactMap { g in g.children.first { $0.id == self.form.groupId }.map { (g.name, $0.name) } }.first }
    var button: String { isNew ? mode.button : "저장하기" }

    private var problem: String? {
        if form.profileId.isEmpty { return "운영 프로필을 골라 주세요" }
        if form.groupId.isEmpty { return "카테고리를 골라 주세요" }
        if CnText.trim(form.title).isEmpty { return "제목을 써 주세요" }
        return CnText.trim(form.content).isEmpty && form.images.isEmpty ? "본문이나 사진을 넣어 주세요" : nil
    }
    private func stop(_ text: String) -> Bool { FTHaptic.warn(); FTToast.show(text, error: true); return false }
    private var path: String { "/operator/posts/\(FTRoutes.escape(id ?? ""))" }

    // MARK: 받기

    func load() async {
        async let people: Void = loadProfiles()
        async let groups: Void = loadGroups()
        if !isNew { await loadPost() }
        _ = await (people, groups)
    }
    func loadPost() async {
        error = nil
        do { take(try await AdAPI.get(path)) } catch { self.error = CnText.fail(error, "글을 불러오지 못했어요") }
    }
    private func take(_ j: J) {
        guard let next = CnOpPost(j) else { error = "글을 불러오지 못했어요"; return }
        withAnimation(.easeOut(duration: 0.18)) {
            post = next
            saved = Fields(profileId: j.profileId.str, groupId: j.groupId.str, title: j.title.str, content: j.content.str, images: j.imageUrls.strings)
            form = saved ?? form
            if let at = next.publishAt { when = at }
        }
    }
    /// 새 글은 첫 프로필(또는 넘어온 프로필)을 골라 둔다
    private func loadProfiles() async {
        try? await CnProfiles.shared.load()
        guard isNew, form.profileId.isEmpty else { return }
        let on = CnProfiles.shared.all.filter(\.isActive)
        form.profileId = on.first { $0.id == from }?.id ?? on.first?.id ?? ""
    }
    private func loadGroups() async { if let j = try? await AdAPI.get("/community/groups") { groups = j.rows.compactMap(CnGroup.init) } }

    // MARK: 사진

    func addPhotos() async {
        await put(await FTPhotos.pick(limit: Self.maxPhotos - form.images.count))
    }
    /// 맥 — 끌어다 놓은 파일
    func drop(_ list: [NSItemProvider]) async {
        let picked = await CnDropped.pictures(list, limit: Self.maxPhotos - form.images.count)
        if picked.isEmpty { FTToast.show("사진 파일만 올릴 수 있어요", error: true) } else { await put(picked) }
    }
    private func put(_ picked: [FTPicked]) async {
        guard !picked.isEmpty else { return }
        uploading = true
        defer { uploading = false }
        do {
            for photo in picked { let url = try await CnUpload.send(photo); withAnimation(.ftSpring) { form.images = Array((form.images + [url]).prefix(Self.maxPhotos)) } }
        } catch { CnText.oops(error, "사진을 올리지 못했어요") }
    }

    // MARK: 저장

    /// 새 글 올리기 — 됐으면 새 글 번호
    func create() async -> String? {
        guard !busy, !uploading else { return nil }
        if let problem { _ = stop(problem); return nil }
        if mode == .schedule, past { _ = stop("지금보다 뒤 시각을 골라 주세요"); return nil }
        if mode == .publish { guard await FTDialog.ask("지금 게시할까요?", "‘\(profile?.nickname ?? "")’ 이름으로 앱 웨딩숲 피드 맨 위에 바로 올라가요.", ok: "게시하기") else { return nil } }
        busy = true
        defer { busy = false }
        var body: [String: Any] = ["profileId": form.profileId, "groupId": form.groupId, "title": form.title, "content": form.content, "imageUrls": form.images, "mode": mode.rawValue]
        if mode == .schedule { body["publishAt"] = FTDate.isoString(when) }
        if !CnText.trim(reason).isEmpty { body["reason"] = CnText.trim(reason) }
        do {
            let j = try await AdAPI.post("/operator/posts", body)
            FTHaptic.success()
            FTToast.show(Self.done[mode == .draft ? "save" : mode.rawValue] ?? "")
            sent = true
            CnNews.tell(.operPost(j.id.str, gone: false))
            return j.id.text
        } catch { CnText.oops(error, "저장하지 못했어요"); return nil }
    }

    /// 상태를 바꿀 때 고치던 내용도 함께 저장된다
    func update(_ action: String) async {
        guard let id, let was = post, let saved, !busy, !uploading else { return }
        if let problem { _ = stop(problem); return }
        if action == "schedule", past { _ = stop("지금보다 뒤 시각을 골라 주세요"); return }
        if action == "publish", was.waiting { guard await FTDialog.ask("지금 게시할까요?", "앱 웨딩숲 피드 맨 위에 바로 올라가요.", ok: "게시하기") else { return } }
        busy = true
        defer { busy = false }
        var body: [String: Any] = ["action": action]
        if !CnText.trim(reason).isEmpty { body["reason"] = CnText.trim(reason) }
        if form.title != saved.title { body["title"] = form.title }
        if form.content != saved.content { body["content"] = form.content }
        if form.groupId != saved.groupId { body["groupId"] = form.groupId }
        if form.profileId != saved.profileId { body["profileId"] = form.profileId }
        if form.images != saved.images { body["imageUrls"] = form.images }
        if action == "schedule" { body["publishAt"] = FTDate.isoString(when) }
        do {
            try await CnOpDesk.patch(id, body)
            let again = action == "publish" && !was.waiting
            if action == "private" { CnUndo.show(Self.done["private"] ?? "") { await self.flip("publish") } }
            else if again, was.status == "private" { CnUndo.show("다시 공개했어요") { await self.flip("private") } }
            else { FTHaptic.success(); FTToast.show(again ? "다시 보이게 했어요" : Self.done[action] ?? "") }
            reason = ""
            CnNews.tell(.operPost(id, gone: false))
            await loadPost()
        } catch { CnText.oops(error, "저장하지 못했어요") }
    }
    /// 되돌리기 — 고치던 글은 건드리지 않고 상태만
    private func flip(_ action: String) async {
        guard let id else { return }
        do {
            try await CnOpDesk.patch(id, ["action": action])
            let draft = form, changed = dirty
            await loadPost()
            if changed { form = draft }
            CnNews.tell(.operPost(id, gone: false))
            FTToast.show("되돌렸어요")
        } catch { CnText.oops(error, "되돌리지 못했어요") }
    }
    /// 지웠으면 true
    func remove() async -> Bool {
        guard let id, !busy, await FTDialog.ask("이 글을 완전히 지울까요?", "댓글과 좋아요까지 사라지고 되돌릴 수 없어요. 잠깐 내리려면 비공개로 바꾸세요.", ok: "완전히 지우기") else { return false }
        busy = true
        defer { busy = false }
        let why = CnText.trim(reason)
        do {
            _ = try await AdAPI.delete(path + (why.isEmpty ? "" : "?reason=\(FTRoutes.escape(why))"))
            FTToast.show("지웠어요")
            CnNews.tell(.operPost(id, gone: true))
            return true
        } catch { CnText.oops(error, "지우지 못했어요"); return false }
    }

    /// 쓰는 대로 보이는 앱 모양
    var look: CnLook {
        CnLook(name: profile?.nickname ?? "운영 프로필", avatar: profile?.avatar, role: "운영팀", bio: profile?.bio, when: post.map { $0.waiting ? "방금" : CnText.stamp($0.createdAt) } ?? "방금",
               group: group?.name, title: CnText.trim(form.title), content: form.content, images: form.images, likes: post?.stats.likes ?? 0, comments: post?.stats.comments ?? 0, views: post?.stats.views ?? 0)
    }
}
