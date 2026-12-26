import SwiftUI

/// 커뮤니티 · 글 — 웨딩숲 글을 찾아 보고 숨기거나 지운다. 줄을 누르면 앱에 보이는 모양 그대로
struct CnPostsPage: View {
    @State private var list = AdList<CnPostRow>(limit: 20)
    @State private var groups: [CnGroup] = []
    @State private var status: String
    @State private var kind: String
    @State private var group: String
    @State private var range: AdRange
    @State private var query: String
    private let opening: String
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all"))
        _kind = State(initialValue: open["kind"])
        _group = State(initialValue: open["group"])
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }
    private var filtered: Bool { status != "all" || !kind.isEmpty || !group.isEmpty || !range.isAll || !query.isEmpty }

    var body: some View {
        let q: AdAPI.Query = ["q": query.isEmpty ? nil : query, "status": status == "all" ? nil : status, "groupId": group.isEmpty ? nil : group, "kind": kind.isEmpty ? nil : kind,
                              "startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to]
        AdListPage("커뮤니티 글", list: list, key: [status, kind, group, range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/community/posts", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnPostRow.init) },
                   unit: "개", search: ("제목 · 내용", $query), open: opening, empty: filtered ? "여기에 맞는 글이 없어요" : "아직 글이 없어요",
                   blank: AdLook.desk && filtered ? FTEmpty("여기에 맞는 글이 없어요", "거르기를 풀면 모두 볼 수 있어요", button: "모두 보기", action: reset) : nil, cols: AdLook.desk ? ContentCols.posts() : []) {
            AdFilterBar {
                CnResetChip(on: filtered, reset: reset)
                AdMenuChip("상태", $status, [("all", "전체"), ("visible", "보이는 글"), ("hidden", "숨긴 글"), ("reported", "신고된 글")])
                kindChip
                CnGroupChip(groups: groups, value: $group)
                AdRangeChip($range, name: "쓴 날")
                CnChipHelp("줄의 스위치를 끄면 앱에서 바로 사라져요. 걸려 있던 신고도 함께 처리돼요.")
            }
        } summary: { CnCommunityStats() } row: { r in
            row(r).cnActs([
                CnAct(r.isActive ? "글 숨기기" : "다시 보이기", r.isActive ? "eye.slash" : "eye", swipe: true) { CnShow.set(post: r.id, !r.isActive, reports: r.reports) },
                CnNick.act(r.author),
                r.isActive ? CnAct("앱 화면으로 보기", "arrow.up.forward.app") { nav.push("/community/\(FTRoutes.escape(r.id))") } : nil,
            ])
        } detail: { id in Detail(id, list: list) }
            .dim { !$0.isActive }.desk(counted: true).panel(460)
            .cnSwipes()
            .task { if groups.isEmpty { groups = (try? await AdAPI.get("/community/groups"))?.rows.compactMap(CnGroup.init) ?? [] } }
            .onCnNews(follow)
    }

    private func reset() { status = "all"; kind = ""; group = ""; range = .all; query = "" }
    @ViewBuilder private var kindChip: some View {
        let kinds = [("", "모두"), ("member", "회원"), ("operator", "운영팀")]
        if AdLook.desk {
            CnRail(chip: kind.isEmpty ? nil : kind == "operator" ? "운영팀 글" : "회원 글", clear: { kind = "" }) { DAGroup("쓴 사람") { DASeg(items: kinds.map { (value: $0.0, label: $0.1) }, value: $kind) } }
        } else { AdMenuChip("쓴 사람", $kind, kinds) }
    }
    private func row(_ r: CnPostRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CnThumb(src: r.image, count: r.imageCount)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.title).ft(16, .semibold, .ftInk, lh: 1.4).lineLimit(2)
                Text(CnText.join([r.group, CnText.kinds[r.type], r.excerpt])).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                Text(CnText.join([r.author?.nickname, r.author?.sub, CnText.ago(r.createdAt)])).ft(13, .medium, .ftSub, lh: 1.4).lineLimit(1)
                Text("좋아요 \(r.likes.comma) · 댓글 \(r.comments.comma) · 조회 \(r.views.comma)").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                if r.reports > 0 { AdTag("신고 \(r.reports)", .red).padding(.top, 3) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(r.isActive ? 1 : 0.45)
            CnSwitch(label: "\(r.title) 보이기", on: r.isActive) { CnShow.set(post: r.id, $0, reports: r.reports) }
        }
    }
    private func follow(_ news: CnNews) {
        switch news {
        case .post(let id, nil): list.remove(id)
        case .post(let id, let on?): list.patch(id) { $0.isActive = on; if !on { $0.reports = 0 } }
        case .nick(let id, let name): for r in list.rows where r.author?.id == id { list.patch(r.id) { $0.author?.rename(id, name) } }
        default: break
        }
    }

    private struct Detail: View {
        let list: AdList<CnPostRow>
        @State private var at: String
        init(_ id: String, list: AdList<CnPostRow>) { _at = State(initialValue: id); self.list = list }
        var body: some View { CnPostDetail(postId: at, items: CnStep.items(list, $at)) }
    }
}
