import Photos
import SwiftUI
import UIKit

/// 사진 · GIF 크게 보기 — 방에 받아 둔 사진을 옆으로 넘겨 본다. 보낸 사람 · 시각 · 저장 · 이미지 분석
@MainActor
enum OtViewer {
    static func open(_ m: OtMessage, in model: OtRoomModel) {
        guard let top = FTNav.shared.top else { return }
        let list = model.talk.messages.filter { $0.isViewable && !$0.isVideo && !$0.pending && !$0.failed }
        let c = OtViewerController(list.contains { $0.key == m.key } ? list : [m], at: m.key)
        c.modalPresentationStyle = .fullScreen
        let feed = model.stage?.feed
        if !UIAccessibility.isReduceMotionEnabled, feed?.cell(m.key) is OtBubbleCell {
            c.preferredTransition = .zoom { [weak c, weak feed] _ in c.flatMap { (feed?.cell($0.now.key) as? OtBubbleCell)?.media } }
        } else { c.modalTransitionStyle = .crossDissolve }
        top.present(c, animated: true)
    }
}

final class OtViewerController: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    private let list: [OtMessage]
    private var index: Int
    var now: OtMessage { list[index] }
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 20])
    private let name = UILabel(), when = UILabel(), close = UIButton(type: .system), save = UIButton(type: .system), send = UIButton(type: .system)
    private let note = OtNoteView()
    private var bare = false
    private var saving = false

    init(_ list: [OtMessage], at key: String) {
        self.list = list
        index = list.firstIndex { $0.key == key } ?? 0
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersHomeIndicatorAutoHidden: Bool { bare }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        pages.dataSource = self
        pages.delegate = self
        addChild(pages)
        pages.view.frame = view.bounds
        pages.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pages.view)
        pages.didMove(toParent: self)
        pages.setViewControllers([page(index)], direction: .forward, animated: false)
        name.font = .ft(16, .bold); when.font = .ft(13)
        for l in [name, when] { l.textColor = .white; l.textAlignment = .center; view.addSubview(l) }
        when.alpha = 0.7
        style(close, "of-close", "닫기") { [weak self] in self?.dismiss(animated: true) }
        style(save, "of-download", "저장") { [weak self] in self?.keep() }
        style(send, "of-share", "공유") { [weak self] in self?.share() }
        view.addSubview(note)
        sync()
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped)), twice = UITapGestureRecognizer(target: self, action: #selector(zoomed))
        twice.numberOfTapsRequired = 2
        tap.require(toFail: twice)
        pages.view.addGestureRecognizer(tap)
        pages.view.addGestureRecognizer(twice)
    }
    private func style(_ b: UIButton, _ icon: String, _ label: String, _ run: @escaping () -> Void) {
        var c: UIButton.Configuration
        if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = UIColor.white.withAlphaComponent(0.16) }
        c.cornerStyle = .capsule
        c.image = ChatGlyph.image(icon, 20, .white)
        b.configuration = c
        b.accessibilityLabel = label
        b.addAction(UIAction { _ in FTHaptic.tap(); run() }, for: .touchUpInside)
        view.addSubview(b)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, top = max(safe.top, 12) + 4, left = safe.left + 14, right = view.bounds.width - safe.right - 14
        close.frame = CGRect(x: left, y: top, width: 44, height: 44)
        save.frame = CGRect(x: right - 44, y: top, width: 44, height: 44)
        send.frame = CGRect(x: right - 96, y: top, width: 44, height: 44)
        let middle = (safe.left + view.bounds.width - safe.right) / 2, room = max(60, (middle - left - 104) * 2)
        name.frame = CGRect(x: middle - room / 2, y: top + 2, width: room, height: 21)
        when.frame = CGRect(x: middle - room / 2, y: top + 23, width: room, height: 17)
        let w = min(view.bounds.width - safe.left - safe.right - 24, 640), h = note.fit(w, limit: view.bounds.height * 0.3)
        note.frame = CGRect(x: middle - w / 2, y: view.bounds.height - max(safe.bottom, 12) - 4 - h, width: w, height: h)
    }

    private func page(_ i: Int) -> UIViewController {
        let p = OtPicturePage(list[i])
        p.view.tag = i
        return p
    }
    func pageViewController(_ p: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? { vc.view.tag > 0 ? page(vc.view.tag - 1) : nil }
    func pageViewController(_ p: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? { vc.view.tag < list.count - 1 ? page(vc.view.tag + 1) : nil }
    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted done: Bool) {
        guard done, let vc = p.viewControllers?.first else { return }
        index = vc.view.tag
        FTHaptic.select()
        sync()
    }
    private func sync() {
        let gif = now.attachment?.kind == .gif
        name.text = now.senderName
        when.text = OtFormat.stamp(now.at)
        // GIF 는 저장소 파일이 아니라 받기가 없다
        save.isHidden = gif; send.isHidden = gif
        note.show(now.imageSummary)
        note.alpha = bare ? 0 : 1
        view.setNeedsLayout()
    }
    @objc private func tapped() {
        bare.toggle()
        UIView.animate(withDuration: 0.2) { [self] in
            for v in [close, save, send, name, note] as [UIView] { v.alpha = bare ? 0 : 1 }
            when.alpha = bare ? 0 : 0.7
        }
        setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
    @objc private func zoomed(_ g: UITapGestureRecognizer) { (pages.viewControllers?.first as? OtPicturePage)?.toggle(at: g) }

    // MARK: 저장 · 공유

    private func file() async -> URL? {
        guard let a = now.attachment else { return nil }
        let m = now
        if OtPictures.shared.data(a.path) == nil { _ = await OtPictures.shared.load(a.path, px: 2600) { if let u = await OtSigned.url(a, m.attachmentURL, need: 5) { return u }; return await OtSigned.renew(m) } }
        guard let data = OtPictures.shared.data(a.path) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(a.name.replacingOccurrences(of: "/", with: "-").ofNil ?? "photo.jpg")
        return (try? data.write(to: url)) != nil ? url : nil
    }
    private func keep() {
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            guard let url = await file() else { ofToast("파일을 불러오지 못했어요", error: true); return }
            #if targetEnvironment(macCatalyst)
            MacFiles.save([url])
            return
            #endif
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                if await FTDialog.ask("사진 권한이 필요해요", "설정에서 사진 추가를 켜 주세요", ok: "설정 열기", cancel: "닫기"), let to = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(to) }
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil) }
                FTHaptic.success()
                ofToast("이미지를 저장했어요")
            } catch { ofToast("이미지를 저장하지 못했어요", error: true) }
        }
    }
    private func share() {
        Task { if let url = await file() { OtShare.show([url], from: send) } else { ofToast("파일을 불러오지 못했어요", error: true) } }
    }
}

