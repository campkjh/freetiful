import AVKit
import SwiftUI
import UIKit

/// 크게 보기에 넣을 한 장(사진 · 영상)
struct FTMedia: Equatable {
    var src: String
    var isVideo = false
    var poster: String?
}

/// 사진 · 영상 크게 보기 — 옆으로 넘기고, 두 손가락 · 두 번 눌러 확대, 아래로 밀어 닫기, 저장 · 공유
///   FTPhotoViewer.show(["/uploads/a.jpg", …], at: 2)
@MainActor
enum FTPhotoViewer {
    /// zoom = 누른 사진의 `.ftZoomSource(id)` — 그 자리에서 커지며 열리고 다시 그리로 들어간다
    static func show(_ list: [String], at index: Int = 0, zoom: ((Int) -> String)? = nil) {
        show(media: list.map { FTMedia(src: $0) }, at: index, zoom: zoom)
    }
    static func show(media: [FTMedia], at index: Int = 0, zoom: ((Int) -> String)? = nil) {
        guard !media.isEmpty, let top = FTNav.shared.top else { return }
        let c = FTMediaViewerController(media: media, index: min(max(0, index), media.count - 1))
        if let zoom, FTZoom.view(zoom(c.index)) != nil, !UIAccessibility.isReduceMotionEnabled {
            c.modalPresentationStyle = .fullScreen
            c.zooms = true
            c.preferredTransition = .zoom { [weak c] _ in c.flatMap { FTZoom.view(zoom($0.index)) } }
        } else {
            c.modalPresentationStyle = .overFullScreen
            c.modalTransitionStyle = .crossDissolve
        }
        top.present(c, animated: true)
    }
}

