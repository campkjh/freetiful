import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 입력 칸 — 단계가 넘어가도 자판이 내려가지 않고 그 자리에서 자판 모양만 바뀐다(SwiftUI 입력 칸은 쓰는 중에 자판을 못 바꾼다)
struct BizAskInput: UIViewRepresentable {
    @Binding var text: String
    let step: BizAsk.Step?
    /// 1씩 늘면 커서를 넣는다
    let focus: Int
    let label: String
    let onSend: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.delegate = context.coordinator
        v.font = .ft(16, .regular)
        v.textColor = .ftInk
        v.tintColor = .ftBlue
        v.backgroundColor = .clear
        v.textContainerInset = UIEdgeInsets(top: 5, left: 0, bottom: 5, right: 0)
        v.textContainer.lineFragmentPadding = 0
        v.showsVerticalScrollIndicator = false
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.focus = focus
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        let c = context.coordinator
        c.owner = self
        if v.text != text { v.text = text; v.selectedRange = NSRange(location: (text as NSString).length, length: 0) }
        v.accessibilityLabel = label
        if c.step != step || !c.ready {
            c.ready = true
            c.step = step
            v.isEditable = step != nil
            v.isSelectable = step != nil
            v.keyboardType = step == .phone ? .phonePad : .default
            v.textContentType = step == .phone ? .telephoneNumber : step == .name ? .name : step == .company ? .organizationName : nil
            v.returnKeyType = step == .message ? .default : .send
            v.autocorrectionType = step == .message ? .default : .no
            if step == nil { v.resignFirstResponder() } else if v.isFirstResponder { v.reloadInputViews() }
        }
        if c.focus != focus {
            c.focus = focus
            DispatchQueue.main.async { v.becomeFirstResponder() }
        }
    }
    /// 쓰는 만큼 늘다가 120 에서 멈추고 안에서 민다
    func sizeThatFits(_ proposal: ProposedViewSize, uiView v: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let need = v.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        v.isScrollEnabled = need > 120
        return CGSize(width: width, height: min(max(need, 30), 120))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var owner: BizAskInput
        var step: BizAsk.Step?
        var focus = 0
        var ready = false
        init(_ owner: BizAskInput) { self.owner = owner }

        func textView(_ v: UITextView, shouldChangeTextIn range: NSRange, replacementText new: String) -> Bool {
            // 문의 내용만 여러 줄 — 나머지는 완료 키가 보내기
            if new == "\n", step != .message { owner.onSend(); return false }
            let limit = step == .message ? 2000 : step == .phone ? 20 : 60
            return (v.text as NSString).length - range.length + (new as NSString).length <= limit || new.isEmpty
        }
        func textViewDidChange(_ v: UITextView) {
            if step == .phone {
                let neat = BizAskPhone.format(v.text)
                if neat != v.text { v.text = neat }
            }
            owner.text = v.text
        }
    }
}

/// 첨부 하나(4MB 까지 — 더 크면 접수가 통째로 안 된다)
struct BizAskFile {
    static let limit = 4 * 1024 * 1024
    let data: Data, name: String, mime: String
    var tooBig = false

    static func size(_ bytes: Int) -> String {
        bytes >= 1024 * 1024 ? String(format: "%.1fMB", Double(bytes) / 1024 / 1024) : "\(max(1, Int((Double(bytes) / 1024).rounded())))KB"
    }

