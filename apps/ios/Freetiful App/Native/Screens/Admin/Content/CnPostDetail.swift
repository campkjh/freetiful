import SwiftUI

/// 글 · 댓글 보이기/숨기기 — 화면 먼저 바꾸고 저장, 안 되면 제자리로. 6초 동안 되돌릴 수 있다
@MainActor
enum CnShow {
    private static var flying: Set<String> = []
    static func set(post id: String, _ on: Bool, reports: Int = 0, back: Bool = false) { Task { await run(false, id, on, reports, back) } }
    static func set(comment id: String, _ on: Bool, reports: Int = 0) { Task { await run(true, id, on, reports, false) } }

    private static func run(_ comment: Bool, _ id: String, _ on: Bool, _ reports: Int, _ back: Bool) async {
        guard flying.insert(id).inserted else { return }
        defer { flying.remove(id) }
        func tell(_ on: Bool) { withAnimation(.easeOut(duration: 0.18)) { CnNews.tell(comment ? .comment(id, on) : .post(id, on)) } }
        tell(on)
        do {
            _ = try await AdAPI.patch("/community/\(comment ? "comments" : "posts")/\(FTRoutes.escape(id))", ["isActive": on])
            let what = comment ? "댓글" : "글"
            // 숨기면 걸려 있던 신고가 함께 닫힌다 — 되돌려도 신고는 닫힌 채다
            if back { FTToast.show(on ? "\(what)을 다시 보이게 했어요\(reports > 0 ? ". 신고는 처리한 걸로 남아요" : "")" : "다시 숨겼어요") }
            else { CnUndo.show(on ? "\(what)을 다시 보이게 했어요" : "\(what)을 숨겼어요") { await run(comment, id, !on, reports, true) } }
            CnNews.tell(.saved)
        } catch {
            tell(!on)
            CnText.oops(error, "바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요")
        }
    }
}

/// 맨 위 숫자 — 네 칸(글 · 댓글 · 신고 · 닉네임)이 같은 것을 본다
@MainActor @Observable
final class CnSummary {
    static let shared = CnSummary()
    private(set) var data: J?
    func load() async { if let j = try? await AdAPI.get("/community/summary") { data = j } }
}
struct CnCommunityStats: View {
    private var summary: CnSummary { .shared }
    var body: some View {
        let s = summary.data, wait = s?.reportsPending.int ?? 0
        AdCard {
            AdStats([
                AdStat("보이는 글", s?.posts.int, unit: "개", sub: s.map { "숨긴 글 \($0.hiddenPosts.int.comma)개" }),
                AdStat("오늘 새 글", s?.postsToday.int, unit: "개", sub: s.map { "오늘 댓글 \($0.commentsToday.int.comma)개" }),
                AdStat("보이는 댓글", s?.comments.int, unit: "개"),
                AdStat("처리할 신고", s?.reportsPending.int, unit: "건", sub: s.map { _ in wait > 0 ? "신고 보러 가기" : "모두 처리했어요" },
                       tone: wait > 0 ? AdTone.red.fg : .ftInk, path: wait > 0 ? "/admin/community/reports" : nil)
                    .noted(AdLook.desk && wait > 0 ? Text("신고 보러 가기").foregroundStyle(Color.ftBlue) : nil),
            ], columns: 2)
        }
        .task { if summary.data == nil { await summary.load() } }
        .onCnNews { news in
            switch news {
            case .saved, .post(_, nil): Task { await summary.load() }
            default: break
            }
        }
    }
}

