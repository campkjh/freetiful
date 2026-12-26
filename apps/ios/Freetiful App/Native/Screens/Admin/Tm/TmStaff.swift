import SwiftUI

/// TM 직원(웹 /admin/tm/staff) — 이메일이 로그인 계정. 칸은 바꾸면 바로 저장된다
struct TmStaffPage: View {
    @State private var feed = TmFeed("staff")
    @State private var list = AdList<TmRow>()
    @Environment(\.ftNav) private var nav
    /// 맥 — 방금 더한 자리를 옆 상세로 연다
    @State private var ask: String?
    private let opening: String
    init(_ open: AdOpen) { opening = open["open"] }

    static func shift(_ s: J) -> String { s.h24.bool ? "24시간" : "\(clock(s.start.str)) ~ \(clock(s.end.str))" }
    static func clock(_ v: String) -> String {
        let p = v.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return v }
        return "\(p[0] < 12 ? "오전" : "오후") \(p[0] == 0 ? 12 : p[0] > 12 ? p[0] - 12 : p[0]):\(String(format: "%02d", p[1]))"
    }
    static func account(_ s: J) -> AdTag? {
        switch s.account.str {
        case "mine": AdTag("내 계정", .blue)
        case "none": AdTag("계정 없음", .red)
        case "first": AdTag("첫 로그인 전", .orange)
        case "ok": AdTag("로그인 사용 중", .green)
        default: nil
        }
    }
    static func seat(_ d: J?, _ id: String) -> (j: J, admin: Bool)? {
        guard let d else { return nil }
        if let s = d.admins.arr.first(where: { $0.id.str == id }) { return (s, true) }
        return d.tms.arr.first { $0.id.str == id }.map { ($0, false) }
    }

    var body: some View {
        TmPage("직원", feed) {
            AdListPage("직원", list: list, key: "staff", fetch: AdList.local(feed, "직원을") { d in (d.admins.arr + d.tms.arr).map { TmRow($0) } }, unit: "명", open: opening,
                       menu: TmAccount.menu(),
                       items: AdLook.desk ? [] : [FTBarItem("add", .symbol("plus"), "자리 더하기", enabled: !feed.busy, menu: [FTMenuItem("관리자", symbol: "person.badge.key") { add(true) }, FTMenuItem("TM 직원", symbol: "headphones") { add(false) }])],
                       empty: "등록된 직원이 없어요", cols: AdLook.desk ? TmCols.staff(feed) : []) { EmptyView() } summary: { summary } row: { s in
                let admin = Self.seat(feed.data, s.id)?.admin == true
                AdRow(s.j.name.text ?? s.id, tags: [AdTag(s.j.duty.bool ? "근무 중" : "근무 외", s.j.duty.bool ? .green : .gray)] + (s.j.on.bool ? [] : [AdTag("알림 꺼짐")]),
                      lines: [s.j.name.text == nil ? "\(admin ? "관리자" : "상담원") · 이름 없음" : "\(s.id) · \(admin ? "관리자" : "상담원")", s.j.email.text ?? "계정이 없어요", Self.shift(s.j)])
                    .overlay(alignment: .topTrailing) { Self.account(s.j) }
            } detail: { id in TmStaffDetail(id: id, feed: feed) }
            .panel(ask: $ask).desk(head: AnyView(head)).foot(AnyView(mine))
            .tmFresh(feed, list)
        }
    }
    private var summary: some View {
        let d = feed.data, store = TmStore.shared
        return VStack(spacing: 12) {
            TmStats(feed, "직원을", [
                AdStat("등록된 직원", d.map { $0.admins.arr.count + $0.tms.arr.count }, unit: "명", sub: d.map { "관리자 \($0.admins.arr.count) · TM \($0.tms.arr.count)" }),
                AdStat("지금 알림 받는 사람", d == nil ? nil : store.duty.count, unit: "명", sub: store.duty.isEmpty ? "없음" : store.duty.map(store.label).joined(separator: ", "), help: "알림을 켜 두고 지금 근무시간인 사람이에요. 새 신청이 들어오면 이 사람들에게 알림이 가요."),
                AdStat("알림 받는 번호", d?.phones.int, unit: "개", help: "알림을 켠 사람 기준이에요."),
                AdStat("알림 받는 이메일", d?.mails.int, unit: "개", help: "실제 이메일 발송은 TM 서비스에 메일 발송을 연결하면 시작돼요. 지금은 알림 대상만 보여 줘요."),
            ])
            if !AdLook.desk, let me = store.me {
                AdCard("내 TM 계정") {
                    VStack(alignment: .leading, spacing: 12) {
                        AdInfo([.init("이메일", me.email), .init("자리", me.label)])
                        FTFlow(gap: 8, lineGap: 8) {
                            if !store.isCommon { FTPill(title: "비밀번호 바꾸기", height: 36) { TmPasswordForm.open() } }
                            FTPill(title: "다른 TM 계정으로", fg: .ftInk3, bg: .ftFill, height: 36) { store.signOut() }
                        }
                    }
                }
            }
        }
    }
    /// 맥 — 표 위 줄: n명 … [＋관리자] [＋TM 직원]
    private var head: some View {
        let off = feed.busy || feed.data == nil
        return HStack(spacing: 6) {
            HStack(spacing: 0) { Text(list.total.comma).ft(13, .semibold, DA.ink, lh: 1.45).monospacedDigit().contentTransition(.numericText()); Text("명").ft(13, .regular, DA.mute, lh: 1.45) }.opacity(list.loaded ? 1 : 0)
            Spacer(minLength: 8)
            DAButton("관리자", icon: "plus", small: true) { add(true) }
            DAButton("TM 직원", icon: "plus", .blue, small: true) { add(false) }
        }
        .disabled(off).opacity(off && feed.data == nil ? 0.5 : 1)
    }
    /// 맥 — 표 아래 '내 TM 계정'
    @ViewBuilder private var mine: some View {
        let store = TmStore.shared
        if let me = store.me {
            DABlock("내 TM 계정") {
                VStack(alignment: .leading, spacing: 12) {
                    AdInfo([.init("이메일", me.email), .init("자리", me.label)])
                    HStack(spacing: 6) {
                        if !store.isCommon { DAButton("비밀번호 바꾸기") { TmPasswordForm.open() } }
                        DAButton("다른 TM 계정으로") { store.signOut() }
                    }
                }
            }
            .frame(maxWidth: 460, alignment: .leading).padding(.top, 34)
        }
    }
    private func add(_ admin: Bool) {
        guard !feed.busy, feed.data != nil else { return }
        Task {
            let r = await feed.act(["action": "staffAdd", "admin": admin], ok: admin ? "관리자 자리를 더했어요" : "TM 직원 자리를 더했어요")
            guard let seat = r?.seat.text else { return }
            if AdLook.desk { ask = seat } else { nav.push("/admin/detail/\(FTRoutes.escape(seat))", seed: AdDetailSeed(view: AnyView(TmStaffDetail(id: seat, feed: feed)))) }
        }
    }
}

