import SwiftUI

// 운영 콘텐츠 공용 — 운영 프로필 · 운영 글 · 반응 수치 · 변경 이력.
// 운영 글은 늘 운영 프로필(전용 계정)로 올라가고 앱에선 '운영팀' 표시가 붙는다. 테스트 수치는 개발 · 스테이징 서버에만 있다

struct CnStats: Equatable {
    let likes: Int
    let kinds: [(name: String, count: Int)]
    let comments: Int
    let replies: Int
    var views: Int
    private static let names = ["heart": "좋아요", "laugh": "웃겨요", "smile": "훈훈해요", "sad": "슬퍼요", "devil": "화나요", "skull": "헉"]
    init(_ j: J) {
        likes = j.likes.int; comments = j.comments.int; replies = j.replies.int; views = j.views.int
        kinds = j.likesByType.dict.map { (name: Self.names[$0.key] ?? $0.key, count: $0.value.int) }.filter { $0.count > 0 }.sorted { ($1.count, $0.name) < ($0.count, $1.name) }
    }
    static func == (a: CnStats, b: CnStats) -> Bool { a.likes == b.likes && a.comments == b.comments && a.views == b.views && a.replies == b.replies }
    var likeText: String { likes.comma + (kinds.count > 1 ? " (" + kinds.map { "\($0.name) \($0.count)" }.joined(separator: " · ") + ")" : "") }
    var commentText: String { comments.comma + (replies > 0 ? " (답글 \(replies.comma))" : "") }
}
/// 테스트로 더해 둔 숫자
struct CnTest: Equatable {
    let likes: Int
    let views: Int
    init?(_ j: J) { guard j.isObject else { return nil }; likes = j.likes.int; views = j.views.int }
    var text: String { "좋아요 +\(likes.comma) · 조회 +\(views.comma)" }
}

enum CnStatus {
    static let names = ["published": "게시됨", "draft": "임시저장", "scheduled": "예약", "private": "비공개"]
    private static let tones: [String: AdTone] = ["published": .green, "draft": .gray, "scheduled": .blue, "private": .orange]
    /// 커뮤니티 관리에서 숨긴 글은 따로 부른다
    static func tag(_ status: String, _ active: Bool) -> AdTag {
        status == "published" && !active ? AdTag("관리자가 숨김", .orange) : AdTag(names[status] ?? status, tones[status] ?? .gray)
    }
}

struct CnOpPost: Identifiable {
    let id: String
    var title: String
    var excerpt: String
    var status: String
    var isActive: Bool
    var publishAt: Date?
    var createdAt: Date?
    var updatedAt: Date?
    let group: String?
    let profileId: String?
    let profile: String?
    let avatar: String?
    let image: String?
    let imageCount: Int
    let stats: CnStats
    let test: CnTest?
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; title = j.title.str; excerpt = j.excerpt.str; status = j.status.str; isActive = j.isActive.bool
        publishAt = j.publishAt.date; createdAt = j.createdAt.date; updatedAt = j.updatedAt.date; group = j.group.name.text
        profileId = j.profile.id.text; profile = j.profile.nickname.text; avatar = j.profile.avatarUrl.text
        image = j.image.text; imageCount = j.imageCount.int; stats = CnStats(j.stats); test = CnTest(j.test)
    }
    var live: Bool { status == "published" && isActive }
    /// 한 번이라도 앱에 보인 글
    var shown: Bool { status == "published" || status == "private" }
    /// 아직 안 올라간 글
    var waiting: Bool { status == "draft" || status == "scheduled" }
    var when: String { status == "scheduled" ? "\(CnText.stamp(publishAt))에 올라가요" : status == "draft" ? "\(CnText.stamp(updatedAt)) 저장" : CnText.stamp(createdAt) }
    var tag: AdTag { CnStatus.tag(status, isActive) }
}

struct CnProfile: Identifiable {
    let id: String
    let nickname: String
    let avatar: String?
    let bio: String?
    var isActive: Bool
    let createdAt: Date?
    let posts: [String: Int]
    let lastPostAt: Date?
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; nickname = j.nickname.str; avatar = j.avatarUrl.text; bio = j.bio.text; isActive = j.isActive.bool; createdAt = j.createdAt.date
        posts = j.posts.dict.mapValues(\.int); lastPostAt = j.lastPostAt.date
    }
    func count(_ status: String) -> Int { posts[status] ?? 0 }
    var label: String { nickname + (isActive ? "" : " (쉬는 중)") }
}

/// 운영 프로필 전부 — 몇 개 안 되어 한 번에 받고 화면에서 거른다. 글 쓰기 · 글 목록의 고르기도 이것을 본다
@MainActor @Observable
final class CnProfiles {
    static let shared = CnProfiles()
    private(set) var all: [CnProfile] = []
    private(set) var loaded = false
    @ObservationIgnored private var view: String?
    subscript(_ id: String?) -> CnProfile? { all.first { $0.id == id } }

    func load() async throws {
        let j = try await AdAPI.get("/operator/profiles")
        withAnimation(.easeOut(duration: 0.18)) { all = j.rows.compactMap(CnProfile.init); loaded = true }
    }
    /// 거르기만 바뀌면 받아 둔 것에서, 같은 거르기로 다시 부르면(당겨서 새로고침 · 고친 뒤) 새로 받는다
    func part(_ view: String, _ keep: (CnProfile) -> Bool) async throws -> AdPart<CnProfile> {
        if !loaded || self.view == nil || self.view == view { try await load() }
        self.view = view
        let rows = all.filter(keep)
        return AdPart(rows: rows, total: rows.count)
    }
    func set(_ id: String, active: Bool) { if let i = all.firstIndex(where: { $0.id == id }) { all[i].isActive = active } }
}

/// 서버 환경 — 테스트 수치를 보여 줄지
@MainActor @Observable
final class CnEnv {
    static let shared = CnEnv()
    private(set) var app = "production"
    private(set) var test = false
    var name: String { ["production": "운영", "staging": "스테이징", "development": "개발"][app] ?? app }
    func load() async {
        let j = try? await AdAPI.get("/operator/env")
        app = j?.appEnv.text ?? "production"; test = j?.testMetricsEnabled.bool ?? false
    }
}

enum CnUpload {
    /// 고른 사진 한 장 올리기 — 서버 주소
    static func send(_ photo: FTPicked) async throws -> String {
        let j = try await FTAPI.upload("/admin/editor-images", file: photo.data, name: photo.name, mime: photo.mime, direct: true)
        guard let url = j.url.text else { throw FTAPI.Failure(status: 0, message: "서버가 사진 주소를 주지 않았어요", body: j) }
        return url
    }
}

/// 고르는 칸 — 입력칸과 같은 모양, 누르면 시스템 메뉴
struct CnPickField<Options: View>: View {
    let label: String
    let placeholder: String
    let text: String?
    var help: String?
    var enabled = true
    @ViewBuilder let options: Options
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CnLabel(label, help: help)
            Menu { options } label: {
                HStack(spacing: 8) {
                    Text(text ?? placeholder).ft(17, .regular, text == nil ? .ftMute : .ftInk).lineLimit(1)
                    Spacer(minLength: 4)
                    if enabled { Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftHint) }
                }
                .padding(.horizontal, 16).frame(height: 52)
                .background(enabled ? Color.white : .ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!enabled).accessibilityLabel(label).accessibilityValue(text ?? placeholder)
        }
    }
}