/// AI 가 읽은 그림 설명
private final class OtNoteView: UIView {
    private let glass = ChatGlass(radius: 20), scroll = UIScrollView(), title = UILabel(), mark = UIImageView(image: ChatGlyph.image("of-twinkle", 13, .white)), text = UILabel()
    init() {
        super.init(frame: .zero)
        title.text = "이미지 분석"; title.font = .ft(13, .bold); title.textColor = .white
        text.numberOfLines = 0
        addSubview(glass)
        [mark, title, text].forEach(scroll.addSubview)
        glass.contentView.addSubview(scroll)
        scroll.showsVerticalScrollIndicator = false
        isHidden = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ words: String?) {
        isHidden = words == nil
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 4
        text.attributedText = words.map { NSAttributedString(string: $0, attributes: [.font: UIFont.ft(14.5), .foregroundColor: UIColor.white, .paragraphStyle: p]) }
        scroll.contentOffset = .zero
    }
    func fit(_ w: CGFloat, limit: CGFloat) -> CGFloat {
        guard !isHidden else { return 0 }
        return min(limit, 13 + 18 + 6 + ceil(text.sizeThatFits(CGSize(width: w - 32, height: .greatestFiniteMagnitude)).height) + 14)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds
        scroll.frame = bounds
        let h = ceil(text.sizeThatFits(CGSize(width: bounds.width - 32, height: .greatestFiniteMagnitude)).height)
        mark.frame = CGRect(x: 16, y: 15.5, width: 13, height: 13)
        title.frame = CGRect(x: 34, y: 13, width: bounds.width - 50, height: 18)
        text.frame = CGRect(x: 16, y: 37, width: bounds.width - 32, height: h)
        scroll.contentSize = CGSize(width: bounds.width, height: 37 + h + 14)
        scroll.alwaysBounceVertical = scroll.contentSize.height > bounds.height
    }
}

