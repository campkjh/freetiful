import SwiftUI

/// 사회자 자동응답 설정 값. 저장이 설정 묶음을 통째로 바꾸므로 화면에 안 보이는 값도 받은 그대로 돌려보낸다
@MainActor
@Observable
final class AutoReplyStore {
    var greeting = ""
    var greetingEnabled = true
    var autoApprove = false
    /// 고객 첫 말에 자동 안내 한 줄(persona.aiEnabled) — nil 이면 아직 못 받음
    var firstNotice: Bool?
    private(set) var defaultGreeting = ""
    private(set) var loaded = false
    private(set) var failed = false
    private(set) var personaFailed = false
    private(set) var saving = false
    private(set) var rewriting = false
    @ObservationIgnored private var mine = J.null
    @ObservationIgnored private var persona: [String: Any] = [:]

    func load() async {
        failed = false
        do {
            let j = try await FTAPI.get("/pro-auto-replies/me", fresh: true)
            mine = j
            greeting = j.greeting.str
            greetingEnabled = j.greetingEnabled.bool
            defaultGreeting = j.defaultGreeting.str
            autoApprove = j.autoApprove.bool
            loaded = true
        } catch {
            guard error.ftMessage != nil else { return }
            failed = true
            FTToast.show("불러오지 못했어요", error: true)
        }
    }

    /// 실패하면 기본값으로 덮지 않고 다시 시도하게 둔다(기본값을 저장하면 예전 설정이 통째로 날아간다)
    func loadPersona() async {
        personaFailed = false
        do {
            let j = try await FTAPI.get("/pro-auto-replies/me/persona", fresh: true)
            persona = (j.raw as? [String: Any] ?? [:]).filter { !["aiAvailable", "signaturePresets"].contains($0.key) }
            withAnimation(.ftSnappy) { firstNotice = j.aiEnabled.bool }
        } catch { if error.ftMessage != nil { personaFailed = true } }
    }

    func save() async {
        guard loaded, !saving else { return }
        saving = true
        defer { saving = false }
        // 자동응답이 비어 있으면 이미 써 둔 프로필 FAQ 로 채운다(웹과 같은 규칙)
        let items = mine.items.arr.isEmpty
            ? mine.faqSuggestions.arr.map { ["question": $0.question.str, "answer": $0.answer.str] as Any }
            : mine.items.arr.compactMap(\.raw)
        do {
            _ = try await FTAPI.put("/pro-auto-replies/me", [
                "greeting": greeting, "greetingEnabled": greetingEnabled, "items": items, "quoteReply": mine.quoteReply.str,
                "quoteAmount": mine.quoteAmount.int > 0 ? mine.quoteAmount.int as Any : NSNull(), "quoteEnabled": mine.quoteEnabled.b ?? true, "autoApprove": autoApprove,
            ])
            if let firstNotice {
                persona["aiEnabled"] = firstNotice
                _ = try await FTAPI.put("/pro-auto-replies/me/persona", persona)
            }
            FTToast.show("저장했어요")
        } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
    }

    /// 다듬은 문구는 칸에만 넣는다 — 눈으로 보고 저장을 눌러야 들어간다
    func rewrite() async {
        guard !greeting.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { FTToast.show("먼저 문구를 적어주세요"); return }
        rewriting = true
        defer { rewriting = false }
        do {
            let j = try await FTAPI.post("/pro-auto-replies/me/rewrite", ["text": greeting])
            guard j.changed.bool, let next = j["text"].text else { FTToast.show(j.reason.text ?? "고칠 부분이 없었어요"); return }
            withAnimation(.ftSnappy) { greeting = next }
            FTToast.show("내 말투로 다듬었어요. 확인하고 저장해주세요")
        } catch { if error.ftMessage != nil { FTToast.show("다듬기에 실패했어요", error: true) } }
    }

    func useDefault() { withAnimation(.ftSnappy) { greeting = defaultGreeting } }
}

