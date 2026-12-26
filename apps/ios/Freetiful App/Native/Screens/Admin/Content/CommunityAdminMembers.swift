import SwiftUI

/// 커뮤니티 · 닉네임 — 웨딩숲에 보이는 이름을 훑어보고, 줄을 누르면 바로 바꾼다
struct CnMembersPage: View {
    @State private var list = AdList<CnMember>()
    @State private var source: String
    @State private var query: String
    private let opening: String
    private static let about = "회원은 꾸밈말과 동물로 된 닉네임이 자동으로 붙고, 허용된 계정만 직접 정할 수 있어요. 바꾼 기록은 변경 이력에 남아요."

    init(_ open: AdOpen) { _source = State(initialValue: open["source"]); _query = State(initialValue: open["q"]); opening = open["open"] }

    var body: some View {
        let q: AdAPI.Query = ["q": query.isEmpty ? nil : query, "source": source.isEmpty ? nil : source]
        let counts = list.extra.counts, filtered = !source.isEmpty || !query.isEmpty
        AdListPage("웨딩숲 닉네임", list: list, key: "\(source)|\(query)",
                   fetch: { page, limit in try await AdAPI.page("/community/members", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnMember.init) },
                   unit: "명", search: ("닉네임 · 실제 이름", $query), open: opening, empty: filtered ? "여기에 맞는 회원이 없어요" : "아직 글이나 댓글을 쓴 회원이 없어요",
                   blank: AdLook.desk && filtered ? FTEmpty("여기에 맞는 회원이 없어요", button: "모두 보기") { source = ""; query = "" } : nil, cols: AdLook.desk ? ContentCols.members() : []) {
            AdFilterBar {
                CnResetChip(on: !query.isEmpty) { source = ""; query = "" }
                CnChoices(options: [(id: "", title: "전체", count: counts.exists ? counts.dict.values.reduce(0) { $0 + $1.int } : nil)]
                    + CnNickSource.allCases.map { (id: $0.rawValue, title: $0.title, count: counts[$0.rawValue].i) }, value: $source, title: "닉네임 종류", help: Self.about)
                CnChipHelp(Self.about)
            }
        } summary: { CnCommunityStats() } row: { r in
            HStack(alignment: .top, spacing: 12) {
                CommunityAvatar(src: r.avatar, name: r.nickname, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) { Text(r.nickname).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1); AdTag(r.source.title, r.source.tone) }
                    Text(CnText.join([r.realName ?? "—", CnText.role(r.role), r.source.own ? "원래 \(r.autoNickname)" : nil])).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                    Text("글 \(r.posts.comma) · 댓글 \(r.comments.comma) · \(r.lastActiveAt == nil ? "활동 없음" : CnText.ago(r.lastActiveAt))").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        } detail: { id in
            CnRowDetail(id, list: list, title: "닉네임 바꾸기", missing: "이 회원을 찾지 못했어요") { r, at in CnMemberDetail(member: r, list: list, at: at).id(r.id) }
        }
            .desk(counted: true)
            .onCnNews { news in if case .nick(let id, let name) = news { Task { await renamed(id, name) } } }
    }

    /// 이름을 바꾸면 종류(직접 · 관리자)와 칸마다의 수도 달라진다 — 한 쪽만 보고 있으면 조용히 다시, 많이 내려왔으면 그 줄만
    private func renamed(_ id: String, _ name: String) async {
        list.patch(id) { $0.nickname = name }
        guard list.rows.count > 30 else { await list.again(); return }
        if let j = try? await AdAPI.get("/community/members/\(FTRoutes.escape(id))/nickname"), let info = CnNickInfo(j) { list.patch(id) { $0.nickname = info.nickname; $0.source = info.source } }
    }
}

private struct CnMemberDetail: View {
    let member: CnMember
    let list: AdList<CnMember>
    @Binding var at: String
    @State private var form: CnNickForm
    @Environment(\.ftNav) private var nav
    init(member: CnMember, list: AdList<CnMember>, at: Binding<String>) { self.member = member; self.list = list; _at = at; _form = State(initialValue: CnNickForm(member.id)) }
    var body: some View {
        let r = member, typing = !form.value.isEmpty || !form.reason.isEmpty
        AdDetail("닉네임 바꾸기", items: CnStep.asking(CnStep.items(list, $at), typing)) {
            CnNickFields(form: form) { Task { _ = await form.save() } }
            AdSec("이 회원") {
                AdInfo([.init("실제 이름", r.realName), .init("구분", CnText.role(r.role)), .init("쓴 글", "\(r.posts.comma)개"), .init("쓴 댓글", "\(r.comments.comma)개"),
                        .init("최근 활동", CnText.ago(r.lastActiveAt)), .init("자동 닉네임", r.autoNickname), .init("관리자가 바꾼 때", r.source == .admin ? CnText.stamp(r.changedAt) : nil)])
                CnSmall("회원 정보 보기") { nav.push("/admin/users?open=\(FTRoutes.escape(r.id))") }
            }
        } foot: { CnNickFoot(form: form) }
            .adUnsaved(typing, ask: CnText.leave)
    }
}
