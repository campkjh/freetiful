import Observation
import SwiftUI

/// 쓰는 중인 글 하나 — 피드 위 글쓰기 칸과 글쓰기 화면이 같은 초안을 쓴다. 앱을 껐다 켜도 남는다(계정마다)
@MainActor
@Observable
final class CommunityDraft {
    static let shared = CommunityDraft(saves: true)
    static let maxPhotos = 5, maxTags = 5, maxQuiz = 5

    struct Photo: Identifiable, Equatable {
        enum State: Equatable { case uploading, done, failed }
        let id = UUID()
        var image: UIImage?
        var data: Data?
        var url: String?
        var state: State
    }
    struct Quiz: Identifiable, Equatable {
        let id = UUID()
        var text = ""
        var answer = true
    }
    struct Line: Identifiable, Equatable {
        let id = UUID()
        var text = ""
    }
    /// 분야를 누가 정했나 — 보던 분야 · 직접 고른 것은 AI 가 안 바꾼다
    enum Source: String { case none, context, manual, ai }

    var content = "" { didSet { if content != oldValue { save() } } }
    var photos: [Photo] = [] { didSet { save() } }
    private(set) var groupId = ""
    private(set) var source = Source.none
    private(set) var tags: [CommunityTag] = []
    var pollOn = false { didSet { save() } }
    var poll: [Line] = [Line(), Line()] { didSet { save() } }
    var quizOn = false { didSet { save() } }
    var quiz: [Quiz] = [Quiz()] { didSet { save() } }
    /// 오늘 더 올릴 수 있는 퀴즈 글 수(켤 때 서버에 묻는다)
    private(set) var quizLeft: Int?
    var blinded = false { didSet { save() } }
    var message = ""
    private(set) var analyzing = false
    private(set) var posting = false
    /// 마지막으로 AI 가 읽은 글 — 같은 글이면 다시 묻지 않는다
    private(set) var analyzed = ""

    @ObservationIgnored private var dismissed: Set<String> = []
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private let saves: Bool
    @ObservationIgnored private var restoring = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    private static let key = "community.draft.v1"

