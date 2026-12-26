import AVKit
import SwiftUI
import UIKit

extension WsMedia {
    /// 0:32 · 1:02:05
    static func clock(_ sec: Double?) -> String? {
        guard let sec, sec.isFinite else { return nil }
        let s = max(0, Int(sec.rounded())), h = s / 3600, m = s % 3600 / 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s % 60) : String(format: "%d:%02d", m, s % 60)
    }
    /// 찍은 때 — 사진 정보(그곳 시각 그대로), 없으면 올린 때(한국 시각)
    var when: String? {
        guard let at else { return nil }
        if let m = at.firstMatch(of: /^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2})/) { return "\(m.1).\(m.2).\(m.3) \(m.4):\(m.5)" }
        return FTDate.parse(at).map { FTDate.text($0, "yyyy.MM.dd HH:mm") }
    }
    var weight: String? {
        guard size > 0 else { return nil }
        if size >= 1e9 { return String(format: "%.1fGB", size / 1e9) }
        if size >= 1e6 { return String(format: size >= 1e8 ? "%.0fMB" : "%.1fMB", size / 1e6) }
        return "\(max(1, Int((size / 1e3).rounded())))KB"
    }
    /// 크게 볼 그림 — 안 뜨면 다음 것으로
    var pictures: [String] { [view, thumb, tp.ofNil].compactMap { $0 } }
}

/// 크게 보기 — 옆으로 넘기고 두 손가락 · 두 번 눌러 확대, 아래로 밀어 닫기. 끝에 가까워지면 다음 장들을 이어 받는다
final class WsMediaViewer: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
    static func show(_ model: WsAlbumModel, at index: Int) {
        guard model.items.indices.contains(index), let top = FTNav.shared.top else { return }
        let c = WsMediaViewer(model, index), id = { (i: Int) in "ws-\(model.items[i].id)" }
        if FTZoom.view(id(index)) != nil, !UIAccessibility.isReduceMotionEnabled {
            c.modalPresentationStyle = .fullScreen
            c.zooms = true
            c.preferredTransition = .zoom { [weak c] _ in c.flatMap { FTZoom.view(id($0.index)) } }
        } else {
            c.modalPresentationStyle = .overFullScreen
            c.modalTransitionStyle = .crossDissolve
        }
        top.present(c, animated: true)
    }

    private let model: WsAlbumModel
    private var index: Int
    private var zooms = false
    private var bare = false
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 20])
    private let back = UIView(), count = UILabel(), info = UILabel(), name = UILabel()
    private let close = UIButton(type: .system), original = UIButton(type: .system)
    /// 밝은 사진이 글 밑까지 와도 읽히게 위아래에 까는 그늘
    private let shades = [WsShade(top: true), WsShade(top: false)]
    private var chrome: [UIView] { shades + [close, original, count, info, name] }

    private init(_ model: WsAlbumModel, _ index: Int) { self.model = model; self.index = index; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { bare }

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
        for v in shades { view.addSubview(v) }
        for (label, size, weight, white) in [(count, 15, FTWeight.semibold, 1), (info, 13.5, .semibold, 0.86), (name, 12, .regular, 0.7)] as [(UILabel, CGFloat, FTWeight, CGFloat)] {
            label.font = .ft(size, weight)
            label.textColor = UIColor(white: 1, alpha: white)
            label.textAlignment = .center
            view.addSubview(label)
        }
        name.lineBreakMode = .byTruncatingMiddle
        style(close, FTGlyph.image("of-close", 20, tint: .white), nil, "닫기") { [weak self] in self?.dismiss(animated: true) }
        style(original, FTGlyph.image("of-download", 18, tint: .white), "원본", "원본") { [weak self] in self?.openOriginal() }
        sync()

        let tap = UITapGestureRecognizer(target: self, action: #selector(toggle)), twice = UITapGestureRecognizer(target: self, action: #selector(zoomTap))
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
    private func style(_ b: UIButton, _ image: UIImage?, _ title: String?, _ label: String, _ run: @escaping () -> Void) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = UIColor.white.withAlphaComponent(0.14) }
        c.cornerStyle = .capsule
        c.image = image
        c.imagePadding = 4
        c.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        if let title { c.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.ft(14, .semibold)])) }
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
        let wide = max(76, original.sizeThatFits(CGSize(width: 200, height: 44)).width)
        original.frame = CGRect(x: safe.left + w - 12 - wide, y: top, width: wide, height: 44)
        count.frame = CGRect(x: safe.left + 64, y: top, width: max(0, w - 72 - wide - 64), height: 44)
        count.center.x = min(max(safe.left + w / 2, count.bounds.width / 2 + safe.left + 60), original.frame.minX - count.bounds.width / 2)
        shades[0].frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: top + 76)
        shades[1].frame = CGRect(x: 0, y: bottom - 92, width: view.bounds.width, height: view.bounds.height - bottom + 92)
        name.frame = CGRect(x: safe.left + 20, y: bottom - 24, width: w - 40, height: 16)
        info.frame = CGRect(x: safe.left + 20, y: bottom - 45, width: w - 40, height: 18)
    }

    // MARK: 쪽

    private func page(_ i: Int) -> UIViewController {
        let vc: UIViewController = model.items[i].isVideo ? WsVideoPage(model.items[i]) : WsPhotoPage(model.items[i])
        vc.view.tag = i
        return vc
    }
    func pageViewController(_ p: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? { vc.view.tag > 0 ? page(vc.view.tag - 1) : nil }
    func pageViewController(_ p: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? { vc.view.tag < model.items.count - 1 ? page(vc.view.tag + 1) : nil }
    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted done: Bool) {
        guard done, let now = p.viewControllers?.first else { return }
        index = now.view.tag
        FTHaptic.select()
        sync()
        guard index >= model.items.count - 4, model.next != nil else { return }
        let edge = index == model.items.count - 1
        Task {
            await model.load(more: true)
            sync()
            // 마지막 장에 서 있던 동안 받았으면 '다음 장 없음'으로 굳은 넘김을 다시 묻게 한다
            if edge, let now = pages.viewControllers?.first, now.view.tag == index { pages.dataSource = nil; pages.dataSource = self }
        }
    }
    private func sync() {
        let m = model.items[index]
        count.text = "\(index + 1) / \(model.items.count)\(model.next == nil ? "" : "+")"
        info.text = [m.when, m.weight, m.isVideo ? WsMedia.clock(m.dur) : nil].compactMap { $0 }.joined(separator: " · ")
        name.text = m.name
        // 영상은 화면을 누르면 재생 단추가 나온다 — 머리 · 아래 글은 숨기지 않는다
        if m.isVideo, bare { toggle() }
        view.setNeedsLayout()
    }

    // MARK: 손짓

    private var photo: FTZoomImagePage? { (pages.viewControllers?.first as? WsPhotoPage)?.zoom }
    @objc private func toggle() {
        guard bare || !model.items[index].isVideo else { return }
        bare.toggle()
        UIView.animate(withDuration: 0.2) { [self] in for v in chrome { v.alpha = bare ? 0 : 1 } }
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
    @objc private func zoomTap(_ g: UITapGestureRecognizer) { photo?.toggleZoom(at: g) }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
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

    /// 사진 = 원본을 받아 저장 · 공유 창, 영상 = 사파리에서 원본(길어서 다 받기를 기다리지 않게)
    private func openOriginal() {
        let m = model.items[index]
        guard let url = URL(string: m.isVideo ? m.src : m.dl.ofNil ?? m.src) else { return }
        guard !m.isVideo else { FTNav.shared.openExternal(url.absoluteString); return }
        original.configuration?.showsActivityIndicator = true
        original.isUserInteractionEnabled = false
        Task {
            defer { original.configuration?.showsActivityIndicator = false; original.isUserInteractionEnabled = true }
            guard let (data, response) = try? await URLSession.shared.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else {
                FTToast.show("불러오지 못했어요", error: true)
                return
            }
            #if targetEnvironment(macCatalyst)
            if MacFiles.take([image]) { return }
            #endif
            let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = original
            present(sheet, animated: true)
        }
    }
}

private final class WsShade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    init(top: Bool) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let dark = [0.55, 0.3, 0].map { UIColor(white: 0, alpha: $0).cgColor }
        (layer as? CAGradientLayer)?.colors = top ? dark : dark.reversed()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

/// 사진 한 장 — 큰 그림이 안 뜨면 작은 그림, 그다음 서버 대리
private final class WsPhotoPage: UIViewController {
    private let item: WsMedia
    private(set) var zoom: FTZoomImagePage?
    private let wait = UIActivityIndicatorView(style: .medium)
    init(_ item: WsMedia) { self.item = item; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        wait.color = .white
        view.addSubview(wait)
        wait.startAnimating()
        Task {
            for src in item.pictures {
                guard let data = try? await FTImageLoader.shared.data(src), UIImage(data: data) != nil else { continue }
                wait.stopAnimating()
                put(FTZoomImagePage(src))
                return
            }
            wait.stopAnimating()
            let none = UIImageView(image: FTGlyph.image("of-picture", 34, tint: UIColor(white: 1, alpha: 0.5)))
            none.contentMode = .center
            none.frame = view.bounds
            none.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(none)
        }
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); wait.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY) }
    private func put(_ page: FTZoomImagePage) {
        zoom = page
        addChild(page)
        page.view.frame = view.bounds
        page.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(page.view)
        page.didMove(toParent: self)
    }
}

