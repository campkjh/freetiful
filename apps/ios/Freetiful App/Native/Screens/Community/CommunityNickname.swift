import Observation
import SwiftUI

/// 웨딩숲에 보일 이름 — 웹 lib/community/nickname.ts · 서버 community-nickname.ts 와 글자 하나까지 같은 계산.
/// 일반 회원은 회원 번호로 정해지는 '꾸밈말 동물'(동물 친구 사진이면 그 동물), 직접 올린 사진이 있으면 실명 · 사회자 등은 원래 이름
enum CommunityNickname {
    static let animals = ["사막여우", "레서판다", "수달", "카피바라", "고슴도치", "라쿤", "코알라", "북극곰", "판다", "호랑이",
                          "사자", "토끼", "다람쥐", "양", "사슴", "펭귄", "오리", "햄스터", "나무늘보", "물범"]
    private static let extra = ["오소리", "강아지", "고양이", "알파카", "부엉이", "돌고래", "해달", "미어캣", "너구리", "기린", "코끼리", "청설모"]
    private static let modifiers = [
        "사랑받는", "행복회로", "설레는", "반짝이는", "꿈꾸는", "포근한", "씩씩한", "느긋한",
        "다정한", "상큼한", "든든한", "말랑한", "보송한", "용감한", "수줍은", "당당한",
        "해맑은", "달달한", "산뜻한", "빛나는", "노래하는", "춤추는", "웃음많은", "눈치빠른",
        "부지런한", "낭만적인", "기분좋은", "센스있는", "야무진", "꼼꼼한", "따뜻한", "사려깊은",
        "잠꾸러기", "여행하는", "산책하는", "편지쓰는", "반지낀", "청첩장쓰는", "설렘가득", "두근두근",
        "콩닥콩닥", "몽글몽글", "알콩달콩", "싱글벙글", "방긋웃는", "복받은", "운좋은", "행운의",
        "봄날의", "햇살같은", "별빛같은", "솜사탕", "꿀떨어지는", "칼퇴하는", "계획왕", "커플링낀",
        "허니문가는", "집들이하는", "축하받는", "손잡은", "미소천사", "긍정왕", "명랑한", "상냥한",
    ]
    /// 운영진 에디터 계정 — 회원 글처럼 보이지 않게 이름 그대로
    private static let staff: Set<String> = [
        "939313a1-1b41-4f2a-b3c0-f9c189616daa", "fe30b69f-5396-4fa6-b466-6e0cdca3431a",
        "03d9933c-454f-4913-9493-d75dff85e8e7", "b30daa89-aad7-488a-acdf-3e2ddc47e7fa",
    ]

