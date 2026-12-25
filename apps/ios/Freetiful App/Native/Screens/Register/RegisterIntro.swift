import SwiftUI

/// 5단계 — 사회자 소개 · 경력 · 언어 · 상세설명 · 소개영상을 쓰고 제출한다
struct RegisterIntroScreen: View {
    // 웹이 보내는 이름 그대로('터키어이' 도 웹과 서버에 쌓인 값과 맞춰 둔다)
    private static let languages = ["영어", "일본어", "중국어", "러시아어", "아랍어", "힌디어", "프랑스어", "포르투갈어", "터키어이", "스페인어", "독일어", "자바어", "베트남어", "이탈리아어", "태국어", "광둥어", "뱅골어"]
    @State private var draft: RegisterDraft
    @State private var editor: RegisterEditorModel
    @State private var asking = false
    @State private var sending = false
    @State private var sent = false
    @FocusState private var focus: Bool?
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen

    init() {
        let draft = RegisterDraft.current
        _draft = State(initialValue: draft)
        _editor = State(initialValue: RegisterEditorModel(draft.detail, look: .init(hint: "상세페이지", least: 160, line: 1.6)))
    }

    var body: some View {
        RegisterStep(step: 5, title: "사회자 프로필") {} content: {
            VStack(alignment: .leading, spacing: 28) {
                RegisterField("사회자 소개", .must) {
                    RegisterInput(placeholder: "자기소개를 작성해주세요.", text: $draft.r.intro, key: true, focus: $focus)
                }
                .mySlide(0)
                RegisterField("경력") { RegisterCareerRow(career: $draft.r.career).padding(.horizontal, -24) }.mySlide(1)
                RegisterField("언어", .optional) {
                    FTFlow { ForEach(Self.languages, id: \.self) { one in FTChip(title: one, on: draft.r.languages.contains(one)) { draft.r.languages.toggle(one) } } }
                }
                .mySlide(2)
                RegisterField("상세설명", .optional) { RegisterEditor(model: editor, edit: false) }.mySlide(3)
                RegisterField("사회자소개영상", .optional) { RegisterVideoSection(draft: draft) }.mySlide(4)
            }
        } bar: {
            FTButton("제출", enabled: !draft.r.intro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { focus = nil; editor.done(); asking = true }
        }
        .onAppear { editor.onChange = { draft.detail = $0 } }
        .onChange(of: screen?.isVisible) { _, on in if on == false { keep() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in keep() }
        .ftSheet(isPresented: $asking, onDismiss: { if sent { RegisterDone.show() } }) { confirm }
    }
    /// 글 칸에 쓰던 것까지 남긴다
    private func keep() { Task { draft.detail = await editor.current() } }

    private var confirm: some View {
        FTSheet("정말로 제출하시겠습니까?") {
            VStack(alignment: .leading, spacing: 8) {
                Text("허위로 작성된 프로필일 경우 영구제재가 이루어질 수 있습니다.").ft(16, .medium, .ftBlue, lh: 1.55)
                Text("심사기간은 최대 7일이며, 결과는 알림으로 안내드립니다.").ft(16, .regular, .ftSub, lh: 1.55)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, -12)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary, enabled: !sending) { asking = false }
                FTButton("제출", loading: sending, action: submit)
            }
        }
        .interactiveDismissDisabled(sending)
    }

    private func submit() {
        guard !sending else { return }
        sending = true
        Task {
            draft.detail = await editor.current()
            do {
                let j = try await FTAPI.post("/pro/register", await draft.payload(), timeout: 60)
                FTHaptic.success()
                if let photo = j.user.profileImageUrl.text { FTSession.shared.update(["profileImageUrl": photo]) }
                RegisterRoutes.refreshPros(j.id.text)
                sent = true
            } catch {
                if let message = error.ftMessage {   // 없으면 기다리는 사이 다른 계정으로 바뀐 것
                    FTHaptic.error()
                    nav.toast("신청 실패: \(message.isEmpty ? "서버 저장 중 오류가 발생했습니다." : message)", error: true)
                }
            }
            sending = false
            asking = false
        }
    }
}

/// 경력 — 옆으로 넘기는 칩(1년 ~ 30년). 본문 여백 밖 화면 끝까지 흐른다
private struct RegisterCareerRow: View {
    @Binding var career: Int
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(1...30, id: \.self) { year in FTChip(title: "\(year)년", on: career == year) { career = year }.id(year) }
                }
                .padding(.horizontal, 24)
            }
            .registerFade()
            .onAppear { if career > 0 { proxy.scrollTo(career, anchor: .center) } }
            .onChange(of: career) { _, year in withAnimation(.ftOut(0.4)) { proxy.scrollTo(year, anchor: .center) } }
        }
    }
}

/// 제출 완료 — 화면 전체를 덮으며 떠오르고, '확인' 을 누르면 홈이 드러난다
private struct RegisterDone: View {
    let close: ((() -> Void)?) -> Void
    @State private var shown = false

    static func show() { FTOverlay.present { close in RegisterDone(close: close) } }

    var body: some View {
        VStack(spacing: 0) {
            if shown {
                MyDoneMark(size: 84)
                Text("제출이 완료되었습니다!").ft(24, .semibold, .ftInk, lh: 1.4, ls: -0.4).padding(.top, 26).myTitleIn().accessibilityAddTraits(.isHeader)
                Text("7일 이내에 승인 결과를 알려드립니다").ft(15, .regular, .ftHint, lh: 1.5).padding(.top, 10).mySubIn()
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 32)
        .ftBottomBar { FTButton("확인", action: finish) }
        .background(Color.white.ignoresSafeArea())
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { shown = true } }
    }
    private func finish() {
        FTNav.shared.selectTab("home")
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.3)) { shown = false }
            try? await Task.sleep(for: .milliseconds(320))
            close(nil)
        }
    }
}
