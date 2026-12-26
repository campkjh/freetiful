import SwiftUI

/// 회원 한 줄(GET /admin/users)
struct MbUser: Identifiable {
    struct Pro { let id: String; let status: String; let photos: Int?; let services: Int?; let isEmpty: Bool }
    let id: String
    var name: String?
    var email: String?
    var phone: String?
    var role: String
    var photo: String?
    let joined: Date?
    /// 처음 가입한 곳(상세 응답에는 없다)
    var device: String?
    var pro: Pro?
    /// 플래너면 소속 업체
    var partner: String?
    let payments: Int?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.name.text; email = j.email.text; phone = j.phone.text; role = MbText.roleKey(j.role.text); photo = j.profileImageUrl.text
        joined = j.createdAt.date; device = j.signupDevice.platform.text; pro = Self.pro(j.proProfile); partner = j.plannerPartner.partnerName.text; payments = j.paymentCount.i
    }
    static func pro(_ j: J) -> Pro? { j.id.text.map { Pro(id: $0, status: j.status.str, photos: j.imageCount.i, services: j.serviceCount.i, isEmpty: j.isEmpty.bool) } }

    var shown: String { MbText.who(name) }
}

/// 목록과 상세가 같이 쓰는 회원 처리 — 권한 · 보관 · 지우기(물음과 답은 웹과 같은 말)
@MainActor @Observable
final class MbUsers {
    let list = AdList<MbUser>()
    /// 줄에서 바꾸면 열려 있는 상세도 다시 받는다
    private(set) var stamp = 0
    private(set) var gone: Set<String> = []

    private func touch(_ id: String, _ change: (inout MbUser) -> Void) { list.patch(id, change); stamp += 1 }

    // MARK: 권한

    private func putRole(_ id: String, _ role: String) async throws {
        let r = try await AdAPI.patch("/users/\(id)/role", ["role": role])
        touch(id) { u in
            u.role = MbText.roleKey(r.role.text ?? role)
            if r.proProfile.exists { u.pro = MbUser.pro(r.proProfile) }
        }
    }
    func setRole(_ u: MbUser, _ role: String) async {
        guard role != u.role else { return }
        let name = u.shown, to = MbText.ro(MbText.role(role))
        if role == "planner" {
            MbPlannerSheet.open(id: u.id, name: name) { partner in
                FTToast.show("\(partner) 플래너로 배정했어요")
                self.touch(u.id) { $0.role = "planner"; $0.partner = partner }
            }
            return
        }
        do {
            if let partner = u.partner {
                // 플래너였던 계정 — 업체 배정도 같이 푼다(쓴 견적서 · 판매 기록은 그대로)
                guard await FTDialog.ask("\(name)님의 \(partner) 플래너 배정도 풀까요?", "권한을 \(to) 바꾸면 견적서 화면을 못 써요. 쓴 견적서와 판매 기록은 그대로예요.", ok: "바꾸기") else { return }
                _ = try await AdAPI.post("/planner-sales/users/\(u.id)/unassign")
                try await putRole(u.id, role)
                touch(u.id) { $0.partner = nil }
                FTToast.show("권한을 바꾸고 플래너 배정을 풀었어요")
                return
            }
            let heavy = [role, u.role].contains { $0 == "pro" || $0 == "admin" }
            if heavy {
                let why = role == "pro" ? "사회자 프로필이 없으면 승인된 프로필이 저절로 만들어져요." : role == "admin" ? "모든 관리자 화면을 쓸 수 있게 돼요." : "지금은 \(MbText.role(u.role))예요."
                guard await FTDialog.ask("\(name)님을 \(to) 바꿀까요?", why, ok: "바꾸기") else { return }
            }
            try await putRole(u.id, role)
            let done = "\(name)님을 \(to) 바꿨어요"
            if heavy { FTToast.show(done) } else {
                MbUndo.show(done) { do { try await self.putRole(u.id, u.role) } catch { MbText.toast(error, "되돌리지 못했어요") } }
            }
        } catch { MbText.toast(error, "권한을 바꾸지 못했어요") }
    }

    // MARK: 보관 · 지우기

