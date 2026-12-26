import SwiftUI

struct CnMetric: Identifiable {
    let id: String
    let title: String
    let status: String
    let isActive: Bool
    let createdAt: Date?
    let group: String?
    let isOperator: Bool
    let author: String?
    let stats: CnStats
    let test: CnTest?
    let fixedAt: Date?
    let fixedWhy: String?
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; title = j.title.str; status = j.status.str; isActive = j.isActive.bool; createdAt = j.createdAt.date; group = j.groupName.text
        isOperator = j.isOperator.bool; author = j.authorName.text; stats = CnStats(j.stats); test = CnTest(j.test); fixedAt = j.lastCorrection.at.date; fixedWhy = j.lastCorrection.reason.text
    }
    var tag: AdTag { CnStatus.tag(status, isActive) }
    var live: Bool { status == "published" && isActive }
}

/// 운영 콘텐츠 · 반응 수치 — 글마다 실제 반응 · 조회수 고치기(줄이기만, 까닭 필수) · 테스트 수치(개발 · 스테이징 서버만)
struct CnMetricsPage: View {
    @State private var list = AdList<CnMetric>(limit: 20)
    @State private var kind: String
    @State private var query: String
    private let opening: String
    private var env: CnEnv { .shared }

    init(_ open: AdOpen) { _kind = State(initialValue: open.or("kind", "operator")); _query = State(initialValue: open["q"]); opening = open["open"] }

    var body: some View {
        let q: AdAPI.Query = ["kind": kind, "q": query.isEmpty ? nil : query]
        AdListPage("반응 수치", list: list, key: "\(kind)|\(query)",
                   fetch: { page, limit in try await AdAPI.page("/operator/metrics", q.merging(["page": page, "limit": limit]) { a, _ in a }, CnMetric.init) },
                   unit: "개", search: AdLook.desk ? nil : ("제목 · 본문", $query), open: opening,
                   menu: env.test && !AdLook.desk ? [FTMenuItem("테스트 수치 모두 지우기", symbol: "trash", danger: true) { Task { await resetAll() } }] : [],
                   empty: query.isEmpty ? "아직 게시한 글이 없어요" : "찾는 글이 없어요",
                   blank: AdLook.desk && !query.isEmpty ? FTEmpty("찾는 글이 없어요", button: "모두 보기") { query = "" } : nil, cols: AdLook.desk ? ContentCols.metrics() : []) {
            AdFilterBar {
                CnResetChip(on: !query.isEmpty) { query = "" }
                if AdLook.desk { deskRail } else { CnChoices(options: [("operator", "운영 글", nil), ("all", "모든 글", nil)], value: $kind) }
                if env.test, !AdLook.desk { AdTag("\(env.name) 서버", .orange); CnChipHelp("이 서버의 앱 화면 숫자에만 더해지는 값이에요.") }
            }
        } row: { m in row(m) } detail: { id in
            CnRowDetail(id, list: list, title: "반응 수치", missing: "이 글을 찾지 못했어요") { m, at in CnMetricDetail(metric: m, list: list, at: at).id(m.id) }
        }
            .dim { !$0.live }.desk(hidesCount: env.test, head: env.test ? AnyView(CnServerLine(list: list, name: env.name)) : nil)
            .task { await env.load() }
            .onCnNews { news in if case .operPost = news { Task { await list.refresh(first: 20) } } }
    }

    /// 맥 조절 칸 — 볼 글 · 찾기 · (시험 서버면) 테스트 수치
    @ViewBuilder private var deskRail: some View {
        CnRail(chip: kind == "all" ? "모든 글" : nil, clear: { kind = "operator" }) { DAGroup("볼 글") { DASeg(items: [(value: "operator", label: "운영 글"), (value: "all", label: "모든 글")], value: $kind) } }
        CnRail(chip: query.isEmpty ? nil : "‘\(query)’", clear: { query = "" }) { DAGroup("찾기") { DASearch("제목 · 본문", $query) } }
        if env.test { CnRail { DAGroup("테스트 수치", help: "이 서버의 앱 화면 숫자에만 더해지는 값이에요.") { DAWide("모두 지우기") { Task { await resetAll() } } } } }
    }
    private func row(_ m: CnMetric) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.title).ft(16, .semibold, .ftInk, lh: 1.4).lineLimit(2)
                Text(CnText.join([m.author, m.group, CnText.day(m.createdAt)])).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                Text("좋아요 \(m.stats.likes.comma)\(plus(m.test?.likes)) · 댓글 \(m.stats.commentText)").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                m.tag.padding(.top, 3)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Text("조회 \(m.stats.views.comma)").ft(16, .semibold, .ftInk).monospacedDigit()
                if let n = m.test?.views, n > 0 { Text("+\(n.comma)").ft(13, .medium, .ftHint).monospacedDigit() } else if m.fixedAt != nil { Text("고친 적 있음").ft(13, .medium, .ftHint) }
            }
            .fixedSize()
        }
        .opacity(m.live ? 1 : 0.55)
    }
    private func plus(_ n: Int?) -> String { n.map { $0 > 0 ? "(+\($0.comma))" : "" } ?? "" }

    private func resetAll() async {
        guard await FTDialog.ask("테스트 수치를 모두 지울까요?", "이 서버에 넣은 테스트 좋아요와 조회수가 모두 사라져요. 실제 수치는 그대로예요.", ok: "모두 지우기") else { return }
        do {
            let j = try await AdAPI.post("/test-metrics/reset-all")
            FTToast.show("글 \(j.deleted.int.comma)개의 테스트 수치를 지웠어요")
            await list.again()
        } catch { CnText.oops(error, "지우지 못했어요") }
    }
}

