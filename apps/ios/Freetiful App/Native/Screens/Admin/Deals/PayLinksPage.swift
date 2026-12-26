import SwiftUI

/// 결제 링크 한 장(GET /admin/pay-links) — 상태는 서버가 정한 그대로
struct AdPayLink: Identifiable {
    struct Pay: Identifiable {
        let id: String, name: String, phone: String, status: String, amount: Int, method: String?, receipt: String?, paidAt: Date?, due: Date?, refunded: Int, refundedAt: Date?, reason: String?
        init?(_ j: J) {
            guard let id = j.id.text else { return nil }
            self.id = id; name = j.name.str; phone = j.phone.str; status = j.status.str; amount = j.amount.int; method = j.method.text; receipt = j.receiptUrl.text; paidAt = j.paidAt.date; due = j.vaDue.date
            refunded = j.refundAmount.int; refundedAt = j.refundedAt.date; reason = j.refundReason.text
        }
        var byHand: Bool { method == "가상계좌" }
        var tag: AdTag {
            switch status {
            case "paid": refunded > 0 ? AdTag("일부 환불", .red) : AdTag("결제 완료", .green)
            case "refunded": AdTag("환불", .red)
            case "waiting": AdTag("입금 대기", .orange)
            default: AdTag("확인 중", .gray)
            }
        }
    }
    let id: String, code: String, kind: String, title: String, amount: Int, detail: String?, single: Bool, expires: String?, state: String, by: String, createdAt: Date?, paidCount: Int, paidAmount: Int, pays: [Pay]

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; code = j.code.str; kind = j.kind.str; title = j.title.str; amount = j.amount.int; detail = j.detail.text; single = j.single.bool; expires = j.expiresOn.text; state = j.state.str
        by = j.createdByName.str; createdAt = j.createdAt.date; paidCount = j.paidCount.int; paidAmount = j.paidAmount.int; pays = j.payments.arr.compactMap(Pay.init)
    }

    static let kinds = [(id: "lesson", title: "수강료"), (id: "event", title: "행사비"), (id: "extra", title: "추가 비용"), (id: "etc", title: "기타")]
    static func kindName(_ k: String) -> String { kinds.first { $0.id == k }?.title ?? "기타" }
    var tag: AdTag {
        if !single, state == "open", paidCount > 0 { return AdTag("\(paidCount)명 결제", .green) }
        return switch state {
        case "open": AdTag("결제 전", .orange)
        case "waiting": AdTag("입금 대기", .orange)
        case "paid": AdTag("결제 완료", .green)
        case "refunded": AdTag("환불", .red)
        case "closed": AdTag("닫음", .gray)
        default: AdTag("기한 지남", .gray)
        }
    }
    var off: Bool { state == "closed" || state == "expired" }
    var who: String { pays.first.map { $0.name + (pays.count > 1 ? " 외 \(pays.count - 1)명" : "") } ?? (single ? "한 명만" : "여러 명") }
    var url: String { FTAPI.webBase + "/pay/link/" + code }
    var message: String { "[프리티풀] \(title) \(AdText.won(amount)) 결제 링크예요.\n\(url)" }

    /// 폰 = 공유 시트(카톡 · 문자), 맥 = 붙여 넣을 문구 복사
    @MainActor func send() { if AdLook.desk { DealText.copy(message, "보낼 문구를 복사했어요") } else { FTNav.shared.share([message]) } }
    @MainActor func copy() { DealText.copy(url, "링크를 복사했어요") }
}

