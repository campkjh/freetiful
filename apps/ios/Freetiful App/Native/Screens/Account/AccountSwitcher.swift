import SwiftUI

/// 계정 전환 — 마이 탭 두 번 누름(웹 components/AccountSwitcher). 계정 추가는 이메일 가입만(261006 사장)
@MainActor
enum AccountSwitcher {
    static let limit = 8

    static func open() {
        guard FTSession.shared.isLoggedIn, FTNav.shared.root?.presentedViewController == nil else { return }
        FTHaptic.press()
        Task {
            await FTSession.shared.rememberCurrent()
            FTDialog.present { close in AccountSheet(close: close) }
        }
    }

    /// '사회자 · 카카오 로그인' / '일반 회원 · me@mail.com' / '일반 회원 · 010-****-1234'
    static func subLabel(_ user: FTUser) -> String {
        let role = ["pro": "사회자", "admin": "관리자", "business": "업체", "planner": "플래너"][user.role] ?? "일반 회원"
        let email = (user.email ?? "").trimmingCharacters(in: .whitespaces)
        var via = email
        if email.range(of: "^(kakao|naver|google|apple)_[^@]+@(kakao|naver|google|apple)\\.freetiful\\.com$", options: [.regularExpression, .caseInsensitive]) != nil {
            let key = email.prefix { $0 != "_" }.lowercased()
            via = (["kakao": "카카오", "naver": "네이버", "google": "구글", "apple": "애플"][key] ?? "간편") + " 로그인"
        } else if email.isEmpty, let phone = user.phone {
            let d = FTPhone.digits(phone)
            via = d.count < 10 ? phone : "\(d.prefix(3))-****-\(d.suffix(4))"
        }
        return via.isEmpty ? role : "\(role) · \(via)"
    }

    static func name(_ user: FTUser?) -> String { user?.name.isEmpty == false ? user!.name : "이름 없음" }
}

/// 사진 44 · 이름 · 아래 회색 한 줄
struct AccountRow: View {
    let user: FTUser
    var body: some View {
        HStack(spacing: 12) {
            FTAvatar(user.image, seed: user.id, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(AccountSwitcher.name(user)).ft(17, .semibold, .ftInk).lineLimit(1)
                Text(AccountSwitcher.subLabel(user)).ft(13, .regular, .ftHint).lineLimit(1)
            }
            Spacer(minLength: 8)
        }
    }
}

private struct AccountSheet: View {
    let close: ((() -> Void)?) -> Void
    @State private var session = FTSession.shared
    @State private var busy: String?
    /// × 를 눌러 '빼기'가 나온 줄
    @State private var asking: String?

    /// 처음 저장한 차례 — 바꿀 때마다 줄이 뒤섞이지 않게
    private var list: [FTSavedAccount] { session.accounts.sorted { $0.addedAt < $1.addedAt } }

