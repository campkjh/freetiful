import SwiftUI

/// 리뷰 한 건(GET /admin/reviews)
struct OpsReview: Identifiable {
    let id: String
    var name: String
    var comment: String
    var day: String
    let written: Date?
    let proId: String?
    let pro: String
    let rating: Double
    let anonymous: Bool
    let visible: Bool
    let byAdmin: Bool
    let event: String?
    let eventDate: String?
    let eventTime: String
    let place: String?
    let amount: Int?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.reviewerName.str; comment = j.comment.str; written = j.createdAt.date; day = j.createdAt.date.map { AdText.ymd($0) } ?? String(j.createdAt.str.prefix(10))
        proId = j.proProfileId.text; pro = j.proName.str; rating = j.avgRating.d ?? 0; anonymous = j.isAnonymous.bool; visible = j.isVisible.b ?? true; byAdmin = j.adminCreated.bool
        event = j.eventTitle.text; place = j.eventLocation.text; amount = j.amount.i
        let date = j.eventDate.str
        eventDate = date.isEmpty ? nil : date.count > 10 ? j.eventDate.date.map { AdText.ymd($0) } : date
        let time = j.eventTime.str
        eventTime = time.range(of: "^\\d{1,2}:\\d{2}", options: .regularExpression) != nil ? String(time.prefix(5)) : OpsText.clock(j.eventTime.date)
    }
    static let fromHelp = "관리자 = 어드민에서 대신 올린 리뷰, 회원 = 고객이 앱에서 직접 쓴 리뷰예요."
    /// 이름표에 쓰는 이름
    var who: String { name.isEmpty ? "익명" : name }
    var when: String { [eventDate.map { AdText.day(AdText.date($0)) }, eventTime].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
}

/// 리뷰 관리 — 줄을 누르면 앱에 보이는 모양을 보며 이름 · 내용 · 날짜를 고친다(칸을 벗어나면 저절로 저장 · 되돌리기)
struct ReviewsPage: View {
    @State private var list = AdList<OpsReview>(limit: 20)
    @State private var range: AdRange
    @State private var writing: Bool
    private let opening: String
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen

    init(_ open: AdOpen) {
        _range = State(initialValue: OpsRange.of(open, [], OpsRange.all))
        _writing = State(initialValue: open["new"] == "1")
        opening = open["open"]
    }

