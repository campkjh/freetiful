import SwiftUI

/// 지원하기 — 고른 직무 · 이름 · 연락처 · 이메일 · 자기소개. 비즈 문의와 같은 길로 접수한다
struct CareersApply: View {
    @Binding var picked: CareersRole?
    @Environment(\.ftNav) private var nav
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var message = ""
    /// 공고를 누르지 않고 목록에서 고른 자리 — role 이거나 '기타 / 열린 지원'
    @State private var choice: Choice?
    @State private var choosing = false
    @State private var sending = false
    @State private var badEmail = false
    /// 접수 번호 — 성공할 때까지 하나로, 다시 보내도 두 번 접수되지 않게
    @State private var number = UUID().uuidString

    private enum Choice: Hashable {
        case role(Int), other
        @MainActor var label: String { switch self { case .role(let i): CareersRole.all[i].label; case .other: CareersCopy.other.now } }
        @MainActor var korean: String { switch self { case .role(let i): CareersRole.all[i].korean; case .other: CareersCopy.other.ko } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CareersHead(eyebrow: "APPLY", title: CareersCopy.apply.now)
            Text(CareersCopy.applyLead.now).ft(14, .regular, .ftHint, lh: 1.5).padding(.top, 12).bizSubRise(40, 0.15)
            if let picked { card(picked).padding(.top, 24).transition(.opacity.combined(with: .offset(y: 12))) }
            VStack(spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    FTField(plain(CareersCopy.name), text: $name, content: .name, required: true, limit: 60, submit: .next)
                    FTField(CareersCopy.phone.now, text: $phone, keyboard: .phonePad, content: .telephoneNumber, limit: 30)
                }
                FTField(plain(CareersCopy.email), text: $email, keyboard: .emailAddress, content: .emailAddress, required: true,
                        error: badEmail ? bt("이메일 주소를 확인해 주세요", "Please check your email address", "メールアドレスをご確認ください", "请检查邮箱地址") : nil, limit: 120)
                if picked == nil {
                    FTPickerField(label: nil, placeholder: CareersCopy.pick.now, value: choice?.label) { choosing = true }.transition(.opacity)
                }
                FTTextArea(plain(CareersCopy.message), text: $message, minLines: 5, required: true)
                VStack(spacing: 12) {
                    FTButton(sending ? CareersCopy.sending.now : CareersCopy.submit.now, loading: sending, action: send)
                    Text(CareersCopy.after.now).ft(11, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 4)
            }
            .padding(.top, 32)
            .bizSubRise(40, 0.2, ratio: 0.05)
        }
        .frame(maxWidth: 552)
        .frame(maxWidth: .infinity)
        .animation(.ftSlide(0.45), value: picked)
        .onChange(of: picked) { if picked != nil { choice = nil } }
        .onChange(of: email) { badEmail = false }
        .ftSheet(isPresented: $choosing) {
            FTPickSheet(CareersCopy.pick.now, items: CareersRole.all.indices.map { (id: Choice.role($0), title: Choice.role($0).label) } + [(id: Choice.other, title: Choice.other.label)], selected: choice) { choice = $0 }
        }
    }

    /// 뒤에 붙은 ' *' 는 칸 이름표가 파란 별로 그린다
    private func plain(_ t: BizText) -> String { t.now.replacingOccurrences(of: " *", with: "") }

    private func card(_ r: CareersRole) -> some View {
        HStack(spacing: 12) {
            FTIcon("lu-CheckCircle", 20, Color(ft: 0x8B5CF6))
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title).ft(14, .bold, Color(ft: 0x6D28D9), lh: 1.4)
                Text("\(r.category) · \(r.type) · \(r.place)").ft(12, .regular, Color(ft: 0x8B5CF6), lh: 1.4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { FTHaptic.tap(); picked = nil } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(ft: 0xA78BFA)).frame(width: 36, height: 36).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(bt("고른 직무 지우기", "Clear position", "選択を解除", "取消选择"))
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 12)
        .background(Color(ft: 0xF5F3FF), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(ft: 0xEDE9FE), lineWidth: 1) }
    }

    private func send() {
        let clean = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let name = clean(name), email = clean(email), message = clean(message), phone = clean(phone)
        guard !name.isEmpty, !email.isEmpty, !message.isEmpty else { nav.toast(CareersCopy.missing.now, error: true); return }
        guard email.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) != nil else { FTHaptic.warn(); withAnimation { badEmail = true }; return }
        ftHideKeyboard()
        sending = true
        let seat = picked?.korean ?? choice?.korean
        Task {
            defer { sending = false }
            do {
                if FTAPI.isMock {
                    try await Task.sleep(for: .seconds(1))   // 시험 서버에서는 진짜 메일이 나가지 않게
                } else {
                    _ = try await FTAPI.form(FTAPI.webBase + "/api/inquiry", fields: [
                        "company": "", "name": name, "phone": phone.isEmpty ? "미입력" : phone, "email": email, "type": "채용 지원",
                        "message": (seat.map { "[지원 포지션] \($0)\n\n" } ?? "") + message, "requestId": number,
                    ])
                }
                FTHaptic.success()
                nav.toast(CareersCopy.done.now)
                (self.name, self.phone, self.email, self.message) = ("", "", "", "")
                (choice, picked, number) = (nil, nil, UUID().uuidString)
            } catch { if let line = error.ftMessage { nav.toast(line, error: true) } }
        }
    }
}
