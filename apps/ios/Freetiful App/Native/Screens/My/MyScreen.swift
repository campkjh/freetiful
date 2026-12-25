import SwiftUI

/// 마이 — 웹 (main)/my. 이름 줄 · 자주 쓰는 것 네 칸 · 흰 카드 목록
struct MyScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var session = FTSession.shared
    /// 듀오 펼침에서 오른쪽 칸에 열어 둔 줄
    @State private var picked: String?

    private var user: FTUser? { session.user }
    /// 사회자 신청 상태(서버 값 — 로그인한 사람 정보에 같이 온다)
    private var status: String? { user?.raw.proProfile.status.text }
    private var isPro: Bool { user?.isPro == true || status == "approved" }
    private var profilePath: String { user?.isPro == true ? "/my/pro-edit" : "/my/settings" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                applyState
                if isPro { article }
                Text("자주 쓰는 것").ft(15, .semibold, Color(ft: 0x2B313D)).padding(.top, 24).mySubIn()
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(tiles.enumerated()), id: \.element.path) { i, tile in tileView(tile).mySlide(i, step: 0.04) }
                }
                .padding(.top, 10)
                ForEach(Array(sections.enumerated()), id: \.element.title) { i, section in
                    Text(section.title).ft(15, .semibold, Color(ft: 0x2B313D)).padding(.top, 24).mySlide(i, from: 0.46, step: 0.06)
                    VStack(spacing: 0) {
                        ForEach(Array(section.rows.enumerated()), id: \.element.id) { n, row in
                            rowView(row)
                            if n < section.rows.count - 1 { Rectangle().fill(Color.ftFill).frame(height: 1) }
                        }
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.top, 10)
                    .mySlide(i, from: 0.49, step: 0.06)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 28)
        }
        .refreshable { await session.refreshProfile() }
        .background(Color(ft: 0xF4F6FA).ignoresSafeArea())
        .ftBar("마이", style: .hidden)
        .task { await session.refreshProfile() }
        .onReceive(NotificationCenter.default.publisher(for: .ftAccountSwitcher)) { _ in AccountSwitcher.open() }
        .onChange(of: screen?.isVisible) { _, on in if on == true { Task { await session.refreshProfile(fresh: 60) } } }
    }

    // MARK: 이름 줄

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(user?.name ?? "게스트").ft(20, .bold, .ftInk, ls: -0.4).lineLimit(1).frame(height: 32)
                Text(sub).ft(13.5, .regular, Color(ft: 0xA4ABBA)).lineLimit(1)
            }
            .myTitleIn()
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                textLink("설정") { open(profilePath) }
                Rectangle().fill(Color.ftLine).frame(width: 1, height: 12)
                textLink("로그아웃", logout)
            }
            .padding(.top, 2)
            .mySubIn()
        }
    }
    private var sub: String {
        let mail = user?.email ?? ""
        let role = user?.role == "pro" ? "사회자" : user?.role == "admin" ? "관리자" : user?.role == "planner" ? "플래너" : "일반회원"
        return [mail.count > 24 ? mail.prefix(24) + "..." : mail, role].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    private func textLink(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Text(title).ft(14, .medium, .ftHint).padding(.vertical, 8).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.95))
    }

    // MARK: 사회자 신청 상태 · 기사 신청

    @ViewBuilder private var applyState: some View {
        if status == "pending" {
            card("document", "사회자 양식 제출 완료", "심사를 기다려 주세요 · 7일 이내 결과를 알려 드려요", chip: Color(ft: 0xF7F8FA), badge: "심사 중").padding(.top, 20).mySlide(0)
        } else if status == "rejected" {
            card("document", "파트너 신청이 반려되었어요", "신청 조건을 확인하고 다시 신청해 주세요", chip: Color(ft: 0xFFF2F3), color: .ftRed).padding(.top, 20).mySlide(0)
        }
    }
    private var article: some View {
        Button { open("/my/article-request") } label: {
            card("pencil", "행사 기사 작성 신청하기", "행사 경력을 기사로 남겨보세요 · 건당 50,000원", chip: .ftBlueSoft, near: "NEW", chevron: true)
        }
        .buttonStyle(FTPress(scale: 0.98))
        .padding(.top, 20)
        .mySlide(0)
    }
    private func card(_ icon: String, _ title: String, _ desc: String, chip: Color, color: Color = .ftInk, badge: String? = nil, near: String? = nil, chevron: Bool = false) -> some View {
        HStack(spacing: 12) {
            FTIcon("icon-toss-" + icon, 24).frame(width: 40, height: 40).background(chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).ft(16, .semibold, color).lineLimit(1)
                    if let near { badgeView(near) }
                }
                Text(desc).ft(12.5, .regular, Color(ft: 0xA4ABBA)).lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
            if let badge { badgeView(badge) }
            if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func badgeView(_ text: String) -> some View {
        Text(text).ft(11.5, .bold, .ftBlue).fixedSize().padding(.horizontal, 8).padding(.vertical, 3).background(Color.ftBlueSoft, in: Capsule())
    }

    // MARK: 자주 쓰는 것

    private struct Tile { let icon: String; let label: String; let path: String; var photo = false }
    private var tiles: [Tile] {
        isPro ? [Tile(icon: "account", label: "프로필 편집", path: profilePath, photo: true), Tile(icon: "chat", label: "자동응답", path: "/pro-dashboard/auto-reply"),
                 Tile(icon: "ledger", label: "구매 내역", path: "/my/purchase-history"), Tile(icon: "headphone", label: "고객센터", path: "/my/support")]
              : [Tile(icon: "ledger", label: "구매 내역", path: "/my/purchase-history"), Tile(icon: "pay-card", label: "결제·환불", path: "/my/payment-history"),
                 Tile(icon: "gift", label: "친구 초대", path: "/my/invite"), Tile(icon: "headphone", label: "고객센터", path: "/my/support")]
    }
    private func tileView(_ tile: Tile) -> some View {
        Button { FTHaptic.tap(); open(tile.path) } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white)
                    if tile.photo { FTAvatar(user?.image, seed: user?.id, size: 38) } else { FTIcon("icon-toss-" + tile.icon, 30) }
                }
                .frame(width: 58, height: 58)
                Text(tile.label).ft(12, .medium, Color(ft: 0x51535C)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.94))
    }

    // MARK: 목록

    private struct Row: Identifiable {
        let icon: String
        let title: String
        var desc = ""
        var badge: String?
        var path = ""
        var disabled = false
        var danger = false
        var photo = false
        var id: String { title }
    }
    private var sections: [(title: String, rows: [Row])] {
        var list: [(title: String, rows: [Row])] = []
        if user?.isAdmin == true {
            list.append(("운영", [Row(icon: "setting", title: "관리자 페이지", desc: "회원 · 결제 · 정산 관리", path: "/admin")]))
        }
        if user?.role != "admin" {
            list.append(("혜택", [Row(icon: "coin", title: "신규 가입 미션", desc: "출석 · 글 · 견적하면", badge: "5,000원", path: "/my/mission")]))
        }
        list.append(("나의 활동", [Row(icon: "ledger", title: "구매 내역", desc: "구매한 서비스 · 견적", path: "/my/purchase-history"),
                                 Row(icon: "pay-card", title: "결제/환불 내역", desc: "결제 · 환불 기록", path: "/my/payment-history")]))
        list.append(("즐길 거리", [Row(icon: "game", title: "웨딩런", desc: "신혼집까지 달려!", badge: "NEW", path: "/wedding-run")]))
        list.append(("설정", [Row(icon: "account", title: "프로필 설정", desc: isPro ? "사회자 프로필 · 소개" : "사진 · 이름 · 연락처", path: profilePath, photo: true)]
                           + (isPro ? [Row(icon: "chat", title: "자동응답 관리", desc: "인사말 · 첫 안내 한 줄", path: "/pro-dashboard/auto-reply")] : [])
                           + [Row(icon: "alarm", title: "알림 설정", desc: "푸시 · 소식 받기", path: "/my/notifications")]))
        list.append(("고객지원", [Row(icon: "headphone", title: "고객센터", desc: "1:1 문의", path: "/my/support"),
                                 Row(icon: "question", title: "FAQ", desc: "자주 묻는 질문", path: "/my/faq"),
                                 Row(icon: "loudspeaker", title: "공지사항", desc: "새 소식 · 업데이트", path: "/my/announcements")]))
        list.append(("기타", [Row(icon: "gift", title: "친구 초대", desc: "초대하고 혜택 받기", badge: "5,000원 이벤트", path: "/my/invite"),
                             Row(icon: "document", title: "약관 및 정책", desc: "이용약관 · 개인정보", path: "/my/terms")] + partner))
        list.append(("계정", [Row(icon: "logout", title: "로그아웃", danger: true)]))
        return list
    }
    /// 파트너 신청 — 승인 전만. 심사 중이면 누를 수 없다
    private var partner: [Row] {
        if status == "approved" || (user?.isPro == true && status == nil) { return [] }
        if status == "pending" { return [Row(icon: "crown-gold", title: "파트너 신청", desc: "심사를 기다리는 중", badge: "심사 중", disabled: true)] }
        return [Row(icon: "crown-gold", title: "파트너 신청", desc: "사회자로 활동하기", path: "/pro-register/terms")]
    }

    private func rowView(_ row: Row) -> some View {
        Button {
            FTHaptic.tap()
            if row.danger { logout() } else { open(row.path) }
        } label: {
            HStack(spacing: 12) {
                if row.photo { FTAvatar(user?.image, seed: user?.id, size: 40) }
                else { FTIcon("icon-toss-" + row.icon, 24).frame(width: 40, height: 40).background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                HStack(spacing: 6) {
                    Text(row.title).ft(16, .semibold, row.danger ? .ftRed : .ftInk).lineLimit(1)
                    if let badge = row.badge { badgeView(badge) }
                }
                .layoutPriority(1)
                Text(row.desc).ft(13, .regular, Color(ft: 0xA4ABBA)).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(picked == row.path && FTLayout.shared.isWide && !row.path.isEmpty ? Color(ft: 0xEAF2FF) : .clear)
        }
        .buttonStyle(FTRowPress(color: Color(ft: 0xF7F8FA)))
        .disabled(row.disabled)
        .opacity(row.disabled ? 0.5 : 1)
    }

    // MARK: 하는 일

    private func open(_ path: String) {
        withAnimation(.easeOut(duration: 0.2)) { picked = path }
        nav.push(path)
    }
    private func logout() {
        Task {
            guard await nav.confirm("로그아웃 하시겠어요?", ok: "로그아웃", cancel: "아니오") else { return }
            await session.signOut()
        }
    }
}