/// 결제 링크(261226) — 금액만 정해 만들고 바로 보낸다. 웹 admin/payments/links 와 같은 화면
struct PayLinksPage: View {
    @State private var list = AdList<AdPayLink>()
    @State private var status: String
    @State private var query: String
    private let opening: String
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) { _status = State(initialValue: open.or("status", "all")); _query = State(initialValue: open["q"]); opening = open["open"] }

    private func make() { FTDialog.present { _ in PayLinkForm(link: nil, list: list) } }

    var body: some View {
        AdListPage("결제 링크", list: list, key: status + "|" + query,
                   fetch: { page, limit in try await DealText.ask("결제 링크를") { try await AdAPI.page("/pay-links", ["page": page, "limit": limit, "state": status, "search": query.isEmpty ? nil : query], AdPayLink.init) } },
                   unit: "개", search: ("이름 · 연락처 · 결제 내용", $query), open: opening,
                   items: [AdLook.desk ? FTBarItem("add", .text("링크 만들기"), "링크 만들기", strong: true, action: make) : FTBarItem("add", .symbol("plus"), "링크 만들기", action: make)],
                   empty: query.isEmpty ? (status == "all" ? "아직 만든 링크가 없어요" : "여기에 맞는 링크가 없어요") : "‘\(query)’에 맞는 링크가 없어요", cols: AdLook.desk ? Self.cols : []) {
            AdFilterBar { AdMenuChip("상태", $status, [("all", "전체"), ("open", "결제 전"), ("paid", "결제한 링크"), ("closed", "닫힌 링크")]) }
        } summary: {
            AdStats([
                AdStat("이번 달 받은 돈", list.loaded ? list.extra.month.amount.int : nil, unit: "원", sub: list.extra.month.count.int > 0 ? "\(list.extra.month.count.int)건" : nil, help: "이번 달에 결제한 금액에서 환불을 뺀 값이에요."),
                AdStat("입금 기다리는 돈", list.loaded ? list.extra.waiting.amount.int : nil, unit: "원", sub: list.extra.waiting.count.int > 0 ? "가상계좌 \(list.extra.waiting.count.int)건" : nil),
            ])
        } row: { l in
            DealCell(l.title, right: AdText.won(l.amount), lines: [l.who]) {
                HStack(spacing: 6) { l.tag; Spacer(minLength: 4); Text("\(l.by) · \(AdText.day(l.createdAt))").ft(13, .medium, .ftHint).lineLimit(1) }
            }
            .opacity(l.off ? 0.5 : 1)
            .dealActs(l.state == "open" ? [DealAct("보내기", "square.and.arrow.up") { l.send() }, DealAct("링크 복사", "doc.on.doc", tint: .ftSub) { l.copy() }] : [])
        } detail: { id in PayLinkDetail(id: id, list: list) }
        .dim(\.off)
        .dealSwipes()
    }

    @MainActor static let cols: [AdCol<AdPayLink>] = [
        AdCol("title", "결제 내용") { l, narrow in DATwo(l.title, narrow ? "\(l.who) · \(AdText.day(l.createdAt))" : l.who, bold: true) },
        AdCol("amount", "금액", .px(106), align: .trailing) { l in DA1(AdText.won(l.amount), bold: true) },
        AdCol("got", "받은 돈", .px(118), p: 4, align: .trailing) { l in DA1(l.paidCount > 0 ? AdText.won(l.paidAmount) : "—") },
        AdCol("by", "만든 사람", .px(132), p: 3) { l in DATwo(l.by, AdText.time(l.createdAt)) },
        AdCol("state", "상태", .px(84), align: .trailing) { l in l.tag },
    ]
}

struct PayLinkDetail: View {
    let id: String
    let list: AdList<AdPayLink>
    @Environment(\.ftNav) private var nav
    @State private var found: AdPayLink?
    @State private var missing = false
    @State private var busy = false
    private var link: AdPayLink? { list[id] ?? found }

