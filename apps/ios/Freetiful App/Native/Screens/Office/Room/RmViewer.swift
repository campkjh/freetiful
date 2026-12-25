import AVKit
import ImageIO
import SwiftUI
import UIKit

/// 사진 · GIF · 동영상 크게 보기 — 보낸 사람과 때, 옆으로 넘기기, 두 손가락 · 두 번 눌러 확대, 아래로 밀어 닫기, AI 이미지 분석(웹 ImageViewer · VideoViewer)
final class RmViewer: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
    /// source = 누른 그림(그 자리에서 커지며 열린다)
    static func show(_ list: [OtMessage], at index: Int, from source: UIView?) {
        guard list.indices.contains(index), let top = FTNav.shared.top else { return }
        let c = RmViewer(list, index), spot = { (i: Int) -> UIView? in FTZoom.view("rm-\(list[i].id)") ?? (i == index ? source : nil) }
        if spot(index) != nil, !UIAccessibility.isReduceMotionEnabled {
            c.modalPresentationStyle = .fullScreen
            c.zooms = true
            c.preferredTransition = .zoom { [weak c] _ in c.flatMap { spot($0.index) } }
        } else {
            c.modalPresentationStyle = .overFullScreen
            c.modalTransitionStyle = .crossDissolve
        }
        top.present(c, animated: true)
    }

    private let list: [OtMessage]
    private var index: Int
    private var zooms = false
    private var bare = false
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 20])
    private let back = UIView(), name = UILabel(), when = UILabel()
    private let close = UIButton(type: .system), action = UIButton(type: .system)
    private var note: UIHostingController<RmImageNote>?
    private var chrome: [UIView] { [close, action, name, when] + (note.map { [$0.view] } ?? []) }

    private init(_ list: [OtMessage], _ index: Int) { self.list = list; self.index = index; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { bare }

    override func viewDidLoad() {
        super.viewDidLoad()
        back.backgroundColor = .black
        back.frame = view.bounds
        back.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(back)
        pages.dataSource = list.count > 1 ? self : nil
        pages.delegate = self
        addChild(pages)
        pages.view.frame = view.bounds
        pages.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pages.view)
        pages.didMove(toParent: self)
        pages.setViewControllers([page(index)], direction: .forward, animated: false)
        for (label, size, weight, white) in [(name, 15, FTWeight.bold, 1), (when, 12, .regular, 0.7)] as [(UILabel, CGFloat, FTWeight, CGFloat)] {
            label.font = .ft(size, weight)
            label.textColor = UIColor(white: 1, alpha: white)
            label.textAlignment = .center
            view.addSubview(label)
        }
        style(close, "of-close", "닫기") { [weak self] in self?.dismiss(animated: true) }
        style(action, "of-share", "공유 · 저장") { [weak self] in self?.act() }
        sync()

        let tap = UITapGestureRecognizer(target: self, action: #selector(toggle)), twice = UITapGestureRecognizer(target: self, action: #selector(zoomTap))
        twice.numberOfTapsRequired = 2
        tap.require(toFail: twice)
        for g in [tap, twice] { g.delegate = self; view.addGestureRecognizer(g) }
        if !zooms {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(pull))
            pan.delegate = self
            view.addGestureRecognizer(pan)
        }
    }
    private func style(_ b: UIButton, _ icon: String, _ label: String, _ run: @escaping () -> Void) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = UIColor.white.withAlphaComponent(0.14) }
        c.cornerStyle = .capsule
        c.image = FTGlyph.image(icon, 20, tint: .white)
        c.contentInsets = .zero
        c.baseForegroundColor = .white
        b.configuration = c
        b.overrideUserInterfaceStyle = .dark
        b.accessibilityLabel = label
        b.addAction(UIAction { _ in FTHaptic.tap(); run() }, for: .touchUpInside)
        view.addSubview(b)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, top = max(safe.top, 12) + 4, w = view.bounds.width - safe.left - safe.right, bottom = view.bounds.height - max(safe.bottom, 14)
        close.frame = CGRect(x: safe.left + 12, y: top, width: 44, height: 44)
        action.frame = CGRect(x: safe.left + w - 56, y: top, width: 44, height: 44)
        name.frame = CGRect(x: safe.left + 64, y: top + 3, width: w - 128, height: 20)
        when.frame = CGRect(x: safe.left + 64, y: top + 24, width: w - 128, height: 16)
        if let note {
            let width = min(w - 24, 640), most = view.bounds.height * 0.3
            let height = min(most, note.sizeThatFits(in: CGSize(width: width, height: 4000)).height)
            note.view.frame = CGRect(x: safe.left + (w - width) / 2, y: bottom - height, width: width, height: height)
        }
    }

    // MARK: 쪽

    private func page(_ i: Int) -> UIViewController {
        let m = list[i], vc: UIViewController = m.isVideo ? RmVideoPage(m) { [weak self] in self?.download() } : RmPhotoPage(m)
        vc.view.tag = i
        return vc
    }
    func pageViewController(_ p: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? { vc.view.tag > 0 ? page(vc.view.tag - 1) : nil }
    func pageViewController(_ p: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? { vc.view.tag < list.count - 1 ? page(vc.view.tag + 1) : nil }
    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted done: Bool) {
        guard done, let now = p.viewControllers?.first else { return }
        index = now.view.tag
        FTHaptic.select()
        sync()
    }
    private func sync() {
        let m = list[index]
        name.text = m.senderName
        when.text = "\(OtFormat.stamp(m.at))"
        action.configuration?.image = FTGlyph.image(m.isVideo ? "of-download" : "of-share", 20, tint: .white)
        action.accessibilityLabel = m.isVideo ? "받기" : "공유 · 저장"
        // GIF 는 저장소 파일이 아니라 받기가 없다
        action.isHidden = m.attachment?.kind == .gif
        note?.view.removeFromSuperview()
        note?.removeFromParent()
        note = nil
        if let text = m.imageSummary, !m.isVideo {
            let c = UIHostingController(rootView: RmImageNote(text: text))
            c.view.backgroundColor = .clear
            c.safeAreaRegions = []
            addChild(c)
            view.addSubview(c.view)
            c.didMove(toParent: self)
            c.view.alpha = 0
            note = c
            UIView.animate(withDuration: 0.25, delay: 0.12) { c.view.alpha = self.bare ? 0 : 1 }
        }
        if m.isVideo, bare { toggle() }
        view.setNeedsLayout()
    }

    // MARK: 받기 · 공유

    private func act() { if list[index].isVideo { download() } else { share() } }
    /// 동영상 받기 = 파일 미리보기 화면(공유 · 저장 · 사파리)
    private func download() { OtPreview.file(list[index]) }
    private func share() {
        let m = list[index]
        guard let a = m.attachment else { return }
        action.configuration?.showsActivityIndicator = true
        action.isUserInteractionEnabled = false
        Task {
            _ = await RmPicture.load(m, a, px: RmPhotoPage.px)
            let data = OtPictures.shared.data(a.path)
            action.configuration?.showsActivityIndicator = false
            action.isUserInteractionEnabled = true
            guard let data, let file = RmShare.file(a.name.ofNil ?? "사진.jpg", data) else { FTToast.show("불러오지 못했어요", error: true); return }
            RmShare.present([file], from: action) { _ in try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        }
    }

    // MARK: 손짓

    private var photo: RmPhotoPage? { pages.viewControllers?.first as? RmPhotoPage }
    @objc private func toggle() {
        guard bare || !list[index].isVideo else { return }
        bare.toggle()
        UIView.animate(withDuration: 0.2) { [self] in for v in chrome { v.alpha = bare ? 0 : 1 } }
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
    @objc private func zoomTap(_ g: UITapGestureRecognizer) { photo?.toggleZoom(at: g) }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !(g is UIPanGestureRecognizer), let hit = touch.view else { return true }
        return !(hit is UIControl) && note.map { !hit.isDescendant(of: $0.view) } ?? true
    }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        if let note, note.view.frame.contains(pan.location(in: view)) { return false }
        return v.y > abs(v.x) * 1.2 && photo?.isZoomed != true
    }
    @objc private func pull(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view), k = min(1, max(0, t.y / view.bounds.height))
        switch g.state {
        case .changed:
            pages.view.transform = CGAffineTransform(translationX: t.x * 0.4, y: max(-20, t.y)).scaledBy(x: 1 - k * 0.3, y: 1 - k * 0.3)
            back.alpha = 1 - k * 1.4
            if !bare { for v in chrome { v.alpha = max(0, 1 - k * 6) } }
        case .ended where t.y > 110 || g.velocity(in: view).y > 900:
            UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseIn) {
                self.pages.view.transform = CGAffineTransform(translationX: 0, y: self.view.bounds.height * 0.9)
                self.back.alpha = 0
            } completion: { _ in self.dismiss(animated: false) }
        case .ended, .cancelled:
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                self.pages.view.transform = .identity
                self.back.alpha = 1
                for v in self.chrome { v.alpha = self.bare ? 0 : 1 }
            }
        default: break
        }
    }
}

