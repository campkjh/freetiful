import SwiftUI

/// 커뮤니티 · 운영 콘텐츠 · 웨딩런의 표 칸 — 웹 admin/community · operator · wedding-run 의 cols 와 같은 폭 · 차례
@MainActor
enum ContentCols {
    // MARK: 커뮤니티

    static func posts() -> [AdCol<CnPostRow>] {
        [
            AdCol("post", "글") { (r: CnPostRow, narrow: Bool) in
                CnPostCell(image: r.image, count: r.imageCount, title: r.title, sub: CnText.join([r.group, CnText.kinds[r.type], r.excerpt]),
                           more: narrow ? CnText.join([r.author?.nickname, CnText.ago(r.createdAt)]) : nil, right: r.reports > 0 ? AdTag("신고 \(r.reports)", .red) : nil)
            },
            AdCol("author", "쓴 사람", .px(200), p: 3) { CnAuthorCell(author: $0.author) },
            AdCol("react", "반응", .px(132), p: 4, align: .trailing) { DATwo("좋아요 \($0.likes.comma) · 댓글 \($0.comments.comma)", "조회 \($0.views.comma)", align: .trailing) },
            AdCol("at", "쓴 때", .px(134), p: 2, align: .trailing) { DATwo(CnText.stamp($0.createdAt), CnText.ago($0.createdAt), align: .trailing) },
            AdCol("on", "보이기", .px(78), align: .trailing, help: "끄면 앱에서 바로 사라져요. 걸려 있던 신고도 함께 처리돼요.") { r in
                DASwitch("\(r.title) 보이기", r.isActive) { CnShow.set(post: r.id, $0, reports: r.reports) }
            },
        ]
    }
    static func comments() -> [AdCol<CnCommentRow>] {
        [
            AdCol("text", "댓글") { (r: CnCommentRow, narrow: Bool) in
                VStack(alignment: .leading, spacing: 1) {
                    CnTagged(text: r.content, lead: r.isReply ? AdTag("답글") : nil, tail: r.reports > 0 ? AdTag("신고 \(r.reports)", .red) : nil)
                    DA2(CnText.join([r.postTitle, r.postActive ? nil : "숨긴 글", r.likes > 0 ? "좋아요 \(r.likes.comma)" : nil]))
                    if narrow { DA2(CnText.join([r.author?.nickname, CnText.ago(r.createdAt)])) }
                }
            },
            AdCol("author", "쓴 사람", .px(210), p: 3) { CnAuthorCell(author: $0.author) },
            AdCol("at", "쓴 때", .px(134), p: 2, align: .trailing) { DATwo(CnText.stamp($0.createdAt), CnText.ago($0.createdAt), align: .trailing) },
            AdCol("on", "보이기", .px(78), align: .trailing, help: "끄면 앱에서 이 댓글만 사라져요. 걸려 있던 신고도 함께 처리돼요.") { r in
                DASwitch("댓글 보이기", r.isActive) { CnShow.set(comment: r.id, $0, reports: r.reports) }
            },
        ]
    }
    static func reports(busy: Bool, handle: @escaping (CnReport, Bool) -> Void) -> [AdCol<CnReport>] {
        [
            AdCol("target", "신고된 것") { (r: CnReport, narrow: Bool) in
                VStack(alignment: .leading, spacing: 1) {
                    Text(CnTagged.loose(r.text)).ft(14, .medium, DA.ink, lh: 1.45).lineLimit(2).accessibilityLabel(r.text)
                    DA2(CnText.join([r.what, r.isComment ? r.postTitle : nil, r.author == nil ? "지워짐" : r.targetActive == false ? "숨김" : nil]))
                    if narrow { DA2(CnText.join([r.reason, CnText.ago(r.createdAt)])) }
                }
            },
            AdCol("why", "까닭", .px(190), p: 2) { r in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) { AdTag(r.reason, r.waiting ? .red : .gray).small(); if r.pending > 1 { AdTag("\(r.pending)건", .orange).small() } }
                    DA2(r.detail ?? "자세한 말은 없어요").help(r.detail ?? "")
                }
            },
            AdCol("author", "쓴 사람", .px(190), p: 4) { CnAuthorCell(author: $0.author) },
            AdCol("by", "신고한 사람", .px(110), p: 5, align: .trailing) { DATwo($0.reporter, CnText.ago($0.createdAt), align: .trailing) },
            AdCol("do", "처리", .px(156), p: 3, align: .trailing) { r in
                if r.waiting {
                    HStack(spacing: 6) {
                        DAButton("숨기기", .blue, small: true, flat: true) { handle(r, true) }.disabled(busy || !r.canHide).opacity(r.canHide ? 1 : 0.45)
                        DAButton("그대로 두기", .line, small: true, flat: true) { handle(r, false) }.disabled(busy)
                    }
                } else { AdTag(r.stateName).small() }
            }.named("처리 단추"),
        ]
    }
    static func members() -> [AdCol<CnMember>] {
        [
            AdCol("nick", "웨딩숲 닉네임") { DAWho($0.nickname, $0.source.own ? "원래 \($0.autoNickname)" : $0.realName, photo: $0.avatar) },
            AdCol("source", "종류", .px(130)) { AdTag($0.source.title, $0.source.tone).small() },
            AdCol("real", "실제 계정", .px(150), p: 3) { DATwo($0.realName ?? "—", CnText.role($0.role)) },
            AdCol("act", "활동", .px(150), p: 2, align: .trailing) { DATwo("글 \($0.posts.comma) · 댓글 \($0.comments.comma)", $0.lastActiveAt == nil ? "활동 없음" : CnText.ago($0.lastActiveAt), align: .trailing) },
        ]
    }

    // MARK: 운영 콘텐츠

    static func operPosts(_ desk: CnOpDesk) -> [AdCol<CnOpPost>] {
        [
            AdCol("post", "글") { (p: CnOpPost, narrow: Bool) in
                CnPostCell(image: p.image, count: p.imageCount, title: p.title, sub: CnText.join([p.group, p.excerpt]), more: narrow ? p.when : nil, moreTag: narrow ? p.tag : nil)
            },
            AdCol("status", "상태", .px(190), p: 2) { p in VStack(alignment: .leading, spacing: 2) { p.tag.small(); DA2(p.when).monospacedDigit() } },
            AdCol("profile", "운영 프로필", .px(170), p: 4) { p in if let name = p.profile { DAWho(name, photo: p.avatar, size: 28) } else { DA1("—", color: DA.text) } },
            AdCol("react", "반응", .px(140), p: 3, align: .trailing) { p in
                if p.shown { DATwo("좋아요 \(p.stats.likes.comma) · 댓글 \(p.stats.comments.comma)", "조회 \(p.stats.views.comma)" + (p.test.map { " · 테스트 +\($0.views.comma)" } ?? ""), align: .trailing) } else { DA1("—", color: DA.text) }
            },
            AdCol("do", "", .px(96), p: 5, align: .trailing) { p in
                DAButton(p.action.short, p.live ? .line : .blue, small: true, busy: desk.busy == p.id, flat: true) { Task { await desk.run(p, p.action.key) } }.disabled(desk.busy != nil)
            }.named("빠른 단추"),
        ]
    }
    static func profiles(_ list: AdList<CnProfile>) -> [AdCol<CnProfile>] {
        [
            AdCol("who", "운영 프로필") { p in
                HStack(spacing: 11) {
                    DAWho(p.nickname, p.bio ?? "소개가 없어요", photo: p.avatar).frame(maxWidth: .infinity, alignment: .leading)
                    if !p.isActive { AdTag("쉬는 중").small() }
                }
            },
            AdCol("posts", "글", .px(170), p: 2, align: .trailing) { DATwo("게시 \($0.count("published").comma)", "예약 \($0.count("scheduled")) · 임시 \($0.count("draft")) · 비공개 \($0.count("private"))", align: .trailing) },
            AdCol("last", "마지막 글", .px(134), p: 3, align: .trailing) { DA1($0.lastPostAt == nil ? "—" : CnText.stamp($0.lastPostAt), color: DA.text).monospacedDigit() },
            AdCol("on", "쓰기", .px(72), align: .trailing, help: "끄면 이 이름으로 새 글을 쓸 수 없어요. 이미 올린 글은 그대로 보여요.") { p in
                DASwitch("\(p.nickname) 쓰기", p.isActive) { on in Task { await list.toggle(p, on) } }
            },
        ]
    }
    static func metrics() -> [AdCol<CnMetric>] {
        [
            AdCol("post", "글") { (m: CnMetric, narrow: Bool) in
                VStack(alignment: .leading, spacing: 1) {
                    DA1(m.title, bold: true)
                    DA2(CnText.join([m.author, m.group, CnText.day(m.createdAt)]))
                    if narrow { DA2("좋아요 \(m.stats.likes.comma) · 댓글 \(m.stats.comments.comma)").monospacedDigit() }
                }
            },
            AdCol("status", "상태", .px(104), p: 3) { $0.tag.small() },
            AdCol("likes", "좋아요", .px(90), p: 2, align: .trailing) { DATwo($0.stats.likes.comma, plus($0.test?.likes), align: .trailing) },
            AdCol("comments", "댓글", .px(90), p: 2, align: .trailing) { DATwo($0.stats.comments.comma, $0.stats.replies > 0 ? "답글 \($0.stats.replies.comma)" : nil, align: .trailing) },
            AdCol("views", "조회", .px(110), align: .trailing) { DATwo($0.stats.views.comma, plus($0.test?.views) ?? ($0.fixedAt == nil ? nil : "고친 적 있음"), align: .trailing) },
        ]
    }
    private static func plus(_ n: Int?) -> String? { n.flatMap { $0 > 0 ? "+\($0.comma)" : nil } }

    static func history() -> [AdCol<CnAudit>] {
        [
            AdCol("what", "바꾼 것") { (r: CnAudit, narrow: Bool) in
                VStack(alignment: .leading, spacing: 1) {
                    DA1(r.title, bold: true)
                    if !r.summary.isEmpty { DA2(r.summary) }
                    if narrow { DA2("\(r.who) · \(CnText.stamp(r.createdAt))").monospacedDigit() }
                }
            },
            AdCol("why", "까닭", .px(220), p: 4) { r in Text(r.reason ?? "—").ft(12.5, .regular, DA.mute, lh: 1.45).lineLimit(2).help(r.reason ?? "") },
            AdCol("who", "관리자", .px(150), p: 2) { DATwo($0.who, $0.adminName == nil ? nil : $0.adminEmail) },
            AdCol("at", "때", .px(134), p: 3, align: .trailing) { DA1(CnText.stamp($0.createdAt), color: DA.text).monospacedDigit() },
        ]
    }

    // MARK: 웨딩런

    static func runs(_ desk: CnRunDesk, leaving: Bool) -> [AdCol<CnRun>] {
        [
            AdCol("who", "플레이어") { DATwo($0.who, CnText.stamp($0.createdAt), bold: true) },
            AdCol("score", "점수", .px(116), align: .trailing) { DATwo($0.score.comma, "초당 \($0.rateText)", bold: true, align: .trailing) },
            AdCol("road", "간 곳", .px(170), p: 3) { DATwo($0.road, $0.time) },
            AdCol("got", "모은 것", .px(130), p: 5, align: .trailing) { DATwo("하트 \($0.hearts.comma)", "봉투 \($0.envelopes.comma)", align: .trailing) },
            AdCol("state", "상태", .px(176), p: 2) { r in VStack(alignment: .leading, spacing: 2) { r.tag.small(); if r.hidden, !r.why.isEmpty { DA2(r.why).help(r.why) } } },
            AdCol("do", "", .px(150), p: 4, align: .trailing) { r in
                if r.hidden {
                    HStack(spacing: 6) {
                        DAButton("반영", .blue, small: true, flat: true) { Task { _ = await desk.publish(r, leaving: leaving) } }
                        if r.held { DAButton("보류 유지", .line, small: true, flat: true) { Task { _ = await desk.keep(r, leaving: leaving) } } }
                    }
                    .disabled(desk.busy)
                }
            }.named("처리 단추"),
        ]
    }
}