    var body: some View {
        let q: AdAPI.Query = ["startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to]
        AdListPage("리뷰 관리", list: list, key: "\(range.from)|\(range.to)",
                   fetch: { page, limit in try await AdAPI.page("/reviews", q.merging(["page": page, "limit": limit]) { a, _ in a }, OpsReview.init) },
                   unit: "개", open: opening, menu: [FTMenuItem("엑셀 내려받기", symbol: "square.and.arrow.down") { Task { await excel() } }],
                   items: [FTBarItem("new", .symbol("plus"), "리뷰 올리기", strong: AdLook.desk) { nav.push("/admin/reviews/new") }],
                   empty: range.isAll ? "아직 리뷰가 없어요" : "이 기간에 쓴 리뷰가 없어요", blank: AdLook.desk ? blank : nil, cols: AdLook.desk ? OpsCols.reviews : []) {
            AdFilterBar { AdRangeChip($range, name: "작성한 날") }
        } row: { r in
            ReviewRow(review: r).opsActs([OpsAct("지우기", "trash", main: true) { Task { await list.drop(r) } }]
                + (r.proId.map { id in [OpsAct("사회자 보기", "person", swipe: false) { nav.push("/admin/pros?open=\(FTRoutes.escape(id))") }] } ?? []))
        } detail: { id in ReviewDetail(id, list: list) }
            .dim { !$0.visible }
            .opsSwipes()
            .onChange(of: screen?.isVisible ?? true) { _, on in if on, ReviewWriteScreen.sent { ReviewWriteScreen.sent = false; Task { await list.again() } } }
            .onAppear { if writing { writing = false; DispatchQueue.main.async { nav.push("/admin/reviews/new") } } }
    }

    /// 맥의 빈 화면
    private var blank: FTEmpty {
        range.isAll ? FTEmpty("아직 리뷰가 없어요", "따로 받은 후기가 있으면 대신 올려 주세요", button: "리뷰 올리기") { nav.push("/admin/reviews/new") } : FTEmpty("이 기간에 쓴 리뷰가 없어요", button: "모두 보기") { range = .all }
    }
    private func excel() async {
        do {
            let rows = try await list.all().enumerated().map { (no: $0.offset + 1, r: $0.element) }
            AdExcel.share("admin-reviews", rows, [
                .init("순번") { "\($0.no)" }, .init("리뷰ID") { $0.r.id }, .init("작성자") { $0.r.anonymous ? "익명" : $0.r.name }, .init("사회자") { $0.r.pro },
                .init("평점") { String(format: "%.1f", $0.r.rating) }, .init("내용") { $0.r.comment }, .init("행사명") { $0.r.event }, .init("행사일") { FTDate.text(AdText.date($0.r.eventDate ?? ""), "yyyy. M. d.") },
                .init("행사시간") { $0.r.eventTime }, .init("행사장소") { $0.r.place }, .init("금액") { $0.r.amount.map(String.init) }, .init("리뷰일") { FTDate.text($0.r.written, "yyyy. M. d. HH:mm:ss") },
                .init("관리자등록") { $0.r.byAdmin ? "Y" : "N" }, .init("익명") { $0.r.anonymous ? "Y" : "N" }, .init("노출") { $0.r.visible ? "Y" : "N" },
            ])
        } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
    }
}

extension AdList where Row == OpsReview {
    /// 지웠으면 true
    @discardableResult func drop(_ r: OpsReview) async -> Bool {
        guard await FTDialog.ask("이 리뷰를 지울까요?", "\(r.who)님이 \(r.pro)님에게 쓴 리뷰예요. 지우면 되돌릴 수 없어요.", ok: "지우기") else { return false }
        do {
            _ = try await AdAPI.delete("/reviews/\(FTRoutes.escape(r.id))")
            withAnimation(.ftSpring) { remove(r.id) }
            FTToast.show("지웠어요")
            return true
        } catch {
            if let text = OpsText.fail(error, "지우지 못했어요") { FTToast.show(text, error: true) }
            return false
        }
    }
}

private struct ReviewRow: View {
    let review: OpsReview
    var body: some View {
        let r = review
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    Image(systemName: "star.fill").font(.system(size: 12)).foregroundStyle(Color.ftStar)
                    Text(String(format: "%.1f", r.rating)).ft(16, .semibold, .ftInk).monospacedDigit()
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("평점 \(String(format: "%.1f", r.rating))")
                Text(r.who).ft(16, .semibold, .ftInk).lineLimit(1)
                AdTag(r.byAdmin ? "관리자" : "회원", r.byAdmin ? .blue : .gray)
                if !r.visible { AdTag("숨김", .orange) }
                Spacer(minLength: 4)
                Text(FTDate.text(r.written, "yy.MM.dd")).ft(13, .medium, .ftHint).monospacedDigit().fixedSize()
            }
            Text(r.comment.isEmpty ? "내용이 없어요" : r.comment).ft(15, .medium, .ftSub, lh: 1.47).lineLimit(2)
            Text([r.pro.isEmpty ? nil : "\(r.pro) 사회자", r.event, r.when.isEmpty ? nil : r.when].compactMap { $0 }.joined(separator: " · ")).ft(13, .medium, .ftHint, lh: 1.4).lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(r.visible ? 1 : 0.5)
    }
}

/// 앱 리뷰 목록의 한 줄 모양
struct ReviewCard: View {
    let name: String
    let anonymous: Bool
    let rating: Double
    let day: String
    let comment: String
    var badge = ""
    /// 앱이 이름을 가리는 규칙 그대로(FTReview)
    private var masked: String { anonymous ? "익명" : name.isEmpty ? "고객" : "\(name.prefix(1))**" }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("🚀").font(.system(size: 17)).frame(width: 34, height: 34).background(Color.ftFill, in: Circle()).accessibilityHidden(true)
                Text(masked).ft(15, .semibold, .ftInk)
            }
            HStack(spacing: 6) {
                FTStars(rating: rating, size: 14)
                Text(String(format: "%.1f", rating)).ft(14, .bold, .ftInk).monospacedDigit()
                Text(day.replacingOccurrences(of: "-", with: ".")).ft(13, .medium, .ftHint).monospacedDigit()
            }
            Text(comment.isEmpty ? "여기에 리뷰 내용이 보여요" : comment).ft(15, .medium, comment.isEmpty ? .ftMute : .ftInk2, lh: 1.6)
            if !badge.isEmpty { Text(badge).ft(13, .medium, .ftSub).padding(.horizontal, 10).padding(.vertical, 6).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous)) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.15), value: anonymous)
    }
}

// MARK: - 상세

private struct ReviewDetail: View {
    let list: AdList<OpsReview>
    @State private var at: String
    @Environment(\.ftNav) private var nav
    @Environment(\.adPane) private var pane
    init(_ id: String, list: AdList<OpsReview>) { self.list = list; _at = State(initialValue: id) }

