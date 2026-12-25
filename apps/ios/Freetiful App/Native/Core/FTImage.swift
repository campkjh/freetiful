import ImageIO
import SwiftUI
import UIKit

/// 그림 받기 — 디스크 300MB + 펼친 그림 메모리. 화면 크기에 맞게 줄여 읽어(ImageIO) 스크롤이 버벅이지 않는다.
final class FTImageLoader: @unchecked Sendable {
    static let shared = FTImageLoader()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private let lock = NSLock()
    private var running: [String: Task<UIImage?, Never>] = [:]
    /// 동시에 푸는 그림 수를 묶는다
    private let decode = DispatchQueue(label: "ft.image.decode", qos: .userInitiated, attributes: .concurrent)

    private init() {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 300 << 20, directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ft-img"))
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.timeoutIntervalForRequest = 20
        c.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: c)
        memory.totalCostLimit = 160 << 20
    }

    private func key(_ url: URL, _ px: Int) -> String { "\(px)|\(url.absoluteString)" }

    /// 앱에 넣어 둔 그림 — 웹 /images/… → web-…(tools/ios/images.txt), /icons/… → icon-…(tools/ios/icons.txt). 있으면 바로
    static func bundled(_ src: String?) -> UIImage? {
        guard let name = bundledName(src) else { return nil }
        return UIImage(named: name)
    }
    static func bundledName(_ src: String?) -> String? {
        guard let src, !src.isEmpty else { return nil }
        let clean = src.split(separator: "?").first.map(String.init) ?? src
        for (folder, prefix) in [("/images/", "web-"), ("/icons/", "icon-")] {
            if let range = clean.range(of: folder), clean.hasPrefix("/") || clean.contains("freetiful.com/") {
                return prefix + (String(clean[range.upperBound...]) as NSString).deletingPathExtension.replacingOccurrences(of: "/", with: "-")
            }
        }
        return nil
    }

    func cached(_ url: URL, px: Int) -> UIImage? { memory.object(forKey: key(url, px) as NSString) }

    func load(_ url: URL, px: Int) async -> UIImage? {
        let k = key(url, px)
        if let hit = memory.object(forKey: k as NSString) { return hit }
        lock.lock()
        if let task = running[k] { lock.unlock(); return await task.value }
        let task = Task<UIImage?, Never> { [session, decode, memory] in
            guard let (data, response) = try? await session.data(from: url), !data.isEmpty,
                  ((response as? HTTPURLResponse)?.statusCode ?? 200) < 400 else { return nil }
            let image: UIImage? = await withCheckedContinuation { done in
                decode.async { done.resume(returning: Self.downsample(data, px: px)) }
            }
            if let image {
                memory.setObject(image, forKey: k as NSString, cost: Int(image.size.width * image.scale * image.size.height * image.scale * 4))
            }
            return image
        }
        running[k] = task
        lock.unlock()
        let image = await task.value
        lock.lock(); running[k] = nil; lock.unlock()
        return image
    }

    /// 원본 바이트(저장 · 공유)
    func data(_ url: URL) async -> Data? { try? await session.data(from: url).0 }
    /// 그림 주소(/uploads/… · https://…)의 원본 바이트 — 크게 보기 · 저장용
    func data(_ src: String) async throws -> Data {
        // 본문에 통째로 박힌 그림(data:image/…;base64,…)
        if src.hasPrefix("data:"), let comma = src.firstIndex(of: ","), let data = Data(base64Encoded: String(src[src.index(after: comma)...]), options: .ignoreUnknownCharacters) { return data }
        guard let url = FTAPI.asset(src), let data = await data(url) else { throw URLError(.badURL) }
        return data
    }

    func prefetch(_ urls: [URL], px: Int) {
        for url in urls.prefix(12) where cached(url, px: px) == nil { Task(priority: .utility) { _ = await load(url, px: px) } }
    }

    static func downsample(_ data: Data, px: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return UIImage(data: data) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(px, 16),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return UIImage(data: data) }
        return UIImage(cgImage: cg)
    }
}

/// 원격 그림. `side` = 화면에 보일 긴 변(pt) 어림 — 그만큼만 풀어 메모리를 아낀다.
///   FTImage(pro.image, side: 220).aspectRatio(4/5, contentMode: .fill)
/// 칸 크기는 바깥에서 정한다(frame · aspectRatio). 그림은 칸을 꽉 채우고 넘치면 잘린다.
struct FTImage: View {
    let src: String?
    var side: CGFloat = 200
    var fit: ContentMode = .fill
    /// 자를 때 기준(웹 object-position) — 얼굴이 위에 있는 사진은 UnitPoint(x: .5, y: .2)
    var anchor: UnitPoint = .center
    var placeholder: Color = .ftFill
    /// 못 받았을 때 대신 보일 앱 안 그림 이름
    var fallback: String?
    var onLoad: ((UIImage) -> Void)?
    var onFail: (() -> Void)?