struct TmStaffDetail: View {
    let id: String
    let feed: TmFeed
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav
    /// 누른 스위치를 먼저 움직여 둔다
    @State private var flips: [String: Bool] = [:]

    var body: some View {
        let hit = TmStaffPage.seat(feed.data, id)
        AdDetail(hit?.admin == false ? "TM 직원" : hit == nil ? "직원" : "관리자") {
            if let hit { content(hit.j, hit.admin) } else if feed.data == nil { AdDetailSkeleton() } else { FTEmpty("이 자리가 이제 없어요").frame(minHeight: 260) }
        } foot: {
            if let s = hit?.j, s.account.str != "mine" { FTButton("자리 지우기", .secondary, enabled: !feed.busy) { remove(s) } }
        }
        .tmDetail(feed)
    }

    /// 맥 — 웹과 같은 칸(이름표 13 · 칸 36) · 줄 스위치
    @ViewBuilder private func desk(_ s: J, _ admin: Bool) -> some View {
        let mine = s.account.str == "mine"
        TmHero(s.name.text ?? id, tag: AdTag(s.duty.bool ? "근무 중" : "근무 외", s.duty.bool ? .green : .gray)) { Text("\(id) · \(admin ? "모든 메뉴를 볼 수 있어요" : "채팅 상담만 볼 수 있어요")").ft(13, .regular, DA.mute, lh: 1.45) }
        AdSec("연락처", help: "칸을 바꾸고 다른 곳을 누르면 바로 저장돼요.") {
            VStack(alignment: .leading, spacing: 14) {
                TmSaveField(label: "이름", placeholder: "이름", value: s.name.str) { await set("name", $0) }
                TmSaveField(label: "전화번호", placeholder: "010-0000-0000", value: s.phone.str, keyboard: .phonePad, help: "알림톡을 받을 번호예요.") { await set("phone", $0) }
            }
        }
        AdSec("로그인", help: Self.loginHelp, trailing: { TmStaffPage.account(s)?.small() }) {
            VStack(alignment: .leading, spacing: 12) {
                TmSaveField(label: "이메일", placeholder: "name@gmail.com", value: s.email.str, keyboard: .emailAddress, back: true, off: mine) { await email(s, $0.lowercased()) }
                if mine { Text("내 계정 이메일은 바꿀 수 없어요").ft(13, .regular, DA.mute, lh: 1.55) }
                else if s.email.text == nil { Text("이메일을 넣으면 로그인 계정이 생겨요").ft(13, .regular, DA.mute, lh: 1.55) }
                else { DAButton(s.account.str == "none" ? "계정 만들기" : "비밀번호 재발급", .blue) { reissue(s) }.disabled(feed.busy) }
            }
        }
        AdSec("근무시간", help: Self.shiftHelp) {
            VStack(alignment: .leading, spacing: 0) {
                TmFlip(title: "신규 고객 알림 받기", seat: id, key: "on", value: s.on.bool, feed: feed, row: true)
                if admin { TmFlip(title: "24시간", seat: id, key: "h24", value: s.h24.bool, feed: feed, row: true, help: "켜면 시간과 상관없이 알림을 받아요.") }
                if !(admin && s.h24.bool) {
                    HStack(spacing: 8) {
                        TmPickField(label: "시작 시각", value: s.start.str, options: Self.times(s.start.str)) { await set("start", $0) }
                        Text("~").ft(14, .regular, DA.mute, lh: 1.45)
                        TmPickField(label: "끝 시각", value: s.end.str, options: Self.times(s.end.str)) { await set("end", $0) }
                    }
                    .padding(.top, 12)
                }
            }
        }
    }
    private static let loginHelp = "이메일이 로그인 계정이에요. 넣으면 계정과 임시 비밀번호가 만들어지고, 바꾸면 앞 계정은 지워져요."
    private static let shiftHelp = "근무시간에 신규 고객이 들어오면 알림톡 · 이메일이 가요. 근무시간 밖에 들어온 신청은 알림톡 기록에 ‘대기’로 남아요."
    @ViewBuilder private func content(_ s: J, _ admin: Bool) -> some View {
        if AdLook.desk { desk(s, admin) } else { phone(s, admin) }
    }
    @ViewBuilder private func phone(_ s: J, _ admin: Bool) -> some View {
        let mine = s.account.str == "mine"
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) { Text(s.name.text ?? id).ft(22, .bold, .ftInk).lineLimit(1); AdTag(s.duty.bool ? "근무 중" : "근무 외", s.duty.bool ? .green : .gray) }
            Text("\(id) · \(admin ? "모든 메뉴를 볼 수 있어요" : "채팅 상담만 볼 수 있어요")").ft(14, .medium, .ftSub)
        }
        AdSec("연락처", help: "칸을 바꾸고 다른 곳을 누르면 바로 저장돼요. 전화번호는 알림톡을 받을 번호예요.") {
            VStack(spacing: 14) {
                TmSaveField(label: "이름", placeholder: "이름", value: s.name.str) { await set("name", $0) }
                TmSaveField(label: "전화번호", placeholder: "010-0000-0000", value: s.phone.str, keyboard: .phonePad) { await set("phone", $0) }
            }
        }
        AdSec("로그인", help: Self.loginHelp, trailing: { TmStaffPage.account(s) }) {
            VStack(alignment: .leading, spacing: 12) {
                TmSaveField(label: "이메일", placeholder: "name@gmail.com", value: s.email.str, keyboard: .emailAddress, back: true, off: mine) { await email(s, $0.lowercased()) }
                if mine { Text("내 계정 이메일은 바꿀 수 없어요").ft(14, .medium, .ftHint) }
                else if s.email.text == nil { Text("이메일을 넣으면 로그인 계정이 생겨요").ft(14, .medium, .ftHint) }
                else { FTPill(title: s.account.str == "none" ? "계정 만들기" : "비밀번호 재발급", height: 36) { reissue(s) }.disabled(feed.busy) }
            }
        }
        AdSec("근무시간", help: Self.shiftHelp) {
            VStack(spacing: 14) {
                flip("신규 고객 알림 받기", "on", s.on.bool)
                if admin { flip("24시간", "h24", s.h24.bool, help: "켜면 시간과 상관없이 알림을 받아요.") }
                if !(admin && s.h24.bool) {
                    HStack(alignment: .bottom, spacing: 10) {
                        TmPickField(label: "시작", value: s.start.str, options: Self.times(s.start.str)) { await set("start", $0) }
                        TmPickField(label: "끝", value: s.end.str, options: Self.times(s.end.str)) { await set("end", $0) }
                    }
                }
            }
        }
    }
    private func flip(_ title: String, _ key: String, _ value: Bool, help: String? = nil) -> some View {
        Toggle(isOn: Binding(get: { flips[key] ?? value }, set: { next in
            guard flips[key] == nil else { return }
            flips[key] = next
            Task { await feed.act(["action": "staffSet", "id": id, "key": key, "value": next]); flips[key] = nil }
        })) {
            HStack(spacing: 4) { Text(title).ft(16, .medium, .ftInk2); if let help { AdHelp(help) } }
        }
        .tint(.ftBlue)
    }
    /// 30분 단위 + 지금 값이 그 사이면 그 값도
    private static func times(_ now: String) -> [(value: String, label: String)] {
        let all = (0..<48).map { String(format: "%02d:%@", $0 / 2, $0 % 2 == 1 ? "30" : "00") }
        return Set(all + [now]).sorted().map { (value: $0, label: TmStaffPage.clock($0)) }
    }

    private func set(_ key: String, _ value: String) async -> Bool { await feed.act(["action": "staffSet", "id": id, "key": key, "value": value]) != nil }
    private func email(_ s: J, _ value: String) async -> Bool {
        if let now = s.email.text, s.account.str != "none" {
            guard await nav.confirm(value.isEmpty ? "로그인 계정을 지울까요?" : "로그인 이메일을 바꿀까요?",
                                    "\(now) 계정은 지워져서 더는 로그인할 수 없어요." + (value.isEmpty ? "" : "\n\(value)로 새 계정과 임시 비밀번호를 만들어요."), ok: value.isEmpty ? "지우기" : "바꾸기") else { return false }
        }
        let r = await feed.act(["action": "staffEmail", "id": id, "email": value])
        if let r, r.invite.isObject { TmInviteSheet.show(r.invite) }
        return r != nil
    }
    private func reissue(_ s: J) {
        guard !feed.busy else { return }
        Task {
            if s.account.str != "none" {
                guard await nav.confirm("비밀번호를 새로 만들까요?", "\(s.email.str)의 지금 비밀번호는 더 이상 못 쓰고, 로그인돼 있던 기기도 로그아웃돼요.", ok: "새로 만들기") else { return }
            }
            if let r = await feed.act(["action": "staffReissue", "id": id]), r.invite.isObject { TmInviteSheet.show(r.invite) }
        }
    }
    private func remove(_ s: J) {
        Task {
            let account = s.email.text != nil && s.account.str != "none" ? "\(s.email.str) 로그인 계정도 같이 지워져요.\n" : ""
            guard await nav.confirm("\(s.name.text ?? id) 자리를 지울까요?", account + "되돌릴 수 없어요.", ok: "지우기") else { return }
            guard let r = await feed.act(["action": "staffDel", "id": id]), r.notice.text == nil else { return }
            if let pane { pane.close() } else { nav.pop() }
        }
    }
}

