import SwiftUI

/// AI 이슈 카드 — 버그제보 · 추가개발 글 아래. 맡기기는 사장 계정만(웹 IssueCard)
struct OtIssueCard: View {
    let issue: OtIssue
    let canHandoff: Bool
    let changed: () -> Void
    @State private var busy = false

    private var submitted: Bool { issue.status == "submitted" }
    private var dev: String { issue.devStatus ?? "submitted" }
    private var again: Bool { submitted && (issue.devStatus == "failed" || issue.devStatus == "dismissed") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 4) { OfIcon("twinkle", 11, .ftBlue); Text("푸리링 분석").ft(12.5, .bold, .ftBlue) }
                    .padding(.horizontal, 9).frame(height: 24).background(Color(ft: 0xE8F3FF), in: Capsule())
                Text(issue.category.label).ft(12.5, .bold, issue.category.fg).padding(.horizontal, 9).frame(height: 24).background(issue.category.bg, in: Capsule())
                if !issue.ai { Text("규칙 분석").ft(12, .regular, .ftHint) }
            }
            Text(issue.title).ft(17, .bold, .ftInk, lh: 1.42, ls: -0.3).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            if !issue.explanation.isEmpty { Text(issue.explanation).ft(15, .regular, .ftInk3, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            if !issue.features.isEmpty {
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(issue.features, id: \.self) { f in
                        Text(f).ft(13, .semibold, .ftInk3).padding(.horizontal, 10).frame(height: 28).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .padding(.top, 12)
            }
            if submitted {
                HStack(spacing: 8) {
                    Text(Self.state[dev] ?? "작업 대기 중").ft(14, .semibold, tone)
                    Spacer(minLength: 0)
                    if let who = issue.submittedBy { Text(who).ft(12.5, .medium, .ftHint).lineLimit(1) }
                }
                .padding(.horizontal, 12).padding(.vertical, 10).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.top, 14)
            }
            if canHandoff, !submitted || again {
                HStack(spacing: 8) {
                    FTButton("설명 보강", .secondary, enabled: !busy) { more() }.frame(width: 104)
                    FTButton("맞아요, 작업 맡기기", loading: busy) { handoff(nil) }
                }
                .padding(.top, 16)
                if !submitted {
                    Button { dismiss() } label: { Text("아니에요").ft(14, .medium, .ftHint).frame(maxWidth: .infinity).frame(height: 38).contentShape(Rectangle()) }
                        .buttonStyle(FTPress(scale: 0.97)).disabled(busy).padding(.top, 4)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    private static let state = ["submitted": "작업 대기 중", "in_progress": "클로드 작업 중", "done": "작업 완료", "failed": "작업 실패 — 다시 맡길 수 있어요",
                                "dismissed": "제보함에서 무시됨", "new": "제보함 새 항목", "seen": "제보함 확인됨"]
    private var tone: Color {
        switch dev {
        case "done": Color(ft: 0x029359)
        case "failed": Color(ft: 0xF04452)
        case "in_progress": .ftBlue
        default: Color(ft: 0xB86E00)
        }
    }

    private func handoff(_ edited: String?) {
        guard !busy else { return }
        busy = true
        Task {
            _ = await Self.handoff(issue, edited)
            busy = false
            changed()
        }
    }
    private static func handoff(_ issue: OtIssue, _ edited: String?) async -> Bool {
        var body: [String: Any] = ["id": issue.id]
        if let edited { body["edited"] = edited }
        let r = await OfficeAPI.call("handoff", body, timeout: 20)
        if r.j == nil { ofToast(r.fail?.say("맡기지 못했어요") ?? "맡기지 못했어요", error: true); return false }
        ofToast("클로드에게 작업을 맡겼어요 — 5분 안에 시작해요")
        return true
    }
    private func more() {
        FTDialog.present(large: false) { close in OtIssueMore(text: issue.prompt.ofNil ?? issue.explanation) { text in
            guard await Self.handoff(issue, text) else { return false }
            close(nil)
            changed()
            return true
        } cancel: { close(nil) } }
    }
    private func dismiss() {
        busy = true
        Task {
            _ = await OfficeAPI.call("dismiss_issue", ["id": issue.id], timeout: 15)
            busy = false
            changed()
        }
    }
}

/// 설명 보강 — 클로드에게 줄 글을 고쳐서 맡긴다
private struct OtIssueMore: View {
    @State var text: String
    let send: (String) async -> Bool
    let cancel: () -> Void
    @State private var busy = false
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        FTSheet("설명 보강", desc: "클로드에게 줄 설명을 고치거나 보태 주세요") {
            FTTextArea(nil, "", text: $text, minLines: 7)
        } footer: {
            HStack(spacing: 8) {
                FTButton("취소", .secondary, enabled: !busy) { cancel() }
                FTButton("보강해서 맡기기", loading: busy, enabled: !clean.isEmpty) {
                    busy = true
                    Task { _ = await send(clean); busy = false }
                }
            }
        }
    }
}

/// 이슈 카드의 줄과 높이 — SwiftUI 로 재서 기억한다
@MainActor
final class OtIssueBox {
    private var heights: [Int: CGFloat] = [:]
    private let ruler = UIHostingController(rootView: AnyView(EmptyView()))
    var changed: () -> Void = {}
    init() { ruler.safeAreaRegions = [] }

    func view(_ issue: OtIssue) -> OtIssueCard { OtIssueCard(issue: issue, canHandoff: OtStore.shared.isBoss) { [weak self] in self?.changed() } }
    func height(_ issue: OtIssue, _ width: CGFloat) -> CGFloat {
        var h = Hasher()
        h.combine(issue); h.combine(width); h.combine(OtStore.shared.isBoss)
        let key = h.finalize()
        if let hit = heights[key] { return hit }
        ruler.rootView = AnyView(view(issue).frame(width: width))
        let tall = ceil(ruler.sizeThatFits(in: CGSize(width: width, height: 6000)).height)
        heights[key] = tall
        return tall
    }
}

final class OtIssueCell: UICollectionViewCell {
    private(set) var stamp = 0
    func show(_ line: OtLine, _ view: OtIssueCard, mine: Bool, width: CGFloat, card: CGFloat) {
        stamp = line.stamp
        contentConfiguration = UIHostingConfiguration {
            view.frame(width: card)
                .padding(.top, 8).padding(.leading, mine ? 0 : 52).padding(.trailing, mine ? 12 : 0)
                .frame(width: width, height: line.height, alignment: mine ? .topTrailing : .topLeading)
                .id(line.id)
        }
        .margins(.all, 0)
    }
    func grow() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        contentView.alpha = 0
        contentView.transform = CGAffineTransform(translationX: 0, y: 10)
        UIView.animate(withDuration: 0.36, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.contentView.alpha = 1; self.contentView.transform = .identity }
    }
}
