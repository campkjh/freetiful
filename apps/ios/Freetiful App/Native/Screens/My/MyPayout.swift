import SwiftUI

/// 상금 · 보상 받을 계좌 시트 — 신규 가입 미션 · 친구 초대가 같이 쓴다
struct MyPayoutSheet: View {
    struct Form { var phone = "", bank = "", account = "", holder = "" }
    static let banks = ["국민은행", "신한은행", "우리은행", "하나은행", "NH농협", "IBK기업", "카카오뱅크", "토스뱅크", "케이뱅크", "SC제일", "새마을금고", "우체국", "수협", "신협",
                        "대구은행", "부산은행", "경남은행", "광주은행", "전북은행", "제주은행"]

    let title: String
    let desc: String
    var asksPhone = false
    let ok: String
    let terms: [(title: String, text: String)]
    let termsNote: String
    /// 실패하면 던진다 — 서버 문구를 시트 안에 보여 준다
    let submit: (Form) async throws -> Void

    @State private var form: Form
    @State private var agreed = false
    @State private var showTerms = false
    @State private var allBanks = false
    @State private var busy = false
    @State private var error: String?
    @Environment(\.ftDismissSheet) private var dismiss

    init(_ title: String, desc: String, asksPhone: Bool = false, form: Form, ok: String, terms: [(title: String, text: String)], termsNote: String, submit: @escaping (Form) async throws -> Void) {
        self.title = title; self.desc = desc; self.asksPhone = asksPhone; self.ok = ok; self.terms = terms; self.termsNote = termsNote; self.submit = submit
        _form = State(initialValue: form)
    }

    private var phoneOk: Bool { FTPhone.digits(form.phone).range(of: "^01\\d{8,9}$", options: .regularExpression) != nil }
    private var ready: Bool {
        (!asksPhone || phoneOk) && !form.bank.isEmpty && (8...20).contains(form.account.count) && !form.holder.trimmingCharacters(in: .whitespaces).isEmpty && agreed
    }
    /// 예전에 직접 적은 은행 이름이면 맨 앞에
    private var banks: [String] {
        let base = allBanks || (!form.bank.isEmpty && !Self.banks.prefix(8).contains(form.bank)) ? Self.banks : Array(Self.banks.prefix(8))
        return form.bank.isEmpty || Self.banks.contains(form.bank) ? base : [form.bank] + base
    }

    var body: some View {
        FTSheet(title, desc: desc) {
            VStack(alignment: .leading, spacing: 18) {
                if asksPhone {
                    FTField("연락처", "010-0000-0000", text: $form.phone, keyboard: .numberPad, content: .telephoneNumber,
                            error: FTPhone.digits(form.phone).count >= 10 && !phoneOk ? "휴대폰 번호를 확인해 주세요" : nil, limit: 13)
                        .onChange(of: form.phone) { _, next in
                            let pretty = FTPhone.pretty(next)
                            if pretty != next { form.phone = pretty }
                        }
                }
                VStack(alignment: .leading, spacing: 8) {
                    FTLabel("은행")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(banks, id: \.self) { name in MyPickTile(title: name, on: form.bank == name) { form.bank = name } }
                        if banks.count < Self.banks.count { MyPickTile(title: "더 보기", on: false) { withAnimation(.ftOut(0.3)) { allBanks = true } } }
                    }
                }
                FTField("계좌번호", "- 없이 숫자만", text: $form.account, keyboard: .numberPad, error: !form.account.isEmpty && form.account.count < 8 ? "계좌번호를 끝까지 넣어 주세요" : nil, limit: 20)
                    .onChange(of: form.account) { _, next in
                        let digits = FTPhone.digits(next)
                        if digits != next { form.account = digits }
                    }
                FTField("예금주", "통장에 적힌 이름", text: $form.holder, content: .name, limit: 20)
                agree
                if let error { Text(error).ft(14, .medium, .ftRed, lh: 1.45).fixedSize(horizontal: false, vertical: true) }
            }
        } footer: {
            FTButton(ok, loading: busy, enabled: ready) { Task { await send() } }
        }
    }

    private var agree: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                MyCheck(on: $agreed) { Text("[필수] ").font(.ft(15, .semibold)).foregroundStyle(Color.ftBlue) + Text("개인정보 수집·이용 동의").font(.ft(15, .semibold)).foregroundStyle(Color.ftInk2) }
                Spacer(minLength: 0)
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.3)) { showTerms.toggle() } } label: { Text(showTerms ? "접기" : "보기").ft(14, .medium, .ftHint).underline().padding(6).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
            }
            if showTerms {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(terms, id: \.title) { t in
                        (Text(t.title + "  ").font(.ft(13, .bold)).foregroundStyle(Color.ftInk3) + Text(t.text).font(.ft(13)).foregroundStyle(Color.ftSub)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(termsNote).ft(13, .regular, .ftHint, lh: 1.5).fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func send() async {
        guard ready, !busy else { return }
        ftHideKeyboard()
        busy = true
        defer { busy = false }
        withAnimation { error = nil }
        var next = form
        next.phone = FTPhone.digits(form.phone)
        next.holder = form.holder.trimmingCharacters(in: .whitespaces)
        do {
            try await submit(next)
            FTHaptic.success()
            dismiss()
        } catch {
            FTHaptic.error()
            if let text = error.ftMessage { withAnimation { self.error = text } }
        }
    }
}

/// 동그란 체크 + 글
struct MyCheck<Label: View>: View {
    @Binding var on: Bool
    @ViewBuilder var label: () -> Label
    var body: some View {
        Button { FTHaptic.select(); withAnimation(.ftSnappy) { on.toggle() } } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundStyle(on ? Color.ftBlue : .ftDash).contentTransition(.symbolEffect(.replace))
                label().multilineTextAlignment(.leading).padding(.top, 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 유의사항 묶음 — 글자 앞은 작은 회색 가운뎃점
struct MyNotes: View {
    var title = "유의사항"
    let lines: [String]
    var size: CGFloat = 13.5
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).ft(15, .bold, .ftInk3).padding(.bottom, 4)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("·").ft(size, .bold, .ftMute)
                    Text(line).ft(size, .regular, .ftHint, lh: 1.55).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
