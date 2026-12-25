import SwiftUI

/// '같은 번호로 쓰던 계정이 있어요 — 합칠까요?' (웹 components/GuestMergePrompt)
///  ① 기기: 저장된 계정 가운데 비회원 계정이 남아 있으면 그 토큰으로 바로 합치기
///  ② 번호: 설정에서 번호가 겹치거나(409) 퀵매칭에 다른 번호를 적었으면 → 알림톡 인증번호 → 합치기
/// '다음에'를 누르면 7일 동안 다시 묻지 않는다
@MainActor
enum GuestMerge {
    /// 이번 실행에서 이미 물어본 짝(저장 계정>나)
    private static var scanned: Set<String> = []
    private static var task: Task<Void, Never>?

    static func start() {
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { _ in MainActor.assumeIsolated { schedule() } }
        schedule()
    }

    private static func schedule() {
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { await scan() }
        }
    }
    private static var me: FTUser? {
        guard let user = FTSession.shared.user, user.role == "general" else { return nil }
        return user
    }
    private static var isFree: Bool { FTNav.shared.root.map { $0.viewIfLoaded?.window != nil && $0.presentedViewController == nil } ?? false }
    private static func isLater(_ key: String) -> Bool { Date().timeIntervalSince1970 - FTStore.double("merge." + key) < 7 * 86400 }
    fileprivate static func later(_ key: String) { FTStore.set("merge." + key, Date().timeIntervalSince1970) }

    private static func scan() async {
        guard let me else { return }
        let list = FTSession.shared.accounts.filter {
            $0.id != me.id && ($0.profile?.role ?? "general") == "general" && !scanned.contains("\($0.id)>\(me.id)") && !isLater("d:\($0.id)>\(me.id)")
        }
        for account in list.prefix(7) {
            guard isFree, !Task.isCancelled else { return }
            scanned.insert("\(account.id)>\(me.id)")
            guard case .ok(_, let tokens) = await FTSession.shared.alive(account), self.me?.id == me.id else { continue }
            guard let j = try? await FTAPI.post("/users/me/merge-guest/check", ["guestToken": tokens.access]), j.eligible.bool, isFree, self.me?.id == me.id else { continue }
            show(.device(id: account.id, token: tokens.access, guest: j.guest))
            return
        }
    }

    /// 이 번호로 합칠 기록이 있는지 물어본다(있을 때만 창이 뜬다)
    static func askPhone(_ phone: String) {
        let digits = FTPhone.digits(phone)
        guard let me, !digits.isEmpty, !isLater("p:\(digits)>\(me.id)") else { return }
        Task {
            guard let j = try? await FTAPI.post("/users/me/merge-guest/phone", ["phone": digits]), j.candidate.bool, self.me?.id == me.id else { return }
            show(.ask(phone: digits, masked: j.phone.text))
        }
    }

    private static func show(_ step: MergeSheet.Step) { FTDialog.present { close in MergeSheet(step: step, close: close) } }

    fileprivate static func lines(_ c: J) -> [String] {
        [c.requests.int > 0 ? "견적 요청 \(c.requests.int)건" : "", c.chats.int > 0 ? "채팅방 \(c.chats.int)개" : "",
         c.quotations.int > 0 ? "받은 견적서 \(c.quotations.int)개" : "", c.payments.int > 0 ? "결제 \(c.payments.int)건" : ""].filter { !$0.isEmpty }
    }
}

