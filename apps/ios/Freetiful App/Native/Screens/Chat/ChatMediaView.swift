import AVFoundation
import UIKit

/// 말풍선 속 한 종류 — 셀이 크기를 정해 주고 내용만 채운다
@MainActor
protocol ChatContent: UIView {
    func show(_ b: ChatBubble)
    /// 보내는 중 · 진행률만 바뀌었을 때
    func phase(_ m: ChatMessage)
}
extension ChatContent { func phase(_ m: ChatMessage) {} }

/// 사진 · 영상 · 이모티콘
final class ChatMediaView: UIView, ChatContent {
    let image = UIImageView()
    private let play = UIImageView(image: UIImage(systemName: "play.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .bold)))
    private let playBack = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let clock = UILabel()
    private let broken = UILabel()
    private lazy var ring = ChatProgressCover()
    private lazy var failed = ChatFailedCover()
    private var showing = ""
    private var task: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerCurve = .continuous
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        addSubview(image)
        playBack.clipsToBounds = true
        playBack.layer.cornerRadius = 24
        play.tintColor = .white
        play.contentMode = .center
        playBack.contentView.addSubview(play)
        addSubview(playBack)
        clock.font = .ft(12, .semibold)
        clock.textColor = .white
        clock.layer.shadowOpacity = 0.5; clock.layer.shadowRadius = 3; clock.layer.shadowOffset = .zero
        addSubview(clock)
        broken.text = "이미지를 불러올 수 없습니다"
        broken.font = .ft(13)
        broken.textColor = UIColor(ft: 0x9CA3AF)
        broken.textAlignment = .center
        broken.numberOfLines = 0
        broken.isHidden = true
        addSubview(broken)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        image.frame = bounds
        playBack.frame = CGRect(x: bounds.midX - 24, y: bounds.midY - 24, width: 48, height: 48)
        play.frame = playBack.bounds.offsetBy(dx: 1.5, dy: 0)
        let s = clock.intrinsicContentSize
        clock.frame = CGRect(x: bounds.width - s.width - 10, y: bounds.height - s.height - 8, width: s.width, height: s.height)
        broken.frame = bounds.insetBy(dx: 12, dy: 0)
        if ring.superview != nil { ring.frame = bounds }
        if failed.superview != nil { failed.frame = bounds }
    }

    func show(_ b: ChatBubble) {
        let m = b.message, sticker = m.kind == .sticker, video = m.kind == .video
        layer.cornerRadius = sticker ? 0 : 16
        backgroundColor = sticker ? .clear : UIColor(ft: 0xEEF0F3)
        image.contentMode = sticker ? .scaleAspectFit : .scaleAspectFill
        clock.text = video && m.duration > 0 ? ChatText.clock(m.duration) : nil
        phase(m)
        let id = m.key + m.content
        guard id != showing else { setNeedsLayout(); return }
        showing = id
        task?.cancel()
        broken.isHidden = true
        if let local = m.local?.image { image.image = local; setNeedsLayout(); return }
        guard let url = FTAPI.asset(m.content) else { image.image = nil; broken.isHidden = false; return }
        if video {
            image.image = ChatPoster.cached(m.content)
            if image.image == nil { task = Task { [weak self] in await self?.take(id, m, await ChatPoster.load(m.content), alarm: false) } }
        } else {
            let px = sticker ? 450 : 1020
            image.image = FTImageLoader.shared.cached(url, px: px)
            if image.image == nil { task = Task { [weak self] in await self?.take(id, m, await FTImageLoader.shared.load(url, px: px), alarm: true) } }
            else if let size = image.image?.size { learned(m, size) }
        }
        setNeedsLayout()
    }

    private func take(_ id: String, _ m: ChatMessage, _ got: UIImage?, alarm: Bool) async {
        guard id == showing, !Task.isCancelled else { return }
        guard let got else { broken.isHidden = !alarm; return }
        UIView.transition(with: image, duration: 0.18, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.image.image = got }
        learned(m, got.size)
    }
    /// 처음 본 크기를 기억하고, 자리가 달라져야 하면 목록에 알린다
    private func learned(_ m: ChatMessage, _ size: CGSize) {
        guard m.kind != .sticker, ChatMediaSize.natural(m) == nil, ChatMediaSize.learn(m.content, size) else { return }
        NotificationCenter.default.post(name: .chatMediaSized, object: nil)
    }

    func phase(_ m: ChatMessage) {
        switch m.phase {
        case .uploading(let p):
            if ring.superview == nil { addSubview(ring); ring.frame = bounds }
            failed.removeFromSuperview()
            ring.set(p, bytes: m.local?.bytes ?? 0)
        case .failed:
            ring.removeFromSuperview()
            if failed.superview == nil { addSubview(failed); failed.frame = bounds }
        default:
            ring.removeFromSuperview()
            failed.removeFromSuperview()
        }
        let video = m.kind == .video
        playBack.isHidden = !video || m.isPending
        clock.isHidden = playBack.isHidden
    }
}

extension Notification.Name {
    static let chatMediaSized = Notification.Name("chatMediaSized")
}

/// 올리는 중 — 둥근 게이지 · % · 보낸 만큼/전체
final class ChatProgressCover: UIView {
    private let track = CAShapeLayer(), bar = CAShapeLayer()
    private let percent = UILabel(), amount = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.45)
        for (l, c) in [(track, UIColor.white.withAlphaComponent(0.3)), (bar, UIColor.white)] {
            l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = 4; l.lineCap = .round
            layer.addSublayer(l)
        }
        bar.strokeEnd = 0
        percent.font = .ft(13, .bold); amount.font = .ft(10, .medium)
        for l in [percent, amount] { l.textColor = .white; l.textAlignment = .center; addSubview(l) }
        amount.alpha = 0.85
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let hasAmount = !(amount.text ?? "").isEmpty
        let total: CGFloat = 54 + 4 + 16 + (hasAmount ? 13 : 0), y = (bounds.height - total) / 2
        let path = UIBezierPath(arcCenter: CGPoint(x: bounds.midX, y: y + 27), radius: 22, startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        track.path = path; bar.path = path
        percent.frame = CGRect(x: 0, y: y + 58, width: bounds.width, height: 16)
        amount.frame = CGRect(x: 0, y: y + 74, width: bounds.width, height: 13)
    }
    func set(_ p: Double, bytes: Int) {
        bar.strokeEnd = p
        percent.text = "\(Int((p * 100).rounded()))%"
        let mb = Double(bytes) / 1_048_576
        amount.text = bytes > 0 ? String(format: "%.1f / %.1fMB", mb * p, mb) : nil
        setNeedsLayout()
    }
}

