import SwiftUI

/// 운영 · 분석의 표 칸 — 웹 admin/alimtalk · welcome-mission · secret · reviews · landing-analytics 의 cols 와 같은 폭 · 차례
@MainActor
enum OpsCols {
    static let alim: [AdCol<OpsAlim>] = [
        AdCol("who", "받는 사람") { a, narrow in
            VStack(alignment: .leading, spacing: 1) {
                DATwo(a.who, a.phone + (a.accounts > 1 ? " · 같은 번호 계정 \(a.accounts)개" : ""), bold: true)
                if narrow { DA2(a.label) }
            }
        },
        AdCol("role", "구분", .px(84), p: 4) { a in if let role = a.userRole { AdTag(OpsText.role(role)) } else { DA1("—", color: DA.text) } },
        AdCol("kind", "알림톡", .px(190), p: 2) { DATwo($0.label, $0.kindNote) },
        AdCol("result", "결과", .px(200)) { a in VStack(alignment: .leading, spacing: 1) { a.tag.small(); DA2(a.outcome).help(a.reason ?? "") } },
        AdCol("at", "보낸 때", .px(134), p: 3, align: .trailing) { DATwo(AdText.time($0.sent), $0.providerName, align: .trailing) },
    ]

    static func claims(_ desk: OpsDesk<OpsClaim>) -> [AdCol<OpsClaim>] {
        [
            AdCol("who", "회원") { c, narrow in
                VStack(alignment: .leading, spacing: 1) {
                    DATwo(c.name, [c.email, c.isPro ? "사회자" : nil].compactMap { $0 }.joined(separator: " · "), bold: true)
                    if narrow { DA2("\(c.bank) \(c.account)") }
                }
            },
            AdCol("bank", "보낼 계좌", .px(220), p: 2) { c in
                VStack(alignment: .leading, spacing: 1) {
                    OpsCopy(text: "\(c.bank) \(c.account)", done: "계좌를 복사했어요")
                    HStack(spacing: 0) { DA2(c.holder); if c.differs { DA2(" · 회원 이름과 달라요", color: AdTone.red.fg) } }
                }
            },
            AdCol("phone", "연락처", .px(130), p: 4) { DATel($0.phone) },
            AdCol("at", "신청한 때", .px(134), p: 3, align: .trailing) { DA1(AdText.time($0.created), color: DA.text).monospacedDigit() },
            AdCol("status", "상태", .px(124)) { c in state(c.tag, c.status == "paid" ? c.doneAt.map(AdText.time) : c.status == "rejected" ? c.note : nil) },
            AdCol("do", "", .px(142), p: 4, align: .trailing) { c in
                if c.status == "pending" { acts("보냈어요", desk.busy) { Task { await desk.pay(c) } } no: { desk.reject(c) } } else { back(desk.busy) { Task { await desk.undo(c) } } }
            }.named("처리 단추"),
        ]
    }
    static func secret(_ desk: OpsDesk<OpsEntry>) -> [AdCol<OpsEntry>] {
        [
            AdCol("insta", "인스타그램") { e in VStack(alignment: .leading, spacing: 1) { OpsLink(text: "@\(e.insta)", bold: true) { e.openInstagram() }.help("인스타그램에서 열기"); DA2(e.name) } },
            AdCol("who", "회원", .px(210), p: 3) { e in DATwo(e.name, [e.email, e.isPro ? "사회자" : nil].compactMap { $0 }.joined(separator: " · ")) },
            AdCol("phone", "연락처", .px(130), p: 4) { DATel($0.phone) },
            AdCol("at", "응모한 때", .px(134), p: 2, align: .trailing) { DA1(AdText.time($0.created), color: DA.text).monospacedDigit() },
            AdCol("status", "상태", .px(124)) { e in state(e.tag, e.status == "won" ? e.doneAt.map(AdText.time) : e.status == "rejected" ? e.note : nil) },
            AdCol("do", "", .px(128), p: 4, align: .trailing) { e in
                if e.status == "entered" { acts("당첨", desk.busy) { Task { await desk.win(e) } } no: { desk.reject(e) } } else { back(desk.busy) { Task { await desk.undo(e) } } }
            }.named("처리 단추"),
        ]
    }
    private static func state(_ tag: AdTag, _ sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) { tag.small(); if let sub, !sub.isEmpty { DA2(sub).monospacedDigit().help(sub) } }
    }
    private static func acts(_ yes: String, _ busy: Bool, _ go: @escaping () -> Void, no: @escaping () -> Void) -> some View {
        HStack(spacing: 6) { DAButton(yes, .blue, small: true, flat: true, action: go); DAButton("반려", .line, small: true, flat: true, action: no) }.disabled(busy)
    }
    private static func back(_ busy: Bool, _ go: @escaping () -> Void) -> some View { DAButton("되돌리기", .line, small: true, flat: true, action: go).disabled(busy) }

    static let reviews: [AdCol<OpsReview>] = [
        AdCol("who", "리뷰") { r in
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 9) {
                    HStack(spacing: 3) { OpsStar(13); DA1(String(format: "%.1f", r.rating), bold: true).monospacedDigit() }.fixedSize()
                    DA1(r.who, bold: true)
                }
                DA2(r.comment.isEmpty ? "내용이 없어요" : r.comment.replacingOccurrences(of: "\n", with: " "))
            }
        },
        AdCol("pro", "사회자", .px(92), p: 2) { DA1($0.pro.isEmpty ? "—" : $0.pro) },
        AdCol("event", "행사", .px(176), p: 4) { r in
            if r.event != nil || r.eventDate != nil { DATwo(r.event ?? "행사", [r.when.isEmpty ? nil : r.when, r.place].compactMap { $0 }.joined(separator: " · ")) } else { DA1("—", color: DA.text) }
        },
        AdCol("from", "구분", .px(92), p: 3, help: OpsReview.fromHelp) { r in
            HStack(spacing: 0) { AdTag(r.byAdmin ? "관리자" : "회원", r.byAdmin ? .blue : .gray); if !r.visible { AdTag("숨김", .orange) } }
        },
        AdCol("at", "작성한 날", .px(104), align: .trailing) { DA1(AdText.day(AdText.date($0.day)), color: DA.text).monospacedDigit() },
    ]

    /// most = 가장 많은 방문자(비중 막대의 끝)
    static func pages(_ most: Double) -> [AdCol<OpsPageRow>] {
        [
            AdCol("page", "화면") { row, narrow in PageCell(row: row, narrow: narrow) },
            AdCol("visitors", "방문자", .px(150), p: 2, align: .trailing, help: "같은 기기는 기간 안에 여러 번 와도 1명이에요.") { row in
                if row.tier == .none { DA1("—", color: DA.text) } else {
                    VStack(alignment: .trailing, spacing: 1) {
                        DA1("\(row.visitors.comma)명", bold: true).monospacedDigit()
                        OpsTrend.line(OpsText.pct(row.share) + " ", row.visitors, row.before).ft(12.5, .regular, DA.mute).monospacedDigit().lineLimit(1).frame(minHeight: 18)
                        GeometryReader { box in Capsule().fill(DA.frame).overlay(alignment: .trailing) { Capsule().fill(Color(ft: 0x7DB4FF)).frame(width: max(2, box.size.width * Double(row.visitors) / most)) } }.frame(height: 4).padding(.top, 5)
                    }
                }
            },
            AdCol("views", "페이지뷰", .px(104), p: 4, align: .trailing) { row in if row.visitors > 0 { DATwo("\(row.views.comma)회", row.perVisitor, align: .trailing) } else { DA1("—", color: DA.text) } },
            AdCol("stay", "평균 체류", .px(110), p: 3, align: .trailing, help: "화면이 실제로 보이던 시간이에요. 다른 앱이나 탭으로 가면 멈추고, 30분까지만 세요.") { row in
                if let stay = row.stay { DATwo(stay, "중간값 \(OpsPageRow.dur(row.medianMs))", align: .trailing) } else { DA1("—", color: DA.text) }
            },
            AdCol("bounce", "바로 나감", .px(110), p: 5, align: .trailing, help: "이 화면으로 들어와서 다른 화면을 안 보고 나간 비율이에요.") { row in
                if let out = row.bounceText { DATwo(out, "첫 화면 \(row.entries.comma)회", align: .trailing) } else { DA1("—", color: DA.text) }
            },
            AdCol("pic", "", .px(68), align: .trailing) { PagePicCell(src: $0.meta.image) }.named("화면 그림"),
        ]
    }
}

