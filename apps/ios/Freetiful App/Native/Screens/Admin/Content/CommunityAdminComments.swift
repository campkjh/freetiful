import SwiftUI

/// 커뮤니티 · 댓글 — 최근 댓글부터. 줄을 누르면 원글이 열리고 그 댓글을 짚어 준다
struct CnCommentsPage: View {
    @State private var list = AdList<CnCommentRow>()
    @State private var status: String
    @State private var range: AdRange
    @State private var query: String
    private let opening: String

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all"))
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }
    private var filtered: Bool { status != "all" || !range.isAll || !query.isEmpty }

    var body: some View {
        let q: AdAPI.Query = ["q": query.isEmpty ? nil : query, "status": status == "all" ? nil : status, "startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to]
        AdListPage("커뮤니티 댓글", list: list, key: [status, range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/community/comments", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnCommentRow.init) },
                   unit: "개", search: ("댓글 내용", $query), open: opening, empty: filtered ? "여기에 맞는 댓글이 없어요" : "아직 댓글이 없어요",
                   blank: AdLook.desk && filtered ? FTEmpty("여기에 맞는 댓글이 없어요", "거르기를 풀면 모두 볼 수 있어요", button: "모두 보기", action: reset) : nil, cols: AdLook.desk ? ContentCols.comments() : []) {
            AdFilterBar {
                CnResetChip(on: filtered, reset: reset)
                AdMenuChip("상태", $status, [("all", "전체"), ("visible", "보이는 댓글"), ("hidden", "숨긴 댓글"), ("reported", "신고된 댓글")])
                AdRangeChip($range, name: "쓴 날")
                CnChipHelp("줄의 스위치를 끄면 앱에서 이 댓글만 사라져요. 걸려 있던 신고도 함께 처리돼요.")
            }
        } summary: { CnCommunityStats() } row: { r in
            row(r).cnActs([
                CnAct(r.isActive ? "댓글 숨기기" : "다시 보이기", r.isActive ? "eye.slash" : "eye", swipe: true) { CnShow.set(comment: r.id, !r.isActive, reports: r.reports) },
                CnNick.act(r.author),
            ])
        } detail: { id in
            CnRowDetail(id, list: list, title: "댓글이 달린 글", missing: "이 댓글을 찾지 못했어요") { r, at in
                CnPostDetail(postId: r.postId, focus: r.id, title: "댓글이 달린 글", items: CnStep.items(list, at))
            }
        }
            .dim { !$0.isActive }.desk(counted: true).panel(460)
            .cnSwipes()
            .onCnNews(follow)
    }

    private func reset() { status = "all"; range = .all; query = "" }
    private func row(_ r: CnCommentRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CommunityAvatar(src: r.author?.avatar, name: r.author?.nickname ?? "", size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.content).ft(16, .semibold, .ftInk, lh: 1.45).lineLimit(2)
                Text(CnText.join([r.postTitle, r.postActive ? nil : "숨긴 글", r.likes > 0 ? "좋아요 \(r.likes.comma)" : nil])).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                Text(CnText.join([r.author?.nickname, r.author?.sub, CnText.ago(r.createdAt)])).ft(13, .medium, .ftHint, lh: 1.4).lineLimit(1)
                if r.isReply || r.reports > 0 {
                    HStack(spacing: 6) { if r.isReply { AdTag("답글") }; if r.reports > 0 { AdTag("신고 \(r.reports)", .red) } }.padding(.top, 3)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(r.isActive ? 1 : 0.45)
            CnSwitch(label: "댓글 보이기", on: r.isActive) { CnShow.set(comment: r.id, $0, reports: r.reports) }
        }
    }
    private func follow(_ news: CnNews) {
        switch news {
        case .comment(let id, let on): list.patch(id) { $0.isActive = on; if !on { $0.reports = 0 } }
        case .post(let id, nil): for r in list.rows where r.postId == id { list.remove(r.id) }
        case .post(let id, let on?): for r in list.rows where r.postId == id { list.patch(r.id) { $0.postActive = on } }
        case .nick(let id, let name): for r in list.rows where r.author?.id == id { list.patch(r.id) { $0.author?.rename(id, name) } }
        default: break
        }
    }
}