final class ChatFailedCover: UIView {
    private let stack = UIStackView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.55)
        let icon = UIImageView(image: UIImage(systemName: "exclamationmark.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)))
        icon.tintColor = .white
        let title = UILabel(), sub = UILabel()
        title.text = "전송 실패"; title.font = .ft(12, .bold); title.textColor = .white
        sub.text = "탭하여 재시도"; sub.font = .ft(10, .medium); sub.textColor = UIColor.white.withAlphaComponent(0.9)
        stack.axis = .vertical; stack.alignment = .center; stack.spacing = 2
        [icon, title, sub].forEach(stack.addArrangedSubview)
        addSubview(stack)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let s = stack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        stack.frame = CGRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    }
}

/// 영상 첫 장면 — 한 번 뽑아 디스크에 남긴다
@MainActor
enum ChatPoster {
    private static let memory: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 80; return c }()
    private static var running: [String: Task<UIImage?, Never>] = [:]
    private nonisolated static let folder: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("chat-posters")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// 영상 · 음성은 Range 를 지키는 원본 서버로 바로(웹 서버를 거치면 재생이 안 된다)
    static func stream(_ src: String) -> URL? { src.hasPrefix("/uploads/") ? URL(string: FTAPI.directBase + src) : FTAPI.asset(src) }

    static func cached(_ src: String) -> UIImage? { memory.object(forKey: src as NSString) }

    static func load(_ src: String) async -> UIImage? {
        if let hit = cached(src) { return hit }
        if let task = running[src] { return await task.value }
        guard let url = stream(src) else { return nil }
        let task = Task.detached(priority: .utility) { () -> UIImage? in
            var hash: UInt64 = 5381
            for b in src.utf8 { hash = hash &* 33 &+ UInt64(b) }
            let file = folder.appendingPathComponent("\(hash).jpg")
            if let data = try? Data(contentsOf: file), let image = UIImage(data: data) { return image.preparingForDisplay() ?? image }
            let maker = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            maker.appliesPreferredTrackTransform = true
            maker.maximumSize = CGSize(width: 1020, height: 1020)
            guard let shot = try? await maker.image(at: CMTime(seconds: 0.1, preferredTimescale: 600)).image else { return nil }
            let image = UIImage(cgImage: shot)
            try? image.jpegData(compressionQuality: 0.8)?.write(to: file)
            return image
        }
        running[src] = task
        let got = await task.value
        running[src] = nil
        if let got { memory.setObject(got, forKey: src as NSString) }
        return got
    }
}