private struct CnMetricDetail: View {
    let metric: CnMetric
    let list: AdList<CnMetric>
    @Binding var at: String
    @State private var views = ""
    @State private var reason = ""
    @State private var testLikes = ""
    @State private var testViews = ""
    @State private var busy = false
    private var env: CnEnv { .shared }
    @Environment(\.ftNav) private var nav

    private var next: Int? { Int(views) }
    private var cut: Int { next.map { metric.stats.views - $0 } ?? 0 }
    private var why: String { CnText.trim(reason) }
    private var typing: Bool { !views.isEmpty || !why.isEmpty }
    private var ok: Bool { next != nil && cut > 0 && why.count >= 5 }

    var body: some View {
        let m = metric, shrinks = next != nil && cut > 0
        AdDetail("반응 수치", items: CnStep.asking(CnStep.items(list, $at), typing)) {
            CnHero(title: m.title, sub: CnText.join([m.author, m.group, CnText.stamp(m.createdAt)]), tag: m.tag)
            AdStats([
                AdStat("좋아요", m.stats.likes, sub: (m.test?.likes ?? 0) > 0 ? "테스트 +\(m.test?.likes.comma ?? "")" : nil),
                AdStat("댓글", m.stats.comments, sub: m.stats.replies > 0 ? "답글 \(m.stats.replies.comma)" : nil),
                AdStat("조회", shrinks ? next : m.stats.views, sub: shrinks ? "\(cut.comma) 줄어요" : (m.test?.views ?? 0) > 0 ? "테스트 +\(m.test?.views.comma ?? "")" : nil, tone: shrinks ? .ftBlueDeep : .ftInk),
            ], columns: 3)
            .inLine().daJoin(bottom: 20)
            if !m.stats.kinds.isEmpty {
                AdSec("좋아요 종류") { CnBars(bars: m.stats.kinds.map { CnBars.Bar(id: $0.name, label: $0.name, value: $0.count, unit: "") }, total: max(1, m.stats.likes)) }
            }
            fix(m)
            if env.test { test(m) }
        } foot: {
            FTButton("글 보기", .secondary) { nav.push(m.isOperator ? "/admin/operator/posts/\(FTRoutes.escape(m.id))" : "/admin/community?open=\(FTRoutes.escape(m.id))") }
            FTButton("조회수 고치기", loading: busy, enabled: ok) { ftHideKeyboard(); Task { await cutViews() } }
        }
        .adUnsaved(typing, ask: CnText.leave)
        .onChange(of: m.test, initial: true) { _, test in testLikes = test.map { "\($0.likes)" } ?? ""; testViews = test.map { "\($0.views)" } ?? "" }
    }