private struct MergeSheet: View {
    enum Step { case device(id: String, token: String, guest: J), ask(phone: String, masked: String?), code(phone: String, masked: String?), done(J) }
    @State var step: Step
    let close: ((() -> Void)?) -> Void
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        Group {
            switch step {
            case .device(let id, let token, let guest): device(id, token, guest)
            case .ask(let phone, let masked): ask(phone, masked)
            case .code(let phone, let masked): codeView(phone, masked)
            case .done(let result): done(result)
            }
        }
        .allowsHitTesting(!busy)
    }

    private func device(_ id: String, _ token: String, _ guest: J) -> some View {
        let lines = GuestMerge.lines(guest.counts)
        return FTSheet("같은 번호로 쓰던 계정이 있어요", desc: "\(guest.phone.text.map { "\($0) 번호로 " } ?? "")로그인 없이 신청한 기록이에요.\n이 계정으로 합치면 견적·채팅을 여기서 볼 수 있어요.") {
            VStack(alignment: .leading, spacing: 12) {
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(lines, id: \.self) { Text($0).ft(15, .semibold, .ftInk2).padding(.vertical, 9) }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
                notes(guest.phone.text)
            }
        } footer: {
            buttons("다음에", { later("d:\(id)") }, "합치기") {
                try await finish(FTAPI.post("/users/me/merge-guest", ["guestToken": token]), account: id)
            }
        }
    }
    private func ask(_ phone: String, _ masked: String?) -> some View {
        FTSheet("이 번호로 신청한 기록이 있어요", desc: "\(masked ?? "이") 번호로 로그인 없이 신청한 견적·채팅이 있어요.\n카카오톡으로 본인 확인하고 이 계정으로 합칠까요?") {
            errorText
        } footer: {
            buttons("다음에", { later("p:\(phone)") }, "인증번호 받기", fail: "인증번호를 보내지 못했어요") { try await send(phone, masked) }
        }
    }
    private func codeView(_ phone: String, _ masked: String?) -> some View {
        FTSheet("인증번호를 보냈어요", desc: "\(masked ?? "그 번호") 카카오톡 알림톡으로 온 6자리를 넣어 주세요.") {
            VStack(alignment: .leading, spacing: 12) {
                FTField(nil, "000000", text: $code, keyboard: .numberPad, content: .oneTimeCode, limit: 6)
                    .onChange(of: code) { _, next in
                        let digits = String(FTPhone.digits(next).prefix(6))
                        if digits != next { code = digits }
                        error = nil
                    }
                notes(masked)
            }
        } footer: {
            buttons("다시 받기", { run("인증번호를 보내지 못했어요") { try await send(phone, masked) } }, "합치기", enabled: code.count == 6) {
                try await finish(FTAPI.post("/users/me/merge-guest/phone/verify", ["phone": phone, "code": code]), account: nil)
            }
        }
    }
    private func done(_ r: J) -> some View {
        let lines = GuestMerge.lines(r.moved)
        return FTSheet("합쳤어요", desc: (lines.isEmpty ? "이제 이 계정에서 예전 기록을 볼 수 있어요." : lines.joined(separator: " · ") + "\n이제 이 계정에서 볼 수 있어요.")
                       + (r.phoneMoved.bool ? "\n앞으로 알림톡도 이 계정으로 와요." : ""), footer: {
            FTButton("확인") {
                close {
                    // 화면마다 들고 있던 목록(채팅 · 견적)을 새로
                    FTCache.shared.clearUser()
                    NotificationCenter.default.post(name: .ftSessionChanged, object: nil, userInfo: ["quiet": true])
                    Task { await FTSession.shared.refreshProfile() }
                }
            }
        })
    }

    private func notes(_ phone: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text((phone != nil && FTSession.shared.user?.phone == nil ? "번호도 이 계정으로 옮겨요 · " : "") + "합친 뒤에는 되돌릴 수 없어요").ft(13, .regular, .ftHint, lh: 1.5)
            errorText
        }
    }
    @ViewBuilder private var errorText: some View {
        if let error { Text(error).ft(14, .medium, .ftRed, lh: 1.45).fixedSize(horizontal: false, vertical: true) }
    }
    private func buttons(_ left: String, _ onLeft: @escaping () -> Void, _ right: String, enabled: Bool = true, fail: String = "합치지 못했어요. 잠시 뒤 다시 해 주세요",
                         _ action: @escaping () async throws -> Void) -> some View {
        HStack(spacing: FT.buttonGap) {
            FTButton(left, .secondary, action: onLeft)
            FTButton(right, loading: busy, enabled: enabled) { run(fail, action) }
        }
    }

    private func later(_ key: String) {
        if let me = FTSession.shared.user?.id { GuestMerge.later("\(key)>\(me)") }
        close(nil)
    }
    private func run(_ fail: String, _ action: @escaping () async throws -> Void) {
        guard !busy else { return }
        ftHideKeyboard()
        busy = true
        withAnimation { error = nil }
        Task {
            do { try await action() } catch {
                FTHaptic.error()
                withAnimation { self.error = error.ftMessage ?? fail }
            }
            busy = false
        }
    }
    private func send(_ phone: String, _ masked: String?) async throws {
        let j = try await FTAPI.post("/users/me/merge-guest/phone/send", ["phone": phone])
        code = ""
        withAnimation(.ftOut(0.3)) { step = .code(phone: phone, masked: j.phone.text ?? masked) }
    }
    private func finish(_ r: J, account: String?) async {
        if let next = r.user.raw as? [String: Any] { FTSession.shared.update(next.mapValues { $0 }) }
        if let account { FTSession.shared.forget(account) }
        await FTSession.shared.rememberCurrent()
        FTHaptic.success()
        withAnimation(.ftOut(0.3)) { step = .done(r) }
    }
}
