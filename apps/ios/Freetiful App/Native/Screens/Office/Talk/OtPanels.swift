import SwiftUI
import UIKit

/// 입력창 아래, 자판 자리에 서는 판 — GIPHY · 맞춤법 · 번역
final class OtPanelHost: UIView {
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }
    private(set) var isGif = false
    private var host: UIHostingController<AnyView>?
    private let card = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        card.backgroundColor = .white
        card.layer.cornerRadius = 26
        card.layer.cornerCurve = .continuous
        card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        card.clipsToBounds = true
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.09; layer.shadowRadius = 14; layer.shadowOffset = CGSize(width: 0, height: -2)
        addSubview(card)
        isHidden = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ p: OtRoomModel.Panel, _ model: OtRoomModel, in parent: UIViewController) {
        clear()
        isGif = p == .gif
        isHidden = false
        let bottom = parent.view.safeAreaInsets.bottom
        let view: AnyView = switch p {
        case .gif: AnyView(OtGiphyPanel(model: model, bottom: bottom))
        case .spell(let t): AnyView(OtSpellPanel(text: t, model: model, bottom: bottom))
        case .translate(let t): AnyView(OtTranslatePanel(text: t, model: model, bottom: bottom))
        }
        let h = UIHostingController(rootView: AnyView(view.environment(\.colorScheme, .light).tint(.ftBlue)))
        h.safeAreaRegions = []
        h.view.backgroundColor = .clear
        parent.addChild(h)
        card.addSubview(h.view)
        h.didMove(toParent: parent)
        host = h
        UIView.performWithoutAnimation { setNeedsLayout(); layoutIfNeeded(); h.view.layoutIfNeeded() }
    }
    func clear() {
        guard let h = host else { return }
        host = nil
        h.willMove(toParent: nil)
        h.view.removeFromSuperview()
        h.removeFromParent()
        isHidden = true
        isGif = false
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        card.frame = bounds
        host?.view.frame = CGRect(x: safe.left, y: 0, width: bounds.width - safe.left - safe.right, height: bounds.height)
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 26).cgPath
    }
}

/// 맞춤법 · 번역 판의 틀 — 위 줄(뒤로 · 오른쪽 안내), 글, 아래 [입력창에 적용하기]
private struct OtToolFrame<Right: View, Content: View>: View {
    let model: OtRoomModel
    let bottom: CGFloat
    let ready: Bool
    let apply: () -> Void
    @ViewBuilder var right: () -> Right
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { FTHaptic.tap(); model.close(panel: true) } label: { OfIcon("back", 18).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("키보드로 돌아가기")
                Spacer(minLength: 8)
                right()
            }
            .padding(.leading, 6).padding(.trailing, 18).padding(.top, 6)
            ScrollView { VStack(alignment: .leading, spacing: 0) { content() }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10) }
                .scrollBounceBehavior(.basedOnSize)
            FTButton("입력창에 적용하기", enabled: ready, action: apply).padding(.horizontal, 16).padding(.top, 6).padding(.bottom, max(bottom, 12))
        }
    }
}
private struct OtToolNote: View {
    let text: String
    var busy = false
    var body: some View {
        HStack(spacing: 8) {
            if busy { ProgressView().controlSize(.mini) }
            Text(text).ft(13.5, .semibold, Color(uiColor: OtColor.ink3))
        }
        .padding(.horizontal, 16).frame(minHeight: 36).background(Color(uiColor: OtColor.field), in: Capsule())
        .frame(maxWidth: .infinity).padding(.top, 30).transition(.opacity)
    }
}

/// 맞춤법 — 고친 조각을 갈래 색으로 보여 주고, 고른 갈래만 넣는다
struct OtSpellPanel: View {
    enum Kind: String, CaseIterable {
        case spell, space, style
        var label: String { switch self { case .spell: "철자"; case .space: "띄어쓰기"; case .style: "통합교정" } }
        var color: Color { switch self { case .spell: Color(ft: 0xFF4D4D); case .space: Color(ft: 0x4A9DFF); case .style: Color(ft: 0x2FCB6E) } }
    }
    private struct Edit { let from: String, to: String, kind: Kind }
    private struct Answer { let original: String, edits: [Edit], note: String? }
    let text: String
    let model: OtRoomModel
    let bottom: CGFloat
    @State private var answer: Answer?
    @State private var kinds = Set(Kind.allCases)
    @State private var turn = 0

