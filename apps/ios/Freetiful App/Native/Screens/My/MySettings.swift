import SwiftUI
import UserNotifications

/// 프로필 설정(사회자가 아닌 회원) — 웹 my/settings. 사진 · 이름 · 전화번호 · 환불 계좌 · 탈퇴
struct MySettingsScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var session = FTSession.shared
    @State private var name = FTSession.shared.user?.name ?? ""
    @State private var phone = FTPhone.pretty(FTSession.shared.user?.phone ?? "")
    @State private var picked: FTPicked?
    @State private var saving = false
    @State private var refund = MyRefundAccount.saved
    @State private var editRefund = false
    @State private var phoneError: String?
    /// 서버에 있는 값 — 바뀐 칸만 보낸다
    @State private var base = (name: FTSession.shared.user?.name ?? "", phone: FTPhone.digits(FTSession.shared.user?.phone ?? ""))

    private var changed: Bool {
        picked != nil || name.trimmingCharacters(in: .whitespaces) != base.name || FTPhone.digits(phone) != base.phone
    }

    var body: some View {
        MyPage("프로필 설정", "사진·이름·연락처를 바꿀 수 있어요", onBack: leave) {
            VStack(spacing: 12) {
                photo.mySlide(0)
                info.mySlide(1)
                account.mySlide(2)
                Button { Task { await withdraw() } } label: { Text("회원 탈퇴").ft(14, .medium, .ftHint).padding(14).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.96))
                    .padding(.top, 8)
                    .mySlide(3)
            }
        }
        .ftBottomBar { FTButton("저장하기", loading: saving, enabled: changed) { Task { await save() } } }
        .task { await sync() }
        .ftSheet(isPresented: $editRefund) { MyRefundSheet { next in refund = next; FTToast.show("계좌가 등록되었습니다") } }
    }

    private var photo: some View {
        Button { Task { if let p = await FTPhotos.choose(limit: 1, maxSide: 1200).first { picked = p } } } label: {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let image = picked?.image { Image(uiImage: image).resizable().scaledToFill() }
                    else { FTAvatar(session.user?.image, seed: session.user?.id, size: 96) }
                }
                .frame(width: 96, height: 96)
                .clipShape(Circle())
                Image(systemName: "camera.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .ftButtonGlass(Color.ftBlue, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
            }
        }
        .buttonStyle(FTPress(scale: 0.95))
        .accessibilityLabel("프로필 사진 바꾸기")
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .myCard()
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("기본 정보").ft(17, .semibold, .ftInk2)
            FTField("이름", "이름을 입력하세요", text: $name, content: .name, limit: 30)
            VStack(alignment: .leading, spacing: 8) {
                FTLabel("이메일")
                HStack(spacing: 8) {
                    Text(session.user?.email ?? "").ft(17, .regular, .ftHint).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "lock.fill").font(.system(size: 13)).foregroundStyle(Color.ftMute)
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
                FTFieldNote(helper: "이메일은 변경할 수 없습니다", error: nil)
            }
            FTField("전화번호", "010-0000-0000", text: $phone, keyboard: .numberPad, content: .telephoneNumber, error: phoneError, limit: 13)
                .onChange(of: phone) { _, next in
                    phoneError = nil
                    let pretty = FTPhone.pretty(next)
                    if pretty != next { phone = pretty }
                }
        }
        .padding(20)
        .myCard()
    }

    private var account: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("환불 계좌").ft(17, .semibold, .ftInk2)
            HStack(spacing: 12) {
                if let refund {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(refund.bank).ft(16, .bold, .ftInk2)
                        Text("\(refund.number) · \(refund.holder)").ft(13, .regular, .ftHint).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    FTPill(title: "삭제") {
                        Task {
                            guard await nav.confirm("환불 계좌를 지울까요?", ok: "지우기") else { return }
                            MyRefundAccount.saved = nil
                            withAnimation(.ftOut(0.25)) { self.refund = nil }
                            FTToast.show("계좌가 삭제되었습니다")
                        }
                    }
                } else {
                    Text("등록된 환불 계좌가 없습니다").ft(14, .regular, .ftHint)
                    Spacer(minLength: 0)
                    FTPill(title: "계좌 등록하기") { editRefund = true }
                }
            }
            .padding(16)
            .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(20)
        .myCard()
    }

    // MARK: 하는 일

    private func sync() async {
        let untouched = !changed
        await session.refreshProfile(fresh: 5)
        guard let user = session.user else { return }
        base = (user.name, FTPhone.digits(user.phone ?? ""))
        if untouched { name = base.name; phone = FTPhone.pretty(base.phone) }
    }

    private func save() async {
        guard !saving else { return }
        ftHideKeyboard()
        let nextName = name.trimmingCharacters(in: .whitespaces)
        guard !nextName.isEmpty else { FTToast.show("이름을 입력해 주세요", error: true); return }
        saving = true
        defer { saving = false }
        do {
            if let file = picked {
                let j = try await FTAPI.upload("/users/profile/image", file: file.data, name: file.name, mime: file.mime)
                if let url = j.profileImageUrl.text ?? j.data.profileImageUrl.text { session.update(["profileImageUrl": url]) }
                picked = nil
            }
            var changes: [String: Any] = [:]
            if nextName != base.name { changes["name"] = nextName }
            let digits = FTPhone.digits(phone)
            if digits != base.phone { changes["phone"] = digits }
            if !changes.isEmpty {
                let j = try await FTAPI.put("/users/profile", changes)
                let box = j.data.isObject ? j.data : j
                session.update(["name": box["name"].text ?? nextName, "phone": box.phone.text ?? digits])
                base = (box["name"].text ?? nextName, FTPhone.digits(box.phone.text ?? digits))
            }
            FTHaptic.success()
            FTToast.show("저장되었습니다")
        } catch {
            guard let message = error.ftMessage else { return }
            FTHaptic.error()
            // 409 = 다른 계정이 쓰는 번호 — 예전에 로그인 없이 신청한 계정이면 합칠지 묻는다
            if (error as? FTAPI.Failure)?.status == 409 {
                phoneError = message
                GuestMerge.askPhone(phone)
            } else { FTToast.show(message, error: true) }
        }
    }

    /// 고친 채로 나가려 하면 한 번 묻는다
    private func leave() -> Bool {
        guard changed, !saving else { return true }
        Task {
            if await nav.confirm("저장하지 않고 나갈까요?", "바꾼 내용이 사라져요.", ok: "나가기", cancel: "계속 쓰기") { nav.pop() }
        }
        return false
    }

    private func withdraw() async {
        guard await nav.confirm("정말 탈퇴하시겠어요?", "탈퇴 시 모든 데이터가 삭제되며\n복구할 수 없습니다.", ok: "탈퇴하기", cancel: "아니오") else { return }
        do {
            _ = try await FTAPI.post("/users/delete-account")
            await session.signOut()
            FTToast.show("회원 탈퇴가 완료되었습니다")
        } catch { FTToast.show("탈퇴 처리에 실패했습니다", error: true) }
    }
}

