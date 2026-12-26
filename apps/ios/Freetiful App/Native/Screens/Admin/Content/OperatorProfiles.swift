import SwiftUI

/// 운영 콘텐츠 · 운영 프로필 — 회원 계정을 빌리지 않는 운영팀 전용 이름. 줄을 누르면 고치고 앱 모양이 바로 바뀐다
struct CnProfilesPage: View {
    @State private var list = AdList<CnProfile>()
    @State private var use: String
    @State private var query: String
    private let opening: String
    private var all: CnProfiles { .shared }
    /// 맥 — 오른쪽 상세 판에 새 프로필을 연다
    @State private var ask: String?
    private static let about = "운영 프로필은 운영팀만 쓰는 이름이에요. 이 이름으로 쓴 글과 댓글에는 늘 ‘운영팀’ 표시가 붙어요."
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) { _use = State(initialValue: open.or("use", "all")); _query = State(initialValue: open["q"]); opening = open["open"] }

    var body: some View {
        let use = use, query = query, on = all.all.filter(\.isActive).count
        AdListPage("운영 프로필", list: list, key: "\(use)|\(query)",
                   fetch: { page, _ in
                       if page > 1 { return AdPart(rows: [], total: 0) }
                       return try await CnProfiles.shared.part("\(use)|\(query)") { p in (use == "all" || (use == "on") == p.isActive) && (query.isEmpty || "\(p.nickname) \(p.bio ?? "")".contains(query)) }
                   },
                   unit: "개", search: ("이름 · 소개", $query), open: opening,
                   items: [FTBarItem("new", AdLook.desk ? .text("프로필 만들기") : .symbol("plus"), "프로필 만들기", strong: true) { create() }],
                   empty: use != "all" || !query.isEmpty ? "여기에 맞는 프로필이 없어요" : "아직 운영 프로필이 없어요",
                   blank: use != "all" || !query.isEmpty ? (AdLook.desk ? FTEmpty("여기에 맞는 프로필이 없어요", button: "모두 보기") { self.use = "all"; self.query = "" } : nil)
                       : FTEmpty("아직 운영 프로필이 없어요", "이름을 하나 만들면 운영 글을 쓸 수 있어요", button: "프로필 만들기") { create() },
                   cols: AdLook.desk ? ContentCols.profiles(list) : []) {
            AdFilterBar {
                CnResetChip(on: !query.isEmpty) { self.use = "all"; self.query = "" }
                CnChoices(options: [("all", "전체", all.loaded ? all.all.count : nil), ("on", "쓰는 중", all.loaded ? on : nil), ("off", "쉬는 중", all.loaded ? all.all.count - on : nil)], value: $use, help: Self.about)
                CnChipHelp("운영 프로필은 운영팀만 쓰는 이름이에요. 이 이름으로 쓴 글과 댓글에는 늘 ‘운영팀’ 표시가 붙어요. 줄의 스위치를 끄면 이 이름으로 새 글을 쓸 수 없어요. 이미 올린 글은 그대로 보여요.")
            }
        } row: { p in row(p) } detail: { id in detail(id) }
            .dim { !$0.isActive }.panel(ask: $ask)
            .onCnNews { news in
                switch news {
                case .operProfile, .operPost: Task { await list.again() }
                default: break
                }
            }
    }
    private func create() { if AdLook.desk { ask = "new" } else { push() } }
    private func push() { nav.push("/admin/detail/new", seed: AdDetailSeed(view: AnyView(CnProfileDetail(profile: nil, list: list, at: .constant("new"))))) }

    @ViewBuilder private func detail(_ id: String) -> some View {
        if id == "new" { CnProfileDetail(profile: nil, list: list, at: .constant("new")) } else {
            CnRowDetail(id, list: list, title: "운영 프로필", missing: "이 프로필을 찾지 못했어요") { p, at in CnProfileDetail(profile: p, list: list, at: at).id(p.id) }
        }
    }
    private func row(_ p: CnProfile) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CommunityAvatar(src: p.avatar, name: p.nickname, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) { Text(p.nickname).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1); if !p.isActive { AdTag("쉬는 중") } }
                Text(p.bio ?? "소개가 없어요").ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                Text("게시 \(p.count("published").comma) · 예약 \(p.count("scheduled")) · 임시 \(p.count("draft")) · 비공개 \(p.count("private"))").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                Text("마지막 글 \(p.lastPostAt == nil ? "—" : CnText.stamp(p.lastPostAt))").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(p.isActive ? 1 : 0.55)
            CnSwitch(label: "\(p.nickname) 쓰기", on: p.isActive) { on in Task { await list.toggle(p, on) } }
        }
    }
}