/// 자동응답 관리 — 웹 (main)/pro-dashboard/auto-reply
struct AutoReplyScreen: View {
    @State private var store = AutoReplyStore()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                note("고객과 대화방이 열리면 인사말이 먼저 나가요. 고객이 처음 말을 걸면 아래 안내 한 줄만 자동으로 나가고, 그다음부터는 사회자님이 직접 답장해 주세요. 새 고객과 채팅이 시작되거나 고객이 답장을 기다리면 푸시와 카카오 알림톡으로 알려 드려요(알림톡은 같은 방에서 10분에 한 번까지). 자동응답은 응답률과 평균 응답시간에 영향을 주지 않아요.")
                    .padding(.horizontal, 4)
                section("섭외 요청이 오면") {
                    toggle("자동 승인", "켜 두면 새 요청을 수락하지 않아도 대화방이 바로 열리고 인사말이 나갑니다. 고객이 기다리지 않아도 되지만, 받을 수 없는 일정도 대화가 시작됩니다.", isOn: $store.autoApprove, ready: store.loaded)
                }
                section("고객이 처음 말을 걸면") { firstNotice }
                section("첫 인사말") { greeting }
            }
            .padding(.horizontal, FT.gutter)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .ftReadable(560)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar {
            if store.failed {
                FTButton("설정을 불러오지 못했어요 · 다시 불러오기", .secondary) { Task { await store.load() } }
            } else {
                FTButton("저장하기", loading: store.saving, enabled: store.loaded) {
                    ftHideKeyboard()
                    Task { await store.save() }
                }
            }
        }
        .ftBar("자동응답 관리")
        .task {
            async let mine: Void = store.load()
            async let persona: Void = store.loadPersona()
            _ = await (mine, persona)
        }
    }

    private func note(_ text: String) -> some View { Text(text).ft(13, .regular, .ftHint, lh: 1.7).fixedSize(horizontal: false, vertical: true) }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).ft(15, .semibold, .ftInk2).padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5) }
        }
    }

    private func toggle(_ title: String, _ desc: String?, isOn: Binding<Bool>, ready: Bool) -> some View {
        HStack(alignment: desc == nil ? .center : .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).ft(15, .bold, .ftInk2)
                if let desc { note(desc) }
            }
            Spacer(minLength: 0)
            FTToggle(isOn: isOn).disabled(!ready).opacity(ready ? 1 : 0.4)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var firstNotice: some View {
        let desc = "사회자님 대신 아래 한 줄만 보내요. 이미 직접 대화한 방이나 채팅방을 보고 계실 때는 보내지 않아요."
        toggle("자동 안내 한 줄 보내기", desc, isOn: Binding(get: { store.firstNotice ?? false }, set: { store.firstNotice = $0 }), ready: store.firstNotice != nil)
        if store.personaFailed {
            HStack {
                note("설정을 불러오지 못했어요.")
                Spacer(minLength: 12)
                FTPill(title: "다시 시도", height: 40) { Task { await store.loadPersona() } }
            }
            .padding(.top, 12)
        }
        // 고객에게 실제로 나가는 한 줄(상대 말풍선처럼 왼쪽 위만 뾰족)
        Text("날짜, 시간, 장소 정보 남겨주시면 확인하는대로 빠르게 답장드리겠습니다.").ft(14, .regular, .ftInk2, lh: 1.7)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.ftFill, in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 14, bottomTrailingRadius: 14, topTrailingRadius: 14, style: .continuous))
            .padding(.top, 16)
        Text("고객이 날짜와 시간·장소를 먼저 적어 보냈다면 ‘남겨주신 정보 확인하는대로 빠르게 답장드리겠습니다.’로 짧게 나가요.")
            .ft(12, .regular, .ftHint, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
    }

    @ViewBuilder
    private var greeting: some View {
        toggle("인사말 자동 발송", nil, isOn: $store.greetingEnabled, ready: store.loaded).padding(.bottom, 12)
        if store.loaded || store.failed {
            FTTextArea(nil, store.defaultGreeting, text: $store.greeting, minLines: 7).disabled(!store.loaded).transition(.opacity)
        } else {
            FTSkeleton(nil, 190, radius: 14)
        }
        Text("비워 두면 위 기본 문구가 나갑니다").ft(12, .regular, .ftHint).padding(.top, 8)
        HStack(spacing: 16) {
            Button { FTHaptic.tap(); Task { await store.rewrite() } } label: {
                HStack(spacing: 5) {
                    if store.rewriting { ProgressView().controlSize(.small).tint(.ftBlue).frame(width: 18, height: 18) }
                    else { Image(decorative: "ic-Ai").resizable().scaledToFit().frame(width: 18, height: 18) }
                    Text(store.rewriting ? "다듬는 중..." : "내 말투로 다듬기").ft(14, .semibold, .ftBlue)
                }
                .frame(height: 40).contentShape(Rectangle())
            }
            .buttonStyle(FTPress())
            .disabled(store.rewriting)
            Spacer(minLength: 0)
            if !store.defaultGreeting.isEmpty, store.greeting != store.defaultGreeting {
                Button { FTHaptic.tap(); store.useDefault() } label: { Text("기본 문구 넣기").ft(14, .semibold, .ftBlue).frame(height: 40).contentShape(Rectangle()) }
                    .buttonStyle(FTPress())
                    .transition(.opacity)
            }
        }
        .padding(.top, 2)
    }
}
