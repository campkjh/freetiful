import AVFoundation
import UIKit

/// 음성 말풍선 — 재생 단추 · 막대 · 남은 시간
final class ChatVoiceView: UIView, ChatContent {
    private static let bars: [CGFloat] = [40, 65, 50, 80, 55, 70, 45, 90, 60, 75, 50, 85, 65, 55, 70, 45, 80, 60, 50, 75, 55, 65]
    private let circle = UIView()
    private let icon = UIImageView()
    private let clock = UILabel()
    private let wave = CAShapeLayer(), played = CAShapeLayer(), mask0 = CALayer()
    private(set) var message: ChatMessage?
    private var token: NSObjectProtocol?

    override init(frame: CGRect) {
        super.init(frame: frame)
        circle.layer.cornerRadius = 18
        icon.contentMode = .center
        circle.addSubview(icon)
        clock.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        clock.textAlignment = .right
        mask0.backgroundColor = UIColor.black.cgColor
        played.mask = mask0
        layer.addSublayer(wave)
        layer.addSublayer(played)
        [circle, clock].forEach(addSubview)
        isUserInteractionEnabled = false
        token = NotificationCenter.default.addObserver(forName: ChatVoicePlayer.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    deinit { if let token { NotificationCenter.default.removeObserver(token) } }

    func show(_ b: ChatBubble) {
        message = b.message
        circle.backgroundColor = b.mine ? UIColor.white.withAlphaComponent(0.2) : UIColor(ft: 0x3180F7)
        icon.tintColor = .white
        clock.textColor = b.mine ? UIColor.white.withAlphaComponent(0.8) : .ftSub
        wave.fillColor = (b.mine ? UIColor.white.withAlphaComponent(0.4) : UIColor(ft: 0xC8CEDA)).cgColor
        played.fillColor = (b.mine ? UIColor.white.withAlphaComponent(0.95) : UIColor(ft: 0x3180F7)).cgColor
        setNeedsLayout()
        sync()
    }
    func phase(_ m: ChatMessage) { message = m; sync() }

    private func sync() {
        guard let m = message else { return }
        let player = ChatVoicePlayer.shared, on = player.key == m.key
        let name: String
        if case .uploading(let p) = m.phase {
            icon.image = nil
            clock.text = "\(Int((p * 100).rounded()))%"
            place(0)
            return
        }
        if m.phase == .failed { name = "arrow.clockwise" } else { name = on && player.playing ? "pause.fill" : "play.fill" }
        icon.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold))
        let total = m.duration > 0 ? m.duration : player.lengths[m.content] ?? 0
        clock.text = ChatText.clock(on && player.position > 0 ? player.position : total)
        place(on && total > 0 ? min(1, player.position / total) : 0)
    }
    private func place(_ share: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask0.frame = CGRect(x: 0, y: 0, width: played.bounds.width * share, height: played.bounds.height)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        circle.frame = CGRect(x: 8, y: (bounds.height - 36) / 2, width: 36, height: 36)
        icon.frame = circle.bounds.offsetBy(dx: 0.5, dy: 0)
        clock.frame = CGRect(x: bounds.width - 16 - 36, y: 0, width: 36, height: bounds.height)
        let box = CGRect(x: 56, y: (bounds.height - 28) / 2, width: max(20, bounds.width - 56 - 58), height: 28)
        let n = CGFloat(Self.bars.count), w = max(1, (box.width - (n - 1) * 2) / n)
        let path = UIBezierPath()
        for (i, h) in Self.bars.enumerated() {
            let height = box.height * h / 100
            path.append(UIBezierPath(roundedRect: CGRect(x: CGFloat(i) * (w + 2), y: (box.height - height) / 2, width: w, height: height), cornerRadius: w / 2))
        }
        for l in [wave, played] { l.frame = box; l.path = path.cgPath }
        sync()
    }
}

/// 음성 재생 — 한 번에 하나만. 다른 앱의 소리를 끊지 않는다
@MainActor
final class ChatVoicePlayer {
    static let shared = ChatVoicePlayer()
    static let changed = Notification.Name("chatVoiceChanged")
    private(set) var key: String?
    private(set) var playing = false
    private(set) var position: Double = 0
    /// 길이를 적지 않은 옛 글 — 한 번 재생하면 안다
    private(set) var lengths: [String: Double] = [:]
    private var player: AVPlayer?
    private var ticks: Any?
    private var tokens: [NSObjectProtocol] = []
    private var watch: NSKeyValueObservation?

    private func tell() { NotificationCenter.default.post(name: Self.changed, object: nil) }

    func toggle(_ m: ChatMessage) {
        if key == m.key, let player {
            if playing { player.pause(); playing = false } else { session(); player.play(); playing = true }
            tell()
            return
        }
        stop()
        guard let url = m.local?.file.flatMap({ FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }) ?? ChatPoster.stream(m.content) else {
            FTToast.show("음성 파일을 찾을 수 없어요", error: true)
            return
        }
        session()
        let item = AVPlayerItem(url: url), p = AVPlayer(playerItem: item)
        player = p
        key = m.key
        playing = true
        position = 0
        let content = m.content
        ticks = p.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.playing else { return }
                self.position = time.seconds
                if let d = self.player?.currentItem?.duration.seconds, d.isFinite, d > 0 { self.lengths[content] = d }
                self.tell()
            }
        }
        watch = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.failed(item.error) } }
        }
        tokens = [
            NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } },
            NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.failed(nil) } },
        ]
        p.play()
        tell()
    }

    private func failed(_ error: Error?) {
        guard key != nil else { return }
        stop()
        let gone = (error as NSError?)?.code == NSURLErrorFileDoesNotExist || (error as? AVError)?.code == .contentIsUnavailable
        FTToast.show(gone ? "음성 파일을 찾을 수 없어요" : "이 기기에서 음성을 재생할 수 없어요. 잠시 후 다시 눌러 주세요.", error: true)
    }

    func stop() {
        guard key != nil else { return }
        if let ticks { player?.removeTimeObserver(ticks) }
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens = []; ticks = nil; watch = nil
        player?.pause()
        player = nil
        key = nil; playing = false; position = 0
        tell()
    }

    private func session() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}
