import SwiftUI

/// 업체에 문의하기 — 이름 · 연락처(로그인 정보로 채움) · 궁금한 것 · 희망 시기 · 내용 → 프리티풀 매니저
struct PartnerInquirySheet: View {
    let partner: PartnerView
    @Bindable var draft: PartnerDraft
    @State private var sending = false
    @State private var sent = false
    @Environment(\.ftDismissSheet) private var close

    var body: some View {
        ZStack {
            if sent { done.transition(.opacity.combined(with: .scale(scale: 0.96))) } else { form.transition(.opacity) }
        }
        .animation(.ftOut(0.4), value: sent)
    }

    private var form: some View {
        FTSheet("\(partner.name)에 문의하기", desc: "남겨 주시면 프리티풀 매니저가 업체와 함께 확인하고 연락드려요") {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 10) {
                    FTField(nil, "이름", text: $draft.name, content: .name, limit: 40)
                    FTField(nil, "연락처 (예: 010-1234-5678)", text: $draft.phone, keyboard: .phonePad, content: .telephoneNumber, limit: 20)
                        .onChange(of: draft.phone) { _, next in
                            let nice = FTPhone.pretty(next)
                            if nice != next { draft.phone = nice }
                        }
                }
                Text("무엇이 궁금하세요?").ft(14, .semibold, .ftInk3, ls: -0.2).padding(.top, 20).padding(.bottom, 8)
                FTFlow(gap: 8, lineGap: 8) {
                    ForEach(PartnerDraft.kinds, id: \.self) { kind in
                        let on = draft.picked.contains(kind)
                        FTChip(title: kind, on: on, icon: on ? "tm-TossCheck" : nil, height: 40) {
                            withAnimation(.ftSnappy) { if on { draft.picked.remove(kind) } else { draft.picked.insert(kind) } }
                        }
                    }
                }
                VStack(spacing: 10) {
                    FTField(nil, "희망 시기 (선택 · 예: 2027년 5월 주말)", text: $draft.when, limit: 60)
                    FTTextArea(nil, "더 남길 내용 (선택)", text: $draft.memo, minLines: 3, limit: 1000)
                }
                .padding(.top, 20)
                Text("문의 안내를 위해 이름·연락처를 프리티풀과 해당 업체가 확인해요.").ft(13, .regular, .ftHint, lh: 1.5, ls: -0.2).padding(.top, 12)
            }
            .padding(.top, 4)
        } footer: {
            FTButton(sending ? "보내는 중…" : "문의 보내기", loading: sending, enabled: draft.ready) { send() }
        }
    }

    private var done: some View {
        FTSheet {
            VStack(spacing: 0) {
                FTIcon("tm-TossCheck", 30, .ftBlue).frame(width: 56, height: 56).background(Color.ftBlueSoft, in: Circle())
                    .modifier(PartnerPop())
                Text("문의를 보냈어요").ft(21, .bold, .ftInk, lh: 1.42, ls: -0.4).padding(.top, 16)
                Text("프리티풀 매니저가 확인하고\n남겨 주신 연락처로 안내드릴게요").ft(15, .regular, .ftSub, lh: 1.55, ls: -0.2).multilineTextAlignment(.center).padding(.top, 8)
            }
            .frame(maxWidth: .infinity).padding(.top, 12)
        } footer: { FTButton("확인") { close() } }
    }

    private func send() {
        guard draft.ready, !sending else { return }
        ftHideKeyboard()
        sending = true
        Task {
            defer { sending = false }
            do {
                try await draft.send(partner)
                FTHaptic.success()
                sent = true
            } catch {
                FTHaptic.error()
                FTToast.show("문의를 보내지 못했어요. 잠시 후 다시 시도해 주세요", error: true)
            }
        }
    }
}

/// 나타날 때 한 번 톡
private struct PartnerPop: ViewModifier {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.scaleEffect(on || still ? 1 : 0.4).onAppear { withAnimation(.bouncy(duration: 0.5)) { on = true } }
    }
}