extension AdList where Row == CnProfile {
    /// 이 이름으로 새 글을 쓸 수 있나 — 예약해 둔 글이 있으면 끄기 전에 한 번 묻는다
    func toggle(_ p: CnProfile, _ on: Bool, back: Bool = false) async {
        let waiting = p.count("scheduled")
        if !on, !back, waiting > 0 {
            guard await FTDialog.ask("‘\(p.nickname)’ 프로필을 쉬게 할까요?", "새 글을 쓸 수 없게 돼요. 이미 올린 글과 예약한 글 \(waiting)개는 그대로예요.", ok: "쉬게 하기") else { return }
        }
        func set(_ on: Bool) { withAnimation(.easeOut(duration: 0.18)) { patch(p.id) { $0.isActive = on }; CnProfiles.shared.set(p.id, active: on) } }
        set(on)
        do {
            _ = try await AdAPI.patch("/operator/profiles/\(FTRoutes.escape(p.id))", ["isActive": on])
            if back { FTToast.show("되돌렸어요"); await again() }
            else { CnUndo.show(on ? "다시 쓸 수 있게 했어요" : "새 글을 못 쓰게 했어요. 올린 글은 그대로예요") { await self.toggle(p, !on, back: true) } }
        } catch { set(!on); CnText.oops(error, "바꾸지 못했어요") }
    }
}

private struct CnProfileDetail: View {
    /// nil = 새 프로필
    let profile: CnProfile?
    let list: AdList<CnProfile>
    @Binding var at: String
    @State private var name: String
    @State private var avatar: String?
    @State private var bio: String
    @State private var busy = false
    @State private var uploading = false
    /// 새로 만들고 나면 그 프로필을 이어서 보인다
    @State private var made: String?
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav

    init(profile: CnProfile?, list: AdList<CnProfile>, at: Binding<String>) {
        self.profile = profile; self.list = list; _at = at
        _name = State(initialValue: profile?.nickname ?? ""); _avatar = State(initialValue: profile?.avatar); _bio = State(initialValue: profile?.bio ?? "")
    }
    private var now: CnProfile? { profile ?? CnProfiles.shared[made] }
    private var dirty: Bool { name != (now?.nickname ?? "") || avatar != now?.avatar || bio != (now?.bio ?? "") }