    init(saves: Bool = false, text: String = "") {
        self.saves = saves
        content = text
        guard saves else { return }
        restore()
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restore() }
        }
    }

    var trimmed: String { CommunityText.trim(content) }
    var firstLine: String { trimmed.components(separatedBy: "\n").first ?? "" }
    var uploading: Bool { photos.contains { $0.state == .uploading } }
    var isEmpty: Bool { trimmed.isEmpty && photos.isEmpty && !pollOn && !quizOn }
    var sub: CommunityGroup? { CommunityStore.shared.group(groupId).flatMap { $0.children.isEmpty ? $0 : nil } }
    var major: CommunityGroup? { CommunityStore.shared.major(of: groupId) }
    var canPost: Bool { !trimmed.isEmpty && !posting && !uploading }

    // MARK: 분야 · 태그

    private var locked: String { source == .manual || source == .context ? groupId : "" }
    /// AI 에게 물을 때가 됐는지 가르는 값(글 · 고른 분야가 같으면 그대로)
    var suggestKey: String { trimmed.count < 8 ? "" : "\(locked)|\(trimmed)" }

    func adopt(context id: String) {
        guard groupId.isEmpty, let g = CommunityStore.shared.group(id), g.children.isEmpty else { return }
        groupId = id; source = .context
    }
    /// 직접 고르기 — 태그 후보가 달라지니 비우고 다시 추천받는다
    func choose(group id: String) {
        guard id != groupId || source != .manual else { return }
        groupId = id; source = .manual; tags = []; analyzed = ""; message = ""
        save()
    }
    func toggle(tag: CommunityTag) {
        if tags.contains(tag) { remove(tag: tag) }
        else if tags.count < Self.maxTags { tags.append(tag); dismissed.remove(tag.id); save() }
    }
    func remove(tag: CommunityTag) {
        tags.removeAll { $0 == tag }
        dismissed.insert(tag.id)
        save()
    }

    /// 0.9초 멈추면 한 번 — 화면이 suggestKey 가 바뀔 때마다 부른다
    func suggestSoon() async {
        guard !suggestKey.isEmpty, analyzed != suggestKey else { return }
        do { try await Task.sleep(for: .seconds(0.9)) } catch { return }
        _ = await suggest()
    }
    private func suggest() async -> Bool {
        turn += 1
        let mine = turn, lock = locked, text = trimmed
        analyzing = true
        defer { if mine == turn { analyzing = false } }
        var body: [String: Any] = ["content": text]
        if !lock.isEmpty { body["groupId"] = lock }
        guard let j = try? await FTAPI.post("/community/suggest", body), mine == turn else { return false }
        analyzed = "\(lock)|\(text)"
        withAnimation(.ftSpring) {
            if lock.isEmpty, let g = j.groupId.text { groupId = g; source = .ai }
            tags = j.tags.arr.map(CommunityTag.init).filter { !dismissed.contains($0.id) }
        }
        save()
        return true
    }

    // MARK: 투표 · OX 퀴즈(둘 중 하나만)

    /// 투표 · 퀴즈 글은 주제가 따로 없어 '자유'로 둔다(다시 바꿀 수 있다)
    func togglePoll(free: Bool) {
        pollOn.toggle(); quizOn = false; message = ""
        if pollOn, free { chooseFree() }
    }
    func toggleQuiz() {
        pollOn = false; message = ""
        quizOn.toggle()
        guard quizOn else { return }
        chooseFree()
        Task {
            guard let j = try? await FTAPI.get("/community/quiz-quota", fresh: true), j.remaining.exists else { return }
            quizLeft = j.remaining.int
            if j.remaining.int <= 0 { withAnimation(.ftSpring) { quizOn = false; message = "OX 퀴즈는 하루에 \(max(1, j.maxPerDay.int))개까지 올릴 수 있어요. 내일 다시 올려주세요." } }
        }
    }
    private func chooseFree() { if let free = CommunityStore.shared.groups.flatMap(\.children).first(where: { $0.slug == "free" }) { choose(group: free.id) } }

    // MARK: 사진

    func addPhotos() async {
        let room = Self.maxPhotos - photos.count
        guard room > 0 else { FTToast.show("사진은 최대 \(Self.maxPhotos)장까지 올릴 수 있어요"); return }
        let picked = await FTPhotos.choose(limit: room)
        guard !picked.isEmpty else { return }
        message = ""
        let next = picked.map { Photo(image: $0.image, data: $0.data, url: nil, state: .uploading) }
        withAnimation(.ftSpring) { photos += next }
        await withTaskGroup(of: Void.self) { all in for p in next { all.addTask { await self.upload(p.id) } } }
    }
    func upload(_ id: UUID) async {
        guard let i = photos.firstIndex(where: { $0.id == id }), let data = photos[i].data else { return }
        photos[i].state = .uploading
        let done = try? await FTAPI.upload("/community/uploads", file: data, name: "photo.jpg", mime: "image/jpeg").url.text
        guard let at = photos.firstIndex(where: { $0.id == id }) else { return }
        if let done { photos[at].url = done; photos[at].state = .done; photos[at].data = nil }
        else { photos[at].state = .failed; message = "사진을 올리지 못했어요. 사진을 눌러 다시 올려 주세요" }
    }
    func remove(photo id: UUID) { withAnimation(.ftSpring) { photos.removeAll { $0.id == id } } }
    func move(photo id: UUID, to target: UUID) {
        guard id != target, let from = photos.firstIndex(where: { $0.id == id }), let to = photos.firstIndex(where: { $0.id == target }) else { return }
        withAnimation(.ftSnappy) { photos.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to) }
        FTHaptic.select()
    }

    // MARK: 올리기

    /// 올린 글 번호. 모자란 것이 있으면 message 에 적고 nil
    func post() async -> String? {
        guard canPost else { return nil }
        if photos.contains(where: { $0.state == .failed }) { return fail("올리지 못한 사진이 있어요. 다시 올리거나 빼 주세요") }
        posting = true
        message = ""
        defer { posting = false }
        // 추천이 아직 안 왔으면 한 번 기다린다(짧은 글도 분야는 필요)
        if groupId.isEmpty { _ = await suggest() }
        guard !groupId.isEmpty else { return fail("카테고리를 골라주세요") }
        let options = poll.map { CommunityText.trim($0.text) }.filter { !$0.isEmpty }
        if pollOn, options.count < 2 { return fail("투표 항목을 2개 이상 입력해주세요") }
        let items = quiz.filter { !CommunityText.trim($0.text).isEmpty }
        if quizOn, items.isEmpty { return fail("OX 퀴즈 문제를 1개 이상 입력해주세요.") }
        var body: [String: Any] = [
            "groupId": groupId, "title": Self.title(trimmed), "content": trimmed, "tagIds": tags.prefix(Self.maxTags).map(\.id),
            "imageUrls": photos.compactMap(\.url), "type": quizOn ? "quiz" : pollOn ? "poll" : "normal", "isBlinded": blinded && !photos.isEmpty,
            "pollOptions": pollOn ? Array(options.prefix(4)) : [], "quizItems": quizOn ? items.map { ["text": CommunityText.trim($0.text), "answer": $0.answer] as [String: Any] } : [],
        ]
        body.merge(CommunityMe.shared.persona) { $1 }
        do {
            let j = try await FTAPI.post("/community/posts", body)
            FTHaptic.success()
            return j.id.str
        } catch {
            guard let text = error.ftMessage else { return nil }
            FTHaptic.error()
            if (error as? FTAPI.Failure)?.status == 401 { FTNav.shared.presentLogin(); return fail("로그인하면 글을 올릴 수 있어요") }
            return fail(text)
        }
    }
    private func fail(_ text: String) -> String? { withAnimation(.ftSnappy) { message = text }; return nil }

    /// 제목 칸은 없다 — 본문 첫 줄(40자)이 곧 제목
    static func title(_ content: String) -> String {
        let line = content.components(separatedBy: "\n").map(CommunityText.trim).first { !$0.isEmpty } ?? ""
        return line.isEmpty ? "새 글" : String(line.prefix(40))
    }

    // MARK: 기억하기

    func clear() {
        restoring = true
        content = ""; photos = []; groupId = ""; source = .none; tags = []; pollOn = false; poll = [Line(), Line()]
        quizOn = false; quiz = [Quiz()]; blinded = false; message = ""; analyzed = ""; dismissed = []; turn += 1; analyzing = false
        restoring = false
        saving?.cancel()
        if saves { FTCache.shared.remove(Self.key, user: true) }
    }
    private func save() {
        guard saves, !restoring else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.4))
            guard let self, !Task.isCancelled else { return }
            if isEmpty { FTCache.shared.remove(Self.key, user: true); return }
            FTCache.shared.write(Self.key, J([
                "content": content, "photos": photos.compactMap(\.url), "groupId": groupId, "source": source.rawValue,
                "tags": tags.map { ["id": $0.id, "name": $0.name] }, "poll": pollOn ? poll.map(\.text) : [], "blinded": blinded,
                "quiz": quizOn ? quiz.map { ["text": $0.text, "answer": $0.answer] as [String: Any] } : [],
            ] as [String: Any]), user: true)
        }
    }
    private func restore() {
        saving?.cancel()
        restoring = true
        defer { restoring = false }
        let j = FTSession.shared.isLoggedIn ? FTCache.shared.read(Self.key, user: true)?.j ?? .null : .null
        // 로그인하려고 나갔다 온 글은 지우지 않는다
        guard j.exists || (content.isEmpty && photos.isEmpty) else { return }
        content = j.content.str
        photos = j.photos.strings.map { Photo(url: $0, state: .done) }
        groupId = j.groupId.str
        source = Source(rawValue: j.source.str) ?? .none
        tags = j.tags.arr.map(CommunityTag.init)
        let lines = j.poll.strings
        pollOn = !lines.isEmpty
        poll = lines.count >= 2 ? lines.map { Line(text: $0) } : [Line(), Line()]
        let items = j.quiz.arr.map { Quiz(text: $0["text"].str, answer: $0.answer.bool) }
        quizOn = !items.isEmpty
        quiz = items.isEmpty ? [Quiz()] : items
        blinded = j.blinded.bool
    }
}
