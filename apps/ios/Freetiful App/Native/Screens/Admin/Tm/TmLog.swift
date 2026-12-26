import SwiftUI
import UIKit

/// 대화 — 앱 채팅방과 같은 말풍선. 우리(상담원 · 봇)는 오른쪽, 고객 · 사회자는 왼쪽
struct TmLog: View {
    let msgs: [J]
    var sending: [TmWait] = []
    var onBack: (TmWait) -> Void = { _ in }
    var onDrop: (TmWait) -> Void = { _ in }
    @State private var width: CGFloat = 340
    @State private var tick = 0

    var body: some View {
        let _ = tick
        VStack(spacing: 0) {
            if msgs.isEmpty, sending.isEmpty {
                FTEmpty("아직 대화가 없어요").frame(minHeight: 200)
            }
            ForEach(lines) { TmBubble(line: $0, limit: width * (AdLook.desk ? 0.74 : 0.76)).equatable() }
            ForEach(sending) { wait($0) }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // 봇의 예약 말은 때가 되면 '곧 보냄'을 뗀다
        .task(id: soon) {
            guard let soon else { return }
            try? await Task.sleep(for: .seconds(max(0.2, soon / 1000 - Date().timeIntervalSince1970)))
            if !Task.isCancelled { tick += 1 }
        }
    }
    private var soon: Double? { let now = Date().timeIntervalSince1970 * 1000; return msgs.compactMap { $0.at.d }.filter { $0 > now + 1000 }.min() }

    private var lines: [TmBubble.Line] {
        let now = Date().timeIntervalSince1970 * 1000
        let facts = msgs.map { m in (m: m, at: m.at.d ?? 0, day: TmText.day(m.at), clock: FTDate.text(m.at.date, "a h:mm")) }
        func joined(_ a: Int, _ b: Int) -> Bool {
            guard facts.indices.contains(a), facts.indices.contains(b) else { return false }
            let x = facts[a], y = facts[b]
            return x.m.from.str == y.m.from.str && x.m.by.str == y.m.by.str && x.day == y.day && abs(y.at - x.at) <= 180_000
        }
        return facts.indices.map { i in
            let f = facts[i], from = f.m.from.str, end = !joined(i, i + 1)
            return TmBubble.Line(
                id: f.m.id.str, text: f.m["text"].str, mine: from == "staff" || from == "bot", bot: from == "bot",
                day: i == 0 || facts[i - 1].day != f.day ? f.day : nil, by: joined(i - 1, i) ? nil : f.m.by.str, end: end,
                time: end || facts[i + 1].clock != f.clock ? (f.at > now + 1000 ? "곧 보냄 " : "") + f.clock : nil)
        }
    }

    private func wait(_ w: TmWait) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(alignment: .bottom, spacing: 6) {
                if w.state == .sending { Text("보내는 중").ft(12, .regular, .ftHint).fixedSize() }
                TmHug(limit: width * 0.76) { TmBubble.words(w.text, mine: true, bot: false, tail: true) }.opacity(w.state == .sending ? 0.6 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            if w.state != .sending {
                Text(w.state == .unsure ? "보내졌는지 확인하지 못했어요. 대화에 안 보이면 다시 보내 주세요" : "못 보냈어요")
                    .ft(13, .medium, AdTone.red.fg, lh: 1.4).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    FTPill(title: "입력창에 되돌리기") { onBack(w) }
                    FTPill(title: "지우기", fg: .ftInk3, bg: .ftFill) { onDrop(w) }
                }
            }
        }
        .padding(.top, 10)
        .transition(.opacity)
    }
}

/// 말 한 줄 — 날짜 · 보낸 사람 · 말풍선 · 시각
struct TmBubble: View, Equatable {
    struct Line: Identifiable, Equatable {
        let id: String
        let text: String
        let mine: Bool
        let bot: Bool
        let day: String?
        let by: String?
        let end: Bool
        let time: String?
    }
    let line: Line
    let limit: CGFloat
    static func == (a: TmBubble, b: TmBubble) -> Bool { a.line == b.line && a.limit == b.limit }

    var body: some View {
        VStack(spacing: 0) {
            if let day = line.day { if desk { Text(day).ft(13, .regular, .ftHint, lh: 1.45).padding(.vertical, 14) } else { Text(day).ft(13, .medium, .ftHint).padding(.top, 18).padding(.bottom, 10) } }
            VStack(alignment: line.mine ? .trailing : .leading, spacing: desk ? 4 : 5) {
                if let by = line.by, !by.isEmpty { Text(by).ft(desk ? 12 : 13, .semibold, desk ? .ftHint : .ftSub, lh: desk ? 1.45 : nil).padding(.horizontal, 4) }
                HStack(alignment: .bottom, spacing: 6) {
                    if line.mine { time }
                    TmHug(limit: limit) { Self.words(line.text, mine: line.mine, bot: line.bot, tail: line.end) }
                    if !line.mine { time }
                }
                .frame(maxWidth: .infinity, alignment: line.mine ? .trailing : .leading)
            }
            .padding(.top, line.by == nil ? 4 : desk ? 14 : 12)
        }
        .accessibilityElement(children: .combine)
    }
    private var desk: Bool { AdLook.desk }
    @ViewBuilder private var time: some View { if let time = line.time { Text(time).ft(12, .regular, .ftHint, lh: desk ? 1.45 : nil).fixedSize().padding(.bottom, desk ? 3 : 0) } }

    static func words(_ text: String, mine: Bool, bot: Bool, tail: Bool) -> some View {
        Text(text).ft(AdLook.desk ? 15 : 16, .regular, mine && !bot ? .white : .ftInk, lh: 1.4)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, AdLook.desk ? 16 : 14).padding(.vertical, AdLook.desk ? 10 : 8)
            .background(TmBubbleShape(mine: mine, tail: tail).fill(bot ? Color.ftBlueSoft : mine ? .ftPrimary : .ftFill))
            .overlay { TmCopyMenu(text: text) }
    }
}
/// 글만큼만 — 최대 폭까지 벌어지지 않아 시각이 말풍선 바로 옆에 붙는다
struct TmHug: Layout {
    let limit: CGFloat
    private func ask(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: min(p.width ?? limit, limit), height: nil) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews.first?.sizeThatFits(ask(proposal)) ?? .zero }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
private struct TmBubbleShape: Shape {
    let mine: Bool
    let tail: Bool
    func path(in rect: CGRect) -> Path { Path(ChatBubblePath.make(rect.size, mine: mine, tail: tail).cgPath) }
}

/// 꾹 누르면 시스템 편집 메뉴로 '복사' — 말풍선이 줄어들거나 떠오르지 않는다
private struct TmCopyMenu: UIViewRepresentable {
    let text: String
    func makeUIView(context: Context) -> Pad { Pad() }
    func updateUIView(_ v: Pad, context: Context) { v.text = text }

    final class Pad: UIView, UIEditMenuInteractionDelegate {
        var text = ""
        private var menu: UIEditMenuInteraction?
        override init(frame: CGRect) {
            super.init(frame: frame)
            let menu = UIEditMenuInteraction(delegate: self)
            addInteraction(menu)
            self.menu = menu
            addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(press)))
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        @objc private func press(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began else { return }
            FTHaptic.tap()
            menu?.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: bounds.midX, y: 0)))
        }
        func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
            UIMenu(children: [UIAction(title: "복사") { [weak self] _ in UIPasteboard.general.string = self?.text; FTToast.show("복사했어요") }])
        }
        func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect { bounds }
    }
}