/// 새 로그인 계정 — 임시 비밀번호는 이 창에서 한 번만 보인다. 어디에도 적어 두지 않는다
private struct TmInviteSheet: View {
    let invite: J
    let close: () -> Void
    @MainActor static func show(_ invite: J) {
        FTDialog.present { close in TmInviteSheet(invite: invite) { close(nil) } }
    }
    var body: some View {
        FTSheet("\(invite.label.str) 로그인 계정이 만들어졌어요", desc: "임시 비밀번호는 지금 한 번만 보여요. 아래 내용을 직원에게 카톡으로 보내 주세요.") {
            VStack(alignment: .leading, spacing: 16) {
                AdInfo([.init("주소", invite.url.str), .init("이메일", invite.email.str)])
                VStack(alignment: .leading, spacing: 4) {
                    Text("임시 비밀번호").ft(13, .medium, .ftSub)
                    Text(invite.password.str).font(.system(size: 24, weight: .bold, design: .monospaced)).foregroundStyle(Color.ftInk).minimumScaleFactor(0.6).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text("직원이 처음 로그인하면 본인 비밀번호로 바꾸게 돼요.").ft(14, .medium, .ftHint, lh: 1.5)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, action: close)
                FTButton("안내 문구 복사") {
                    // 비밀번호가 든 글이라 붙임판에는 10분만 둔다
                    UIPasteboard.general.setItems([["public.utf8-plain-text": invite.message.str]], options: [.expirationDate: Date().addingTimeInterval(600)])
                    FTToast.show("복사했어요. 카톡에 붙여넣으세요")
                }
            }
        }
        .interactiveDismissDisabled()   // 밀어서 실수로 닫으면 다시 볼 수 없다
    }
}