/// 한 장 — 두 손가락 · 두 번 눌러 확대
private final class OtPicturePage: UIViewController, UIScrollViewDelegate {
    private let message: OtMessage
    private let scroll = UIScrollView(), picture = UIImageView(), wait = UIActivityIndicatorView(style: .medium), miss = UILabel()
    private var gif: OtGifView?
    init(_ m: OtMessage) { message = m; super.init(nibName: nil, bundle: nil) }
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
        picture.accessibilityLabel = message.attachment?.name
        scroll.addSubview(picture)
        wait.color = .white
        miss.text = "사진을 불러오지 못했어요"; miss.font = .ft(15); miss.textColor = UIColor.white.withAlphaComponent(0.7); miss.textAlignment = .center; miss.isHidden = true
        view.addSubview(miss)
        view.addSubview(wait)
        guard let a = message.attachment else { return }
        if a.kind == .gif { showGif(OtGifBook.sources(a.url ?? "", large: true)) }
        else if a.mime == "image/gif", let url = OtSigned.url(a, message.attachmentURL, need: 5) { showGif([url.absoluteString]) }
        else { showPhoto(a) }
    }
    private func showGif(_ sources: [String]) {
        let v = OtGifView(frame: .zero)
        gif = v
        picture.addSubview(v)
        v.show(sources, px: 960)
    }
    private func showPhoto(_ a: OtAttachment) {
        // 말풍선에서 보던 그림을 먼저 놓고, 선명한 것으로 바꾼다
        picture.image = OtPictures.shared.cached(a.path, px: 900)
        if picture.image == nil { wait.startAnimating() }
        let m = message
        Task {
            var got = await OtPictures.shared.load(a.path, px: 3200) { await OtSigned.url(a, m.attachmentURL, need: 5) }
            if got == nil, let fresh = await OtSigned.renew(m) { got = await OtPictures.shared.load(a.path, px: 3200) { fresh } }
            wait.stopAnimating()
            if let got { picture.image = got; fit() } else { miss.isHidden = picture.image != nil }
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        wait.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        miss.frame = CGRect(x: 20, y: view.bounds.midY - 12, width: view.bounds.width - 40, height: 24)
        if scroll.zoomScale <= 1.01 { fit() }
    }
    private func fit() {
        guard scroll.zoomScale <= 1.01 else { return }
        scroll.zoomScale = 1
        let box = view.bounds.size, a = message.attachment
        var size = picture.image?.size ?? CGSize(width: a?.w ?? 0, height: a?.h ?? 0)
        if size.width < 1 || size.height < 1 { size = box }
        var k = min(box.width / size.width, box.height / size.height)
        // GIF 는 작은 그림이라 긴 변을 480(더 크면 원래 크기)까지만 키운다
        if gif != nil { k = min(k, max(480, max(size.width, size.height)) / max(size.width, size.height)) }
        picture.frame = CGRect(x: 0, y: 0, width: size.width * k, height: size.height * k)
        gif?.frame = picture.bounds
        scroll.contentSize = picture.frame.size
        center()
    }
    private func center() {
        let b = scroll.bounds.size, c = scroll.contentSize
        picture.center = CGPoint(x: max(b.width, c.width) / 2, y: max(b.height, c.height) / 2)
    }
    func viewForZooming(in s: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ s: UIScrollView) { center() }
    func toggle(at g: UITapGestureRecognizer) {
        if scroll.zoomScale > 1.01 { scroll.setZoomScale(1, animated: true); return }
        let p = g.location(in: picture), w = scroll.bounds.width / 2.4, h = scroll.bounds.height / 2.4
        scroll.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
    }
}
