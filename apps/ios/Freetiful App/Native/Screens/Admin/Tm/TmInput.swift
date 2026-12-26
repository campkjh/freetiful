import SwiftUI
import UIKit

/// 입력칸 손잡이 — 자판 띄우기 · 조합 중인 한글 마치기
@MainActor
final class TmBox {
    weak var field: ChatField?
    func focus() {
        guard let field else { return }
        field.becomeFirstResponder()
        field.selectedRange = NSRange(location: field.text.utf16.count, length: 0)
        // 긴 말은 칸이 다 자란 다음 끝줄 아래 여백까지 보이게
        DispatchQueue.main.async { if field.isScrollEnabled { field.setContentOffset(CGPoint(x: 0, y: max(0, field.contentSize.height - field.bounds.height)), animated: false) } }
    }
    /// 조합 중인 마지막 글자까지 넣는다 — 안 그러면 보낸 뒤 그 글자가 칸에 남는다
    func settle() { if field?.markedTextRange != nil { field?.unmarkText() } }
}

/// 아래 입력 막대 — 유리 셋이 한 묶음: 도우미 동그라미 · 글 알약 · 파란 보내기 동그라미.
/// 글이 생기면 보내기가 알약에서 갈라져 나온다
struct TmInputBar: View {
    @Binding var text: String
    let box: TmBox
    /// 도우미 단추(오른쪽 칸이 이미 떠 있으면 없음)
    var help: (() -> Void)?
    let send: () -> Void
    @Namespace private var glass
    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        group {
            HStack(alignment: .bottom, spacing: 8) {
                if let help {
                    Button { FTHaptic.tap(); help() } label: { FTIcon("lu-Sparkles", 21, .ftInk).frame(width: 48, height: 48).contentShape(Circle()) }
                        .buttonStyle(.plain).otGlass(Circle(), interactive: true).accessibilityLabel("멘트 도우미")
                }
                TmTextBox(text: $text, box: box) { if ready { box.settle(); send() } }
                    .padding(.horizontal, 18)
                    .otGlass(RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: true)
                    .modifier(TmGlassID(id: "글", space: glass))
                if ready {
                    Button { FTHaptic.tap(); box.settle(); send() } label: {
                        Image(systemName: "arrow.up").font(.system(size: 19, weight: .bold)).foregroundStyle(.white).frame(width: 48, height: 48).contentShape(Circle())
                    }
                    .buttonStyle(.plain).modifier(TmSendGlass()).modifier(TmGlassID(id: "보내기", space: glass))
                    .accessibilityLabel("보내기")
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 8)
        .animation(.ftSnappy, value: ready)
    }
    @ViewBuilder private func group<V: View>(@ViewBuilder _ inner: () -> V) -> some View {
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 7, content: inner) } else { inner() }
    }
}
/// 맥 입력칸 — 테두리 글칸 72 와 오른쪽 [보내기] 48, 아래 안내 한 줄
struct TmDeskInput: View {
    @Binding var text: String
    let box: TmBox
    let send: () -> Void
    @State private var on = false
    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .bottom, spacing: 8) {
                TmTextBox(text: $text, box: box, desk: true, focus: { on = $0 }) { go() }
                    .padding(.horizontal, 14)
                    .background(Color.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
                    .animation(.easeOut(duration: 0.16), value: on)
                FTButton("보내기", enabled: ready) { go() }.frame(width: 80)
            }
            Text("고객이 5분 동안 답이 없으면 ‘답변 도착’ 알림이 나가요. 고객이 답장할 때까지 한 번만 가요.").ft(12, .regular, DA.mute, lh: 1.45).padding(.horizontal, 2)
        }
    }
    private func go() { if ready { box.settle(); send() } }
}
private struct TmGlassID: ViewModifier {
    let id: String
    let space: Namespace.ID
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.glassEffectID(id, in: space) } else { content }
    }
}
private struct TmSendGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var solid
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !solid { content.glassEffect(.regular.tint(.ftPrimary).interactive(), in: Circle()) } else { content.background(Color.ftPrimary, in: Circle()) }
    }
}

/// 여러 줄 글칸(앱 채팅과 같은 것) — 여섯 줄까지 늘고 그다음은 안에서 민다
private struct TmTextBox: UIViewRepresentable {
    @Binding var text: String
    let box: TmBox
    /// 맥 상담 채팅의 넓은 칸(두 줄 높이에서 시작)
    var desk = false
    var focus: ((Bool) -> Void)?
    /// 맥 자판의 Return
    let enter: () -> Void
    private static let tall: CGFloat = 146

    func makeCoordinator() -> Pen { Pen() }
    func makeUIView(context: Context) -> ChatField {
        let v = ChatField(frame: .zero, textContainer: nil)
        let pad = (48 - ceil(v.font!.lineHeight)) / 2
        v.textContainerInset = UIEdgeInsets(top: pad, left: 0, bottom: pad, right: 0)
        v.hint.text = "답변 입력"
        v.hint.textColor = UIColor.black.withAlphaComponent(0.5)   // 유리 뒤에 무엇이 지나가도 읽히게
        if desk {
            v.font = .ft(15); v.hint.font = .ft(15)
            v.textContainerInset = UIEdgeInsets(top: 12, left: 0, bottom: 11, right: 0)
            v.hint.text = "답변 입력 (Enter 보내기, Shift+Enter 줄바꿈)"
            v.hint.textColor = UIColor(DA.dis)
            v.hint.adjustsFontSizeToFitWidth = true; v.hint.minimumScaleFactor = 0.7
        }
        v.accessibilityLabel = "답변"
        v.delegate = context.coordinator
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        box.field = v
        return v
    }
    func updateUIView(_ v: ChatField, context: Context) {
        context.coordinator.change = { text = $0 }
        context.coordinator.enter = enter
        context.coordinator.focus = focus
        if v.text != text {
            if v.markedTextRange != nil { v.unmarkText() }
            v.text = text
            v.hint.isHidden = !text.isEmpty
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView v: ChatField, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        let h = ceil(v.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height)
        if v.isScrollEnabled != (h > Self.tall) { v.isScrollEnabled = h > Self.tall }
        return CGSize(width: w, height: min(max(desk ? 72 : 48, h), Self.tall))
    }
    @MainActor final class Pen: NSObject, UITextViewDelegate {
        var change: ((String) -> Void)?
        var enter: () -> Void = {}
        var focus: ((Bool) -> Void)?
        func textViewDidBeginEditing(_ v: UITextView) { focus?(true) }
        func textViewDidEndEditing(_ v: UITextView) { focus?(false) }
        #if targetEnvironment(macCatalyst)
        /// Return = 보내기 · Shift+Return = 줄 바꿈
        func textView(_ v: UITextView, shouldChangeTextIn r: NSRange, replacementText t: String) -> Bool {
            guard t == "\n", MacDesk.shared.kit?.shift != true else { return true }
            enter()
            return false
        }
        #endif
        func textViewDidChange(_ v: UITextView) {
            // 서버가 받는 길이까지만
            if v.markedTextRange == nil, v.text.count > 5000 { v.text = String(v.text.prefix(5000)) }
            (v as? ChatField)?.hint.isHidden = !v.text.isEmpty
            change?(v.text)
        }
    }
}
