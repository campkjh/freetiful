import SwiftUI

/// 바뀐 기록 한 줄(GET /admin/audit-logs)
struct CnAudit: Identifiable {
    struct Change: Identifiable {
        let id: String
        let name: String
        let before: J
        let after: J
        /// 앞뒤에 다 있는 칸 · 그중 값이 달라진 칸
        let both: Bool
        let moved: Bool
        /// 한쪽에만 있으면 있는 쪽
        let only: J
    }
    let id: String
    let adminName: String?
    let adminEmail: String?
    let adminId: String
    let action: String
    let targetType: String?
    let targetId: String?
    let before: J
    let after: J
    let reason: String?
    let createdAt: Date?
    /// 앞뒤가 정말 달라진 칸이 먼저
    let changes: [Change]
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; adminName = j.adminName.text; adminEmail = j.adminEmail.text; adminId = j.adminId.str; action = j.action.str
        targetType = j.targetType.text; targetId = j.targetId.text; before = j.before; after = j.after; reason = j.reason.text; createdAt = j.createdAt.date
        let b = j.before.raw as? [String: Any] ?? [:], a = j.after.raw as? [String: Any] ?? [:]
        let order = Dictionary(uniqueKeysWithValues: Self.fields.enumerated().map { ($0.element.0, $0.offset) })
        changes = Set(b.keys).union(a.keys).subtracting(["source"]).map { key in
            let both = b[key] != nil && a[key] != nil
            return Change(id: key, name: Self.field(key), before: J(b[key]), after: J(a[key]), both: both, moved: both && Self.same(b[key]) != Self.same(a[key]), only: J(a[key] ?? b[key]))
        }.sorted { ($0.moved ? 0 : 1, order[$0.id] ?? 99, $0.id) < ($1.moved ? 0 : 1, order[$1.id] ?? 99, $1.id) }
    }
    private static func same(_ v: Any?) -> Data? { v.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed, .sortedKeys]) } }

    var who: String { adminName ?? adminEmail ?? (adminId == "admin-key" ? "관리자 키" : adminId) }
    var title: String { Self.actions[action] ?? "그 밖의 변경" }
    var summary: String {
        guard let c = changes.first else { return "" }
        return "\(c.name) " + (c.both ? "\(Self.show(c.id, c.before)) → \(Self.show(c.id, c.after))" : Self.show(c.id, c.only))
    }
    var target: String? { targetType.map { ["operator_profile": "운영 프로필", "community_post": "글", "community_comment": "댓글", "community_test_metric": "글", "user": "회원", "pro": "사회자", "pro_profile": "사회자"][$0] ?? $0 } }
    /// 바뀐 것을 볼 수 있는 화면
    var link: String? {
        guard let targetId, !action.hasSuffix("_delete"), !action.hasSuffix(".delete") else { return nil }
        let id = FTRoutes.escape(targetId)
        if action.hasPrefix("operator_post.") { return "/admin/operator/posts/\(id)" }
        if targetType == "operator_profile" { return "/admin/operator/profiles?open=\(id)" }
        if targetType == "community_post" || targetType == "community_test_metric" { return "/admin/community?open=\(id)" }
        if targetType == "community_comment", let post = before.postId.text { return "/admin/community?open=\(FTRoutes.escape(post))" }
        if targetType == "user" { return "/admin/users?open=\(id)" }
        return action.hasPrefix("pro.") ? "/admin/pros?open=\(id)" : nil
    }

    /// 값 한 줄로
    static func show(_ key: String, _ v: J, long: Bool = false) -> String {
        guard let raw = v.raw, v.s != "" else { return "없음" }
        if key == "status", raw is String { return CnStatus.names[v.str] ?? v.str }
        if key == "quickMatchGender", raw is String { return ["male": "남", "female": "여"][v.str] ?? v.str }
        if let n = raw as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() ? (n.boolValue ? "켜짐" : "꺼짐") : v.i.map(\.comma) ?? v.str }
        if key.hasSuffix("At"), raw is String, let d = v.date { return CnText.stamp(d) }
        if v.isArray { return key == "imageUrls" ? "사진 \(v.arr.count)장" : v.arr.map(\.str).joined(separator: ", ") }
        if v.isObject { return v.dict.sorted { $0.key < $1.key }.map { "\(field($0.key)) \(show($0.key, $0.value))" }.joined(separator: " · ") }
        return !long && v.str.count > 60 ? "\(v.str.prefix(60))…" : v.str
    }
    static func field(_ key: String) -> String { fields.first { $0.0 == key }?.1 ?? key }

    private static let fields: [(String, String)] = [
        ("nickname", "이름"), ("avatarUrl", "사진"), ("bio", "소개"), ("isActive", "노출/사용"), ("title", "제목"), ("content", "본문"), ("groupId", "카테고리"), ("imageUrls", "사진"),
        ("status", "상태"), ("publishAt", "예약 시각"), ("profileId", "운영 프로필"), ("views", "조회수"), ("hidden", "숨김"), ("hiddenAt", "숨긴 때"), ("likes", "좋아요"),
        ("publishedAt", "게시 시각"), ("createdAt", "게시 시각"), ("reason", "신고 사유"), ("reportId", "신고"), ("hidTarget", "대상 숨김"), ("closedReports", "함께 닫은 신고"), ("deleted", "지운 개수"),
        ("userId", "계정"), ("stats", "반응"), ("custom", "직접 정한 닉네임"), ("quickMatchDesignated", "프라임 사회자"), ("quickMatchGender", "첫 화면 묶음"),
    ]
    private static let actions = [
        "operator_profile.create": "운영 프로필 생성", "operator_profile.update": "운영 프로필 수정", "operator_profile.activate": "운영 프로필 다시 사용", "operator_profile.deactivate": "운영 프로필 쉬기",
        "operator_post.create": "운영 글 임시저장", "operator_post.update": "운영 글 수정", "operator_post.publish": "운영 글 게시", "operator_post.schedule": "운영 글 예약",
        "operator_post.unschedule": "운영 글 예약 취소", "operator_post.visibility": "운영 글 공개/비공개", "operator_post.delete": "운영 글 삭제",
        "metric.view_correction": "조회수 보정", "test_metric.set": "테스트 수치 설정", "test_metric.reset": "테스트 수치 초기화", "test_metric.reset_all": "테스트 수치 전체 초기화",
        "community.post_visibility": "커뮤니티 글 숨김/보이기", "community.post_delete": "커뮤니티 글 삭제", "community.comment_visibility": "커뮤니티 댓글 숨김/보이기", "community.report_resolve": "커뮤니티 신고 처리",
        "community.nickname_change": "웨딩숲 닉네임 변경", "community.nickname_reset": "웨딩숲 닉네임 원래대로", "pro.quick_match": "프라임 사회자 변경",
        "game.wedding_run.score_hide": "웨딩런 판 숨김", "game.wedding_run.score_unhide": "웨딩런 판 순위 반영", "game.wedding_run.player_update": "웨딩런 플레이어 변경",
    ]
}