// MARK: - 칸 조각

/// 사진 44 + 제목 · 한 줄 설명(좁으면 한 줄 더) … 오른쪽 작은 이름표
struct CnPostCell: View {
    let image: String?
    let count: Int
    let title: String
    let sub: String
    var more: String?
    var moreTag: AdTag?
    var right: AdTag?
    var body: some View {
        HStack(spacing: 12) {
            CnThumb(src: image, count: count, size: 44)
            VStack(alignment: .leading, spacing: 1) {
                DA1(title, bold: true)
                if !sub.isEmpty { DA2(sub) }
                if let more { HStack(spacing: 4) { moreTag?.small(); DA2(more).monospacedDigit() } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            right?.small()
        }
    }
}
/// 쓴 사람 — 사진 36 + 닉네임 / 실명 · 역할, 줄에 올리면 오른쪽 끝에 연필
struct CnAuthorCell: View {
    let author: CnAuthor?
    @Environment(\.daRowOver) private var over
    var body: some View {
        if let author {
            HStack(spacing: 5) {
                DAWho(author.nickname, author.sub, photo: author.avatar).frame(maxWidth: .infinity, alignment: .leading)
                if author.canRename { CnPen(author: author).opacity(over ? 1 : 0) }
            }
        } else { DA1("—", color: DA.text) }
    }
}
/// 두 줄까지 흐르는 글 — 앞뒤에 작은 이름표가 글과 함께 흐른다. 줄은 웹(break-word)처럼 글자 사이에서도 넘어간다
struct CnTagged: View {
    let text: String
    var lead: AdTag?
    var tail: AdTag?
    @Environment(\.displayScale) private var scale
    @Environment(\.daOff) private var off
    var body: some View {
        let a = lead.flatMap(picture), b = tail.flatMap(picture)
        var line = Text("")
        if let a { line = Text("\(line)\(gap(a, .lead)) ") }
        line = Text("\(line)\(Text(CnTagged.loose(text)))")
        if let b { line = Text("\(line) \(gap(b, .tail))") }
        return line.ft(14, .medium, off ? DA.dis : DA.ink, lh: 1.45).lineLimit(2).textRenderer(CnTagPen(lead: a, tail: b))
            .accessibilityLabel([lead?.text, text, tail?.text].compactMap { $0 }.joined(separator: " "))
    }
    /// 이름표가 앉을 빈자리(높이가 거의 없어 줄 높이가 늘지 않는다)
    private func gap(_ pic: UIImage, _ at: CnTagSpot.At) -> Text { Text(Image(uiImage: Self.blank(pic.size.width))).customAttribute(CnTagSpot(at: at)) }
    @MainActor private static var blanks: [CGFloat: UIImage] = [:]
    private static func blank(_ w: CGFloat) -> UIImage {
        if let old = blanks[w] { return old }
        let pic = UIGraphicsImageRenderer(size: CGSize(width: w, height: 1)).image { _ in }
        blanks[w] = pic
        return pic
    }
    /// 글자 사이 어디서나 줄이 넘어가게
    static func loose(_ text: String) -> String {
        var out = ""
        for c in text { if let u = c.unicodeScalars.first, (0xAC00...0xD7A3).contains(u.value), let last = out.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) { out += "\u{200B}" }; out.append(c) }
        return out
    }
    /// 이름표 그림(같은 이름표는 한 번만 그린다)
    @MainActor private static var drawn: [String: UIImage] = [:]
    private func picture(_ tag: AdTag) -> UIImage? {
        let key = "\(tag.text)|\(tag.tone)|\(scale)"
        if Self.drawn[key] == nil {
            let r = ImageRenderer(content: tag.small())
            r.scale = max(2, scale)
            Self.drawn[key] = r.uiImage
        }
        return Self.drawn[key]
    }
}
private struct CnTagSpot: TextAttribute {
    enum At { case lead, tail }
    let at: At
}
/// 빈자리에 이름표를 그린다 — 두 줄을 넘어 잘린 이름표는 자리도 없어서 안 그려진다
private struct CnTagPen: TextRenderer {
    var lead: UIImage?
    var tail: UIImage?
    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0) }
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout {
            let box = line.typographicBounds.rect
            for run in line {
                if let spot = run[CnTagSpot.self] {
                    guard let pic = spot.at == .lead ? lead : tail else { continue }
                    ctx.draw(Image(uiImage: pic), in: CGRect(x: run.typographicBounds.rect.minX, y: box.midY - pic.size.height / 2, width: pic.size.width, height: pic.size.height))
                } else { ctx.draw(run) }
            }
        }
    }
}