/// 순위 · 이름과 등급 · 어떤 화면 · 주소(ad3-pagecell)
private struct PageCell: View {
    let row: OpsPageRow
    let narrow: Bool
    var body: some View {
        let meta = row.meta
        HStack(spacing: 12) {
            Text(row.rank > 0 ? "\(row.rank)" : "—").ft(15, .semibold, row.tier == .main ? .ftBlue : DA.mute).monospacedDigit().frame(width: 22)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) { Text(meta.name).ft(14.5, .semibold, DA.ink).lineLimit(1).frame(minHeight: 21); row.tag.small() }
                DA2(meta.known ? meta.desc : "아직 이름을 붙이지 않은 화면이에요").padding(.top, 1)
                Text(meta.url).ft(12, .regular, DA.dis).lineLimit(1).frame(minHeight: 17)
                if narrow { DA2("\(row.visitors.comma)명 · 평균 \(row.stay ?? "—")").monospacedDigit().padding(.top, 1) }
            }
        }
    }
}
/// 화면 그림 48×68 r9
private struct PagePicCell: View {
    let src: String?
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Group { if let src { FTImage(src, side: 90, anchor: .top, placeholder: Color(ft: 0xF4F4F6)) } else { Color(ft: 0xF4F4F6).overlay { Mo("picture", 18, DA.off) } } }
            .frame(width: 48, height: 68).clipShape(shape).overlay { shape.strokeBorder(Color(ft: 0x14183C).opacity(0.07), lineWidth: 1) }
            // 이 칸만 위아래 7
            .padding(.vertical, -3).accessibilityHidden(true)
    }
}

/// 앞 기간과 견준 글 — 늘면 초록, 줄면 빨강
enum OpsTrend {
    static func text(_ now: Double, _ was: Double?) -> Text? {
        guard let word = OpsPageRow.trend(now, was) else { return nil }
        return word == "그대로" ? Text(word) : Text(word).foregroundStyle(word.hasPrefix("-") ? AdTone.red.fg : AdTone.green.fg)
    }
    static func line(_ head: String, _ now: Int, _ was: Int?) -> Text { text(Double(now), was.map(Double.init)).map { Text("\(head)\($0)") } ?? Text(head) }
}