/// 운영 콘텐츠 · 변경 이력 — 누가 · 무엇을 · 어떻게 · 왜 바꿨는지
struct CnHistoryPage: View {
    @State private var list = AdList<CnAudit>()
    @State private var group: String
    @State private var query: String
    private let opening: String

    init(_ open: AdOpen) { _group = State(initialValue: open["group"]); _query = State(initialValue: open["q"]); opening = open["open"] }

    var body: some View {
        let q: AdAPI.Query = ["group": group.isEmpty ? nil : group, "q": query.isEmpty ? nil : query], filtered = !group.isEmpty || !query.isEmpty
        AdListPage("변경 이력", list: list, key: "\(group)|\(query)",
                   fetch: { page, limit in try await AdAPI.page("/audit-logs", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnAudit.init) },
                   search: ("까닭 · 관리자 이메일", $query), open: opening, empty: filtered ? "여기에 맞는 기록이 없어요" : "아직 바뀐 기록이 없어요",
                   blank: AdLook.desk && filtered ? FTEmpty("여기에 맞는 기록이 없어요", button: "모두 보기") { group = ""; query = "" } : nil, cols: AdLook.desk ? ContentCols.history() : []) {
            AdFilterBar {
                CnResetChip(on: filtered) { group = ""; query = "" }
                AdMenuChip("종류", $group, [("", "전체"), ("operator", "운영 프로필 · 글"), ("metric", "조회수 고치기"), ("test", "테스트 수치"), ("community", "커뮤니티 관리"), ("pro", "사회자 설정")])
            }
        } row: { r in
            VStack(alignment: .leading, spacing: 3) {
                Text(r.title).ft(16, .semibold, .ftInk).lineLimit(1)
                if !r.summary.isEmpty { Text(r.summary).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1) }
                if let why = r.reason { Text("까닭 \(why)").ft(14, .medium, .ftSub, lh: 1.43).lineLimit(2) }
                Text(CnText.join([r.who, r.adminName == nil ? nil : r.adminEmail, CnText.stamp(r.createdAt)])).ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
            }
            .multilineTextAlignment(.leading)
        } detail: { id in
            CnRowDetail(id, list: list, title: "변경 이력", missing: "이 기록을 찾지 못했어요") { r, at in CnAuditDetail(audit: r, list: list, at: at) }
        }
    }
}