/// AI 가 사진을 보고 적은 글
struct RmImageNote: View {
    let text: String
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) { OfIcon("twinkle", 12, .white); Text("이미지 분석").ft(12.5, .bold, .white) }.opacity(0.9)
                Text(text).ft(14, .regular, .white, lh: 1.6).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 13)
        }
        .scrollBounceBehavior(.basedOnSize)
        .ftGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

/// 사진 한 장 — 작은 그림을 먼저 보이고 큰 그림으로 바꾼다. GIF 는 움직인다
final class RmPhotoPage: UIViewController, UIScrollViewDelegate {
    /// 확대해도 흐리지 않을 만큼
    static let px = 3200
    private let m: OtMessage
    private let scroll = UIScrollView(), picture = UIImageView(), wait = UIActivityIndicatorView(style: .medium)
    private var gone = false
    var isZoomed: Bool { scroll.zoomScale > 1.01 }

    init(_ m: OtMessage) { self.m = m; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.delegate = self
        scroll.maximumZoomScale = 5
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)
        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = m.attachment?.name.ofNil ?? "사진"
        scroll.addSubview(picture)
        wait.color = .white
        view.addSubview(wait)
        guard let a = m.attachment else { return }
        wait.startAnimating()
        Task { [weak self, m] in
            if a.kind == .gif { await self?.playGif(a); return }
            let image = await RmPicture.load(m, a, px: Self.px)
            self?.show(image)
        }
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); gone = true }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); gone = false }

    private func show(_ image: UIImage?) {
        wait.stopAnimating()
        picture.image = image ?? FTGlyph.image("of-picture", 40, tint: UIColor(white: 1, alpha: 0.5))
        if image == nil { picture.contentMode = .center }
        fit()
    }
    private func playGif(_ a: OtAttachment) async {
        guard let src = a.url ?? m.attachmentURL, let data = try? await FTImageLoader.shared.data(src), let first = UIImage(data: data) else { show(nil); return }
        show(first)
        CGAnimateImageDataWithBlock(data as CFData, nil) { [weak self] _, frame, stop in
            guard let self else { stop.pointee = true; return }
            if !gone { picture.image = UIImage(cgImage: frame) }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        wait.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        if !isZoomed { fit() }
    }
    private func fit() {
        scroll.zoomScale = 1
        let box = view.bounds.size
        guard let size = picture.image?.size, size.width > 0, picture.contentMode == .scaleAspectFit else { picture.frame = view.bounds; return }
        // 작은 GIF 를 화면 가득 늘리지 않는다
        let most: CGFloat = m.attachment?.kind == .gif ? max(1, 480 / max(size.width, size.height)) : .greatestFiniteMagnitude
        let k = min(box.width / size.width, box.height / size.height, most)
        picture.frame = CGRect(x: 0, y: 0, width: size.width * k, height: size.height * k)
        scroll.contentSize = picture.frame.size
        center()
    }
    private func center() {
        let b = scroll.bounds.size, c = scroll.contentSize
        picture.center = CGPoint(x: max(b.width, c.width) / 2, y: max(b.height, c.height) / 2)
    }
    func viewForZooming(in s: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ s: UIScrollView) { center() }
    func toggleZoom(at g: UITapGestureRecognizer) {
        if isZoomed { scroll.setZoomScale(1, animated: true); return }
        let p = g.location(in: picture), w = scroll.bounds.width / 2.4, h = scroll.bounds.height / 2.4
        scroll.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
    }
}