    init(_ src: String?, side: CGFloat = 200, fit: ContentMode = .fill, anchor: UnitPoint = .center, placeholder: Color = .ftFill,
         fallback: String? = nil, onLoad: ((UIImage) -> Void)? = nil, onFail: (() -> Void)? = nil) {
        self.src = src; self.side = side; self.fit = fit; self.anchor = anchor; self.placeholder = placeholder
        self.fallback = fallback; self.onLoad = onLoad; self.onFail = onFail
        let first = Self.instant(src, side)
        _image = State(initialValue: first)
        _shown = State(initialValue: src)
    }

    @State private var image: UIImage?
    @State private var shown: String?
    @State private var failed = false

    private static func px(_ side: CGFloat) -> Int { Int((side * 3).rounded(.up)) }
    private static func instant(_ src: String?, _ side: CGFloat) -> UIImage? {
        if let hit = FTImageLoader.bundled(src) { return hit }
        guard let url = FTAPI.asset(src) else { return nil }
        return FTImageLoader.shared.cached(url, px: px(side))
    }

    var body: some View {
        placeholder
            .opacity(image == nil ? 1 : 0)
            .overlay { picture }
            .clipped()
            .contentShape(Rectangle())
            .task(id: src) { await load() }
    }

    @ViewBuilder private var picture: some View {
        if let image {
            GeometryReader { box in
                let size = Self.placed(image.size, in: box.size, fit: fit)
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: size.width, height: size.height)
                    .offset(x: (box.size.width - size.width) * anchor.x, y: (box.size.height - size.height) * anchor.y)
            }
            .transition(.opacity)
        } else if failed, let fallback {
            Image(fallback).resizable().scaledToFill()
        }
    }

    private static func placed(_ image: CGSize, in box: CGSize, fit: ContentMode) -> CGSize {
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return box }
        let a = box.width / image.width, b = box.height / image.height
        let k = fit == .fill ? max(a, b) : min(a, b)
        return CGSize(width: image.width * k, height: image.height * k)
    }

    private func load() async {
        if shown != src {
            shown = src
            failed = false
            image = Self.instant(src, side)
        }
        if let image { onLoad?(image); return }
        guard let url = FTAPI.asset(src) else { failed = true; onFail?(); return }
        var got = await FTImageLoader.shared.load(url, px: Self.px(side))
        if got == nil, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            got = await FTImageLoader.shared.load(url, px: Self.px(side))
        }
        guard !Task.isCancelled else { return }
        if let got {
            withAnimation(.easeOut(duration: 0.22)) { image = got }
            onLoad?(got)
        } else {
            failed = true
            onFail?()
        }
    }
}

/// 웹에서 옮긴 아이콘(Icons.xcassets — tools/ios/gen-icons.cjs 가 웹 TSX 에서 만든다).
///   ic-… (mono.tsx · HeaderIcons) · tm-… (TossMonoIcons) · chat-… (chat.tsx) · co-… (color.tsx, 색 있음) · lu-… (lucide)
struct FTIcon: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = .ftInk

    init(_ name: String, _ size: CGFloat = 24, _ color: Color = .ftInk) { self.name = name; self.size = size; self.color = color }

    var body: some View {
        Image(decorative: name).resizable().scaledToFit().frame(width: size, height: size).foregroundStyle(color)
    }
}

/// 프로필 사진 — 없으면 웹과 같은 기본 그림(사람마다 정해진 것)
struct FTAvatar: View {
    let src: String?
    var seed: String?
    var size: CGFloat = 40
    var ring: Bool = false

    init(_ src: String?, seed: String? = nil, size: CGFloat = 40, ring: Bool = false) { self.src = src; self.seed = seed; self.size = size; self.ring = ring }

    /// 웹 lib/default-profile.ts 와 같은 계산(같은 사람 = 같은 그림)
    static func resolved(_ src: String?, seed: String?) -> String {
        if let s = src?.trimmingCharacters(in: .whitespaces), !s.isEmpty, !s.contains("/images/default-profile") { return s }
        let key = (seed?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : $0 } ?? "freetiful-user"
        var hash: UInt32 = 0
        for unit in key.utf16 { hash = hash &* 31 &+ UInt32(unit) }
        return String(format: "/images/default-profiles/avatar-%02d.png", Int(hash % 9) + 1)
    }

    var body: some View {
        FTImage(Self.resolved(src, seed: seed), side: size, anchor: UnitPoint(x: 0.5, y: 0.25))
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay { if ring { Circle().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5) } }
    }
}
