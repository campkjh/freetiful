import SwiftUI

/// 시크릿 미션 응모 한 건(GET /admin/mission/welcome/secret)
struct OpsEntry: OpsCase {
    let id: String
    let insta: String
    let userId: String?
    let userName: String?
    let email: String?
    let phone: String?
    let isPro: Bool
    /// 첫 배포 때 받던 캡처(지금은 받지 않는다)
    let image: String?
    let thumb: String?
    let created: Date?
    var status: String
    var note: String?
    var doneAt: Date?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; insta = j.instagramId.str; userId = j.user.id.text; userName = j.user.name.text; email = j.user.email.text; phone = j.user.phone.text; isPro = j.user.role.str == "pro"
        image = j.imageUrl.text ?? j.thumbUrl.text; thumb = j.thumbUrl.text ?? j.imageUrl.text; created = j.createdAt.date
        status = j.status.str; note = j.adminNote.text; doneAt = j.wonAt.date
    }
    static let statuses: [(String, String, AdTone)] = [("entered", "추첨 대상", .orange), ("won", "당첨", .green), ("rejected", "반려", .red)]
    var words: [String?] { [insta, userName, email, phone] }
    var name: String { userName ?? "이름 없음" }
    var tag: AdTag { let s = Self.statuses.first { $0.0 == status }; return AdTag(s?.1 ?? status, s?.2 ?? .gray) }
    /// 인스타그램 앱이 있으면 앱으로, 없으면 브라우저로
    @MainActor func openInstagram() { if let url = URL(string: "https://instagram.com/\(FTRoutes.escape(insta))") { UIApplication.shared.open(url) } }
}

/// 시크릿 미션 — 인스타 스토리에 @freetiful_ 을 태그하고 아이디로 응모. 확인하고 추첨한다
struct SecretPage: View {
    @State private var desk: OpsDesk<OpsEntry>
    private let opening: String

    init(_ open: AdOpen) {
        _desk = State(initialValue: OpsDesk("/mission/welcome/secret", field: "entries", finished: "won", status: open.or("status", "all"), query: open["q"], make: OpsEntry.init))
        opening = open["open"]
    }

    private var bulk: [AdBulk] {
        switch desk.status {
        case "entered": [AdBulk("당첨") { await desk.winMany($0) }]
        case "all": []
        default: [AdBulk("되돌리기") { await desk.undoMany($0) }]
        }
    }

    var body: some View {
        AdListPage("시크릿 미션", list: desk.list, key: desk.key, fetch: { _, _ in try await desk.part() }, unit: "명",
                   search: AdLook.desk ? nil : ("인스타 아이디 · 이름 · 연락처", $desk.query), open: opening, bulk: AdLook.desk ? [] : bulk,
                   empty: !desk.query.isEmpty || desk.status != "all" ? "여기에 맞는 응모가 없어요" : "아직 응모가 없어요",
                   blank: AdLook.desk ? blank : nil, cols: AdLook.desk ? OpsCols.secret(desk) : []) {
            if AdLook.desk { OpsCaseRail(placeholder: "인스타 아이디 · 이름 · 연락처", query: $desk.query, status: $desk.status, options: choices) }
            else { AdFilterBar { OpsChoices(options: choices, value: $desk.status) } }
        } summary: {
            VStack(spacing: AdLook.desk ? 0 : 12) {
                if desk.list.error != nil, desk.loaded { OpsRetry(what: "응모를") { await desk.list.again() } }
                AdCard {
                    AdStats([
                        AdStat("응모", desk.count("total"), unit: "명", help: "반려한 응모까지 모두 더한 숫자예요."),
                        AdStat("추첨 대상", desk.count("entered"), unit: "명"),
                        AdStat("당첨", desk.count("won"), unit: "명", help: "4만원 상당 화장품 세트를 드려요.", tone: (desk.count("won") ?? 0) > 0 ? AdTone.green.fg : .ftInk),
                        AdStat("반려", desk.count("rejected"), unit: "명", help: "반려해도 회원이 다시 응모할 수 있어요."),
                    ], columns: 2)
                }
            }
            .padding(.top, AdLook.desk ? 1 : 0)
        } row: { e in
            AdRow("@\(e.insta)", tags: [e.tag],
                  lines: [[e.name, e.isPro ? "사회자" : nil, e.email].compactMap { $0 }.joined(separator: " · "), e.phone.map(AdText.phone),
                          e.status == "won" ? e.doneAt.map { "\(AdText.time($0)) 당첨" } : e.status == "rejected" ? e.note : nil],
                  rightSub: FTDate.text(e.created, "MM.dd HH:mm"))
                .opsActs(acts(e))
        } detail: { id in SecretDetail(id, desk: desk) }
            .desk(counted: true)
            .opsSwipes()
    }
    private var choices: [(id: String, title: String, count: Int?)] { [("all", "전체", desk.count("total"))] + OpsEntry.statuses.map { ($0.0, $0.1, desk.count($0.0)) } }
    /// 맥의 빈 화면
    private var blank: FTEmpty {
        desk.query.isEmpty && desk.status == "all" ? FTEmpty("아직 응모가 없어요") : FTEmpty("여기에 맞는 응모가 없어요", button: "모두 보기") { desk.status = "all"; desk.query = "" }
    }

