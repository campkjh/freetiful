import SwiftUI

/// 5,000원 신청 한 건(GET /admin/mission/welcome/claims)
struct OpsClaim: OpsCase {
    let id: String
    let userId: String?
    let userName: String?
    let email: String?
    let isPro: Bool
    let joined: Date?
    let reward: Int
    let phone: String
    let bank: String
    let account: String
    let holder: String
    let created: Date?
    var status: String
    var note: String?
    var doneAt: Date?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; userId = j.user.id.text; userName = j.user.name.text; email = j.user.email.text; isPro = j.user.role.str == "pro"; joined = j.user.createdAt.date
        reward = j.rewardAmount.int; phone = j.phone.str; bank = j.bankName.str; account = j.accountNumber.str; holder = j.accountHolder.str
        created = j.createdAt.date; status = j.status.str; note = j.adminNote.text; doneAt = j.paidAt.date
    }
    static let statuses: [(String, String, AdTone)] = [("pending", "보낼 차례", .orange), ("paid", "보냄", .green), ("rejected", "반려", .red)]
    var words: [String?] { [userName, email, holder, phone, account] }
    var name: String { userName ?? (holder.isEmpty ? "이름 없음" : holder) }
    /// 회원 이름과 예금주가 다르면 한 번 더 보게 한다
    var differs: Bool { userName != nil && OpsText.flat(userName) != OpsText.flat(holder) }
    var tag: AdTag { let s = Self.statuses.first { $0.0 == status }; return AdTag(s?.1 ?? status, s?.2 ?? .gray) }
}

/// 5,000원 신청 — 미션을 마친 사람의 계좌를 보고, 돈을 보낸 뒤 표시한다
struct ClaimsPage: View {
    @State private var desk: OpsDesk<OpsClaim>
    private let opening: String

    init(_ open: AdOpen) {
        _desk = State(initialValue: OpsDesk("/mission/welcome/claims", field: "claims", finished: "paid", status: open.or("status", "pending"), query: open["q"], make: OpsClaim.init))
        opening = open["open"]
    }

    private var bulk: [AdBulk] {
        switch desk.status {
        case "pending": [AdBulk("계좌 복사") { desk.copyAccounts($0) }, AdBulk("보냈어요") { await desk.payMany($0) }]
        case "all": []
        default: [AdBulk("되돌리기") { await desk.undoMany($0) }]
        }
    }