    /// 보관함 · 카메라 · 파일 가운데 물어보고 하나
    @MainActor static func choose() async -> BizAskFile? {
        let way: Int = await withCheckedContinuation { done in
            var way = 0, answered = false
            FTDialog.present(onDismiss: {
                guard !answered else { return }
                answered = true
                done.resume(returning: way)
            }) { close in
                FTSheet(BizAskCopy.attach.now, inset: 0) {
                    VStack(spacing: 0) {
                        FTSheetRow(bt("보관함에서 고르기", "Photo library", "写真ライブラリ", "从相册选择"), icon: "tm-TossPicture") { way = 1; close(nil) }
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            FTSheetRow(bt("사진 찍기", "Take a photo", "写真を撮る", "拍照"), icon: "tm-TossCamera") { way = 2; close(nil) }
                        }
                        FTSheetRow(BizAskCopy.pickFile.now, icon: "lu-FileText") { way = 3; close(nil) }
                    }
                }
            }
        }
        switch way {
        case 1: return await FTPhotos.pick(maxSide: 2400).first.map(BizAskFile.init)
        case 2: return await FTPhotos.camera(maxSide: 2400).map(BizAskFile.init)
        case 3: return await document()
        default: return nil
        }
    }
    private init(_ photo: FTPicked) { self.init(data: photo.data, name: photo.name, mime: photo.mime, tooBig: photo.data.count > Self.limit) }
    init(data: Data, name: String, mime: String, tooBig: Bool = false) { self.data = data; self.name = name; self.mime = mime; self.tooBig = tooBig }

    @MainActor private static func document() async -> BizAskFile? {
        guard let top = FTNav.shared.top else { return nil }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        let url: URL? = await withCheckedContinuation { done in
            let watcher = Watcher { done.resume(returning: $0) }
            picker.delegate = watcher
            picker.presentationController?.delegate = watcher
            objc_setAssociatedObject(picker, &Watcher.key, watcher, .OBJC_ASSOCIATION_RETAIN)
            top.present(picker, animated: true)
        }
        guard let url else { return nil }
        let name = url.lastPathComponent, mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard bytes <= limit else { return BizAskFile(data: Data(), name: name, mime: mime, tooBig: true) }
        guard let data = await Task.detached(operation: { try? Data(contentsOf: url) }).value else {
            FTToast.show(bt("파일을 읽지 못했어요", "Couldn't read the file", "ファイルを読み込めませんでした", "无法读取文件"), error: true)
            return nil
        }
        return BizAskFile(data: data, name: name, mime: mime, tooBig: data.count > limit)
    }

    private final class Watcher: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        static var key: UInt8 = 0
        private var done: ((URL?) -> Void)?
        init(_ done: @escaping (URL?) -> Void) { self.done = done }
        private func finish(_ url: URL?) { done?(url); done = nil }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.first) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }
    }
}

extension String {
    var bizTrimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// 전화번호 하이픈 — 휴대폰 010-1234-5678 · 서울 02-123-4567 · 지역 031-123-4567 · 대표번호 1588-1234. + 로 시작하면(해외) 숫자만
enum BizAskPhone {
    static func format(_ raw: String) -> String {
        let s = raw.filter { ("0"..."9").contains($0) || $0 == "+" }
        if s.hasPrefix("+") { return "+" + s.filter { $0 != "+" }.prefix(15) }
        let d = Array(s.filter { $0 != "+" }.prefix(11))
        func cut(_ parts: Int...) -> String {
            var out: [String] = [], i = 0
            for n in parts where i < d.count { out.append(String(d[i..<min(i + n, d.count)])); i += n }
            return out.joined(separator: "-")
        }
        if d.starts(with: Array("02")) { return d.count <= 9 ? cut(2, 3, 4) : cut(2, 4, 4) }
        if d.count > 1, d[0] == "1", ("5"..."9").contains(d[1]) { return cut(4, 4) }
        return d.count <= 10 ? cut(3, 3, 4) : cut(3, 4, 4)
    }
    static func isValid(_ text: String) -> Bool {
        let d = text.filter(\.isNumber)
        if text.hasPrefix("+") { return (8...15).contains(d.count) }
        if d.hasPrefix("02") { return d.count == 9 || d.count == 10 }
        if d.hasPrefix("010") { return d.count == 11 }
        if d.hasPrefix("0") { return d.count == 10 || d.count == 11 }
        return d.count == 8 && d.first == "1" && d.dropFirst().first.map { ("5"..."9").contains($0) } == true
    }
}