    var body: some View {
        AdDetail("결제 링크", menu: link.map(menu) ?? []) {
            if let l = link {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.title).ft(14, .medium, .ftSub)
                    AdMoneyHero(amount: l.amount, tag: l.tag)
                }
                ForEach(l.pays) { p in
                    AdSec(l.pays.count > 1 ? p.name : "결제한 분") {
                        VStack(alignment: .leading, spacing: 14) {
                            AdInfo([
                                l.pays.count > 1 ? nil : .init("이름", p.name), .phone("연락처", p.phone), .init("상태", p.tag.text, tone: p.tag.tone),
                                .init("결제", p.status == "waiting" ? "가상계좌" + (p.due.map { " · \(AdText.time($0))까지" } ?? "") : p.status == "checking" ? "토스에 확인하고 있어요" : [p.method, p.paidAt.map { AdText.time($0) }].compactMap { $0 }.joined(separator: " · ")),
                                .init("환불", p.refunded > 0 ? [AdText.won(p.refunded), p.refundedAt.map { AdText.time($0) }].compactMap { $0 }.joined(separator: " · ") : nil), .init("환불한 까닭", p.reason),
                                p.receipt.map { r in .init("영수증", "열어 보기") { nav.open(r) } },
                            ])
                            if p.status == "paid" { FTButton("환불하기", .secondary) { FTDialog.present { _ in PayLinkRefund(p: p, list: list) } } }
                        }
                    }
                }
                AdSec("링크") {
                    AdInfo([
                        .init("주소", "/pay/link/\(l.code)") { l.copy() }.copying(), .init("종류", AdPayLink.kindName(l.kind)), .init("받는 방식", l.single ? "한 명만" : "여러 명"),
                        .init("마감일", l.expires.map { "\(FTDate.text(AdText.date($0), "yyyy년 M월 d일"))까지" }), .init("설명", l.detail), .init("만든 사람", "\(l.by) · \(AdText.time(l.createdAt))"),
                    ])
                }
            } else if missing { FTEmpty("이 링크를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let l = link, l.state == "open" {
                FTButton("링크 복사", .secondary) { l.copy() }
                FTButton(AdLook.desk ? "보낼 문구 복사" : "보내기") { l.send() }
            }
        }
        .task(id: list.loaded) {
            guard link == nil, list.loaded else { return }
            found = (try? await AdAPI.get("/pay-links/\(FTRoutes.escape(id))")).flatMap(AdPayLink.init)
            missing = found == nil
        }
    }

    private func menu(_ l: AdPayLink) -> [FTMenuItem] {
        var out = [FTMenuItem("결제 화면 열어 보기", symbol: "safari") { nav.open(l.url) }, FTMenuItem("고치기", symbol: "pencil") { FTDialog.present { _ in PayLinkForm(link: l, list: list) } }]
        if l.state == "open" || l.state == "expired" { out.append(FTMenuItem("링크 닫기", symbol: "lock") { Task { await close(l, true) } }) }
        if l.state == "closed" { out.append(FTMenuItem("다시 열기", symbol: "lock.open") { Task { await close(l, false) } }) }
        if l.pays.isEmpty { out.append(FTMenuItem("지우기", symbol: "trash", danger: true, separated: true) { Task { await remove(l) } }) }
        return out
    }
    private func act(_ done: String, _ run: () async throws -> J) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do { _ = try await run() } catch { if let m = error.ftMessage { FTToast.show(m, error: true) }; return false }
        FTHaptic.success(); FTToast.show(done)
        await list.again()
        return true
    }
    private func close(_ l: AdPayLink, _ shut: Bool) async { _ = await act(shut ? "링크를 닫았어요" : "다시 열었어요") { try await AdAPI.patch("/pay-links/\(FTRoutes.escape(l.id))", ["closed": shut]) } }
    private func remove(_ l: AdPayLink) async {
        guard await FTDialog.ask("결제 링크를 지울까요?", "아직 아무도 결제하지 않은 링크예요. 지우면 되돌릴 수 없어요.", ok: "지우기") else { return }
        if await act("지웠어요", { try await AdAPI.delete("/pay-links/\(FTRoutes.escape(l.id))") }) { missing = true }
    }
}

/// 만들기 · 고치기 — 꼭 정할 것은 금액뿐. 만든 뒤에는 같은 시트에서 바로 보낸다
struct PayLinkForm: View {
    let link: AdPayLink?
    let list: AdList<AdPayLink>
    @Environment(\.ftDismissSheet) private var close
    @State private var amount: String
    @State private var kind: String
    @State private var title: String
    @State private var single: Bool
    @State private var note: String
    @State private var due: Date?
    @State private var more: Bool
    @State private var busy = false
    @State private var made: AdPayLink?

    init(link: AdPayLink?, list: AdList<AdPayLink>) {
        self.link = link; self.list = list
        _amount = State(initialValue: link.map { "\($0.amount)" } ?? ""); _kind = State(initialValue: link?.kind ?? "lesson"); _title = State(initialValue: link?.title ?? ""); _single = State(initialValue: link?.single ?? true)
        _note = State(initialValue: link?.detail ?? ""); _due = State(initialValue: link?.expires.flatMap { AdText.date($0) }); _more = State(initialValue: link?.detail != nil || link?.expires != nil)
    }
    private var n: Int { Int(amount) ?? 0 }
    private var ready: Bool { (1_000...50_000_000).contains(n) }
    private var locked: Bool { !(link?.pays.isEmpty ?? true) }
    private var hint: String { kind == "etc" ? "프리티풀 결제" : AdPayLink.kindName(kind) }

    var body: some View {
        if let made { sent(made) } else { form }
    }

