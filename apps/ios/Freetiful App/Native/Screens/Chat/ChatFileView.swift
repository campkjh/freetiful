import QuickLook
import UIKit

/// 파일 말풍선 — 아이콘 · 이름 · 올리는 중 %
final class ChatFileView: UIView, ChatContent {
    private let icon = UIImageView()
    private let label = UILabel()
    private let percent = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .ft(15)
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        percent.font = .ft(12, .bold)
        [icon, label, percent].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private static func title(_ m: ChatMessage) -> String { m.fileName + (m.isExpired ? " · 만료됨" : "") }
    static func size(_ m: ChatMessage, limit: CGFloat) -> CGSize {
        let r = (title(m) as NSString).boundingRect(with: CGSize(width: limit - 58, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                    attributes: [.font: UIFont.ft(15), .paragraphStyle: { let p = NSMutableParagraphStyle(); p.lineBreakMode = .byCharWrapping; return p }()], context: nil)
        return CGSize(width: min(limit, ceil(r.width) + 58 + (m.isPending ? 34 : 0)), height: max(46, ceil(r.height) + 26))
    }

    func show(_ b: ChatBubble) {
        let m = b.message, tone: UIColor = b.mine ? .white : UIColor(ft: 0x2B313D)
        icon.image = FTGlyph.image("lu-FileText", 18, tint: tone)
        label.text = Self.title(m)
        label.textColor = tone
        percent.textColor = tone.withAlphaComponent(0.8)
        alpha = m.isExpired ? 0.6 : 1
        phase(m)
    }
    func phase(_ m: ChatMessage) {
        if case .uploading(let p) = m.phase { percent.text = "\(Int((p * 100).rounded()))%" } else { percent.text = nil }
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        icon.frame = CGRect(x: 16, y: (bounds.height - 18) / 2, width: 18, height: 18)
        let right: CGFloat = percent.text == nil ? 16 : 50
        label.frame = CGRect(x: 42, y: 0, width: bounds.width - 42 - right, height: bounds.height)
        percent.frame = CGRect(x: bounds.width - 46, y: 0, width: 36, height: bounds.height)
    }
}

/// 받은 파일 열기 — 내려받아 시스템 미리보기로(저장 · 공유 · 인쇄는 그 안에서)
@MainActor
final class ChatFileOpener: NSObject, QLPreviewControllerDataSource {
    private static var live: ChatFileOpener?
    private var url: URL?
    private static var busy = false

    static func open(_ m: ChatMessage) {
        if let local = m.local?.file, FileManager.default.fileExists(atPath: local.path) { show(local); return }
        guard !busy, let url = FTAPI.asset(m.content) else { return }
        busy = true
        FTToast.show("파일을 여는 중이에요")
        Task {
            defer { busy = false }
            do {
                let (temp, res) = try await URLSession.shared.download(from: url)
                guard (res as? HTTPURLResponse)?.statusCode ?? 200 < 400 else { throw URLError(.fileDoesNotExist) }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("chat-files/\(m.id)")
                try? FileManager.default.removeItem(at: dir)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let file = dir.appendingPathComponent(m.fileName.replacingOccurrences(of: "/", with: "_"))
                try FileManager.default.moveItem(at: temp, to: file)
                show(file)
            } catch { FTToast.show("파일을 열지 못했어요", error: true) }
        }
    }
    private static func show(_ file: URL) {
        let me = ChatFileOpener()
        me.url = file
        live = me
        let c = QLPreviewController()
        c.dataSource = me
        FTNav.shared.top?.present(c, animated: true)
    }
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { url == nil ? 0 : 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { (url ?? URL(fileURLWithPath: "/")) as NSURL }
}