    var body: some View {
        FTSheet("계정 전환", desc: list.count > 1 ? "이 기기에 저장된 계정끼리 바로 바꿔요" : "계정을 추가하면 마이를 두 번 눌러\n바로 바꿀 수 있어요", inset: 16) {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, account in
                    if let user = account.profile { row(account, user).mySlide(i, from: 0.06, step: 0.045) }
                }
                Button(action: add) {
                    HStack(spacing: 12) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ftSub)
                            .frame(width: 44, height: 44).background(Color.ftFill, in: Circle())
                        Text("계정 추가").ft(17, .semibold, .ftInk2)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10).padding(.horizontal, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(AccountPress())
                .mySlide(list.count, from: 0.06, step: 0.045)
            }
            .animation(.ftOut(0.32), value: list.map(\.id))
        } footer: {
            FTButton("닫기", .secondary) { close(nil) }
        }
        .allowsHitTesting(busy == nil)
    }

    private func row(_ account: FTSavedAccount, _ user: FTUser) -> some View {
        let now = account.id == session.user?.id
        return HStack(spacing: 0) {
            Button { choose(account, user) } label: { AccountRow(user: now ? session.user ?? user : user).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(now ? .isSelected : [])
            Group {
                if now { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.ftBlue).frame(width: 40, height: 44) }
                else if busy == account.id { ProgressView().frame(width: 40, height: 44) }
                else if asking == account.id {
                    Button { remove(account, user) } label: {
                        Text("빼기").ft(14, .semibold, .ftRed).padding(.horizontal, 12).frame(height: 32).ftButtonGlass(Color.ftRedSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(FTPress())
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                } else {
                    Button { ask(account.id) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute).frame(width: 40, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(FTPress(scale: 0.9))
                        .accessibilityLabel("\(AccountSwitcher.name(user)) 이 기기에서 빼기")
                }
            }
        }
        .padding(.vertical, 10).padding(.leading, 8).padding(.trailing, 4)
        .background(now ? Color.ftFillSoft : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func ask(_ id: String) {
        FTHaptic.select()
        withAnimation(.ftSnappy) { asking = id }
        Task {
            try? await Task.sleep(for: .seconds(3))
            if asking == id { withAnimation(.ftSnappy) { asking = nil } }
        }
    }
    private func remove(_ account: FTSavedAccount, _ user: FTUser) {
        FTHaptic.warn()
        asking = nil
        session.remove(account)
        FTToast.show("\(AccountSwitcher.name(user)) 계정을 이 기기에서 뺐어요")
    }
    private func choose(_ account: FTSavedAccount, _ user: FTUser) {
        guard account.id != session.user?.id else { close(nil); return }
        FTHaptic.tap()
        busy = account.id
        Task {
            let result = await session.switchTo(account)
            busy = nil
            switch result {
            case .ok, .current:
                FTHaptic.success()
                close { FTToast.show("\(AccountSwitcher.name(user)) 계정으로 바꿨어요") }
            case .expired: FTHaptic.error(); FTToast.show("로그인이 만료돼 목록에서 뺐어요", error: true)
            case .offline: FTHaptic.error(); FTToast.show("연결이 불안정해요. 잠시 후 다시 시도해 주세요", error: true)
            }
        }
    }
    private func add() {
        FTHaptic.tap()
        guard session.accounts.count < AccountSwitcher.limit else { FTToast.show("계정은 8개까지 저장돼요. 하나를 빼고 추가해 주세요", error: true); return }
        close { FTNav.shared.push("/email/signup") }
    }
}

private struct AccountPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? Color.ftFillSoft : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 로그인 창에 붙는 '저장된 계정으로 계속' — 최근에 쓴 차례로
struct SavedAccountsList: View {
    /// 로그인이 끝났을 때(창을 닫는 건 부른 쪽)
    let onDone: () -> Void
    @State private var session = FTSession.shared
    @State private var busy: String?
    var body: some View {
        let list = session.accounts.sorted { $0.lastUsedAt > $1.lastUsedAt }.prefix(3)
        if !session.isLoggedIn, !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("저장된 계정으로 계속").ft(13, .semibold, .ftHint).padding(.leading, 8).padding(.bottom, 2)
                ForEach(list) { account in
                    if let user = account.profile {
                        Button { go(account) } label: {
                            HStack(spacing: 0) {
                                AccountRow(user: user)
                                if busy == account.id { ProgressView().frame(width: 24) }
                                else { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute) }
                            }
                            .padding(8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(AccountPress())
                    }
                }
            }
            .allowsHitTesting(busy == nil)
        }
    }
    private func go(_ account: FTSavedAccount) {
        FTHaptic.tap()
        busy = account.id
        Task {
            let result = await session.switchTo(account)
            busy = nil
            switch result {
            case .ok, .current: onDone()
            case .expired: FTHaptic.error(); FTToast.show("로그인이 만료돼 목록에서 뺐어요", error: true)
            case .offline: FTHaptic.error(); FTToast.show("연결이 불안정해요. 잠시 후 다시 시도해 주세요", error: true)
            }
        }
    }
}