/// 환불 계좌 — 이 기기에만 적어 둔다(서버에 보내지 않음, 웹과 같다)
struct MyRefundAccount: Codable, Equatable {
    var bank: String, number: String, holder: String
    static let banks = ["국민은행", "신한은행", "하나은행", "우리은행", "IBK기업", "NH농협", "카카오뱅크", "토스뱅크", "케이뱅크"]

    @MainActor private static var key: String { "refund." + (FTSession.shared.user?.id ?? "guest") }
    @MainActor static var saved: MyRefundAccount? {
        get { FTKeychain.read(MyRefundAccount.self, key) }
        set { FTKeychain.write(newValue, key) }
    }
}

private struct MyRefundSheet: View {
    let onSave: (MyRefundAccount) -> Void
    @Environment(\.ftDismissSheet) private var dismiss
    @State private var bank: String?
    @State private var number = ""
    @State private var holder = FTSession.shared.user?.name ?? ""

    var body: some View {
        FTSheet("환불 받을 계좌를 알려주세요", desc: "이 기기에만 저장돼요") {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    FTLabel("은행")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(MyRefundAccount.banks, id: \.self) { name in
                            MyPickTile(title: name, on: bank == name) { bank = name }
                        }
                    }
                }
                FTField("계좌번호", "숫자만 입력해 주세요", text: $number, keyboard: .numberPad, limit: 20)
                FTField("예금주", "예금주명", text: $holder, content: .name, limit: 20)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { dismiss() }
                FTButton("등록", enabled: bank != nil && number.count >= 8 && !holder.trimmingCharacters(in: .whitespaces).isEmpty) {
                    let next = MyRefundAccount(bank: bank ?? "", number: number, holder: holder.trimmingCharacters(in: .whitespaces))
                    MyRefundAccount.saved = next
                    dismiss()
                    onSave(next)
                }
            }
        }
    }
}

