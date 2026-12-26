import SwiftUI

/// 운영 콘텐츠 · 운영 글 — 운영 프로필로 쓴 웨딩숲 글(임시저장 · 예약 · 비공개 포함)
struct CnOpPostsPage: View {
    static let states = [("all", "전체"), ("published", "게시됨"), ("scheduled", "예약"), ("draft", "임시저장"), ("private", "비공개")]
    @State private var desk = CnOpDesk()
    @State private var status: String
    @State private var profile: String
    @State private var query: String
    private let opening: String
    private var profiles: CnProfiles { .shared }
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all")); _profile = State(initialValue: open["profile"]); _query = State(initialValue: open["q"]); opening = open["open"]
    }
    private var filtered: Bool { status != "all" || !profile.isEmpty || !query.isEmpty }

    var body: some View {
        let list = desk.list, counts = list.extra.counts
        let q: AdAPI.Query = ["status": status == "all" ? nil : status, "profileId": profile.isEmpty ? nil : profile, "q": query.isEmpty ? nil : query]
        AdListPage("운영 글", list: list, key: [status, profile, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/operator/posts", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnOpPost.init) },
                   unit: "개", search: ("제목 · 본문", $query), open: opening,
                   items: [FTBarItem("write", AdLook.desk ? .text("글 쓰기") : .symbol("square.and.pencil"), "글 쓰기", strong: true) { nav.push("/admin/operator/posts/new" + (profile.isEmpty ? "" : "?profile=\(FTRoutes.escape(profile))")) }],
                   empty: filtered ? "여기에 맞는 글이 없어요" : "아직 운영 글이 없어요",
                   blank: blank, cols: AdLook.desk ? ContentCols.operPosts(desk) : []) {
            AdFilterBar {
                CnResetChip(on: !profile.isEmpty || !query.isEmpty, reset: reset)
                CnChoices(options: Self.states.map { s in (s.0, s.1, counts.exists ? (s.0 == "all" ? Self.states.dropFirst().reduce(0) { $0 + counts[$1.0].int } : counts[s.0].int) : nil) }, value: $status)
                profileChip
            }
        } summary: { stats(counts) } row: { p in
            row(p).cnActs([
                CnAct(p.action.title, p.live ? "eye.slash" : "paperplane", swipe: true) { Task { await desk.run(p, p.action.key) } },
                CnAct("고치기", "pencil", swipe: true) { nav.push("/admin/operator/posts/\(FTRoutes.escape(p.id))") },
                p.status == "scheduled" ? CnAct("예약 취소하기", "calendar.badge.minus") { Task { await desk.run(p, "unschedule") } } : nil,
                p.live ? CnAct("앱 화면으로 보기", "arrow.up.forward.app") { nav.push("/community/\(FTRoutes.escape(p.id))") } : nil,
            ])
        } detail: { id in
            CnRowDetail(id, list: list, title: "운영 글", missing: "이 글을 찾지 못했어요") { p, at in CnOpPostDetail(post: p, desk: desk, at: at) }
        }
            .dim { !$0.live }.desk(counted: true)
            .cnSwipes()
            .task { try? await profiles.load() }
            .onCnNews { news in
                switch news {
                case .operPost(let id, let gone): if gone { list.remove(id) }; Task { await list.refresh(first: 20) }
                case .post(let id, let on): if let on { list.patch(id) { $0.isActive = on } } else { list.remove(id) }
                default: break
                }
            }
    }

    private func reset() { status = "all"; profile = ""; query = "" }
    private var blank: FTEmpty? {
        if AdLook.desk { return filtered ? FTEmpty("여기에 맞는 글이 없어요", button: "모두 보기", action: reset) : FTEmpty("아직 운영 글이 없어요", "오른쪽 위 글 쓰기로 첫 글을 올려 보세요") }
        return filtered ? nil : FTEmpty("아직 운영 글이 없어요", "글 쓰기를 눌러 첫 글을 올려 보세요")
    }
    @ViewBuilder private var profileChip: some View { if AdLook.desk { deskProfile } else { phoneProfile } }
    private var deskProfile: some View {
        CnRail(chip: profile.isEmpty ? nil : profiles[profile]?.nickname ?? "운영 프로필", clear: { profile = "" }) {
            DAGroup("운영 프로필") { DASelect("운영 프로필", [("", "모든 프로필")] + profiles.all.map { ($0.id, $0.label) }, profile) { profile = $0 }.tall() }
                .overlay(alignment: .topTrailing) { CnMore(title: "관리") { nav.push("/admin/operator/profiles") } }
        }
    }
    private var phoneProfile: some View {
        Menu {
            Picker("운영 프로필", selection: Binding(get: { profile }, set: { next in FTHaptic.select(); profile = next })) {
                Text("모든 프로필").tag("")
                ForEach(profiles.all) { Text($0.label).tag($0.id) }
            }
            Divider()
            Button("관리", systemImage: "gearshape") { nav.push("/admin/operator/profiles") }
        } label: { AdChipLabel(text: profiles[profile]?.nickname ?? "운영 프로필", on: !profile.isEmpty, arrow: true) }
            .accessibilityLabel("운영 프로필").accessibilityValue(profiles[profile]?.label ?? "모든 프로필")
    }
    private func stats(_ counts: J) -> some View {
        let n: (String) -> Int? = { counts.exists ? counts[$0].int : nil }
        return AdCard {
            AdStats([AdStat("게시한 글", n("published"), unit: "개", help: "앱에 보이는 글이에요. 늘 '운영팀' 표시가 붙어요."),
                     AdStat("예약", n("scheduled"), unit: "개", help: "정한 시각에서 1분 안에 저절로 올라가요.", tone: (n("scheduled") ?? 0) > 0 ? .ftBlueDeep : .ftInk),
                     AdStat("임시저장", n("draft"), unit: "개"),
                     AdStat("운영 프로필", profiles.loaded ? profiles.all.filter(\.isActive).count : nil, unit: "개")], columns: 2)
        }
    }
    private func row(_ p: CnOpPost) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CnThumb(src: p.image, count: p.imageCount).opacity(p.live ? 1 : 0.55)
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    Text(p.title).ft(16, .semibold, .ftInk, lh: 1.4).lineLimit(2)
                    Text(CnText.join([p.group, p.excerpt])).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                    Text(CnText.join([p.profile ?? "—", p.when])).ft(13, .medium, .ftSub, lh: 1.4).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
                    if p.shown {
                        Text(CnText.join(["좋아요 \(p.stats.likes.comma)", "댓글 \(p.stats.comments.comma)", "조회 \(p.stats.views.comma)", p.test.map { "테스트 +\($0.views.comma)" }]))
                            .ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                    }
                }
                .opacity(p.live ? 1 : 0.55)
                HStack(spacing: 6) {
                    p.tag
                    Spacer(minLength: 4)
                    if desk.busy == p.id { ProgressView().frame(height: 32) } else {
                        FTPill(title: p.action.short, fg: p.live ? .ftInk3 : .ftBlueDeep, bg: p.live ? .ftFill : .ftBlueSoft) { Task { await desk.run(p, p.action.key) } }.fixedSize().disabled(desk.busy != nil)
                    }
                }
                .padding(.top, 2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension CnOpPost {
    /// 지금 상태에서 할 일 하나
    var action: (title: String, short: String, key: String) {
        live ? ("비공개로 바꾸기", "비공개로", "private") : status == "private" ? ("다시 공개하기", "다시 공개", "publish")
            : status == "published" ? ("다시 보이게 하기", "다시 보이게", "publish") : ("지금 게시하기", "지금 게시", "publish")
    }
}

/// 상태 바꾸기 — 목록과 상세가 같은 것을 쓴다
@MainActor @Observable
final class CnOpDesk {
    let list = AdList<CnOpPost>(limit: 20)
    private(set) var busy: String?

    static func patch(_ id: String, _ body: [String: Any]) async throws { _ = try await AdAPI.patch("/operator/posts/\(FTRoutes.escape(id))", body) }

    func run(_ p: CnOpPost, _ action: String) async {
        guard busy == nil else { return }
        let first = action == "publish" && p.waiting
        if first { guard await FTDialog.ask("지금 게시할까요?", "앱 웨딩숲 피드 맨 위에 바로 올라가고 ‘운영팀’ 표시가 붙어요.", ok: "게시하기") else { return } }
        busy = p.id
        defer { busy = nil }
        do {
            try await Self.patch(p.id, ["action": action])
            func back(_ text: String, _ body: [String: Any]) {
                CnUndo.show(text) {
                    do { try await Self.patch(p.id, body); FTToast.show("되돌렸어요"); CnNews.tell(.operPost(p.id, gone: false)) } catch { CnText.oops(error, "되돌리지 못했어요") }
                }
            }
            if action == "private" { back("비공개로 바꿨어요", ["action": "publish"]) }
            else if action == "unschedule" { back("예약을 취소했어요", ["action": "schedule", "publishAt": p.publishAt.map(FTDate.isoString) ?? ""]) }
            else if p.status == "private" { back("다시 공개했어요", ["action": "private"]) }
            else { FTToast.show(first ? "게시했어요" : "다시 보이게 했어요") }
            withAnimation(.easeOut(duration: 0.18)) {
                list.patch(p.id) { x in
                    switch action {
                    case "private": x.status = "private"; x.isActive = false
                    case "unschedule": x.status = "draft"; x.publishAt = nil; x.updatedAt = Date()
                    default: if first { x.createdAt = Date() }; x.status = "published"; x.isActive = true; x.publishAt = nil
                    }
                }
            }
            CnNews.tell(.operPost(p.id, gone: false))
        } catch { CnText.oops(error, "바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요") }
    }
}

private struct CnOpPostDetail: View {
    let post: CnOpPost
    let desk: CnOpDesk
    @Binding var at: String
    @State private var full: J?
    @State private var error: String?
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav

    var body: some View {
        let p = post
        AdDetail("운영 글", items: CnStep.items(desk.list, $at), menu: menu) {
            if !AdLook.desk || !p.live { VStack(alignment: .leading, spacing: 14) {
                if !AdLook.desk { HStack(spacing: 8) { p.tag; if p.status != "scheduled" { Text(p.when).ft(14, .medium, .ftSub).monospacedDigit() } } }
                if !p.live {
                    AdNote(p.status == "scheduled" ? "\(CnText.stamp(p.publishAt))에 저절로 올라가요" : p.status == "draft" ? "임시저장한 글이라 앱에는 안 보여요" : "앱에서 빠져 있어요. 좋아요와 댓글은 그대로 남아 있어요",
                           p.status == "scheduled" ? .gray : .orange)
                }
            }.daJoin(bottom: 14) }
            if let full, full.id.str == p.id {
                CnAppBox {
                    CnAppPost(CnLook(name: p.profile ?? "운영팀", avatar: p.avatar, role: "운영팀", bio: CnProfiles.shared[p.profileId]?.bio, when: p.when, group: p.group,
                                     title: full.title.str, content: full.content.str, images: full.imageUrls.strings, likes: p.stats.likes, comments: p.stats.comments, views: p.stats.views))
                }
                .daJoin(bottom: 26)
            } else if let error { FTErrorView(message: error) { Task { await load() } }.frame(minHeight: 280) } else { AdDetailSkeleton() }
            if p.shown { AdSec("반응") { AdInfo([.init("좋아요", p.stats.likeText), .init("댓글", p.stats.commentText), .init("조회", p.stats.views.comma), .init("테스트 수치", p.test?.text)]) } }
        } foot: {
            FTButton("고치기", .secondary) { nav.push("/admin/operator/posts/\(FTRoutes.escape(p.id))") }
            FTButton(p.action.title, loading: desk.busy == p.id, enabled: desk.busy == nil) { Task { await desk.run(p, p.action.key) } }
        }
        .task(id: p.id) { await load() }
        .onCnNews { news in
            guard case .operPost(let id, let gone) = news, id == p.id else { return }
            if gone { if let pane { pane.close() } else { nav.pop() } } else { Task { await load() } }
        }
    }
    private var menu: [FTMenuItem] {
        post.status == "scheduled" ? [FTMenuItem("예약 취소하기", symbol: "calendar.badge.minus") { Task { await desk.run(post, "unschedule") } }]
            : post.live ? [FTMenuItem("앱 화면으로 보기", symbol: "arrow.up.forward.app") { nav.push("/community/\(FTRoutes.escape(post.id))") }] : []
    }
    private func load() async {
        error = nil
        do {
            let j = try await AdAPI.get("/operator/posts/\(FTRoutes.escape(post.id))")
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.18)) { full = j } }
        } catch { if !Task.isCancelled { self.error = CnText.fail(error, "글을 불러오지 못했어요") } }
    }
}
