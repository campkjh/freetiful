import SwiftUI

/// 회원 한 사람 — 목록의 상세와 /admin/users/:id 가 같은 화면이다(숫자 · 권한 · 사회자 · 플래너 · 이어진 기록)
struct UserDetail: View {
    let id: String
    let users: MbUsers
    @Environment(\.ftNav) private var nav
    @Environment(\.adPane) private var pane
    @State private var data: J?
    @State private var error: String?

    /// 목록 줄이 있으면 그 값부터 보이고, 상세가 오면 채운다
    private var user: MbUser? {
        let row = users.list[id]
        guard var u = data.flatMap({ MbUser($0.user) }) else { return row }
        u.device = u.device ?? row?.device
        if u.pro?.photos == nil, let pro = row?.pro { u.pro = pro }
        u.partner = u.partner ?? row?.partner
        return u
    }

    var body: some View {
        AdDetail("회원", menu: user.map(menu) ?? []) {
            if AdLook.desk, let u = user { desk(u) } else if let u = user {
                hero(u)
                if let data { numbers(data) }
                AdSec("기본 정보") { AdInfo(lines(u)) }
                AdSec("권한") {
                    MbPick(title: MbText.role(u.role), help: "플래너로 고르면 어느 업체 소속인지 물어봐요.", value: u.role, options: MbText.roles(for: u.role)) { next in Task { await users.setRole(u, next) } }
                }
                if let pro = u.pro { proPart(pro) }
                if data != nil {
                    AdSec("플래너 업체") { MbPlannerPanel(userId: id, userName: u.shown, stamp: users.stamp) { await users.list.again(); await load() } }
                    AdSec("이어진 기록") { MbRelations(relations: data?.relations ?? .null, side: .user) { await load() } }
                } else if let error { retry(error) } else { FTSkeleton(nil, 160, radius: 16) }
            } else if let error { retry(error) } else { AdDetailSkeleton() }
        } foot: {
            if let u = user {
                FTButton("대화 보기", .secondary) { nav.push("/admin/chat-connections?q=\(FTRoutes.escape(u.name ?? ""))") }
                FTButton("자세히 고치기", enabled: data != nil) { edit() }
            }
        }
        .task(id: users.stamp) { await load() }
        .onChange(of: users.gone.contains(id)) { _, gone in if gone { if let pane { pane.close() } else { nav.pop() } } }
    }

    private func load() async {
        do { data = try await AdAPI.get("/users/\(id)"); error = nil }
        catch { if let text = MbText.fail(error, "회원을 불러오지 못했어요") { self.error = text } }
    }
    private func retry(_ text: String) -> some View { FTErrorView(message: text) { Task { await load() } }.frame(minHeight: 260) }

    private func menu(_ u: MbUser) -> [FTMenuItem] {
        [FTMenuItem("회원 번호 복사", symbol: "doc.on.doc") { MbText.copy(id, "회원 번호를 복사했어요") },
         FTMenuItem("보관하기", symbol: "archivebox") { Task { await users.archive(u) } },
         FTMenuItem("완전히 지우기", symbol: "trash", danger: true, separated: true) { Task { await users.drop(u) } }]
    }
    private func edit() {
        guard let data else { return }
        nav.push("/admin/detail/edit-\(id)", seed: AdDetailSeed(view: AnyView(UserEdit(id: id, data: data) { next in
            self.data = next
            users.list.patch(id) { row in
                guard let now = MbUser(next.user) else { return }
                row.name = now.name; row.email = now.email; row.phone = now.phone; row.role = now.role; row.photo = now.photo
            }
        })))
    }

    /// 맥 — 웹 어드민 상세와 같은 묶음 · 차례
    @ViewBuilder private func desk(_ u: MbUser) -> some View {
        let me = data?.user ?? .null
        Button { if let photo = u.photo { FTPhotoViewer.show([photo]) } } label: {
            AdPersonHero(name: u.shown, photo: u.photo, sub: u.email ?? "이메일 없음", trailing: AnyView(DASelect("권한", MbText.roles(for: u.role), u.role, width: 108) { next in if next != u.role { Task { await users.setRole(u, next) } } }))
        }
        .buttonStyle(.plain)
        AdSec("기본 정보") { AdInfo(lines(u)) }
        if let pro = u.pro {
            AdSec("사회자 프로필") {
                VStack(alignment: .leading, spacing: 12) {
                    AdInfo([.init("상태", MbText.proState(pro.status).text, tone: MbText.proState(pro.status).tone), pro.isEmpty ? .init("프로필", "빈 프로필", tone: .red) : nil,
                            .init("채운 것", "사진 \(pro.photos.map(String.init) ?? "—") · 서비스 \(pro.services.map(String.init) ?? "—")")])
                    HStack(spacing: 6) {
                        DAButton("사회자 고치기", .blue) { nav.push("/admin/pros/\(pro.id)/edit") }
                        DAButton("공개 페이지") { nav.push("/pros/\(pro.id)") }
                    }
                }
            }
        }
        if data != nil, u.role == "planner" || u.partner != nil {
            AdSec("플래너 업체") { MbPlannerPanel(userId: id, userName: u.shown, stamp: users.stamp) { await users.list.again(); await load() } }
        }
        if let rel = data?.relations {
            let paid = rel.payments.arr, count = me._count
            let sum = paid.filter { ["completed", "escrowed", "settled"].contains($0.status.str) }.reduce(0) { $0 + $1.amount.int }
            AdSec("기록") {
                AdInfo([.init("채팅", "\((count.chatRooms.i ?? rel.mbCount("chatRooms")).comma)개"), .init("매칭 요청", "\((count.matchRequests.i ?? rel.mbCount("matchRequests")).comma)번"),
                        .init("견적", "\(rel.mbCount("quotations").comma)건"), .init("결제", paid.isEmpty ? "아직 없어요" : "\(paid.count.comma)건 · \(AdText.won(sum))"),
                        .init("쓴 리뷰", "\((count.reviews.i ?? rel.mbCount("reviews")).comma)개")])
            }
        } else if let error { retry(error) } else { FTSkeleton(nil, 160, radius: 16) }
    }

