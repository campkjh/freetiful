import AVFoundation
import UIKit

/// 음성 녹음 막대 — 취소 · 시간 · 소리 크기 · 보내기. 입력 막대 자리에 그대로 겹친다
@MainActor
final class ChatRecordBar: UIView {
    static let limit = 300
    private let cancelGlass = ChatGlass(radius: 22, interactive: true), pill = ChatGlass(radius: 22)
    private var cancel: ChatIconButton!, send: ChatIconButton!
    private let clock = UILabel()
    private let wave = ChatLevelView(frame: .zero)
    private var recorder: AVAudioRecorder?
    private var ticker: Timer?
    private var file: URL?
    private var resumeAt = Date.distantPast
    private var opening = false
    /// 끝 — 파일이 nil 이면 버린 것
    var onDone: ((URL?, Int) -> Void)?
    var safe: UIEdgeInsets = .zero { didSet { if safe != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        cancel = ChatIconButton(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))?.withTintColor(.ftInk3, renderingMode: .alwaysOriginal), label: "녹음 취소") { [weak self] in FTHaptic.tap(); self?.finish(keep: false) }
        send = ChatIconButton(ChatGlyph.image("icon-chat-kr-send", 26, .ftBlue), label: "음성 보내기") { [weak self] in FTHaptic.tap(); self?.finish(keep: true) }
        clock.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        clock.textColor = .ftRed
        cancelGlass.contentView.addSubview(cancel)
        [clock, wave, send].forEach(pill.contentView.addSubview)
        [cancelGlass, pill].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let room = bounds.width - safe.left - safe.right, column = min(room - 24, 680), left = safe.left + ((room - column) / 2).rounded(), y = bounds.height - ChatInputBar.bottom - 44
        cancelGlass.frame = CGRect(x: left, y: y, width: 44, height: 44)
        cancel.frame = cancelGlass.bounds
        pill.frame = CGRect(x: left + 52, y: y, width: column - 52, height: 44)
        clock.frame = CGRect(x: 18, y: 0, width: 46, height: 44)
        wave.frame = CGRect(x: 70, y: 10, width: pill.bounds.width - 70 - 56, height: 24)
        send.frame = CGRect(x: pill.bounds.width - 46, y: 0, width: 44, height: 44)
    }

    // MARK: 녹음

    func start() async -> Bool {
        guard recorder == nil, !opening else { return false }
        opening = true
        defer { opening = false }
        guard await AVAudioApplication.requestRecordPermission() else {
            if await FTDialog.ask("마이크 권한이 거부되었습니다", "설정에서 마이크를 켜 주세요", ok: "설정 열기", cancel: "닫기"), let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
            return false
        }
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).m4a")
            switch try await withCheckedThrowingContinuation({ done in Self.line.async { done.resume(with: Result { try Self.open(url) }) } }) {
            case .ready(let r): recorder = r
            case .noMic: FTToast.show("마이크를 찾을 수 없습니다", error: true); quiet(); return false
            case .busy: FTToast.show("마이크가 다른 앱에서 사용 중입니다", error: true); quiet(); return false
            }
            file = url
        } catch {
            FTToast.show("녹음 시작 실패: \(error.localizedDescription)", error: true)
            quiet()
            return false
        }
        FTHaptic.press()
        clock.text = "0:00"
        wave.clear()
        let t = Timer(timeInterval: 0.07, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
        return true
    }

    private enum Opened { case ready(AVAudioRecorder), noMic, busy }
    /// 마이크를 여닫는 데 오래 걸릴 때가 있어(블루투스 · 다른 앱) 화면이 굳지 않게 뒤에서 차례로 한다
    private nonisolated static let line = DispatchQueue(label: "chat.recorder", qos: .userInitiated)
    private nonisolated static func open(_ url: URL) throws -> Opened {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try session.setActive(true)
        guard session.isInputAvailable else { return .noMic }
        let r = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
        r.isMeteringEnabled = true
        return r.record() ? .ready(r) : .busy
    }

    private func tick() {
        guard let recorder else { return }
        recorder.updateMeters()
        if recorder.isRecording { wave.push(CGFloat(max(0, min(1, (recorder.averagePower(forChannel: 0) + 48) / 42)))) } else if resumeAt < Date(), UIApplication.shared.applicationState == .active {
            // 전화가 왔거나 다른 앱에 다녀와 멈췄다 — 이어서 녹음한다
            resumeAt = Date().addingTimeInterval(1)
            Self.line.async { try? AVAudioSession.sharedInstance().setActive(true); recorder.record() }
        }
        clock.text = ChatText.clock(recorder.currentTime.rounded(.down))
        if recorder.currentTime >= Double(Self.limit) {
            FTToast.show("음성은 최대 5분까지 보낼 수 있어요. 지금까지 녹음한 걸 보낼게요.")
            finish(keep: true)
        }
    }

    func finish(keep: Bool) {
        guard let recorder, let file else { return }
        let seconds = max(1, Int(recorder.currentTime.rounded()))
        ticker?.invalidate()
        ticker = nil
        recorder.stop()
        self.recorder = nil
        self.file = nil
        quiet()
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        guard keep, size > 0 else {
            try? FileManager.default.removeItem(at: file)
            if keep { FTToast.show("녹음 데이터가 없습니다. 마이크 권한을 확인해주세요.", error: true) }
            onDone?(nil, 0)
            return
        }
        onDone?(file, seconds)
    }

    /// 마이크를 놓고, 다른 앱 소리를 끊지 않는 재생으로 되돌린다
    private func quiet() {
        Self.line.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
    }
}

/// 말소리 크기대로 흐르는 막대
private final class ChatLevelView: UIView {
    private let shape = CAShapeLayer()
    private var levels: [CGFloat] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        shape.fillColor = UIColor(ft: 0xF04452).withAlphaComponent(0.55).cgColor
        layer.addSublayer(shape)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); shape.frame = bounds; draw() }
    func clear() { levels = []; draw() }
    func push(_ v: CGFloat) {
        levels.append(v)
        if levels.count > 160 { levels.removeFirst(levels.count - 160) }
        draw()
    }
    private func draw() {
        let step: CGFloat = 5, n = Int(bounds.width / step), path = UIBezierPath()
        for i in 0..<max(0, n) {
            let at = levels.count - n + i, v = at >= 0 ? levels[at] : 0, h = max(3, bounds.height * v)
            path.append(UIBezierPath(roundedRect: CGRect(x: CGFloat(i) * step, y: (bounds.height - h) / 2, width: 3, height: h), cornerRadius: 1.5))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = path.cgPath
        CATransaction.commit()
    }
}