/// 고르는 네모 칸(은행 등)
struct MyPickTile: View {
    let title: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            Text(title).ft(15, .semibold, on ? .ftBlue : .ftInk3).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity).frame(height: 48)
                .ftButtonGlass(on ? Color.ftBlueSoft : .ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.ftBlue : .clear, lineWidth: 1.5))
        }
        .buttonStyle(FTPress())
        .animation(.easeOut(duration: 0.15), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - 알림 설정

struct MyNotifySettingsScreen: View {
    private struct Item: Identifiable { let id: String; let title: String; let desc: String; var on: Bool }
    private static let rows: [(String, String, String, Bool)] = [
        ("chatPush", "채팅 알림", "새 메시지 수신 시 알림", true),
        ("bookingPush", "예약 알림", "예약 확정, 변경, 취소 시 알림", true),
        ("paymentPush", "결제 알림", "결제 완료, 환불 처리 시 알림", true),
        ("reviewPush", "리뷰 알림", "리뷰 작성 요청 및 답변 알림", true),
        ("systemPush", "시스템 알림", "서비스 공지, 업데이트 알림", true),
        ("marketingPush", "마케팅 알림", "이벤트, 프로모션 정보", false),
        ("marketingSms", "마케팅 SMS", "SMS로 마케팅 정보 수신", false),
        ("marketingEmail", "마케팅 이메일", "이메일로 마케팅 정보 수신", false),
    ]
    private static func items(_ j: J?) -> [Item] {
        rows.map { key, title, desc, on in Item(id: key, title: title, desc: desc, on: j?[key].b ?? on) }
    }

    @Environment(\.scenePhase) private var phase
    @Environment(\.ftNav) private var nav
    @State private var data = FTResource<J>("my.notify", user: true, fetch: { try await FTAPI.get("/users/notification-settings") }, map: { $0.data.isObject ? $0.data : $0 })
    @State private var permission: UNAuthorizationStatus?
    @State private var saving: Set<String> = []

    var body: some View {
        let items = Self.items(data.value)
        MyPage("알림 설정", "받고 싶은 알림만 골라 받으세요") {
            VStack(spacing: 10) {
                push.mySlide(0)
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).ft(17, .semibold, .ftInk2)
                            Text(item.desc).ft(13, .regular, .ftHint)
                        }
                        Spacer(minLength: 0)
                        FTToggle(isOn: Binding(get: { item.on }, set: { next in Task { await toggle(item.id, next) } }))
                            .allowsHitTesting(!saving.contains(item.id))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .frame(minHeight: 60)
                    .myCard()
                    .mySlide(i + 1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .task { await check(); await data.load() }
        .onChange(of: phase) { _, now in if now == .active { Task { await check() } } }
    }

    private var push: some View {
        let on = permission == .authorized || permission == .provisional || permission == .ephemeral
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("푸시 알림 권한").ft(17, .semibold, .ftInk2)
                Text(on ? "이 기기에서 푸시 수신 가능" : permission == .denied ? "아이폰 설정에서 알림을 허용해 주세요" : "알림을 받으려면 권한을 허용해주세요").ft(13, .regular, .ftSub)
            }
            Spacer(minLength: 0)
            Button { Task { await allow() } } label: {
                Text(on ? "활성화됨" : permission == .denied ? "설정 열기" : "허용").ft(14, .semibold, on ? .ftBlue : .white)
                    .padding(.horizontal, 14).frame(height: 36)
                    .ftButtonGlass(on ? Color(ft: 0xDCEBFF) : .ftBlue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(FTPress(scale: 0.95))
            .disabled(on)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(minHeight: 60)
        .myCard(fill: Color(ft: 0xEDF4FF), line: Color(ft: 0xC9DFFF))
    }

    private func check() async {
        let now = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if now != permission { withAnimation(permission == nil ? nil : .ftOut(0.25)) { permission = now } }
    }
    private func allow() async {
        FTHaptic.tap()
        if permission == .denied {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { _ = await UIApplication.shared.open(url) }
            return
        }
        let ok = await FTPush.shared.ask()
        await check()
        if ok { FTToast.show("푸시 알림이 활성화되었습니다") }
    }
    private func toggle(_ key: String, _ on: Bool) async {
        let before = data.value
        saving.insert(key)
        defer { saving.remove(key) }
        func put(_ value: Bool, in j: J?) -> J {
            var dict = (j?.raw as? [String: Any]) ?? Dictionary(uniqueKeysWithValues: Self.rows.map { ($0.0, $0.3 as Any) })
            dict[key] = value
            return J(dict)
        }
        data.set(put(on, in: before))
        do {
            let j = try await FTAPI.put("/users/notification-settings", [key: on])
            let box = j.data.isObject ? j.data : j
            data.set(put(box[key].b ?? on, in: data.value))
            if on, key.hasSuffix("Push"), permission != .authorized { await allow() }
        } catch {
            data.set(put(!on, in: data.value))
            FTToast.show("알림 설정 저장에 실패했습니다", error: true)
        }
    }
}
