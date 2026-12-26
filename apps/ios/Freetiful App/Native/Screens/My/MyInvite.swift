import SwiftUI

/// 친구 초대 5,000원 — 웹 my/invite
struct MyInviteScreen: View {
    private struct Row: Identifiable { let id: Int; let label: String; let avatar: String; var flip = false }
    private static let rows = [
        Row(id: 1, label: "가입완료보상", avatar: "avatar-girl-main"), Row(id: 2, label: "친구 2명 초대", avatar: "avatar-boy-main", flip: true),
        Row(id: 3, label: "친구 3명 초대", avatar: "avatar-girl"), Row(id: 4, label: "친구 4명 초대", avatar: "avatar-boy", flip: true), Row(id: 5, label: "친구 5명 초대", avatar: "avatar-woman"),
    ]
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var status = FTResource<J>("my.invite", user: true, fetch: { try await FTAPI.get("/users/referral-event", fresh: true) }, map: { $0.data.isObject ? $0.data : $0 })
    @State private var claiming: Int?
    @State private var copied = false
    @State private var asking = false
    @State private var width: CGFloat = 393

    private var st: J { status.value ?? .null }
    private var code: String? { st.referralCode.text ?? FTSession.shared.user?.raw.referralCode.text }

    var body: some View {
        let rail = FTLayout.shared.hasRail
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    FTImage("/images/referral-event/hero-top.png", side: 603, fit: .fit, placeholder: .white).aspectRatio(2268 / 3476, contentMode: .fit).id("top").accessibilityLabel("친구 초대 이벤트")
                    VStack(spacing: 24) {
                        ForEach(Array(Self.rows.enumerated()), id: \.element.id) { i, row in rowView(row).mySlide(i, from: 0.1) }
                    }
                    .padding(.horizontal, 25).padding(.top, 20).padding(.bottom, 42)
                    VStack(alignment: .leading, spacing: 30) {
                        reward
                        codeView
                        notes
                    }
                    .padding(.horizontal, 25)
                    .padding(.bottom, 48)
                }
                .frame(maxWidth: 603)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .frame(maxWidth: .infinity)
            }
            .refreshable { await status.load(force: true) }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("친구 초대", style: rail ? .hidden : .clear, items: [.share { shareCode() }])
        .task {
            await status.load()
            if status.value == nil, status.error != nil { nav.toast("이벤트 정보를 불러오지 못했습니다.", error: true) }
        }
        .ftSheet(isPresented: $asking) { claimSheet }
    }

    // MARK: 줄

    /// 화면 폭에 맞춰 늘고 주는 값(웹 clamp)
    private func fit(_ low: CGFloat, _ percent: CGFloat, _ high: CGFloat) -> CGFloat { min(high, max(low, width * percent / 100)) }

    private func rowView(_ row: Row) -> some View {
        let milestone = st.milestones.arr.first { $0.step.int == row.id }
        let claimed = milestone?.claimed.bool ?? false
        let eligible = row.id == 1 || (milestone?.eligible.bool ?? false)
        let avatar = FTImage("/images/referral-event/\(row.avatar).png", side: 72, fit: .fit, placeholder: .clear).frame(width: fit(49, 11.9, 72), height: fit(49, 11.9, 72))
        let label = Text(row.label).ft(fit(17, 3.65, 23), .bold, Color(ft: 0x343944), ls: -0.6).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
        let button = InviteButton(state: claimed ? .done : eligible ? .ready : .locked, loading: claiming == row.id, size: CGSize(width: fit(84, 20.56, 124), height: fit(36, 7.46, 45)),
                                  radius: fit(10, 2.16, 13), font: fit(15, 3.15, 20)) { claim(row.id) }
        return HStack(spacing: 12) {
            if row.flip { button; label; avatar } else { avatar; label; button }
        }
        .padding(.horizontal, fit(18, 4.64, 28)).padding(.vertical, fit(14, 3.15, 19))
        .frame(minHeight: fit(78, 17.24, 104))
        .background(Color(ft: 0xFAFAFA), in: RoundedRectangle(cornerRadius: fit(28, 6.63, 40), style: .continuous))
    }

    private var reward: some View {
        let claim = st.claim
        let state = ["approved": "승인됨", "paid": "지급완료", "rejected": "반려됨"][claim.status.str] ?? "접수중"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("받은 보상").ft(14, .semibold, Color(ft: 0x8F98AA))
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(st.claimedRewardAmount.int.comma)원").ft(24, .bold, Color(ft: 0x4482FF), ls: -0.8).contentTransition(.numericText(value: Double(st.claimedRewardAmount.int)))
                        Text("/ 5,000원").ft(14, .semibold, Color(ft: 0xA4ABBA))
                    }
                }
                Spacer(minLength: 0)
                if st.claimEligible.bool { FTButton("지급신청") { asking = true }.frame(width: 104) }
            }
            if claim.isObject { Text("신청 상태: \(state)").ft(13, .semibold, Color(ft: 0x8A93A5)) }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .background(Color(ft: 0xF8FAFF), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var codeView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("내 초대코드").ft(16, .semibold, Color(ft: 0xA4ABBA))
            HStack(spacing: 12) {
                Text(code ?? (status.isLoading ? "불러오는 중" : "잠시 뒤 다시 열어 주세요")).ft(code == nil ? 18 : 26, .bold, .ftInk, ls: 0.4).lineLimit(1).minimumScaleFactor(0.6).textSelection(.enabled)
                Spacer(minLength: 0)
                Button {
                    guard let code else { return }
                    UIPasteboard.general.string = code
                    FTHaptic.success()
                    FTToast.show("초대코드를 복사했어요.")
                    withAnimation(.easeOut(duration: 0.15)) { copied = true }
                    Task { try? await Task.sleep(for: .seconds(1.5)); withAnimation { copied = false } }
                } label: {
                    Text(copied ? "완료" : "복사").ft(17, .bold, .ftInk2).contentTransition(.opacity).padding(.horizontal, 18).frame(height: 46).ftButtonGlass(Color(ft: 0xF1F3F6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress())
                .disabled(code == nil)
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("유의사항").ft(20, .bold, .ftInk)
            ForEach(["추천 코드를 통해 친구가 가입을 완료하면 현금이 쌓입니다.", "자기 자신을 추천할 수 없습니다.", "마지막 1,000원까지 받은 뒤 본인 계좌로 5,000원이 지급됩니다.",
                     "부정한 방법으로 초대할 경우 회수될 수 있습니다."], id: \.self) {
                Text($0).ft(16, .medium, Color(ft: 0xA8B3C7), lh: 1.5).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 하는 일

    private func shareCode() {
        let text = code.map { "프리티풀에서 딱 맞는 사회자를 찾아보세요. 가입할 때 초대코드 \($0) 를 넣어 주세요!" } ?? "프리티풀에서 딱 맞는 사회자를 찾아보세요."
        nav.share(text: text, path: "/main")
    }

    private func claim(_ step: Int) {
        guard claiming == nil else { return }
        claiming = step
        Task {
            defer { claiming = nil }
            let could = st.claimEligible.bool
            do {
                let j = try await FTAPI.post("/users/referral-event/rewards/\(step)/claim")
                let next = j.data.isObject ? j.data : j
                withAnimation(.ftOut(0.4)) { status.set(next) }
                FTHaptic.success()
                FTToast.show("1,000원 보상을 받았어요.")
                // 마지막 보상까지 받았으면 바로 계좌를 묻는다
                if !could, next.claimEligible.bool, !next.claim.isObject { asking = true }
            } catch { if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) } }
        }
    }

    private var claimSheet: some View {
        let claim = st.claim
        let state = ["approved": "승인됨", "paid": "지급완료", "rejected": "반려됨"][claim.status.str] ?? "접수중"
        return MyPayoutSheet("현금 지급 신청", desc: claim.isObject ? "현재 상태: \(state)" : "5,000원 보상을 모두 받았어요.\n지급 받을 계좌를 입력해주세요.",
                      form: .init(bank: claim.bankName.str, account: FTPhone.digits(claim.accountNumber.str), holder: claim.accountHolder.text ?? FTSession.shared.user?.name ?? ""),
                      ok: claim.isObject ? "계좌정보 저장하기" : "5,000원 신청하기",
                      terms: [("수집 항목", "계좌번호, 은행명, 이름"), ("이용 목적", "프리티풀 서비스 제공 및 회원 관리, 이벤트 혜택 관리"),
                              ("보유 기간", "회원 탈퇴 시 또는 서비스 종료 시까지 보유하며, 관련 법령에 따라 일정 기간 보관될 수 있습니다.")],
                      termsNote: "개인정보 수집·이용에 동의하지 않을 권리가 있으나, 동의를 거부하실 경우 서비스 이용이 제한될 수 있습니다.") { form in
            let j = try await FTAPI.post("/users/referral-event/claim", ["bankName": form.bank, "accountHolder": form.holder, "accountNumber": form.account])
            withAnimation(.ftOut(0.3)) { status.set(j.data.isObject ? j.data : j) }
            FTToast.show("이벤트 현금 지급 신청이 접수됐어요.")
        }
    }
}

/// '+1,000원' — 받을 수 있으면 위에 '지금 받기' 말풍선이 떠다닌다
private struct InviteButton: View {
    enum Look { case ready, done, locked }
    let state: Look
    let loading: Bool
    let size: CGSize
    let radius: CGFloat
    let font: CGFloat
    let action: () -> Void
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button { FTHaptic.press(); action() } label: {
            Group {
                if loading { ProgressView().tint(.white) }
                else if state == .done { HStack(spacing: 4) { Image(systemName: "checkmark").font(.system(size: font * 0.72, weight: .bold)); Text("완료") } }
                else { Text("+1,000원") }
            }
            .font(.ft(font, .bold)).tracking(-0.5).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(minWidth: size.width).frame(height: size.height)
            .ftButtonGlass(Color(ft: state == .ready ? 0x4482FF : state == .done ? 0x8FAEFF : 0xD6E1FF), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(FTPress())
        .disabled(state != .ready || loading)
        .fixedSize()
        .overlay(alignment: .top) {
            if state == .ready, !loading {
                Text("지금 받기").ft(13, .bold, Color(ft: 0x4482FF)).fixedSize().padding(.horizontal, 10).frame(height: 28)
                    .background { InviteTail().fill(.white).shadow(color: Color(ft: 0x4482FF, 0.22), radius: 7, y: 3) }
                    .offset(y: -34 + (up && !still ? -3 : 3))
                    .onAppear { withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { up = true } }
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
    }
}

private struct InviteTail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: r, cornerRadius: 10, style: .continuous)
        p.move(to: CGPoint(x: r.midX - 5, y: r.maxY - 0.5))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY + 5))
        p.addLine(to: CGPoint(x: r.midX + 5, y: r.maxY - 0.5))
        p.closeSubpath()
        return p
    }
}
