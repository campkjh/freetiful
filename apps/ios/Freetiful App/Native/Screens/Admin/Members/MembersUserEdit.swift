import SwiftUI

/// 회원 고치기 — 바뀐 값만 보낸다. 서버는 권한 '사회자'가 오면 프로필을 승인으로 돌려놓기 때문에, 안 바꾼 권한을 보내면 정지 · 반려한 프로필이 다시 승인된다
struct UserEdit: View {
    let id: String
    let done: (J) -> Void
    @Environment(\.ftNav) private var nav
    @State private var saved: Form
    @State private var form: Form
    @State private var busy = false

    private struct Form: Equatable {
        var name, email, phone, role, photo, code, why: String
        var active, banned: Bool
        var noti: Set<String>
        init(_ u: J) {
            name = u.name.str; email = u.email.str; phone = MbText.phone(u.phone.str); role = MbText.roleKey(u.role.text); photo = u.profileImageUrl.str; code = u.referralCode.str; why = u.banReason.str
            active = u.isActive.bool; banned = u.isBanned.bool
            noti = Set(UserEdit.kinds.map(\.0).filter { u.notificationSettings[$0].bool })
        }
    }
    private static let kinds = [("chatPush", "채팅"), ("bookingPush", "예약"), ("paymentPush", "결제"), ("reviewPush", "리뷰"), ("systemPush", "공지"), ("marketingPush", "혜택 알림"), ("marketingSms", "혜택 문자"), ("marketingEmail", "혜택 이메일")]

    init(id: String, data: J, done: @escaping (J) -> Void) {
        self.id = id; self.done = done
        let form = Form(data.user)
        _saved = State(initialValue: form); _form = State(initialValue: form)
    }

    private var dirty: Bool { form != saved }
    private var badEmail: Bool { !form.email.isEmpty && form.email.range(of: "^\\S+@\\S+\\.\\S+$", options: .regularExpression) == nil }
    /// 플래너는 업체를 골라야 해서 이미 플래너일 때만 보인다
    private var roles: [(String, String)] { MbText.roles.filter { $0.0 != "planner" || form.role == "planner" || saved.role == "planner" } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                AdSec("기본 정보") {
                    VStack(spacing: 18) {
                        FTField("이름", "이름", text: $form.name, limit: 40)
                        FTField("이메일", "name@example.com", text: $form.email, keyboard: .emailAddress, content: .username, error: badEmail ? "이메일을 다시 확인해 주세요" : nil)
                        FTField("연락처", "010-0000-0000", text: Binding(get: { form.phone }, set: { form.phone = MbText.phone($0) }), keyboard: .phonePad)
                        FTField("프로필 사진 주소", "https://", text: $form.photo, keyboard: .URL)
                        FTField("추천 코드", "추천 코드", text: $form.code, keyboard: .asciiCapable)
                    }
                }
                AdSec("권한", help: "플래너는 회원 화면의 ‘플래너 업체’에서 배정하면 바뀌어요.") {
                    MbPick(title: MbText.role(form.role), value: form.role, options: roles) { form.role = $0 }
                }
                AdSec("계정") {
                    VStack(spacing: 4) {
                        MbSwitch(title: "로그인할 수 있어요", on: form.active) { form.active = $0 }
                        MbSwitch(title: "차단", help: "차단하면 앱을 쓸 수 없어요.", on: form.banned) { on in withAnimation(.ftSpring) { form.banned = on } }
                        if form.banned || !form.why.isEmpty { FTTextArea("차단한 까닭", "", text: $form.why, minLines: 2).padding(.top, 8).transition(.opacity) }
                    }
                }
                AdSec("알림 받기") {
                    Button { withAnimation(.ftSnappy) { form.noti = form.noti.count == Self.kinds.count ? [] : Set(Self.kinds.map(\.0)) } } label: {
                        Text(form.noti.count == Self.kinds.count ? "모두 끄기" : "모두 켜기").ft(14, .semibold, .ftBlueDeep).contentTransition(.opacity)
                    }
                    .buttonStyle(FTPress())
                } content: {
                    VStack(spacing: 0) {
                        ForEach(Self.kinds, id: \.0) { kind in
                            MbSwitch(title: kind.1, on: form.noti.contains(kind.0)) { on in if on { form.noti.insert(kind.0) } else { form.noti.remove(kind.0) } }
                        }
                    }
                }
            }
            .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 32)
            .ftReadable()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar { FTButton("저장하기", loading: busy, enabled: dirty) { ftHideKeyboard(); Task { await save() } } }
        .ftBar("회원 고치기", onBack: {
            guard dirty else { return true }
            Task { if await MbText.leave() { nav.pop() } }
            return false
        })
    }

    private func save() async {
        guard dirty, !busy else { return }
        if badEmail { FTToast.show("이메일을 다시 확인해 주세요", error: true); return }
        var body: [String: Any] = [:]
        func put(_ key: String, _ now: String, _ was: String) { if now != was { body[key] = now.trimmingCharacters(in: .whitespacesAndNewlines) } }
        put("name", form.name, saved.name); put("email", form.email, saved.email); put("role", form.role, saved.role); put("profileImageUrl", form.photo, saved.photo)
        put("banReason", form.why, saved.why); put("referralCode", form.code, saved.code)
        if form.phone != saved.phone { body["phone"] = MbText.digits(form.phone) }
        if form.active != saved.active { body["isActive"] = form.active }
        if form.banned != saved.banned { body["isBanned"] = form.banned }
        if form.noti != saved.noti { body["notificationSettings"] = Dictionary(uniqueKeysWithValues: Self.kinds.map { ($0.0, form.noti.contains($0.0)) }) }
        if body["role"] as? String == "pro" { guard await FTDialog.ask("사회자로 바꿀까요?", "사회자 프로필이 없으면 승인된 프로필이 저절로 만들어져요.", ok: "바꾸기") else { return } }
        if body["role"] as? String == "admin" { guard await FTDialog.ask("관리자로 바꿀까요?", "모든 관리자 화면을 쓸 수 있게 돼요.", ok: "바꾸기") else { return } }
        busy = true
        defer { busy = false }
        do {
            let next = try await AdAPI.patch("/users/\(id)", body)
            // 웹처럼 응답이 새 상세다 — 저장된 값이 새 기준
            if next.user.id.text != nil { saved = Form(next.user); form = saved; done(next) } else { saved = form }
            FTToast.show("저장했어요")
        } catch {
            MbText.toast(error, body["phone"] != nil || body["email"] != nil ? "저장하지 못했어요. 같은 번호나 이메일을 쓰는 회원이 있는지 봐 주세요" : "저장하지 못했어요")
        }
    }
}