    var body: some View {
        AdListPage("5,000원 신청", list: desk.list, key: desk.key, fetch: { _, _ in try await desk.part() },
                   search: AdLook.desk ? nil : ("이름 · 연락처 · 계좌", $desk.query), open: opening, bulk: AdLook.desk ? [] : bulk,
                   empty: !desk.query.isEmpty ? "찾는 신청이 없어요" : desk.status == "pending" ? "보낼 신청이 없어요" : "아직 신청이 없어요",
                   blank: AdLook.desk ? blank : nil, cols: AdLook.desk ? OpsCols.claims(desk) : []) {
            if AdLook.desk { OpsCaseRail(placeholder: "이름 · 연락처 · 계좌", query: $desk.query, status: $desk.status, options: choices, base: "pending") } else { AdFilterBar {
                OpsChoices(options: choices, value: $desk.status)
            } }
        } summary: {
            VStack(spacing: AdLook.desk ? 0 : 12) {
                if desk.list.error != nil, desk.loaded { OpsRetry(what: "신청을") { await desk.list.again() } }
                let pending = desk.count("pending"), paid = desk.count("paid")
                AdCard {
                    AdStats([
                        AdStat("출석한 신규 가입자", desk.count("participants"), unit: "명", help: "미션 화면에 한 번이라도 들어온 사람이에요."),
                        AdStat("보낼 차례", pending, unit: "건", sub: pending.map { AdText.won($0 * 5000) }, tone: (pending ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
                        AdStat("보냄", paid, unit: "건", sub: paid.map { AdText.won($0 * 5000) }),
                        AdStat("반려", desk.count("rejected"), unit: "건", help: "반려해도 회원이 미션 화면에서 다시 신청할 수 있어요."),
                    ], columns: 2)
                }
            }
            .padding(.top, AdLook.desk ? 1 : 0)
        } row: { c in
            AdRow(c.name, tags: [c.tag] + (c.differs ? [AdTag("회원 이름과 달라요", .red)] : []),
                  lines: ["\(c.bank) \(c.account) · \(c.holder)", [AdText.phone(c.phone), c.isPro ? "사회자" : nil, c.email].compactMap { $0 }.joined(separator: " · "),
                          c.status == "paid" ? c.doneAt.map { "\(AdText.time($0)) 보냄" } : c.status == "rejected" ? c.note : nil],
                  right: AdText.won(c.reward), rightSub: FTDate.text(c.created, "MM.dd HH:mm"))
                .opsActs(acts(c))
        } detail: { id in ClaimDetail(id, desk: desk) }
            .desk(counted: true)
            .opsSwipes()
    }
    private var choices: [(id: String, title: String, count: Int?)] {
        OpsClaim.statuses.map { ($0.0, $0.1, desk.count($0.0)) } + [("all", "전체", desk.loaded ? OpsClaim.statuses.reduce(0) { $0 + (desk.count($1.0) ?? 0) } : nil)]
    }
    /// 맥의 빈 화면
    private var blank: FTEmpty {
        if !desk.query.isEmpty { return FTEmpty("찾는 신청이 없어요", button: "찾는 말 지우기") { desk.query = "" } }
        return desk.status == "pending" ? FTEmpty("보낼 신청이 없어요", "새 신청이 오면 여기에 쌓여요", button: "모두 보기") { desk.status = "all" } : FTEmpty("아직 신청이 없어요")
    }

    private func acts(_ c: OpsClaim) -> [OpsAct] {
        let copy = OpsAct("계좌 복사", "doc.on.doc", swipe: false) { OpsText.copy("\(c.bank) \(c.account)", "계좌를 복사했어요") }
        if c.status == "pending" {
            return [OpsAct("보냈어요", "checkmark", main: true) { Task { await desk.pay(c) } }, OpsAct("반려", "arrow.uturn.backward") { desk.reject(c) }, copy]
        }
        return [OpsAct("되돌리기", "arrow.uturn.backward", main: true) { Task { await desk.undo(c) } }, copy]
    }
}

// MARK: - 처리

extension OpsDesk where Row == OpsClaim {
    @discardableResult func pay(_ c: OpsClaim) async -> Bool {
        let desc = "\(c.bank) \(c.account)" + (c.differs ? "\n회원 이름은 \(c.userName ?? "")이에요. 예금주와 달라요." : "") + "\n확인을 누르면 회원에게 입금 알림이 가요."
        guard await FTDialog.ask("\(c.holder)님께 \(AdText.won(c.reward)) 보냈어요?", desc, ok: "보냈어요"), await update(c.id, "paid") else { return false }
        FTHaptic.success(); FTToast.show("\(c.holder)님께 보낸 걸로 표시했어요")
        return true
    }
    @discardableResult func undo(_ c: OpsClaim) async -> Bool {
        guard await FTDialog.ask("보낼 차례로 되돌릴까요?", c.status == "paid" ? "보낸 기록이 지워져요. 회원에게 알림은 가지 않아요." : "회원 화면에는 다시 확인 중으로 보여요.", ok: "되돌리기"),
              await update(c.id, "pending") else { return false }
        FTToast.show("보낼 차례로 되돌렸어요")
        return true
    }
    func reject(_ c: OpsClaim, then: @escaping () -> Void = {}) {
        OpsReject.ask("신청을 반려할까요?", "\(c.name)님에게 까닭이 그대로 전해져요", placeholder: "예: 예금주 이름이 회원님과 달라요. 본인 계좌로 다시 신청해 주세요.",
                      picks: ["본인 계좌로 다시 신청해 주세요", "계좌번호를 다시 확인해 주세요", "이미 받은 적이 있어요"]) { [self] note in
            guard await update(c.id, "rejected", note: note) else { return false }
            FTToast.show("반려했어요. 회원이 다시 신청할 수 있어요")
            then()
            return true
        }
    }
    func copyAccounts(_ ids: [String]) {
        let rows = list.rows.filter { ids.contains($0.id) }
        OpsText.copy(rows.map { "\($0.bank) \($0.account) \($0.holder) \(AdText.won($0.reward))" }.joined(separator: "\n"), "계좌 \(rows.count)개를 복사했어요")
    }
    func payMany(_ ids: [String]) async {
        let rows = list.rows.filter { ids.contains($0.id) }, odd = rows.filter(\.differs)
        let desc = (odd.isEmpty ? "" : "\(odd.map(\.name).joined(separator: " · "))님은 회원 이름과 예금주가 달라요.\n") + "확인을 누르면 회원에게 입금 알림이 가요."
        guard await FTDialog.ask("\(rows.count)명에게 모두 \(AdText.won(rows.reduce(0) { $0 + $1.reward })) 보냈어요?", desc, ok: "보냈어요") else { return }
        let done = await updateMany(rows.map(\.id), "paid")
        if done == rows.count { FTHaptic.success(); FTToast.show("\(done)명에게 보낸 걸로 표시했어요") }
    }
    func undoMany(_ ids: [String]) async {
        guard await FTDialog.ask("\(ids.count)건을 보낼 차례로 되돌릴까요?", status == "paid" ? "보낸 기록이 지워져요. 회원에게 알림은 가지 않아요." : "회원 화면에는 다시 확인 중으로 보여요.", ok: "되돌리기") else { return }
        if await updateMany(ids, "pending") == ids.count { FTToast.show("보낼 차례로 되돌렸어요") }
    }
}

// MARK: - 상세

private struct ClaimDetail: View {
    let desk: OpsDesk<OpsClaim>
    @State private var at: String
    @Environment(\.ftNav) private var nav
    @Environment(\.adPane) private var pane
    init(_ id: String, desk: OpsDesk<OpsClaim>) { self.desk = desk; _at = State(initialValue: id) }

    private func run(_ c: OpsClaim, _ job: @escaping (OpsClaim) async -> Bool) {
        let next = desk.neighbor(c.id)
        Task { if await job(c), desk.list[c.id] == nil { OpsMove(at: $at, pane: pane, nav: nav)(next) } }
    }

    var body: some View {
        let row = desk[at]
        AdDetail("5,000원 신청", items: OpsStep.items(desk.list, $at), follow: at) {
            if let c = row {
                if AdLook.desk { deskHead(c) } else { AdMoneyHero(amount: c.reward, sub: c.name, tag: c.tag) }
                if !AdLook.desk, c.differs, c.status == "pending" { AdNote("회원 이름(\(c.userName ?? ""))과 예금주(\(c.holder))가 달라요", .orange) }
                if !AdLook.desk, c.status == "rejected", let note = c.note { OpsReason(title: "반려한 까닭", text: note, tone: .red) }
                AdSec("보낼 계좌") { OpsSmall("한 번에 복사") { OpsText.copy("\(c.bank) \(c.account) \(c.holder)", "계좌를 복사했어요") } } content: {
                    AdInfo([.init("은행", c.bank), AdInfo.Line("계좌번호", c.account) { OpsText.copy(c.account, "계좌번호를 복사했어요") }.copying(), .init("예금주", c.holder), .time("보낸 때", c.doneAt)])
                }
                AdSec("신청한 회원") { if let id = c.userId { OpsSmall("회원 보기") { nav.push("/admin/users?open=\(FTRoutes.escape(id))") } } } content: {
                    AdInfo([.init("이름", c.userName), .init("이메일", c.email), .phone("연락처", c.phone), .time("가입한 날", c.joined), .time("신청한 때", c.created)])
                }
            } else if desk.loaded { FTEmpty("이 신청을 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let c = row {
                if c.status == "pending" {
                    FTButton("반려하기", .secondary, enabled: !desk.busy) { let next = desk.neighbor(c.id); desk.reject(c) { if desk.list[c.id] == nil { OpsMove(at: $at, pane: pane, nav: nav)(next) } } }
                    FTButton("보냈어요", loading: desk.busy) { run(c) { await desk.pay($0) } }
                } else {
                    FTButton("보낼 차례로 되돌리기", .secondary, loading: desk.busy) { run(c) { await desk.undo($0) } }
                }
            }
        }
        .id(at)
    }
    /// 맥 — 이름 · 금액, 바로 아래 알릴 것(금 없이)
    private func deskHead(_ c: OpsClaim) -> some View {
        VStack(spacing: 18) {
            OpsHero(title: AdText.won(c.reward), sub: c.name, tag: c.tag, under: true)
            if c.differs, c.status == "pending" { OpsSay(text: "회원 이름(\(c.userName ?? ""))과 예금주(\(c.holder))가 달라요") }
            if c.status == "rejected", let note = c.note { OpsReason(title: "반려한 까닭", text: note, tone: .red) }
        }
    }
}