private struct CnAuditDetail: View {
    let audit: CnAudit
    let list: AdList<CnAudit>
    @Binding var at: String
    @Environment(\.ftNav) private var nav

    var body: some View {
        if let link = audit.link {
            AdDetail("변경 이력", items: CnStep.items(list, $at)) { content } foot: { FTButton("바뀐 화면 보기") { nav.push(link) } }
        } else { AdDetail("변경 이력", items: CnStep.items(list, $at)) { content } }
    }
    @ViewBuilder private var content: some View {
        let r = audit
        CnHero(title: r.title, sub: "\(r.who) · \(CnText.stamp(r.createdAt))")
        if let why = r.reason { AdSec("까닭") { AdNote(why) } }
        AdSec("바뀐 것") {
            if AdLook.desk { if r.changes.isEmpty { Text("남은 값이 없어요").ft(13.5, .regular, DA.mute) } else { CnDiff(changes: r.changes) } }
            else if r.changes.isEmpty { Text("남은 값이 없어요").ft(15, .medium, .ftHint) } else {
                VStack(alignment: .leading, spacing: 18) { ForEach(r.changes) { change($0) } }
            }
        }
        AdSec("기록") {
            if AdLook.desk { CnAuditInfo(audit: r) } else { AdInfo([.init("관리자", r.who), .init("이메일", r.adminName == nil ? nil : r.adminEmail), .init("대상", r.target),
                    .init("대상 번호", r.targetId.map { "\($0.prefix(8))… 복사" }) { UIPasteboard.general.string = r.targetId; FTHaptic.success(); FTToast.show("번호를 복사했어요") }]) }
        }
    }
    private func change(_ c: CnAudit.Change) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(c.name).ft(13, .medium, .ftHint)
            if c.moved {
                Text(CnAudit.show(c.id, c.before, long: true)).ft(15, .medium, .ftHint, lh: 1.55).strikethrough(color: Color.ftMute).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(CnAudit.show(c.id, c.after, long: true)).ft(15, .medium, .ftInk2, lh: 1.55).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .background(Color(ft: 0xF1F6FF), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else { Text(CnAudit.show(c.id, c.only, long: true)).ft(15, .medium, .ftInk2, lh: 1.55) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 맥 — 바뀐 것(웹 ad3-diff)
private struct CnDiff: View {
    let changes: [CnAudit.Change]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(changes.enumerated()), id: \.element.id) { i, c in
                VStack(alignment: .leading, spacing: 5) {
                    Text(c.name).ft(12.5, .medium, DA.mute)
                    if c.moved {
                        box(CnAudit.show(c.id, c.before, long: true), was: true)
                        box(CnAudit.show(c.id, c.after, long: true), was: false)
                    } else { Text(CnAudit.show(c.id, c.only, long: true)).ft(14, .regular, DA.ink, lh: 1.6) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, i == 0 ? 0 : 12).padding(.bottom, 12)
                .overlay(alignment: .top) { if i > 0 { Rectangle().fill(DA.line).frame(height: 1) } }
            }
        }
        .padding(.bottom, -12)
    }
    private func box(_ text: String, was: Bool) -> some View {
        Text(text).strikethrough(was, color: DA.sub.opacity(0.4)).ft(14, .regular, was ? DA.mute : DA.ink, lh: 1.6)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color(ft: was ? 0xF6F6F8 : 0xF1F6FF), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
/// 맥 — 누가 · 어디를(대상 번호는 작은 단추로 복사)
private struct CnAuditInfo: View {
    let audit: CnAudit
    var body: some View {
        let r = audit
        VStack(alignment: .leading, spacing: 9) {
            AdInfo([.init("관리자", r.who), .init("이메일", r.adminName == nil ? nil : r.adminEmail), .init("대상", r.target)])
            if let id = r.targetId {
                HStack(spacing: 12) {
                    Text("대상 번호").ft(13.5, .regular, DA.mute).frame(width: 92, alignment: .leading)
                    DAButton("\(id.prefix(8))… 복사", .line, small: true) { UIPasteboard.general.string = id; FTToast.show("번호를 복사했어요") }
                }
            }
        }
    }
}