    static func hash(_ text: String, _ seed: UInt32) -> Int {
        var h: UInt32 = 0x811C9DC5 ^ seed
        for unit in text.utf16 { h ^= UInt32(unit); h = h &* 0x01000193 }
        return Int(h)
    }
    /// 동물 친구 사진 주소의 번호(0~19), 아니면 nil
    static func animalIndex(_ url: String?) -> Int? {
        guard let url, let m = url.firstMatch(of: #//images/avatars/animal-(\d{2})\.webp/#), let n = Int(m.1), (1...animals.count).contains(n) else { return nil }
        return n - 1
    }
    static func animalSrc(_ index: Int) -> String { String(format: "/images/avatars/animal-%02d.webp", index + 1) }

    /// 카톡 · 직접 올린 진짜 사진인가(가입 때 받은 동물 친구 · 기본 그림이 아님)
    static func hasRealPhoto(_ url: String?) -> Bool {
        let u = CommunityText.trim(url ?? "")
        guard !u.isEmpty else { return false }
        return u.lowercased().firstMatch(of: #//images/avatars/animal-\d{2}\.webp|default-profile/#) == nil
    }

    static func name(id: String, role: String, name raw: String, image: String?) -> String {
        let name = CommunityText.trim(raw)
        if id.isEmpty || (!role.isEmpty && role != "general" && role != "planner") || staff.contains(id) { return name.isEmpty ? "회원" : name }
        if !name.isEmpty, hasRealPhoto(image) { return name }
        let pool = animals + extra
        let animal = animalIndex(image).map { animals[$0] } ?? pool[hash(id, 1) % pool.count]
        return "\(modifiers[hash(id, 0) % modifiers.count]) \(animal)"
    }
    static func name(_ user: FTUser) -> String { name(id: user.id, role: user.role, name: user.name, image: user.image) }
}

/// 내 웨딩숲 프로필(/community/me/nickname) — 글쓰기 칸 · 댓글 칸이 같이 본다. 닉네임을 정할 수 있는지는 서버가 정한다
@MainActor
@Observable
final class CommunityMe {
    static let shared = CommunityMe()

    struct Editor: Identifiable, Hashable {
        let id: String
        let name: String
        let avatar: String?
    }
    struct Profile: Equatable {
        let nickname: String
        let custom: String?
        let avatar: String?
        let customAvatar: String?
        let canSet: Bool
        let editors: [Editor]
        init(_ j: J) {
            nickname = j.nickname.str; custom = j.custom.text; avatar = j.avatar.text; customAvatar = j.customAvatar.text; canSet = j.canSetNickname.bool
            editors = j.editors.arr.map { Editor(id: $0.id.str, name: $0.name.str, avatar: $0.avatar.text) }
        }
    }
    struct Suggestion: Identifiable, Hashable {
        let id: String
        let avatar: String
    }

    private(set) var profile: Profile?
    @ObservationIgnored private var owner: String?
    /// 글 · 댓글을 올릴 운영진 이름(없으면 내 프로필). 고른 계정에 묶어 둔다 — 계정을 바꾸면 따라가지 않게
    private var pickedEditor: (user: String, id: String)?

    var editor: Editor? {
        guard let pickedEditor, pickedEditor.user == FTSession.shared.user?.id else { return nil }
        return profile?.editors.first { $0.id == pickedEditor.id }
    }
    func pick(_ editor: Editor?) {
        guard let me = FTSession.shared.user?.id else { return }
        pickedEditor = editor.map { (me, $0.id) }
    }
    /// 저장할 때 붙일 값
    var persona: [String: Any] { editor.map { ["asEditorId": $0.id] } ?? [:] }

    /// 내 웨딩숲 이름 · 사진(좋아요에 보이는 나)
    var myName: String {
        guard let user = FTSession.shared.user else { return "나" }
        return (owner == user.id ? profile?.nickname : nil) ?? CommunityNickname.name(user)
    }
    var myAvatar: String? {
        guard let user = FTSession.shared.user else { return nil }
        return (owner == user.id ? profile?.avatar : nil) ?? user.image
    }
    /// 글 · 댓글에 올라갈 이름 · 사진(운영진 이름을 골랐으면 그것)
    var name: String { editor?.name ?? myName }
    var avatar: String? { editor == nil ? myAvatar : editor?.avatar }
    var canSet: Bool { profile?.canSet == true && owner == FTSession.shared.user?.id }

    func load(force: Bool = false) async {
        guard let me = FTSession.shared.user?.id else { profile = nil; owner = nil; return }
        if owner != me { profile = nil }
        guard force || profile == nil else { return }
        guard let j = try? await FTAPI.get("/community/me/nickname"), FTSession.shared.user?.id == me else { return }
        owner = me
        profile = Profile(j)
    }
    /// photo: 동물 친구 주소 · nil = 원래 사진으로
    func save(nickname: String, photo: String?) async throws {
        profile = Profile(try await FTAPI.put("/community/me/nickname", ["nickname": nickname, "avatarUrl": photo ?? NSNull()] as [String: Any]))
    }
    func rename(_ editor: Editor, name: String, photo: String?) async throws {
        var body: [String: Any] = ["name": name]
        if let photo { body["avatarUrl"] = photo }
        profile = Profile(try await FTAPI.put("/community/editors/\(editor.id)", body))
    }
    func suggest() async throws -> [Suggestion] {
        try await FTAPI.post("/community/me/nickname/suggest").items.arr.map { Suggestion(id: $0.nickname.str, avatar: $0.avatarUrl.str) }
    }
}
