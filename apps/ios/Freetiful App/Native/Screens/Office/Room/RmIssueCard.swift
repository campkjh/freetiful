import SwiftUI

/// AI 이슈 — 버그제보 · 추가개발 글에서 짚은 것. 작업 맡기기는 서버가 된다고 한 계정에만
struct RmIssueCard: View {
    let issue: OtIssue
    let canHandOff: Bool
    let reload: () async -> Void
    @State private var busy = false
    private var submitted: Bool { issue.status == "submitted" }
    private var dev: String { issue.devStatus ?? "submitted" }
    private var again: Bool { submitted && (dev == "failed" || dev == "dismissed") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 4) { OfIcon("twinkle", 12, .ftBlue); Text("AI 분석").ft(12.5, .bold, .ftBlue, ls: -0.2) }.padding(.horizontal, 9).frame(height: 24).background(Color.ftBlueSoft, in: Capsule())
                RmCategoryTag(issue.category)
                if !issue.ai { Text("규칙 분석").ft(12, .regular, .ftHint, ls: 0) }
            }
            Text(issue.title).ft(17, .bold, .ftInk, lh: 1.42, ls: -0.3).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            if !issue.explanation.isEmpty { Text(issue.explanation).ft(15, .regular, .ftInk3, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            if !issue.features.isEmpty {
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(issue.features, id: \.self) { f in
                        Text(f).ft(13, .semibold, .ftInk3, ls: -0.2).padding(.horizontal, 10).frame(height: 28).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .padding(.top, 12)
            }
            if submitted { status.padding(.top, 14) }
            if canHandOff, !submitted || again { actions.padding(.top, 16) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var status: some View {
        let (label, tint, icon): (String, Color, String) = switch dev {
        case "in_progress": ("클로드 작업 중", .ftBlue, "")
        case "done": ("작업 완료", Color(ft: 0x20A85A), "checkCircle")
        case "failed": ("작업 실패 — 다시 맡길 수 있어요", .ftRed, "warning")
        case "dismissed": ("제보함에서 무시됨", Color(ft: 0xB86E00), "info")
        case "new": ("제보함 새 항목", Color(ft: 0xB86E00), "inbox")
        case "seen": ("제보함 확인됨", Color(ft: 0xB86E00), "inbox")
        default: ("작업 대기 중", Color(ft: 0xB86E00), "clock")
        }
        return HStack(spacing: 8) {
            if icon.isEmpty { ProgressView().controlSize(.mini).tint(tint) } else { OfIcon(icon, 16, tint) }
            Text(label).ft(14, .semibold, tint, ls: -0.2).frame(maxWidth: .infinity, alignment: .leading)
            if let by = issue.submittedBy?.ofNil { Text(by).ft(12.5, .medium, .ftHint, ls: 0).lineLimit(1) }
        }
        .padding(.horizontal, 12).padding(.vertical, 10).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    private var actions: some View {
        VStack(spacing: 4) {
            HStack(spacing: FT.buttonGap) {
                FTButton("설명 보강", .secondary, enabled: !busy) {
                    FTDialog.present { close in RmIssueEdit(text: issue.prompt.ofNil ?? issue.explanation) { text in if await handOff(text) { close(nil) } } cancel: { close(nil) } }
                }
                .frame(width: 112)
                FTButton("맞아요, 작업 맡기기", loading: busy, enabled: !busy) { Task { await handOff(nil) } }
            }
            if !submitted {
                Button { FTHaptic.tap(); dismiss() } label: { Text("아니에요").ft(14, .medium, .ftHint).frame(maxWidth: .infinity).frame(height: 38).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.97)).disabled(busy)
            }
        }
    }
    @discardableResult
    private func handOff(_ edited: String?) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        var body: [String: Any] = ["id": issue.id]
        if let edited { body["edited"] = edited }
        let r = await OfficeAPI.call("handoff", body, timeout: 20)
        guard r.j != nil else { if !r.cancelled { ofToast(r.fail?.say("맡기지 못했어요") ?? "맡기지 못했어요", error: true) }; return false }
        FTHaptic.success()
        ofToast("클로드에게 작업을 맡겼어요 — 5분 안에 시작해요")
        await reload()
        return true
    }
    private func dismiss() {
        busy = true
        Task {
            _ = await OfficeAPI.call("dismiss_issue", ["id": issue.id], timeout: 12)
            await reload()
            busy = false
        }
    }
}

private struct RmIssueEdit: View {
    @State var text: String
    let send: (String) async -> Void
    let cancel: () -> Void
    @State private var busy = false
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        FTSheet("설명 보강", desc: "클로드에게 줄 설명을 고치거나 보태 주세요") {
            FTTextArea(nil, "", text: $text, minLines: 7)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary, enabled: !busy, action: cancel)
                FTButton("보강해서 맡기기", loading: busy, enabled: !clean.isEmpty && !busy) { busy = true; Task { await send(clean); busy = false } }
            }
        }
    }
}