    private func fix(_ m: CnMetric) -> some View {
        AdSec("조회수 고치기", help: "같은 사람이나 봇이 여러 번 센 조회를 빼는 용도예요. 늘리는 건 할 수 없어요.") {
            if AdLook.desk { deskFix(m) } else if m.stats.views == 0 { Text("조회수가 0이라 줄일 게 없어요").ft(15, .medium, .ftHint) } else {
                VStack(alignment: .leading, spacing: 18) {
                    FTField("바꿀 조회수", "\(m.stats.views)", text: digits($views), keyboard: .numberPad, error: next != nil && cut <= 0 ? "지금보다 작은 숫자만 쓸 수 있어요" : nil)
                    VStack(alignment: .leading, spacing: 8) {
                        CnLabel("까닭", required: true, count: "\(why.count)/200", help: "5자 이상 써 주세요. 변경 이력에 남아요.")
                        FTField(nil, "예: 새로고침으로 겹쳐 센 12건", text: $reason, limit: 200)
                    }
                }
            }
            if m.fixedAt != nil { AdInfo([.init("지난번에 고친 때", CnText.stamp(m.fixedAt)), .init("그때 까닭", m.fixedWhy)]) }
        }
    }
    @ViewBuilder private func deskFix(_ m: CnMetric) -> some View {
        if m.stats.views == 0 { Text("조회수가 0이라 줄일 게 없어요").ft(13.5, .regular, DA.mute) } else {
            let bad = next != nil && cut <= 0
            VStack(alignment: .leading, spacing: 16) {
                DAField("바꿀 조회수") {
                    DAInput("\(m.stats.views)", digits($views), bad: bad)
                    if bad { Text("지금보다 작은 숫자만 쓸 수 있어요").ft(12.5, .medium, Color(ft: 0xE5484D)) }
                }
                DAField("까닭", help: "5자 이상 써 주세요. 변경 이력에 남아요.", required: true, count: "\(why.count)/200") { CnLine("예: 새로고침으로 겹쳐 센 12건", $reason, limit: 200) }
            }
        }
    }
    @ViewBuilder private func deskTest(_ m: CnMetric) -> some View {
        CnSplit { DAField("좋아요") { DAInput("0", digits($testLikes)) }; DAField("조회") { DAInput("0", digits($testViews)) } }
        HStack(spacing: 6) {
            DAButton("테스트 수치 넣기", .blue) { putTest(m) }
            if m.test != nil { DAButton("지우기", .line) { dropTest(m) } }
        }
        .disabled(busy)
    }
    private func putTest(_ m: CnMetric) {
        Task { await job("테스트 수치를 넣었어요", "넣지 못했어요") { _ = try await AdAPI.put("/test-metrics/\(FTRoutes.escape(m.id))", ["likes": Int(testLikes) ?? 0, "views": Int(testViews) ?? 0]) } }
    }
    private func dropTest(_ m: CnMetric) {
        Task { await job("테스트 수치를 지웠어요", "지우지 못했어요") { _ = try await AdAPI.delete("/test-metrics/\(FTRoutes.escape(m.id))") } }
    }
    private func test(_ m: CnMetric) -> some View {
        AdSec("테스트 수치", help: "\(env.name) 서버에서만 쓸 수 있어요. 실제 수치는 그대로 두고 이 서버의 앱 화면 숫자에만 더해져요. 인기순과 통계에는 안 들어가요.") {
            if AdLook.desk { deskTest(m) } else {
            HStack(spacing: 10) {
                FTField("좋아요", "0", text: digits($testLikes), keyboard: .numberPad)
                FTField("조회", "0", text: digits($testViews), keyboard: .numberPad)
            }
            HStack(spacing: 8) {
                FTPill(title: "테스트 수치 넣기", height: 38) { putTest(m) }
                if m.test != nil {
                    FTPill(title: "지우기", fg: .ftInk3, bg: .ftFill, height: 38) { dropTest(m) }
                }
            }
            .disabled(busy)
            }
        }
    }
    private func digits(_ text: Binding<String>) -> Binding<String> {
        Binding(get: { text.wrappedValue }, set: { text.wrappedValue = String($0.filter { ("0"..."9").contains($0) }.prefix(9)) })
    }
    private func cutViews() async {
        guard ok, let next else { return }
        guard await FTDialog.ask("조회수를 \(next.comma)으로 바꿀까요?", "지금 \(metric.stats.views.comma)에서 \(cut.comma)만큼 줄어요. 되돌릴 수 없고 변경 이력에 까닭과 함께 남아요.", ok: "바꾸기") else { return }
        await job("조회수를 고쳤어요", "고치지 못했어요") { _ = try await AdAPI.patch("/operator/metrics/\(FTRoutes.escape(metric.id))/views", ["value": next, "reason": why] as [String: Any]) }
        views = ""; reason = ""
    }
    private func job(_ done: String, _ fail: String, _ run: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await run(); FTHaptic.success(); FTToast.show(done); await list.again() }
        catch let error as FTAPI.Failure where error.status == 404 { FTToast.show("이 서버에서는 테스트 수치를 쓸 수 없어요", error: true) }
        catch { CnText.oops(error, fail) }
    }
}

/// 맥 — 시험 서버일 때 건수 줄(오른쪽에 서버 이름)
private struct CnServerLine: View {
    let list: AdList<CnMetric>
    let name: String
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) { Text(list.total.comma).ft(13, .semibold, DA.ink).monospacedDigit(); Text("개").ft(13, .regular, DA.mute) }.opacity(list.loaded ? 1 : 0)
            Spacer(minLength: 8)
            AdTag("\(name) 서버", .orange)
        }
    }
}