    var body: some View {
        OtToolFrame(model: model, bottom: bottom, ready: answer != nil && result != text) { FTHaptic.success(); model.stage?.apply(result) } right: {
            HStack(spacing: 14) { ForEach(Kind.allCases, id: \.self) { legend($0) } }
        } content: {
            if let answer {
                pieces(answer).ft(16, .regular, lh: 1.6).textSelection(.disabled)
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.2)) { self.answer = nil }; turn += 1 } label: {
                    HStack(spacing: 2) { Text("다시 검사").ft(13, .regular, Color(uiColor: OtColor.ink3)); OfIcon("arrowRight", 10, Color(uiColor: OtColor.ink3)) }.frame(height: 36).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.97))
                if answer.edits.isEmpty { OtToolNote(text: answer.note ?? "교정된 내용이 없습니다.") }
            } else { OtToolNote(text: "맞춤법을 보고 있어요", busy: true) }
        }
        .task(id: turn) {
            let r = await OfficeAPI.call("spell", ["text": text], timeout: 16)
            guard !Task.isCancelled else { return }
            withAnimation(.ftOut(0.24)) {
                if let j = r.j {
                    answer = Answer(original: j.result.original.s ?? text, edits: j.result.edits.arr.compactMap { e in
                        guard let from = e.from.text, let to = e.to.s else { return nil }
                        return Edit(from: from, to: to, kind: Kind(rawValue: e.type.str) ?? .style)
                    }, note: j.note.text)
                } else { answer = Answer(original: text, edits: [], note: r.fail?.say("검사하지 못했어요") ?? "검사하지 못했어요") }
            }
        }
    }
    private func legend(_ k: Kind) -> some View {
        let on = kinds.contains(k)
        return Button { FTHaptic.select(); if on { kinds.remove(k) } else { kinds.insert(k) } } label: {
            Text(k.label).ft(13, .semibold, k.color).underline(on, color: k.color).opacity(on ? 1 : 0.4).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.94)).accessibilityLabel(k.label).accessibilityAddTraits(on ? .isSelected : [])
    }
    /// 켠 갈래만 앞에서부터 한 번씩 고친 글
    private var result: String {
        guard let a = answer else { return text }
        var out = a.original
        for e in a.edits where kinds.contains(e.kind) { if let at = out.range(of: e.from) { out.replaceSubrange(at, with: e.to) } }
        // 서버가 앞부분만 봤으면 뒤는 그대로 붙인다
        return out + (text.hasPrefix(a.original) ? String(text.dropFirst(a.original.count)) : "")
    }
    private func pieces(_ a: Answer) -> Text {
        let spans = a.edits.compactMap { e in a.original.range(of: e.from).map { (e, $0) } }.sorted { $0.1.lowerBound < $1.1.lowerBound }
        var out = Text(""), at = a.original.startIndex
        for (e, r) in spans where r.lowerBound >= at {
            let on = kinds.contains(e.kind)
            out = out + Text(a.original[at..<r.lowerBound]) + Text(on ? e.to : e.from).foregroundStyle(on ? e.kind.color : .ftInk).underline(true, color: e.kind.color)
            at = r.upperBound
        }
        return out + Text(a.original[at...])
    }
}

struct OtTranslatePanel: View {
    let text: String
    let model: OtRoomModel
    let bottom: CGFloat
    @State private var out: (text: String, toEnglish: Bool)?
    @State private var problem: String?
    var body: some View {
        OtToolFrame(model: model, bottom: bottom, ready: out != nil) { if let out { FTHaptic.success(); model.stage?.apply(out.text) } } right: {
            HStack(spacing: 5) {
                OfIcon("translate", 14, Color(uiColor: OtColor.ink2))
                Text(out.map { $0.toEnglish ? "한국어 → English" : "English → 한국어" } ?? "자동 번역").ft(13, .semibold, Color(uiColor: OtColor.ink2))
            }
            .frame(height: 40)
        } content: {
            Text(text).ft(14, .regular, Color(uiColor: OtColor.ink3), lh: 1.5).lineLimit(3)
            Rectangle().fill(Color(uiColor: OtColor.line)).frame(height: 0.5).padding(.vertical, 12)
            if let out { Text(out.text).ft(16, .regular, lh: 1.6).transition(.opacity) }
            else if let problem { OtToolNote(text: problem) }
            else { OtToolNote(text: "번역하는 중", busy: true) }
        }
        .task {
            let r = await OfficeAPI.call("translate", ["text": text], timeout: 16)
            guard !Task.isCancelled else { return }
            withAnimation(.ftOut(0.24)) {
                if let j = r.j, let t = j["text"].text { out = (t, j.to.str == "en") } else { problem = r.fail?.say("번역하지 못했어요") ?? "번역하지 못했어요" }
            }
        }
    }
}