    // MARK: 조각

    private func hero(_ u: MbUser) -> some View {
        var tags = [MbText.roleTag(u.role)]
        if data?.user.isBanned.bool == true { tags.append(AdTag("차단", .red)) } else if data?.user.isActive.b == false { tags.append(AdTag("보관됨")) }
        return Button { if let photo = u.photo { FTPhotoViewer.show([photo]) } } label: { AdPersonHero(name: u.shown, photo: u.photo, sub: u.email ?? "이메일 없음", tags: tags) }
            .buttonStyle(FTPress()).allowsHitTesting(u.photo != nil)
    }
    private func numbers(_ j: J) -> some View {
        let rel = j.relations, count = j.user._count
        let paid = rel.payments.arr.filter { ["completed", "escrowed", "settled"].contains($0.status.str) }
        return AdStats([
            AdStat("채팅", count.chatRooms.i ?? rel.mbCount("chatRooms"), unit: "개"),
            AdStat("매칭 요청", count.matchRequests.i ?? rel.mbCount("matchRequests"), unit: "번"),
            AdStat("결제", paid.reduce(0) { $0 + $1.amount.int }, unit: "원", sub: paid.isEmpty ? nil : "\(paid.count)건"),
            AdStat("쓴 리뷰", count.reviews.i ?? rel.mbCount("reviews"), unit: "개"),
        ])
    }
    private func lines(_ u: MbUser) -> [AdInfo.Line?] {
        let me = data?.user ?? .null
        let logins = me.authProviders.arr.compactMap { $0.provider.text }.map(MbText.provider).joined(separator: " · ")
        let state: AdInfo.Line? = !me.exists ? nil : me.isBanned.bool ? .init("계정", "차단", tone: .red) : me.isActive.b == false ? .init("계정", "보관됨", tone: .gray) : .init("계정", "쓰는 중", tone: .green)
        return [
            u.phone == nil ? .init("연락처", "아직 없어요") : .phone("연락처", u.phone),
            .time("가입한 날", u.joined), .init("가입한 곳", u.device.map(MbText.device)), .init("로그인", logins),
            state, me.isBanned.bool ? .init("차단 까닭", me.banReason.text) : nil, AdLook.desk ? nil : .init("추천 코드", me.referralCode.text),
        ]
    }
    private func proPart(_ pro: MbUser.Pro) -> some View {
        let more = data?.user.proProfile ?? .null, count = more._count
        return AdSec("사회자 프로필", help: "사회자로 등록한 회원만 보여요. 승인된 프로필만 고객에게 보여요.") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    FTAvatar(more.images[0].imageUrl.text ?? user?.photo, seed: user?.shown, size: 48)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) { MbText.proState(pro.status); if pro.isEmpty { AdTag("빈 프로필", .red) } }
                        if more.exists { Text("리뷰 \(count.reviews.int) · 견적 \(count.quotations.int) · 채팅 \(count.chatRooms.int)").ft(14, .semibold, .ftInk2) }
                        if let photos = pro.photos { Text("사진 \(photos) · 서비스 \(pro.services ?? 0)").ft(14, .medium, .ftSub) }
                        if more.exists { Text(more.shortIntro.text ?? "한 줄 소개가 없어요").ft(14, .medium, .ftSub, lh: 1.5) }
                    }
                }
                HStack(spacing: 8) {
                    FTPill(title: "사회자 고치기", height: 38) { nav.push("/admin/pros/\(pro.id)/edit") }
                    FTPill(title: "공개 페이지", height: 38) { nav.push("/pros/\(pro.id)") }
                }
            }
        }
    }
}
