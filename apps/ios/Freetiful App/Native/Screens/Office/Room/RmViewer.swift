import AVKit
import SwiftUI
import UIKit

/// 크게 보기 — 사진 · GIF 는 채팅방과 같은 보기(옆으로 넘기기 · 저장 · 이미지 분석), 동영상은 아래 화면
@MainActor
enum RmViewer {
    /// source = 누른 그림(그 자리에서 커지며 열린다)
    static func show(_ m: OtMessage, among list: [OtMessage], from source: UIView?) {
        guard let top = FTNav.shared.top else { return }
        let c: UIViewController, now: () -> OtMessage
        if m.isVideo { c = RmVideoViewer(m); now = { m } } else {
            let photos = OtViewerController(list.filter { !$0.isVideo }, at: m.key)
            c = photos
            now = { [weak photos] in photos?.now ?? m }
        }
        let spot = { () -> UIView? in FTZoom.view("rm-\(now().id)") ?? (now().id == m.id ? source : nil) }
        c.modalPresentationStyle = .fullScreen
        if spot() != nil, !UIAccessibility.isReduceMotionEnabled { c.preferredTransition = .zoom { _ in spot() } } else { c.modalTransitionStyle = .crossDissolve }
        top.present(c, animated: true)
    }
}

/// 동영상 크게 보기 — 보낸 사람 · 때 · 받기(웹 VideoViewer)
/// 주소가 끝났으면 새 주소로 한 번 더(보던 자리부터), 그래도 안 되면 받기로 안내
final class RmVideoViewer: UIViewController {
    private let m: OtMessage
    private let player = AVPlayerViewController(), wait = UIActivityIndicatorView(style: .large)
    private let name = UILabel(), when = UILabel(), close = UIButton(type: .system), get = UIButton(type: .system)
    private var watch: NSKeyValueObservation?, ready: NSKeyValueObservation?
    private var retried = false, shown = false
    private var url: URL?

    init(_ m: OtMessage) { self.m = m; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        player.view.backgroundColor = .clear
        player.allowsPictureInPicturePlayback = false
        player.player = AVPlayer()
        addChild(player)
        view.addSubview(player.view)
        player.didMove(toParent: self)
        wait.color = UIColor(white: 1, alpha: 0.72)
        wait.accessibilityLabel = "동영상을 불러오는 중"
        wait.startAnimating()
        view.addSubview(wait)
        name.font = .ft(16, .bold); when.font = .ft(13)
        name.text = m.senderName; when.text = OtFormat.stamp(m.at)
        for l in [name, when] { l.textColor = .white; l.textAlignment = .center; view.addSubview(l) }
        when.alpha = 0.7
        style(close, "of-close", "닫기") { [weak self] in self?.dismiss(animated: true) }
        style(get, "of-download", "받기") { [weak self] in self?.download() }
        let pull = UISwipeGestureRecognizer(target: self, action: #selector(leave))
        pull.direction = .down
        view.addGestureRecognizer(pull)

        ready = player.observe(\.isReadyForDisplay, options: [.new]) { [weak self] p, _ in
            guard p.isReadyForDisplay else { return }
            Task { @MainActor in self?.wait.stopAnimating() }
        }
        Task {
            guard let a = m.attachment else { fail(); return }
            // 다 볼 때까지 주소가 살아 있어야 한다(길이 + 5분, 10~45분 — 웹 signNeedMs)
            let need = min(45 * 60, max(10 * 60, (OtPoster.duration(a) ?? 0) + 5 * 60))
            var next = OtSigned.url(a, m.attachmentURL, need: need)
            if next == nil || OtSigned.left(a) < need { next = await OtSigned.renew(m) ?? next }
            guard let next else { fail(); return }
            play(next, from: nil)
        }
    }
    private func style(_ b: UIButton, _ icon: String, _ label: String, _ run: @escaping () -> Void) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = UIColor.white.withAlphaComponent(0.16) }
        c.cornerStyle = .capsule
        c.image = FTGlyph.image(icon, 20, tint: .white)
        b.configuration = c
        b.accessibilityLabel = label
        b.addAction(UIAction { _ in FTHaptic.tap(); run() }, for: .touchUpInside)
        view.addSubview(b)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, top = max(safe.top, 12) + 4, left = safe.left + 14, right = view.bounds.width - safe.right - 14
        close.frame = CGRect(x: left, y: top, width: 44, height: 44)
        get.frame = CGRect(x: right - 44, y: top, width: 44, height: 44)
        name.frame = CGRect(x: left + 52, y: top + 2, width: right - left - 104, height: 21)
        when.frame = CGRect(x: left + 52, y: top + 23, width: right - left - 104, height: 17)
        player.view.frame = CGRect(x: 0, y: top + 52, width: view.bounds.width, height: view.bounds.height - top - 52 - max(safe.bottom, 12))
        wait.center = player.view.center
    }

    @objc private func leave() { dismiss(animated: true) }
    /// 받기 = 파일 미리보기 화면(공유 · 저장 · 사파리)
    private func download() { OtPreview.file(m) }

    private func play(_ next: URL, from at: CMTime?) {
        url = next
        let item = AVPlayerItem(url: next)
        watch = item.observe(\.status, options: [.new]) { [weak self] i, _ in
            guard i.status == .failed else { return }
            Task { @MainActor in self?.again(at: self?.player.player?.currentTime()) }
        }
        player.player?.replaceCurrentItem(with: item)
        if let at, at.isValid, at.seconds > 0.5 { player.player?.seek(to: at) }
        if shown { player.player?.play() }
    }
    private func again(at: CMTime?) {
        guard !retried else { fail(); return }
        retried = true
        Task {
            guard let next = await OtSigned.renew(m), next != url else { fail(); return }
            play(next, from: at)
        }
    }
    private func fail() {
        wait.stopAnimating()
        player.view.isHidden = true
        let c = UIHostingController(rootView: RmVideoFail { [weak self] in self?.download() })
        c.view.backgroundColor = .clear
        addChild(c)
        c.view.frame = player.view.frame
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(c.view)
        c.didMove(toParent: self)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        shown = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        player.player?.play()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        shown = false
        player.player?.pause()
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
private struct RmVideoFail: View {
    let download: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            OfIcon("video", 40, .white.opacity(0.5))
            Text("이 기기에서 재생할 수 없는 동영상이에요").ft(15, .bold, .white).padding(.top, 12)
            Text("받아서 기기의 플레이어로 열어 주세요").ft(13, .regular, .white.opacity(0.62), lh: 1.5).padding(.top, 6)
            FTButton("받기", action: download).frame(width: 140).padding(.top, 20)
        }
        .padding(.horizontal, 32).ftRise(0, distance: 8)
    }
}