    private func acts(_ e: OpsEntry) -> [OpsAct] {
        let look = OpsAct("인스타그램에서 열기", "arrow.up.right.square", swipe: false) { e.openInstagram() }
        if e.status == "entered" {
            return [OpsAct("당첨", "checkmark", main: true) { Task { await desk.win(e) } }, OpsAct("반려", "arrow.uturn.backward") { desk.reject(e) }, look]
        }
        return [OpsAct("되돌리기", "arrow.uturn.backward", main: true) { Task { await desk.undo(e) } }, look]
    }
}

// MARK: - 처리

extension OpsDesk where Row == OpsEntry {
    @discardableResult func win(_ e: OpsEntry) async -> Bool {
        guard await FTDialog.ask("@\(e.insta) 님을 당첨으로 할까요?", "확인을 누르면 회원에게 당첨 알림이 가요.", ok: "당첨으로 하기"), await update(e.id, "won") else { return false }
        FTHaptic.success(); FTToast.show("당첨으로 바꿨어요")
        return true
    }
    @discardableResult func undo(_ e: OpsEntry) async -> Bool {
        guard await FTDialog.ask("추첨 대상으로 되돌릴까요?", "회원에게 알림은 가지 않아요.", ok: "되돌리기"), await update(e.id, "entered") else { return false }
        FTToast.show("추첨 대상으로 되돌렸어요")
        return true
    }
    func reject(_ e: OpsEntry, then: @escaping () -> Void = {}) {
        OpsReject.ask("응모를 반려할까요?", "@\(e.insta) 님에게 까닭이 그대로 전해져요", placeholder: "예: 스토리에서 @freetiful_ 태그를 찾지 못했어요. 태그하고 다시 응모해 주세요.",
                      picks: ["스토리에서 태그를 찾지 못했어요", "계정이 비공개라 볼 수 없어요", "아이디를 다시 확인해 주세요"]) { [self] note in
            guard await update(e.id, "rejected", note: note) else { return false }
            FTToast.show("반려했어요. 회원이 다시 응모할 수 있어요")
            then()
            return true
        }
    }
    func winMany(_ ids: [String]) async {
        guard await FTDialog.ask("\(ids.count)명을 당첨으로 할까요?", "확인을 누르면 회원에게 당첨 알림이 가요.", ok: "당첨으로 하기") else { return }
        if await updateMany(ids, "won") == ids.count { FTHaptic.success(); FTToast.show("\(ids.count)명을 당첨으로 바꿨어요") }
    }
    func undoMany(_ ids: [String]) async {
        guard await FTDialog.ask("\(ids.count)명을 추첨 대상으로 되돌릴까요?", "회원에게 알림은 가지 않아요.", ok: "되돌리기") else { return }
        if await updateMany(ids, "entered") == ids.count { FTToast.show("추첨 대상으로 되돌렸어요") }
    }
}

