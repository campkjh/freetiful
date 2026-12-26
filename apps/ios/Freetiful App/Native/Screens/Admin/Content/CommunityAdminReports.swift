import SwiftUI

/// 커뮤니티 · 신고 — 숨기기(대상을 숨기고 같은 대상의 신고를 함께 처리) / 그대로 두기. 처리하면 다음 신고로 넘어간다
struct CnReportsPage: View {
    /// 주소에 남기는 값 → 서버 값 · 이름
    static let states = [(id: "wait", server: "접수", title: "처리 대기"), (id: "hidden", server: "처리", title: "숨긴 것"), (id: "kept", server: "기각", title: "그대로 둔 것"), (id: "all", server: "all", title: "전체")]
    private static let about = "글이나 댓글을 숨기면 거기에 걸린 신고가 모두 함께 처리돼요."
    @State private var list = AdList<CnReport>()
    @State private var status: String
    @State private var working: String?
    private let opening: String

    init(_ open: AdOpen) { _status = State(initialValue: open.or("status", "wait")); opening = open["open"] }

    var body: some View {
        let server = Self.states.first { $0.id == status }?.server ?? "접수"
        AdListPage("커뮤니티 신고", list: list, key: status,
                   fetch: { page, limit in try await AdAPI.page("/community/reports", ["page": page, "limit": limit, "status": server], CnReport.init) },
                   open: opening, empty: status == "wait" ? "처리할 신고가 없어요" : "신고가 없어요",
                   blank: AdLook.desk && status == "wait" ? FTEmpty("처리할 신고가 없어요", "새 신고가 오면 여기에 쌓여요", button: "지난 신고 보기") { status = "all" } : nil,
                   cols: AdLook.desk ? ContentCols.reports(busy: working != nil, handle: handle) : []) {
            AdFilterBar {
                CnChoices(options: Self.states.map { ($0.id, $0.title, $0.id == status && list.loaded && !list.busy ? list.total : nil) }, value: $status, help: Self.about, base: "wait")
                CnChipHelp(Self.about)
            }
        } summary: { CnCommunityStats() } row: { r in
            row(r).cnActs((r.waiting ? [
                r.canHide ? CnAct("\(r.what) 숨기기", "eye.slash", swipe: true) { handle(r, true) } : nil,
                CnAct("그대로 두기", "checkmark", swipe: true) { handle(r, false) },
            ] : []) + [CnNick.act(r.author)])
        } detail: { id in
            CnRowDetail(id, list: list, title: "신고", missing: "이 신고를 찾지 못했어요") { r, at in CnReportDetail(report: r, list: list, leaving: status == "wait", at: at) }
        }
            .desk(counted: true).panel(460)
            .cnSwipes()
            .onCnNews(follow)
    }

    private func row(_ r: CnReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                AdTag(r.reason, r.waiting ? .red : .gray)
                if r.pending > 1 { AdTag("\(r.pending)건", .orange) }
                if !r.waiting { AdTag(r.stateName) }
                Spacer(minLength: 0)
                Text(CnText.join([r.what, r.author == nil ? "지워짐" : r.targetActive == false ? "숨김" : nil])).ft(13, .medium, .ftHint)
            }
            Text(r.text).ft(16, .semibold, .ftInk, lh: 1.45).lineLimit(2).padding(.top, 2)
            if r.isComment, let title = r.postTitle { Text(title).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1) }
            Text(r.detail ?? "자세한 말은 없어요").ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
            Text(CnText.join([r.author.map { "쓴 사람 \($0.nickname)" }, "신고 \(r.reporter)", CnText.ago(r.createdAt)])).ft(13, .medium, .ftHint, lh: 1.4).lineLimit(1)
            if r.waiting {
                HStack(spacing: 8) {
                    FTPill(title: "숨기기", height: 34) { handle(r, true) }.disabled(working != nil || !r.canHide).opacity(r.canHide ? 1 : 0.4)
                    FTPill(title: "그대로 두기", fg: .ftInk3, bg: .ftFill, height: 34) { handle(r, false) }.disabled(working != nil)
                    if working == r.id { ProgressView().padding(.leading, 4) }
                }
                .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func handle(_ r: CnReport, _ hide: Bool) {
        guard working == nil else { return }
        working = r.id
        Task { _ = await list.resolve(r, hide: hide, leaving: status == "wait"); working = nil }
    }
    private func follow(_ news: CnNews) {
        func set(_ comment: Bool, _ id: String, _ on: Bool) { for r in list.rows where r.isComment == comment && r.target == id { list.patch(r.id) { $0.targetActive = on } } }
        switch news {
        case .post(_, nil): Task { await list.again() }
        case .post(let id, let on?): set(false, id, on)
        case .comment(let id, let on): set(true, id, on)
        case .nick(let id, let name): for r in list.rows where r.author?.id == id { list.patch(r.id) { $0.author?.rename(id, name) } }
        default: break
        }
    }
}

private struct CnReportDetail: View {
    let report: CnReport
    let list: AdList<CnReport>
    /// 처리 대기 — 처리하면 목록에서 빠지고 다음 신고로
    let leaving: Bool
    @Binding var at: String
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav
    var body: some View {
        CnPostDetail(postId: report.postId, focus: report.isComment ? report.commentId : nil, title: "신고된 \(report.what)", items: CnStep.items(list, $at), report: report,
                     resolve: report.waiting ? { hide in await handle(hide) } : nil)
    }
    private func handle(_ hide: Bool) async {
        let rows = list.rows, i = rows.firstIndex { $0.id == report.id } ?? 0
        let next = (rows.dropFirst(i + 1) + rows.prefix(i)).first { !$0.same(report) }
        guard await list.resolve(report, hide: hide, leaving: leaving), leaving else { return }
        if let next { withAnimation(.easeOut(duration: 0.2)) { at = next.id } } else if let pane { pane.close() } else { nav.pop() }
    }
}

extension AdList where Row == CnReport {
    /// 신고 처리 — 같은 대상의 신고가 함께 닫힌다. leaving = 처리한 줄이 이 목록에서 빠진다
    func resolve(_ r: CnReport, hide: Bool, leaving: Bool) async -> Bool {
        do {
            _ = try await AdAPI.patch("/community/reports/\(FTRoutes.escape(r.id))", ["action": hide ? "hide" : "dismiss"])
            let same = rows.filter { $0.same(r) }, n = same.filter(\.waiting).count
            FTToast.show((hide ? "\(r.what)을 숨겼어요" : "그대로 뒀어요") + (n > 1 ? ". 같은 신고 \(n)건도 함께 처리했어요" : ""))
            withAnimation(.ftSpring) {
                for x in same { if leaving { remove(x.id) } else { patch(x.id) { $0.status = hide ? "처리" : "기각"; if hide { $0.targetActive = false } } } }
            }
            if hide { CnNews.tell(r.isComment ? .comment(r.target, false) : .post(r.target, false)) }
            CnNews.tell(.saved)
            if leaving, rows.isEmpty { await again() }
            return true
        } catch { CnText.oops(error, "처리하지 못했어요. 잠시 뒤 다시 눌러 주세요"); return false }
    }
}
