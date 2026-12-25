import UIKit

/// 말풍선 속 사진 · GIF · 동영상
final class OtMediaView: UIView {
    private let bone = UIView()
    let image = UIImageView()
    private var gif: OtGifView?
    private var dark: OtDarkCard?, play: OtPlayMark?
    private lazy var ring = ChatProgressCover()
    private let clock = OtPillLabel(size: 11.5, pad: 7)
    private let broken = UILabel()
    private var showing = ""
    private var task: Task<Void, Never>?
    private var watch: Task<Void, Never>?
    /// 크기를 몰랐던 사진을 받았다 — 자리가 달라진다
    var onSized: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false
        bone.backgroundColor = OtColor.skeleton
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        broken.font = .ft(13, .bold); broken.textColor = OtColor.ink3; broken.textAlignment = .center; broken.text = "GIF"; broken.backgroundColor = OtColor.field
        broken.isHidden = true
        clock.isHidden = true
        [bone, image, broken, clock].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// 모서리 — 왼위 · 오른위 · 아래 둘
    func corner(_ tl: CGFloat, _ tr: CGFloat, _ bottom: CGFloat) {
        if #available(iOS 26.0, *) {
            cornerConfiguration = .corners(topLeftRadius: .fixed(tl), topRightRadius: .fixed(tr), bottomLeftRadius: .fixed(bottom), bottomRightRadius: .fixed(bottom))
        } else {
            layer.cornerRadius = 16
            var on: CACornerMask = []
            if tl > 8 { on.insert(.layerMinXMinYCorner) }
            if tr > 8 { on.insert(.layerMaxXMinYCorner) }
            if bottom > 8 { on.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
            layer.maskedCorners = on
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for v in [bone, image, broken] { v.frame = bounds }
        gif?.frame = bounds
        dark?.frame = bounds
        if ring.superview != nil { ring.frame = bounds }
        let s: CGFloat = bounds.width < 150 || bounds.height < 110 ? 40 : 48
        play?.frame = CGRect(x: bounds.midX - s / 2, y: bounds.midY - s / 2, width: s, height: s)
        let c = clock.fit
        clock.frame = CGRect(x: bounds.width - c.width - 7, y: bounds.height - 27, width: c.width, height: 20)
    }

    func show(_ m: OtMessage, upload: OtUpload?) {
        guard let a = m.attachment else { return }
        // 보내던 사진이 서버 것으로 바뀌어도(자리 이름이 달라진다) 같은 그림이면 그대로 둔다
        let id = m.key + "|" + a.kind.rawValue
        progress(upload, m)
        movie(a.isVideo, busy: m.pending)
        if a.isVideo { length(a) } else { clock.isHidden = true }
        guard id != showing else { return }
        showing = id
        task?.cancel()
        broken.isHidden = true
        image.image = nil
        image.alpha = 1
        bone.isHidden = false
        gif?.clear()
        gif?.isHidden = true
        if a.kind == .gif { showGif(OtGifBook.sources(a.url ?? "")) }
        else if a.isVideo { showVideo(m, a, upload, id) }
        // 올린 GIF 파일도 웹처럼 움직인다
        else if a.mime == "image/gif", upload == nil, let url = OtSigned.url(a, m.attachmentURL, need: 5) { showGif([url.absoluteString], file: m) }
        else { showImage(m, a, upload, id) }
        setNeedsLayout()
    }
    private func movie(_ on: Bool, busy: Bool) {
        if on, dark == nil {
            let d = OtDarkCard(), p = OtPlayMark()
            insertSubview(d, belowSubview: image); insertSubview(p, belowSubview: clock)
            dark = d; play = p
        }
        dark?.isHidden = !on
        play?.isHidden = !on || busy
    }
    private func length(_ a: OtAttachment) {
        clock.text = OtFormat.duration(OtPoster.duration(a))
        clock.isHidden = clock.text?.isEmpty != false
        setNeedsLayout()
    }

    private func showGif(_ sources: [String], file: OtMessage? = nil) {
        let view = gif ?? OtGifView()
        if gif == nil { gif = view; insertSubview(view, aboveSubview: image) }
        view.isHidden = false
        view.onReady = { [weak self, weak view] ok in
            guard let self, let view else { return }
            // 끝난 주소면 그림으로라도(새 주소를 받아 그린다)
            if !ok, let m = file, let a = m.attachment { view.isHidden = true; self.showImage(m, a, nil, self.showing); return }
            self.bone.isHidden = ok
            self.broken.isHidden = ok
            guard ok, self.window != nil else { return }
            view.alpha = 0
            UIView.animate(withDuration: 0.32, delay: 0, options: .allowUserInteraction) { view.alpha = 1 }
        }
        view.show(sources, px: file == nil ? 460 : 720)
    }
    private func showImage(_ m: OtMessage, _ a: OtAttachment, _ upload: OtUpload?, _ id: String) {
        if let local = upload?.image { put(local, nil); return }
        let px = 900
        if let hit = OtPictures.shared.cached(a.path, px: px) { put(hit, a); return }
        task = Task { [weak self] in
            var got = await OtPictures.shared.load(a.path, px: px) { await OtSigned.url(a, m.attachmentURL, need: 5) }
            // 서명 주소가 끝났으면 새로 받아 한 번 더
            if got == nil, let fresh = await OtSigned.renew(m) { got = await OtPictures.shared.load(a.path, px: px) { fresh } }
            guard let self, self.showing == id, !Task.isCancelled, let got else { return }
            self.put(got, a)
            self.image.alpha = 0
            UIView.animate(withDuration: 0.32, delay: 0, options: .allowUserInteraction) { self.image.alpha = 1 }
        }
    }
    private func put(_ got: UIImage, _ a: OtAttachment?) {
        image.contentMode = .scaleAspectFill
        image.image = got
        bone.isHidden = true
        if let a, OtMediaBox.learn(a, got.size) { DispatchQueue.main.async { [weak self] in self?.onSized?() } }
    }
    private func showVideo(_ m: OtMessage, _ a: OtAttachment, _ upload: OtUpload?, _ id: String) {
        bone.isHidden = true
        // 크기를 모르는 옛 동영상은 검은 띠를 두고 통째로
        image.contentMode = OtMediaBox.natural(a) == nil ? .scaleAspectFit : .scaleAspectFill
        if let hit = upload?.image ?? OtPoster.cached(a.path) { image.image = hit; if upload != nil { OtPoster.put(hit, path: a.path) }; return }
        task = Task { [weak self] in
            let got = await OtPoster.load(m, a)
            guard let self, self.showing == id, !Task.isCancelled else { return }
            self.length(a)
            guard let got else { return }
            self.image.image = got
            self.image.alpha = 0
            UIView.animate(withDuration: 0.32, delay: 0, options: .allowUserInteraction) { self.image.alpha = 1 }
        }
    }

    /// 올리는 중 — 둥근 게이지
    private func progress(_ upload: OtUpload?, _ m: OtMessage) {
        watch?.cancel()
        guard let upload, m.pending else { if ring.superview != nil { ring.removeFromSuperview() }; return }
        if ring.superview == nil { addSubview(ring); setNeedsLayout() }
        follow(upload)
    }
    private func follow(_ upload: OtUpload) {
        ring.set(withObservationTracking { upload.progress } onChange: { [weak self, weak upload] in
            Task { @MainActor in if let self, let upload, self.ring.superview != nil { self.follow(upload) } }
        }, bytes: upload.size)
    }
}

/// 첫 장면이 없는 동영상 — 어두운 카드에 필름 표시
final class OtDarkCard: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private let mark = UIImageView(image: ChatGlyph.image("of-video", 18, UIColor.white.withAlphaComponent(0.38)))
    override init(frame: CGRect) {
        super.init(frame: frame)
        let g = layer as! CAGradientLayer
        g.colors = [UIColor(ft: 0x2A323E).cgColor, UIColor(ft: 0x161B23).cgColor]
        g.startPoint = CGPoint(x: 0.3, y: 0); g.endPoint = CGPoint(x: 0.7, y: 1)
        mark.frame = CGRect(x: 10, y: 9, width: 18, height: 18)
        addSubview(mark)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

/// 가운데 유리 재생 단추
final class OtPlayMark: UIView {
    private let back = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let mark = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        back.clipsToBounds = true
        back.layer.borderWidth = 0.5
        back.layer.borderColor = UIColor.white.withAlphaComponent(0.42).cgColor
        mark.contentMode = .center
        back.contentView.addSubview(mark)
        addSubview(back)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        back.frame = bounds
        back.layer.cornerRadius = bounds.width / 2
        mark.image = ChatGlyph.image("of-play", (bounds.width * 0.42).rounded(), .white)
        mark.frame = back.bounds.offsetBy(dx: bounds.width * 0.03, dy: 0)
    }
}

/// 어두운 알약 글자(동영상 길이)
final class OtPillLabel: UILabel {
    private let pad: CGFloat
    init(size: CGFloat, pad: CGFloat) {
        self.pad = pad
        super.init(frame: .zero)
        font = .monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        textColor = .white
        textAlignment = .center
        backgroundColor = UIColor.black.withAlphaComponent(0.52)
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    var fit: CGSize { CGSize(width: ceil(intrinsicContentSize.width) + pad * 2, height: 20) }
    override func layoutSubviews() { super.layoutSubviews(); layer.cornerRadius = bounds.height / 2 }
}