/// 동영상 — 주소가 끝났으면 새 주소로 한 번 더(보던 자리부터), 그래도 안 되면 받기로 안내
private final class RmVideoPage: UIViewController {
    private let m: OtMessage
    private let download: () -> Void
    private let player = AVPlayerViewController(), wait = UIActivityIndicatorView(style: .large)
    private var watch: NSKeyValueObservation?, ready: NSKeyValueObservation?
    private var retried = false, shown = false
    private var url: URL?

    init(_ m: OtMessage, download: @escaping () -> Void) { self.m = m; self.download = download; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        player.view.backgroundColor = .clear
        player.allowsPictureInPicturePlayback = false
        player.player = AVPlayer()
        addChild(player)
        player.view.frame = view.bounds
        player.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(player.view)
        player.didMove(toParent: self)
        wait.color = UIColor(white: 1, alpha: 0.72)
        wait.accessibilityLabel = "동영상을 불러오는 중"
        view.addSubview(wait)
        wait.startAnimating()
        ready = player.observe(\.isReadyForDisplay, options: [.new]) { [weak self] p, _ in
            guard p.isReadyForDisplay else { return }
            Task { @MainActor in self?.wait.stopAnimating() }
        }
        Task {
            guard let a = m.attachment else { fail(); return }
            // 보는 동안 끊기지 않게 길이보다 넉넉히 남은 주소로
            var next = OtSigned.url(a, m.attachmentURL, need: (a.dur ?? 0) + 180)
            if next == nil { next = await OtSigned.renew(m) }
            guard let next else { fail(); return }
            play(next, from: nil)
        }
    }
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
        let c = UIHostingController(rootView: RmVideoFail(download: download))
        c.view.backgroundColor = .clear
        addChild(c)
        c.view.frame = view.bounds
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(c.view)
        c.didMove(toParent: self)
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); wait.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY) }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        shown = true
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player.player?.play()
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); shown = false; player.player?.pause() }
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
