import AVFoundation
import ImageIO
import UIKit

/// 움직이는 그림(GIF · WebP) 한 개 — 장면을 하나씩 풀어 쓴다(다 풀어 두면 메모리가 넘친다)
final class OtFrames: @unchecked Sendable {
    let count: Int
    let size: CGSize
    private let source: CGImageSource
    private let delays: [Double]
    private let px: Int

    init?(_ data: Data, px: Int) {
        guard let s = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary), CGImageSourceGetCount(s) > 0 else { return nil }
        source = s
        count = CGImageSourceGetCount(s)
        self.px = px
        let first = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any]
        size = CGSize(width: first?[kCGImagePropertyPixelWidth] as? Int ?? 0, height: first?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        delays = (0..<count).map { i in
            let p = CGImageSourceCopyPropertiesAtIndex(s, i, nil) as? [CFString: Any]
            let g = p?[kCGImagePropertyGIFDictionary] as? [CFString: Any], w = p?[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            let d = g?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? g?[kCGImagePropertyGIFDelayTime] as? Double
                ?? w?[kCGImagePropertyWebPUnclampedDelayTime] as? Double ?? w?[kCGImagePropertyWebPDelayTime] as? Double ?? 0.1
            // 브라우저처럼 너무 짧은 값은 0.1초로
            return d < 0.011 ? 0.1 : d
        }
    }
    func delay(_ i: Int) -> Double { delays[i] }
    /// 화면 밖 일꾼에서 부른다
    func image(_ i: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                                                        kCGImageSourceThumbnailMaxPixelSize: px, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
    }
}

/// 받은 GIF 를 들고 있는다 — GIPHY 판에서 본 것이 말풍선에서 바로 뜨게
@MainActor
enum OtGifBook {
    private static let memory: NSCache<NSString, OtFrames> = { let c = NSCache<NSString, OtFrames>(); c.totalCostLimit = 48 << 20; return c }()
    private static var running: [String: Task<OtFrames?, Never>] = [:]
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 120 << 20)
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    /// GIPHY 는 같은 폴더의 가벼운 것부터(원본은 2MB 가 넘는다) — 웹 gifSources · gifViewerSources
    static func sources(_ url: String, large: Bool = false) -> [String] {
        guard let u = URL(string: url), u.scheme == "https", u.host?.hasSuffix(".giphy.com") == true else { return url.isEmpty ? [] : [url] }
        let folder = u.deletingLastPathComponent()
        let names = large ? ["giphy.webp"] : ["200w.webp", "200w.gif"]
        return names.map { folder.appendingPathComponent($0).absoluteString } + [url]
    }
    static func cached(_ src: String, px: Int) -> OtFrames? { memory.object(forKey: "\(px)|\(src)" as NSString) }
    static func load(_ src: String, px: Int) async -> OtFrames? {
        if let hit = cached(src, px: px) { return hit }
        let key = "\(px)|\(src)"
        if let task = running[key] { return await task.value }
        guard let url = URL(string: src) else { return nil }
        let task = Task<OtFrames?, Never>.detached(priority: .userInitiated) { [session] in
            guard let (data, res) = try? await session.data(from: url), ((res as? HTTPURLResponse)?.statusCode ?? 200) < 400 else { return nil }
            return OtFrames(data, px: px)
        }
        running[key] = task
        let got = await task.value
        running[key] = nil
        if let got { memory.setObject(got, forKey: key as NSString, cost: Int(got.size.width * got.size.height) * 2) }
        return got
    }
}

