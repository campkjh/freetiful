import SwiftUI
import UIKit

/// 말풍선을 길게 눌렀을 때의 메뉴
@MainActor
enum ChatMenus {
    static let reactions = ["❤️", "👍", "😂", "😮", "😢", "🙏"]

    static func bubble(_ m: ChatMessage, _ model: ChatRoomModel) -> UIMenu {
        let thread = model.thread, mine = m.senderId == thread.me
        if m.phase == .failed {
            return FTMenuItem.menu([
                FTMenuItem("다시 보내기", symbol: "arrow.clockwise") { thread.retry(m.key) },
                FTMenuItem("삭제", icon: "icon-toss-bin", danger: true) { thread.discard(m.key) },
            ]) { $0.action() }
        }
        let given = Set(m.reactions.filter { $0.userId == thread.me }.map(\.emoji))
        let faces = UIMenu(options: [.displayInline, .displayAsPalette], children: reactions.map { e in
            UIAction(title: "공감 \(e)", image: face(e), state: given.contains(e) ? .on : .off) { _ in FTHaptic.tap(); thread.react(m.id, e) }
        })
        faces.preferredElementSize = .small
        var items = [
            FTMenuItem("답장", icon: "icon-toss-chat") { model.stage?.reply(to: m) },
            FTMenuItem("복사", icon: "icon-toss-copy") { copy(m) },
            FTMenuItem("부분복사", icon: "icon-toss-crop") {
                guard m.kind == .text else { FTToast.show("텍스트 메시지만 부분복사할 수 있습니다", error: true); return }
                FTDialog.present(large: true) { close in ChatPartialCopy(text: m.content) { close(nil) } }
            },
            FTMenuItem("공지로 등록", icon: "icon-toss-loudspeaker") { model.pin(m) },
            FTMenuItem("신고하기", icon: "icon-toss-siren") {
                Task { if await FTDialog.ask("이 메시지를 신고하시겠습니까?", ok: "신고하기") { FTToast.show("신고가 접수되었습니다") } }
            },
        ]
        if mine, m.kind == .text { items.append(FTMenuItem("수정", icon: "icon-toss-pencil") { model.stage?.edit(m) }) }
        if mine {
            items.append(FTMenuItem("삭제", icon: "icon-toss-bin", danger: true) {
                Task { if await FTDialog.ask("메시지를 삭제할까요?", "상대방 대화방에서도 사라져요.", ok: "삭제") { thread.delete(m.id) } }
            })
        }
        let rest = FTMenuItem.menu(items) { $0.action() }
        return UIMenu(children: [faces, UIMenu(options: .displayInline, children: rest.children)])
    }

    private static func copy(_ m: ChatMessage) {
        switch m.kind {
        case .image, .sticker:
            Task {
                guard let url = FTAPI.asset(m.content), let image = await FTImageLoader.shared.load(url, px: 2000) else { FTToast.show("복사하지 못했어요", error: true); return }
                UIPasteboard.general.image = image
                FTToast.show("복사됨")
            }
            return
        case .video, .file, .voice: UIPasteboard.general.string = FTAPI.asset(m.content)?.absoluteString ?? m.content
        case .location:
            let t = ChatPlaceCard.texts(m)
            UIPasteboard.general.string = t.sub.isEmpty ? t.title : "\(t.title)\n\(t.sub)"
        default: UIPasteboard.general.string = m.content
        }
        FTToast.show("복사됨")
    }

    private static var faces: [String: UIImage] = [:]
    /// 메뉴의 공감 줄은 그림만 받는다
    private static func face(_ e: String) -> UIImage {
        if let hit = faces[e] { return hit }
        let text = e as NSString, font = UIFont.systemFont(ofSize: 25), s = text.size(withAttributes: [.font: font])
        let image = UIGraphicsImageRenderer(size: s).image { _ in text.draw(at: .zero, withAttributes: [.font: font]) }.withRenderingMode(.alwaysOriginal)
        faces[e] = image
        return image
    }
}

/// 부분복사 — 글을 끌어 고른 만큼만
struct ChatPartialCopy: View {
    let text: String
    let close: () -> Void
    @State private var picked = ""

    var body: some View {
        FTSheet("부분복사", desc: "텍스트를 드래그하여 복사할 부분을 선택하세요") {
            ChatSelectText(text: text, picked: $picked)
                .padding(16)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } footer: {
            HStack(spacing: 8) {
                FTButton("취소", .secondary) { close() }
                FTButton("선택한 부분 복사") {
                    guard !picked.isEmpty else { FTToast.show("선택된 텍스트가 없습니다", error: true); return }
                    UIPasteboard.general.string = picked
                    FTToast.show("\(picked.count)자 복사됨")
                    close()
                }
            }
        }
    }
}

private struct ChatSelectText: UIViewRepresentable {
    let text: String
    @Binding var picked: String
    func makeCoordinator() -> Coordinator { Coordinator($picked) }
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.tintColor = .ftBlue
        v.delegate = context.coordinator
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 6
        v.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.ft(16), .foregroundColor: UIColor.ftInk, .paragraphStyle: p])
        // 열자마자 모두 골라 두고 끝을 끌어 줄이게
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { v.becomeFirstResponder(); v.selectAll(nil) }
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let w = proposal.width ?? 300
        return CGSize(width: w, height: ceil(uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height))
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding var picked: String
        init(_ b: Binding<String>) { _picked = b }
        func textViewDidChangeSelection(_ v: UITextView) {
            let next = v.selectedTextRange.flatMap { v.text(in: $0) } ?? ""
            DispatchQueue.main.async { if self.picked != next { self.picked = next } }
        }
    }
}