    var body: some View {
        let row = list[at]
        AdDetail("리뷰", items: OpsStep.items(list, $at), menu: AdLook.desk ? row.map { r in [FTMenuItem("리뷰 지우기", symbol: "trash") { drop(r) }] } ?? [] : [], follow: at) {
            if let r = row { ReviewEdit(r: r, list: list) } else if list.loaded { FTEmpty("이 리뷰를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            // 맥은 웹처럼 머리의 ⋯ 안에
            if let r = row, !AdLook.desk { FTButton("리뷰 지우기", .secondary) { drop(r) } }
        }
        .id(at)
        .opsUndoHost()
    }
    private func drop(_ r: OpsReview) { Task { if await list.drop(r) { if let pane { pane.close() } else { nav.pop() } } } }
}

/// 위는 앱에 보이는 모양, 아래 칸을 고치면 바로 비친다
private struct ReviewEdit: View {
    let r: OpsReview
    let list: AdList<OpsReview>
    @State private var name: String
    @State private var comment: String
    @State private var undo = OpsUndo()
    @Environment(\.ftNav) private var nav

    init(r: OpsReview, list: AdList<OpsReview>) {
        self.r = r; self.list = list
        _name = State(initialValue: r.name); _comment = State(initialValue: r.comment)
    }
    private enum Field: String { case reviewerName, comment, createdAt
        var done: String { switch self { case .reviewerName: "이름을 고쳤어요"; case .comment: "내용을 고쳤어요"; case .createdAt: "날짜를 고쳤어요" } }
    }

    var body: some View {
        Group { if AdLook.desk { desk } else { phone } }
        .onChange(of: r.name) { _, next in name = next }
        .onChange(of: r.comment) { _, next in comment = next }
        .onDisappear { saveName(); save(.comment, comment) }
        .opsUndo(undo)
    }
    private var desk: some View { ReviewDeskEdit(r: r, name: $name, comment: $comment, saveName: saveName, saveComment: { save(.comment, comment) }, saveDay: { save(.createdAt, $0) }) }
    private var phone: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    AdTag(r.byAdmin ? "관리자가 올렸어요" : "회원이 썼어요", r.byAdmin ? .blue : .gray)
                    if !r.visible { AdTag("앱에 안 보여요", .orange) }
                    if r.anonymous { AdTag("익명") }
                    AdHelp(OpsReview.fromHelp)
                }
                ReviewCard(name: name, anonymous: r.anonymous, rating: r.rating, day: r.day, comment: comment)
                    .padding(18).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.ftLine))
            }
            AdSec("고치기", help: "칸을 벗어나면 저절로 저장돼요.") {
                VStack(alignment: .leading, spacing: 18) {
                    FTField("작성자", r.anonymous ? "익명" : "이름", text: $name, limit: 30).opsLeave { saveName() }
                    VStack(alignment: .trailing, spacing: 0) {
                        FTTextArea("내용", text: $comment).opsLeave { save(.comment, comment) }
                        Text("\(comment.count)자").ft(13, .regular, .ftHint).monospacedDigit()
                    }
                    FTDateField(label: "작성한 날", placeholder: "날짜", date: Binding(get: { AdText.date(r.day) }, set: { if let day = $0 { save(.createdAt, AdText.ymd(day)) } }))
                }
            }
            AdSec("행사") { if let id = r.proId { FTPill(title: "사회자 보기") { nav.push("/admin/pros?open=\(FTRoutes.escape(id))") } } } content: {
                AdInfo([.init("사회자", r.pro), .init("행사", r.event), .init("날짜", r.when.isEmpty ? nil : r.when), .init("장소", r.place), .init("금액", (r.amount ?? 0) > 0 ? AdText.won(r.amount ?? 0) : nil)])
            }
        }
    }

    /// 서버는 빈 이름을 받지 않는다 — 비우고 나가면 있던 이름으로
    private func saveName() {
        let next = name.trimmingCharacters(in: .whitespaces)
        if next.isEmpty { name = r.name } else { save(.reviewerName, next) }
    }
    private func put(_ field: Field, _ value: String) {
        list.patch(r.id) { row in
            switch field { case .reviewerName: row.name = value; case .comment: row.comment = value; case .createdAt: row.day = value }
        }
    }
    private func save(_ field: Field, _ value: String, back: Bool = false) {
        guard let now = list[r.id] else { return }
        let was = switch field { case .reviewerName: now.name; case .comment: now.comment; case .createdAt: now.day }
        guard value != was else { return }
        put(field, value)
        Task {
            do {
                _ = try await AdAPI.patch("/reviews/\(FTRoutes.escape(r.id))", [field.rawValue: value])
                if back { FTToast.show("되돌렸어요") } else { undo.show(field.done) { save(field, was, back: true) } }
            } catch {
                put(field, was)
                if let text = OpsText.fail(error, "저장하지 못했어요") { FTToast.show(text, error: true) }
            }
        }
    }
}