    private var form: some View {
        FTSheet(link == nil ? "결제 링크 만들기" : "결제 링크 고치기") {
            VStack(alignment: .leading, spacing: 20) {
                if !locked {
                    VStack(alignment: .leading, spacing: 10) {
                        DealWonField("금액", $amount, error: !amount.isEmpty && !ready ? "1,000원~50,000,000원 사이로 적어 주세요" : nil)
                        HStack(spacing: 8) { ForEach([1, 5, 10, 50], id: \.self) { m in FTChip(title: "+\(m)만", on: false) { FTHaptic.select(); amount = "\(min(50_000_000, n + m * 10_000))" } } }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("종류").ft(15, .semibold, .ftInk3)
                    HStack(spacing: 8) { ForEach(AdPayLink.kinds, id: \.id) { k in FTChip(title: k.title, on: kind == k.id) { withAnimation(.ftSnappy) { kind = k.id } } } }
                }
                FTField("결제 내용", hint, text: $title, limit: 60)
                if !locked {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) { Text("받는 방식").ft(15, .semibold, .ftInk3); AdHelp("한 명만은 한 번 결제되면 링크가 끝나요. 여러 명은 같은 링크로 각자 결제해요.") }
                        FTSegment(items: [(id: true, title: "한 명만"), (id: false, title: "여러 명")], selection: $single)
                    }
                }
                if more {
                    FTTextArea("설명", "예) 1월 화 · 목 저녁반", text: $note, minLines: 2, limit: 1000)
                    FTDateField(label: "마감일", placeholder: "마감 없음", date: $due, range: Calendar.current.startOfDay(for: Date())...Date().addingTimeInterval(730 * 86400))
                } else {
                    Button { withAnimation(.ftSnappy) { more = true } } label: { Text("설명 · 마감일 적기").ft(15, .semibold, .ftBlue).frame(minHeight: 32).contentShape(Rectangle()) }.buttonStyle(FTPress())
                }
            }
            .padding(.bottom, more ? 16 : 0)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { close() }
                FTButton(link == nil ? "만들기" : "저장", loading: busy, enabled: ready) { Task { await save() } }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func sent(_ l: AdPayLink) -> some View {
        FTSheet("링크를 만들었어요", desc: "\(l.title) \(AdText.won(l.amount))") {
            Text(l.message).ft(15, .regular, .ftInk, lh: 1.6).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("링크 복사", .secondary) { l.copy() }
                FTButton(AdLook.desk ? "보낼 문구 복사" : "보내기") { l.send() }
            }
        }
    }

    private func save() async {
        guard ready, !busy else { return }
        busy = true
        defer { busy = false }
        let body: [String: Any] = ["kind": kind, "amount": n, "title": title.trimmingCharacters(in: .whitespacesAndNewlines), "single": single, "detail": note, "expiresOn": due.map { AdText.ymd($0) as Any } ?? NSNull()]
        do {
            let j = if let link { try await AdAPI.patch("/pay-links/\(FTRoutes.escape(link.id))", body) } else { try await AdAPI.post("/pay-links", body) }
            FTHaptic.success()
            if link == nil, let l = AdPayLink(j) { withAnimation(.ftSnappy) { made = l } } else { FTToast.show("고쳤어요"); close() }
            await list.again()
        } catch { if let m = error.ftMessage { FTToast.show(m, error: true) } }
    }
}

private struct PayLinkRefund: View {
    let p: AdPayLink.Pay
    let list: AdList<AdPayLink>
    @Environment(\.ftDismissSheet) private var close
    @State private var amount: String
    @State private var reason = ""
    @State private var busy = false

    init(p: AdPayLink.Pay, list: AdList<AdPayLink>) { self.p = p; self.list = list; _amount = State(initialValue: "\(p.amount - p.refunded)") }
    private var left: Int { p.amount - p.refunded }
    private var n: Int { Int(amount) ?? 0 }
    private var why: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { n > 0 && n <= left && why.count >= 2 }

    var body: some View {
        FTSheet("\(p.name)님 결제를 환불해요", desc: p.byHand ? "가상계좌라 돈은 직접 보내야 해요" : "결제가 바로 취소돼요") {
            VStack(alignment: .leading, spacing: 20) {
                DealWonField("환불할 금액", $amount, helper: "\(AdText.won(left))까지", error: n > left ? "\(AdText.won(left))까지 환불할 수 있어요" : nil)
                FTTextArea("환불하는 까닭", "예) 수강을 취소했어요", text: $reason, minLines: 2, limit: 200, required: true)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { close() }
                FTButton("환불하기", loading: busy, enabled: ready) { Task { await submit() } }
            }
        }
        .interactiveDismissDisabled(busy)
    }
    private func submit() async {
        guard ready, !busy else { return }
        guard await FTDialog.ask("\(AdText.won(n))을 환불할까요?", p.byHand ? "가상계좌 결제라 기록만 남아요. 돈은 고객 계좌로 직접 보내 주세요." : "결제가 바로 취소되고 되돌릴 수 없어요.", ok: "환불하기") else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await AdAPI.post("/pay-links/payments/\(FTRoutes.escape(p.id))/refund", ["amount": n, "reason": why])
            FTHaptic.success(); FTToast.show(p.byHand ? "환불로 적었어요. 돈은 직접 보내 주세요" : "환불했어요"); close()
        } catch { if let m = error.ftMessage { FTToast.show(m, error: true) } }
        await list.again()
    }
}