    func archive(_ u: MbUser) async {
        guard await FTDialog.ask("\(u.shown)님 계정을 보관할까요?", "로그인할 수 없게 되고 이메일 앞에 표시가 붙어요. 채팅·결제 기록은 그대로 남아요.", ok: "보관하기") else { return }
        do {
            _ = try await AdAPI.patch("/users/\(u.id)/archive")
            FTToast.show("계정을 보관했어요")
            stamp += 1
            await list.again()
        } catch { MbText.toast(error, "보관하지 못했어요") }
    }
    func drop(_ u: MbUser) async {
        guard await FTDialog.ask("\(u.shown)님을 완전히 지울까요?", "채팅·견적·리뷰·매칭 기록까지 함께 지워지고 되돌릴 수 없어요.", ok: "완전히 지우기") else { return }
        do {
            _ = try await AdAPI.delete("/users/\(u.id)")
            erase(u.id)
            FTToast.show("지웠어요")
        } catch {
            if let why = MbText.fail(error, "지우지 못했어요") { FTToast.show("\(why) — 이어진 기록 때문에 막히면 ‘보관하기’를 써 주세요", error: true) }
        }
    }
    private func erase(_ id: String) { gone.insert(id); withAnimation(.ftSpring) { list.remove(id) } }

    /// 고른 회원 한꺼번에 지우기 — 하나씩 지운다
    func drop(all ids: [String]) async {
        let targets = list.rows.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return }
        let names = targets.prefix(15).map { "\($0.shown) · \($0.email ?? "이메일 없음")\($0.role == "admin" ? " (관리자)" : "")" }.joined(separator: "\n")
        let rest = targets.count > 15 ? "\n외 \(targets.count - 15)명" : ""
        guard await FTDialog.ask("\(targets.count.comma)명을 완전히 지울까요?", "채팅·견적·리뷰·매칭 기록까지 함께 지워지고 되돌릴 수 없어요.\n\n\(names)\(rest)", ok: "완전히 지우기") else { return }
        let admins = targets.filter { $0.role == "admin" }.count
        if admins > 0 { guard await FTDialog.ask("관리자 계정 \(admins)개가 들어 있어요", "그래도 함께 지울까요?", ok: "함께 지우기") else { return } }
        var failed: [MbUser] = []
        for (i, u) in targets.enumerated() {
            if targets.count > 3 { FTToast.show("지우는 중 \(i + 1)/\(targets.count)") }
            do { _ = try await AdAPI.delete("/users/\(u.id)"); erase(u.id) } catch { failed.append(u) }
        }
        let ok = targets.count - failed.count
        if failed.isEmpty { FTToast.show("\(ok.comma)명을 지웠어요") }
        else { FTToast.show("\(ok.comma)명을 지웠고 \(failed.map(\.shown).joined(separator: ", "))님은 지우지 못했어요. 이어진 기록이 있으면 ‘보관하기’를 써 주세요", error: true) }
    }
}

/// 유저 — 찾기 · 가입한 날로 거르고, 줄을 누르면 회원 한 사람. 권한은 줄을 길게 눌러 바로 바꾼다
struct UsersPage: View {
    @State private var users = MbUsers()
    @State private var range: AdRange
    @State private var query: String
    @Environment(\.ftNav) private var nav
    private let opening: String

    init(_ open: AdOpen) {
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }

    private var filters: AdAPI.Query {
        ["startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to, "search": query.isEmpty ? nil : query]
    }
    /// 이 목록은 이름과 이메일만 찾는다 — 번호를 치면 전체 찾기로 보낸다
    private var looksPhone: Bool { query.range(of: "^[\\d-]{4,}$", options: .regularExpression) != nil }
    private var empty: String { !query.isEmpty ? "‘\(query)’에 맞는 회원이 없어요" : range.isAll ? "아직 회원이 없어요" : "이 기간에 가입한 회원이 없어요" }

    var body: some View {
        let filters = filters
        AdListPage("유저 관리", list: users.list, key: [range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/users", filters.merging(["page": page, "limit": limit]) { a, _ in a }, MbUser.init) },
                   unit: "명", search: ("이름 또는 이메일", $query), open: opening,
                   menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down") { Task { await excel() } }],
                   bulk: [AdBulk("완전히 지우기") { await users.drop(all: $0) }], empty: empty, cols: AdLook.desk ? MembersCols.users(users) : []) {
            AdFilterBar {
                AdRangeChip($range, name: "가입한 날")
                if looksPhone { Button { nav.push("/admin/search") } label: { AdChipLabel(text: "번호로 찾기", icon: "ic-Search") }.buttonStyle(.plain).transition(.opacity) }
            }
        } row: { u in
            MbUserRow(user: u)
                .mbSwipe(u.id, [
                    MbSwipeAction("대화", "bubble.left") { nav.push("/admin/chat-connections?q=\(FTRoutes.escape(u.name ?? ""))") },
                    MbSwipeAction("보관", "archivebox", strong: true) { Task { await users.archive(u) } },
                ])
                .contextMenu { MbUserMenu(user: u, users: users) } preview: { MbUserRow(user: u).padding(16).frame(width: 340, alignment: .leading).background(Color.white) }
        } detail: { id in UserDetail(id: id, users: users) }
    }

    private func excel() async {
        FTToast.show("모두 모으고 있어요")
        guard let rows = try? await users.list.all() else { FTToast.show("내려받지 못했어요", error: true); return }
        AdExcel.share("admin-users", Array(rows.enumerated()), [
            .init("번호") { "\($0.offset + 1)" }, .init("유저ID") { $0.element.id }, .init("이름") { $0.element.name }, .init("이메일") { $0.element.email },
            .init("연락처") { $0.element.phone.map(AdText.phone) }, .init("가입기기") { MbText.device($0.element.device) }, .init("권한") { MbText.role($0.element.role) },
            .init("프로필상태") { $0.element.pro.map { MbText.proState($0.status).text } }, .init("프로필사진수") { $0.element.pro?.photos.map(String.init) },
            .init("서비스수") { $0.element.pro?.services.map(String.init) }, .init("결제수") { $0.element.payments.map(String.init) },
            .init("가입일") { FTDate.text($0.element.joined, "yyyy. M. d. HH:mm:ss") },
        ])
    }
}

private struct MbUserRow: View {
    let user: MbUser
    var body: some View {
        AdRow(user.shown, photo: .some(user.photo), tags: tags,
              lines: [user.email ?? "이메일 없음", [user.phone.map(AdText.phone), MbText.device(user.device), FTDate.text(user.joined, "yy.MM.dd") + " 가입"].compactMap { $0 }.joined(separator: " · "), pro])
    }
    private var tags: [AdTag] {
        var out = user.role == "general" ? [] : [MbText.roleTag(user.role)]
        if let partner = user.partner { out.append(AdTag(partner)) }
        if user.pro?.isEmpty == true { out.append(AdTag("빈 프로필", .red)) }
        return out
    }
    private var pro: String? { user.pro.map { "프로필 \(MbText.proState($0.status).text) · 사진 \($0.photos ?? 0) · 서비스 \($0.services ?? 0)" } }
}

/// 줄을 길게 누르면 — 권한 바로 바꾸기 · 보관 · 지우기
private struct MbUserMenu: View {
    let user: MbUser
    let users: MbUsers
    @Environment(\.ftNav) private var nav
    var body: some View {
        Picker(selection: Binding(get: { user.role }, set: { next in Task { await users.setRole(user, next) } })) {
            ForEach(MbText.roles, id: \.0) { Text($0.1).tag($0.0) }
        } label: { Label("권한 바꾸기", systemImage: "person.badge.key") }
            .pickerStyle(.menu)
        if let pro = user.pro { Button("사회자 고치기", systemImage: "person.text.rectangle") { nav.push("/admin/pros/\(pro.id)/edit") } }
        Button("회원 번호 복사", systemImage: "doc.on.doc") { MbText.copy(user.id, "회원 번호를 복사했어요") }
        Divider()
        Button("보관하기", systemImage: "archivebox") { Task { await users.archive(user) } }
        Button("완전히 지우기", systemImage: "trash", role: .destructive) { Task { await users.drop(user) } }
    }
}