/// 움직이는 그림 칸 — 화면에 나와 있을 때만 움직인다
final class OtGifView: UIView {
    private static let work = DispatchQueue(label: "ot.gif", qos: .userInitiated, attributes: .concurrent)
    private var frames: OtFrames?
    private var link: CADisplayLink?
    private var index = 0
    private var due: CFTimeInterval = 0
    /// 미리 풀어 둔 다음 장면
    private var ready: CGImage?
    private var decoding = false
    private var run = 0
    private(set) var showing = ""
    private var task: Task<Void, Never>?
    /// 다 받아 첫 장면이 나왔다(false = 모두 못 받음)
    var onReady: ((Bool) -> Void)?
    var isEmpty: Bool { layer.contents == nil }
    /// 지금 보이는 장면(캡처)
    var still: UIImage? { layer.contents.map { UIImage(cgImage: $0 as! CGImage) } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.contentsGravity = .resizeAspect
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// 앞에서부터 받아 보고 되는 것을 튼다
    func show(_ sources: [String], px: Int) {
        let id = sources.joined(separator: "|")
        guard id != showing else { return }
        clear()
        showing = id
        if let hit = sources.first.flatMap({ OtGifBook.cached($0, px: px) }) { start(hit); onReady?(true); return }
        task = Task { [weak self] in
            for src in sources {
                let got = await OtGifBook.load(src, px: px)
                guard let self, self.showing == id, !Task.isCancelled else { return }
                if let got { self.start(got); self.onReady?(true); return }
            }
            self?.onReady?(false)
        }
    }
    func clear() {
        task?.cancel(); task = nil
        run += 1
        showing = ""; frames = nil; ready = nil; index = 0; decoding = false
        layer.contents = nil
        pause()
    }
    private func start(_ f: OtFrames) {
        frames = f
        index = 0; ready = nil; due = 0
        decode(0)
        play()
    }
    private func decode(_ i: Int) {
        guard let frames, !decoding else { return }
        decoding = true
        let mine = run
        Self.work.async { [weak self] in
            let image = frames.image(i)
            DispatchQueue.main.async {
                guard let self, self.run == mine else { return }
                self.decoding = false
                if self.layer.contents == nil, let image { self.put(image, i) } else { self.ready = image }
            }
        }
    }
    private func put(_ image: CGImage, _ i: Int) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = image
        CATransaction.commit()
        guard let frames else { return }
        due = CACurrentMediaTime() + frames.delay(i)
        guard frames.count > 1 else { return }
        index = (i + 1) % frames.count
        decode(index)
    }
    private func play() {
        guard link == nil, window != nil, let frames, frames.count > 1, !UIAccessibility.isReduceMotionEnabled else { return }
        let l = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 60, preferred: 30)
        l.add(to: .main, forMode: .common)
        link = l
    }
    private func pause() { link?.invalidate(); link = nil }
    fileprivate func tick() {
        guard CACurrentMediaTime() >= due, let image = ready else { return }
        ready = nil
        put(image, index)
    }
    override func didMoveToWindow() { super.didMoveToWindow(); if window == nil { pause() } else { play() } }

    private final class Ticker: NSObject {
        weak var view: OtGifView?
        init(_ v: OtGifView) { view = v }
        @objc func tick(_ l: CADisplayLink) { MainActor.assumeIsolated { if let view { view.tick() } else { l.invalidate() } } }
    }
}

/// 동영상 첫 장면(0.1초) — 한 번 뽑아 디스크에 남긴다. 길이도 같이 배운다
@MainActor
enum OtPoster {
    private static let memory: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 80; return c }()
    private static var running: [String: Task<UIImage?, Never>] = [:]
    private static var seconds: [String: Double] = [:]
    private static var broken: [String: Date] = [:]

    static func cached(_ path: String) -> UIImage? { memory.object(forKey: path as NSString) ?? OtPictures.shared.cached(path, px: 0) }
    static func duration(_ a: OtAttachment) -> Double? { a.dur ?? seconds[a.path] }
    static func put(_ image: UIImage, path: String) { memory.setObject(image, forKey: path as NSString) }

    static func load(_ m: OtMessage, _ a: OtAttachment) async -> UIImage? {
        if let hit = cached(a.path) { return hit }
        if let task = running[a.path] { return await task.value }
        if let at = broken[a.path], Date().timeIntervalSince(at) < 60 { return nil }
        let task = Task<UIImage?, Never> {
            var url = OtSigned.url(a, m.attachmentURL)
            if url == nil { url = await OtSigned.renew(m) }
            guard let url else { return nil }
            let (image, length) = await shot(url)
            if let length { seconds[a.path] = length }
            return image
        }
        running[a.path] = task
        let image = await task.value
        running[a.path] = nil
        if let image { memory.setObject(image, forKey: a.path as NSString) } else { broken[a.path] = Date() }
        return image
    }
    private nonisolated static func shot(_ url: URL) async -> (UIImage?, Double?) {
        let asset = AVURLAsset(url: url)
        let length = (try? await asset.load(.duration)).map(\.seconds).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 900, height: 900)
        let image = (try? await maker.image(at: CMTime(seconds: 0.1, preferredTimescale: 600)).image).map { UIImage(cgImage: $0) }
        return (await image?.byPreparingForDisplay() ?? image, length)
    }
}