    var body: some View {
        CnEditDetail(now == nil ? "새 운영 프로필" : "운영 프로필", items: profile == nil ? [] : CnStep.items(list, $at), dirty: dirty) {
            CnAppBox { CnAppPost(CnLook(name: name.isEmpty ? "운영 프로필 이름" : name, avatar: avatar, role: "운영팀", bio: bio.isEmpty ? nil : bio), blank: true) }
                .daJoin(bottom: 26)
            if AdLook.desk { deskFields.daJoin() } else { VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    CnLabel("사진")
                    HStack(spacing: 10) {
                        Button { if let avatar { FTPhotoViewer.show([avatar]) } } label: { CommunityAvatar(src: avatar, name: name.isEmpty ? "운" : name, size: 56) }
                            .buttonStyle(FTPress()).disabled(avatar == nil).accessibilityLabel("사진 크게 보기")
                        FTPill(title: uploading ? "올리는 중" : avatar == nil ? "사진 올리기" : "사진 바꾸기", height: 38) { Task { await pick() } }.disabled(uploading)
                        if avatar != nil { FTPill(title: "빼기", fg: .ftInk3, bg: .ftFill, height: 38) { withAnimation(.ftSnappy) { avatar = nil } } }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    CnLabel("이름", count: "\(name.count)/16", help: "2~16자예요. 회원이나 사회자처럼 보이는 말, ‘꾸밈말 동물’ 모양은 쓸 수 없어요.")
                    FTField(nil, "예: 웨딩숲 운영팀", text: $name, limit: 16)
                }
                VStack(alignment: .leading, spacing: 8) {
                    CnLabel("소개", count: "\(bio.count)/120", help: "운영 글을 눌러 들어가면 이름 아래에 보여요.")
                    FTTextArea(nil, "예: 결혼 준비에 필요한 정보를 모아 드려요", text: $bio, minLines: 2)
                        .onChange(of: bio) { _, next in if next.count > 120 { bio = String(next.prefix(120)) } }
                }
            } }
            if let p = now { record(p) }
        } foot: {
            if let p = now, p.isActive { FTButton("이 이름으로 글 쓰기", .secondary) { nav.push("/admin/operator/posts/new?profile=\(FTRoutes.escape(p.id))") } }
            FTButton(now == nil ? "만들기" : "저장하기", loading: busy, enabled: dirty && !uploading) { ftHideKeyboard(); Task { await save() } }
        }
    }

    /// 맥 — 사진 · 이름 · 소개
    private var deskFields: some View {
        VStack(alignment: .leading, spacing: 16) {
            DAField("사진") {
                HStack(spacing: 8) {
                    Button { if let avatar { FTPhotoViewer.show([avatar]) } } label: { DAAvatar(avatar, name.isEmpty ? "운" : name, 56) }
                        .buttonStyle(DAPress()).disabled(avatar == nil).accessibilityLabel("사진 크게 보기")
                    DAButton(avatar == nil ? "사진 올리기" : "사진 바꾸기", busy: uploading) { Task { await pick() } }
                    if avatar != nil { DAButton("빼기", .line) { withAnimation(.ftSnappy) { avatar = nil } } }
                }
            }
            DAField("이름", help: "2~16자예요. 회원이나 사회자처럼 보이는 말, ‘꾸밈말 동물’ 모양은 쓸 수 없어요.", count: "\(name.count)/16") { CnLine("예: 웨딩숲 운영팀", $name, limit: 16) }
            DAField("소개", help: "운영 글을 눌러 들어가면 이름 아래에 보여요.", count: "\(bio.count)/120") { CnArea("예: 결혼 준비에 필요한 정보를 모아 드려요", $bio, lines: 2, limit: 120) }
        }
    }
    private func record(_ p: CnProfile) -> some View {
        AdSec("기록", help: "이름과 사진을 바꿔도 이미 올라간 글 · 댓글은 그때 이름으로 남아요. 임시저장 · 예약 글은 새 이름으로 올라가요.") {
            if AdLook.desk { DASwitchRow("새 글을 쓸 수 있어요", on: p.isActive) { on in Task { await list.toggle(p, on) } } }
            else { HStack { Text("새 글을 쓸 수 있어요").ft(16, .semibold, .ftInk2); Spacer(); CnSwitch(label: "\(p.nickname) 쓰기", on: p.isActive) { on in Task { await list.toggle(p, on) } } } }
            AdInfo([.init("게시한 글", "\(p.count("published").comma)개"), .init("예약 · 임시", "\(p.count("scheduled").comma) · \(p.count("draft").comma)"), .init("비공개", p.count("private") > 0 ? "\(p.count("private").comma)개" : nil),
                    .init("마지막 글", CnText.stamp(p.lastPostAt)), .init("만든 날", CnText.stamp(p.createdAt))])
            CnSmall("쓴 글 보기") { nav.push("/admin/operator?profile=\(FTRoutes.escape(p.id))") }
        }
    }
    private func pick() async {
        guard let photo = await FTPhotos.pick().first else { return }
        uploading = true
        defer { uploading = false }
        do { let url = try await CnUpload.send(photo); withAnimation(.ftSnappy) { avatar = url } } catch { CnText.oops(error, "사진을 올리지 못했어요") }
    }
    private func save() async {
        guard !busy, !uploading, dirty else { return }
        let clean = CnText.trim(name)
        guard clean.count >= 2 else { FTHaptic.warn(); FTToast.show("이름을 2자 이상 써 주세요", error: true); return }
        busy = true
        defer { busy = false }
        let body: [String: Any] = ["nickname": clean, "avatarUrl": avatar ?? NSNull(), "bio": CnText.trim(bio)]
        let old = now
        do {
            let j: J
            if let old { j = try await AdAPI.patch("/operator/profiles/\(FTRoutes.escape(old.id))", body) } else { j = try await AdAPI.post("/operator/profiles", body) }
            try? await CnProfiles.shared.load()
            if old == nil { made = j.id.text }
            name = clean; bio = CnText.trim(bio)
            FTHaptic.success()
            FTToast.show(old == nil ? "운영 프로필을 만들었어요" : "저장했어요")
            CnNews.tell(.operProfile)
            // 맥 — 목록이 새로 온 뒤 그 줄을 고른 것으로
            if AdLook.desk, old == nil, let made { await list.again(); pane?.mark(made) }
        } catch { CnText.oops(error, old == nil ? "만들지 못했어요" : "저장하지 못했어요") }
    }
}