/// 신고 한 줄 — 까닭 · 자세한 말 / 누가 · 언제
struct CnReportLine: View {
    let report: CnReport
    var body: some View { if AdLook.desk { desk } else { phone } }
    /// 맥 — 이름표 | 글
    private var desk: some View {
        HStack(alignment: .top, spacing: 10) {
            AdTag(report.reason, report.waiting ? .red : .gray)
            VStack(alignment: .leading, spacing: 3) {
                Text(report.detail ?? "자세한 말은 없어요").ft(14, .regular, DA.ink, lh: 1.5)
                Text(CnText.join([report.reporter, CnText.ago(report.createdAt), report.waiting ? nil : report.stateName])).ft(12.5, .regular, DA.mute)
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 1)
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(Color(ft: 0xFFF6F6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private var phone: some View {
        VStack(alignment: .leading, spacing: 6) {
            AdTag(report.reason, report.waiting ? .red : .gray)
            Text(report.detail ?? "자세한 말은 없어요").ft(15, .medium, .ftInk2, lh: 1.47)
            Text(CnText.join([report.reporter, CnText.ago(report.createdAt), report.waiting ? nil : report.stateName])).ft(13, .medium, .ftHint)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Color(ft: 0xFFF6F6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 글 상세 — 앱에 보이는 모양 그대로 · 투표 · 신고 · 댓글. 신고에서 열면 위에 신고 내용, 아래에 처리 단추가 온다
struct CnPostDetail: View {
    /// 비면 '지워진 글'
    let postId: String?
    /// 짚어 줄 댓글
    var focus: String?
    var title = "글"
    /// 머리의 앞뒤 줄 단추
    var items: [FTBarItem] = []
    var report: CnReport?
    /// 신고 처리(nil = 처리가 끝난 신고이거나 그냥 글)
    var resolve: ((_ hide: Bool) async -> Void)?

    @State private var post: CnPost?
    @State private var error: String?
    @State private var working: Bool?
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav

    var body: some View {
        ScrollViewReader { reader in
            AdDetail(title, items: items, menu: post.map { p in [FTMenuItem("글 완전히 지우기", symbol: "trash", danger: true) { Task { await remove(p) } }] } ?? []) {
                if let report {
                    VStack(spacing: 10) {
                        CnReportLine(report: report)
                        if report.pending > 1 { AdNote("같은 \(report.what)에 신고가 \(report.pending)건 쌓였어요", .orange) }
                    }
                    .daJoin(bottom: 20)
                }
                if postId == nil { FTEmpty("지워진 글이에요").frame(minHeight: 220) }
                else if let post, post.id == postId { content(post) }
                else if let error { FTErrorView(message: error) { Task { await load() } }.frame(minHeight: 280) }
                else { AdDetailSkeleton() }
            } foot: { foot }
            .task(id: (postId ?? "") + "|" + (focus ?? "")) {
                if post?.id != postId { await load() }
                guard focus != nil, post != nil else { return }
                try? await Task.sleep(for: .milliseconds(420))
                if !Task.isCancelled { withAnimation(.ftSlide()) { reader.scrollTo(focus, anchor: .center) } }
            }
        }
        .onCnNews(follow)
    }

    // MARK: 아래 단추

    @ViewBuilder private var foot: some View {
        if let report, let resolve {
            FTButton("그대로 두기", .secondary, loading: working == false, enabled: working != true) { act(false, resolve) }
            FTButton("\(report.what) 숨기기", loading: working == true, enabled: working != false && report.canHide) { act(true, resolve) }
        } else if let post, post.id == postId {
            if post.isActive { FTButton("앱 화면으로 보기", .secondary) { nav.push("/community/\(FTRoutes.escape(post.id))") } }
            FTButton(post.isActive ? "글 숨기기" : "다시 보이기") {
                CnShow.set(post: post.id, !post.isActive, reports: post.reports.filter { $0.waiting && !$0.isComment }.count)
            }
        }
    }
    private func act(_ hide: Bool, _ resolve: @escaping (Bool) async -> Void) {
        guard working == nil else { return }
        working = hide
        Task { await resolve(hide); working = nil }
    }

    // MARK: 내용

    @ViewBuilder private func content(_ p: CnPost) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !p.isActive { AdNote("숨긴 글이에요. 앱에서는 보이지 않아요") }
            CnAppBox {
                CnAppPost(CnLook(name: p.author?.nickname ?? "", avatar: p.author?.avatar, role: p.author?.badge, when: CnText.join([CnText.ago(p.createdAt), p.author?.real]),
                                 group: p.group, title: p.title, content: p.content, images: p.images, likes: p.likes, comments: p.comments.filter(\.isActive).count, views: p.views)) {
                    CnPen(author: p.author, strong: true)
                }
            }
            if !AdLook.desk { Text(CnText.stamp(p.createdAt)).ft(13, .medium, .ftHint).padding(.horizontal, 4) }
        }
        .daJoin(bottom: 26)
        if !p.poll.isEmpty {
            let votes = p.poll.reduce(0) { $0 + $1.value }
            AdSec(CnText.kinds[p.type] ?? "투표", count: "\(votes.comma)표") { CnBars(bars: p.poll, total: votes) }
        }
        let reports = p.reports.filter { !$0.isComment }
        if report == nil, !reports.isEmpty {
            AdSec("이 글에 온 신고", count: "\(reports.count)") { VStack(spacing: 8) { ForEach(reports) { CnReportLine(report: $0) } } }
        }
        AdSec("댓글", count: "\(p.comments.count)", help: p.comments.isEmpty ? nil : "스위치를 끄면 앱에서 그 댓글만 사라져요.") {
            if p.comments.isEmpty { if AdLook.desk { CnNone("아직 댓글이 없어요") } else { Text("아직 댓글이 없어요").ft(15, .medium, .ftHint).padding(.vertical, 8) } } else {
                VStack(spacing: 0) {
                    ForEach(Array(p.comments.enumerated()), id: \.element.id) { i, c in
                        if AdLook.desk { CnDeskComment(comment: c, first: i == 0, hit: c.id == focus).id(c.id) } else { comment(c).id(c.id) }
                    }
                }
            }
        }
    }
    private func comment(_ c: CnPost.Comment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CommunityAvatar(src: c.author?.avatar, name: c.author?.nickname ?? "", size: 32)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(c.author?.nickname ?? "").ft(15, .semibold, .ftInk).lineLimit(1)
                    CnPen(author: c.author)
                    Spacer(minLength: 0)
                }
                Text(CnText.join([c.author?.sub, CnText.ago(c.createdAt), c.likes > 0 ? "좋아요 \(c.likes.comma)" : nil])).ft(13, .medium, .ftHint).lineLimit(1)
                Text(c.content).ft(15, .medium, .ftInk2, lh: 1.55).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                if c.reports > 0 { AdTag("신고 \(c.reports)", .red).padding(.top, 2) }
            }
            .opacity(c.isActive ? 1 : 0.45)
            CnSwitch(label: "댓글 보이기", on: c.isActive) { CnShow.set(comment: c.id, $0, reports: c.reports) }
        }
        .padding(.leading, c.isReply ? 32 : 0).padding(.vertical, 12).padding(.horizontal, 10)
        .background(c.id == focus ? Color(ft: 0xF1F6FF) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, -10)
    }

    // MARK: 받기 · 지우기

    private func load() async {
        guard let postId else { return }
        error = nil
        do {
            let next = CnPost(try await AdAPI.get("/community/posts/\(FTRoutes.escape(postId))"))
            guard !Task.isCancelled else { return }
            if let next { withAnimation(.easeOut(duration: 0.18)) { post = next } } else { error = "글을 불러오지 못했어요" }
        } catch { if !Task.isCancelled { self.error = CnText.fail(error, "글을 불러오지 못했어요") } }
    }
    private func follow(_ news: CnNews) {
        guard post != nil else { return }
        switch news {
        case .post(let id, let on?): if post?.id == id { post?.isActive = on }
        case .comment(let id, let on): if let i = post?.comments.firstIndex(where: { $0.id == id }) { post?.comments[i].isActive = on }
        case .nick(let id, let name):
            post?.author?.rename(id, name)
            for i in post?.comments.indices ?? 0..<0 { post?.comments[i].author?.rename(id, name) }
        default: break
        }
    }
    private func remove(_ p: CnPost) async {
        guard await nav.confirm("이 글을 완전히 지울까요?", "댓글 · 좋아요 · 투표까지 모두 사라지고 되돌릴 수 없어요. 잠깐 안 보이게만 하려면 글 숨기기를 쓰세요.", ok: "완전히 지우기") else { return }
        do {
            _ = try await AdAPI.delete("/community/posts/\(FTRoutes.escape(p.id))")
            FTToast.show("글을 지웠어요")
            if let pane { pane.close() } else { nav.pop() }
            withAnimation(.ftSpring) { CnNews.tell(.post(p.id, nil)) }
        } catch { CnText.oops(error, "지우지 못했어요") }
    }
}

/// 맥 — 댓글 한 줄(웹 ad3-cmts): 쓴 사람 · 연필 … 언제 · 스위치 / 글 / 좋아요 · 신고
private struct CnDeskComment: View {
    let comment: CnPost.Comment
    let first: Bool
    /// 짚어 줄 댓글
    let hit: Bool
    var body: some View {
        let c = comment, ink = c.isActive ? DA.ink : DA.dis
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    HStack(spacing: 11) {
                        DAAvatar(c.author?.avatar, c.author?.nickname ?? "", 28)
                        VStack(alignment: .leading, spacing: 1) {
                            DA1(c.author?.nickname ?? "", color: ink)
                            if let sub = c.author?.sub, !sub.isEmpty { DA2(sub) }
                        }
                    }
                    CnPen(author: c.author)
                    Spacer(minLength: 0)
                }
                Text(CnText.ago(c.createdAt)).ft(12.5, .regular, DA.mute).monospacedDigit().fixedSize().help(CnText.stamp(c.createdAt))
                DASwitch("댓글 보이기", c.isActive) { CnShow.set(comment: c.id, $0, reports: c.reports) }
            }
            Text(c.content).ft(14.5, .regular, ink, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
            if c.likes > 0 || c.reports > 0 {
                HStack(spacing: 6) {
                    if c.likes > 0 { Text("좋아요 \(c.likes.comma)").ft(12.5, .regular, DA.mute).monospacedDigit() }
                    if c.reports > 0 { AdTag("신고 \(c.reports)", .red).small() }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, c.isReply ? 36 : 0).padding(.top, first && !hit ? 2 : 13).padding(.bottom, 13).padding(.horizontal, hit ? 12 : 0)
        .background(hit ? Color(ft: 0xF1F6FF) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .top) { if !first, !hit { Rectangle().fill(DA.line).frame(height: 1) } }
        .padding(.horizontal, hit ? -12 : 0)
    }
}