/// 영상 — 서버가 준 서명 주소 그대로 재생한다
private final class WsVideoPage: UIViewController {
    private let item: WsMedia
    private let player = AVPlayerViewController(), poster = UIImageView()
    private var ready: NSKeyValueObservation?
    init(_ item: WsMedia) { self.item = item; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        player.view.backgroundColor = .clear
        player.allowsPictureInPicturePlayback = false
        if let url = URL(string: item.src) { player.player = AVPlayer(url: url) }
        addChild(player)
        poster.contentMode = .scaleAspectFit
        for v in [player.view!, poster] { view.addSubview(v) }
        player.didMove(toParent: self)
        ready = player.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] p, _ in
            guard p.isReadyForDisplay else { return }
            Task { @MainActor in UIView.animate(withDuration: 0.2) { self?.poster.alpha = 0 } }
        }
        Task {
            for src in item.pictures { if let data = try? await FTImageLoader.shared.data(src), let image = UIImage(data: data) { poster.image = image; return } }
        }
    }
    /// 위 단추 줄과 아래 글 사이에 놓는다 — 재생 단추 줄이 겹치지 않게
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.window?.safeAreaInsets ?? view.safeAreaInsets
        // 펼친 듀오처럼 넓으면 영상이 시계 밑까지 커지므로 기둥 옆에서 멈춘다
        let broad = view.bounds.width > view.bounds.height
        let area = view.bounds.inset(by: UIEdgeInsets(top: max(safe.top, 12) + 56, left: broad ? safe.left : 0, bottom: max(safe.bottom, 14) + 54, right: broad ? safe.right : 0))
        for v in [player.view!, poster] { v.frame = area }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player.player?.play()
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); player.player?.pause() }
}