final class FTMediaViewerController: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
    private let media: [FTMedia]
    private(set) var index: Int
    var zooms = false
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 20])
    private let back = UIView()
    private let count = UILabel()
    private let close = UIButton(type: .system)
    private let share = UIButton(type: .system)
    private var chromeHidden = false

    init(media: [FTMedia], index: Int) {
        self.media = media
        self.index = index
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { chromeHidden }

    override func viewDidLoad() {
        super.viewDidLoad()
        back.backgroundColor = .black
        back.frame = view.bounds
        back.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(back)
        pages.dataSource = self
        pages.delegate = self
        addChild(pages)
        pages.view.frame = view.bounds
        pages.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pages.view)
        pages.didMove(toParent: self)
        pages.setViewControllers([page(index)], direction: .forward, animated: false)

        count.font = .ft(16, .semibold)
        count.textColor = .white
        view.addSubview(count)
        style(close, "xmark", "닫기") { [weak self] in self?.dismiss(animated: true) }
        style(share, "square.and.arrow.up", "저장 · 공유") { [weak self] in self?.shareCurrent() }
        sync()

        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleChrome))
        let twice = UITapGestureRecognizer(target: self, action: #selector(zoomTap))
        twice.numberOfTapsRequired = 2
        tap.require(toFail: twice)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(twice)
        if !zooms {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(pull))
            pan.delegate = self
            view.addGestureRecognizer(pan)
        }
    }

    private func style(_ b: UIButton, _ symbol: String, _ label: String, _ run: @escaping () -> Void) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = UIColor.white.withAlphaComponent(0.16) }
        c.cornerStyle = .capsule
        c.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
        c.baseForegroundColor = .white
        b.configuration = c
        b.overrideUserInterfaceStyle = .dark
        b.accessibilityLabel = label
        b.addAction(UIAction { _ in FTHaptic.tap(); run() }, for: .touchUpInside)
        view.addSubview(b)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, top = max(safe.top, 12) + 4
        close.frame = CGRect(x: safe.left + 14, y: top, width: 44, height: 44)
        share.frame = CGRect(x: view.bounds.width - safe.right - 58, y: top, width: 44, height: 44)
        count.sizeToFit()
        count.center = CGPoint(x: (safe.left + view.bounds.width - safe.right) / 2, y: top + 22)
    }

    private func page(_ i: Int) -> UIViewController {
        let vc: UIViewController = media[i].isVideo ? VideoPage(media[i]) : FTZoomImagePage(media[i].src)
        vc.view.tag = i
        return vc
    }
    func pageViewController(_ p: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? { vc.view.tag > 0 ? page(vc.view.tag - 1) : nil }
    func pageViewController(_ p: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? { vc.view.tag < media.count - 1 ? page(vc.view.tag + 1) : nil }
    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted done: Bool) {
        guard done, let now = p.viewControllers?.first else { return }
        index = now.view.tag
        FTHaptic.select()
        sync()
    }
    private func sync() {
        count.text = media.count > 1 ? "\(index + 1) / \(media.count)" : ""
        view.setNeedsLayout()
    }

    @objc private func toggleChrome() {
        guard !media[index].isVideo else { return }
        chromeHidden.toggle()
        UIView.animate(withDuration: 0.2) { [self] in for v in [close, share, count] as [UIView] { v.alpha = chromeHidden ? 0 : 1 } }
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
    @objc private func zoomTap(_ g: UITapGestureRecognizer) { (pages.viewControllers?.first as? FTZoomImagePage)?.toggleZoom(at: g) }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        return v.y > abs(v.x) * 1.2 && ((pages.viewControllers?.first as? FTZoomImagePage)?.isZoomed != true)
    }
    @objc private func pull(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view), k = min(1, max(0, t.y / view.bounds.height))
        switch g.state {
        case .changed:
            pages.view.transform = CGAffineTransform(translationX: t.x * 0.4, y: max(-20, t.y)).scaledBy(x: 1 - k * 0.3, y: 1 - k * 0.3)
            back.alpha = 1 - k * 1.4
            for v in [close, share, count] as [UIView] { v.alpha = max(0, 1 - k * 6) }
        case .ended where t.y > 110 || g.velocity(in: view).y > 900:
            UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseIn) {
                self.pages.view.transform = CGAffineTransform(translationX: 0, y: self.view.bounds.height * 0.9)
                self.back.alpha = 0
            } completion: { _ in self.dismiss(animated: false) }
        case .ended, .cancelled:
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                self.pages.view.transform = .identity
                self.back.alpha = 1
                for v in [self.close, self.share, self.count] as [UIView] { v.alpha = self.chromeHidden ? 0 : 1 }
            }
        default: break
        }
    }

    private func shareCurrent() {
        let item = media[index]
        Task {
            var things: [Any] = []
            if !item.isVideo, let data = try? await FTImageLoader.shared.data(item.src), let image = UIImage(data: data) { things = [image] }
            else if let url = FTAPI.asset(item.src) {
                // 영상은 파일로 내려받아야 '비디오 저장' 이 뜬다
                FTToast.show("불러오는 중이에요")
                if let (file, _) = try? await URLSession.shared.download(from: url) {
                    let named = FileManager.default.temporaryDirectory.appendingPathComponent("freetiful-\(Int(Date().timeIntervalSince1970)).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)")
                    try? FileManager.default.moveItem(at: file, to: named)
                    things = [named]
                } else { things = [url] }
            }
            guard !things.isEmpty else { FTToast.show("불러오지 못했어요", error: true); return }
            #if targetEnvironment(macCatalyst)
            if MacFiles.take(things) { return }
            #endif
            let sheet = UIActivityViewController(activityItems: things, applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = share
            present(sheet, animated: true)
        }
    }

    private final class VideoPage: UIViewController {
        private let media: FTMedia
        private let player = AVPlayerViewController()
        init(_ media: FTMedia) { self.media = media; super.init(nibName: nil, bundle: nil) }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func viewDidLoad() {
            super.viewDidLoad()
            player.view.backgroundColor = .clear
            player.allowsPictureInPicturePlayback = false
            if let url = FTAPI.asset(media.src) { player.player = AVPlayer(url: url) }
            addChild(player)
            player.view.frame = view.bounds
            player.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(player.view)
            player.didMove(toParent: self)
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            player.player?.play()
        }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); player.player?.pause() }
    }
}

/// 확대되는 사진 한 장
final class FTZoomImagePage: UIViewController, UIScrollViewDelegate {
    private let src: String
    private let scroll = UIScrollView()
    private let picture = UIImageView()
    private let wait = UIActivityIndicatorView(style: .medium)
    var isZoomed: Bool { scroll.zoomScale > 1.01 }

    init(_ src: String) { self.src = src; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.delegate = self
        scroll.maximumZoomScale = 4
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)
        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = "사진"
        scroll.addSubview(picture)
        wait.color = .white
        view.addSubview(wait)
        wait.startAnimating()
        Task {
            let data = try? await FTImageLoader.shared.data(src)
            let image = await Task.detached(priority: .userInitiated) { data.flatMap { UIImage(data: $0)?.preparingForDisplay() } }.value
            wait.stopAnimating()
            picture.image = image ?? UIImage(systemName: "photo")?.withTintColor(.gray, renderingMode: .alwaysOriginal)
            if image == nil { picture.contentMode = .center }
            fit()
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        wait.center = view.center
        if !isZoomed { fit() }
    }
    private func fit() {
        scroll.zoomScale = 1
        let box = view.bounds.size
        guard let size = picture.image?.size, size.width > 0, picture.contentMode == .scaleAspectFit else { picture.frame = view.bounds; return }
        let k = min(box.width / size.width, box.height / size.height)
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