// MARK: - 상세

/// 맥 — 보낸 사진을 판 폭 그대로(비율은 사진대로)
private struct SecretPhoto: View {
    let src: String?
    @State private var ratio: CGFloat = 0.75
    var body: some View {
        FTImage(src, side: 900, fit: .fit) { ratio = $0.size.width / max(1, $0.size.height) }
            .aspectRatio(ratio, contentMode: .fit).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct SecretDetail: View {
    let desk: OpsDesk<OpsEntry>
    @State private var at: String
    @Environment(\.ftNav) private var nav
    @Environment(\.adPane) private var pane
    init(_ id: String, desk: OpsDesk<OpsEntry>) { self.desk = desk; _at = State(initialValue: id) }

    private func run(_ e: OpsEntry, _ job: @escaping (OpsEntry) async -> Bool) {
        let next = desk.neighbor(e.id)
        Task { if await job(e), desk.list[e.id] == nil { OpsMove(at: $at, pane: pane, nav: nav)(next) } }
    }

    var body: some View {
        let row = desk[at]
        AdDetail("시크릿 미션 응모", items: OpsStep.items(desk.list, $at), follow: at) {
            if let e = row {
                if AdLook.desk {
                    VStack(spacing: 18) { OpsHero(title: "@\(e.insta)", sub: e.name, tag: e.tag); if e.status == "rejected", let note = e.note { OpsReason(title: "반려한 까닭", text: note, tone: .red) } }
                } else {
                    OpsHero(title: "@\(e.insta)", sub: e.name, tag: e.tag)
                    if e.status == "rejected", let note = e.note { OpsReason(title: "반려한 까닭", text: note, tone: .red) }
                }
                AdSec("인스타그램에서 확인", help: "스토리에 @freetiful_ 을 태그했는지 보면 돼요.") { if AdLook.desk { DAWide("@\(e.insta) 열기") { e.openInstagram() } } else { FTButton("@\(e.insta) 열기", .secondary) { e.openInstagram() } } }
                if let image = e.image {
                    AdSec("보낸 사진") {
                        Button { FTPhotoViewer.show([image], zoom: { _ in "ops-secret-\(e.id)" }) } label: {
                            if AdLook.desk { SecretPhoto(src: e.thumb).ftZoomSource("ops-secret-\(e.id)", radius: 16) } else { FTImage(e.thumb, side: 640).frame(maxWidth: 420).frame(height: 280).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .ftZoomSource("ops-secret-\(e.id)", radius: 18) }
                        }
                        .buttonStyle(FTPress()).accessibilityLabel("보낸 사진 크게 보기")
                    }
                }
                AdSec("응모한 회원") { if let id = e.userId { OpsSmall("회원 보기") { nav.push("/admin/users?open=\(FTRoutes.escape(id))") } } } content: {
                    AdInfo([.init("이름", e.userName), .init("이메일", e.email), .phone("연락처", e.phone), .time("응모한 때", e.created), .time("당첨한 때", e.doneAt)])
                }
            } else if desk.loaded { FTEmpty("이 응모를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let e = row {
                if e.status == "entered" {
                    FTButton("반려하기", .secondary, enabled: !desk.busy) { let next = desk.neighbor(e.id); desk.reject(e) { if desk.list[e.id] == nil { OpsMove(at: $at, pane: pane, nav: nav)(next) } } }
                    FTButton("당첨으로 하기", loading: desk.busy) { run(e) { await desk.win($0) } }
                } else {
                    FTButton("추첨 대상으로 되돌리기", .secondary, loading: desk.busy) { run(e) { await desk.undo($0) } }
                }
            }
        }
        .id(at)
    }
}
