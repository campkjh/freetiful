import AVFoundation
import Observation
import UIKit

/// 올리는 파일 하나 — 서버가 준 주소로 바로 보낸다(50MB 까지). 말풍선이 진행률과 미리 보는 그림을 본다
@MainActor
@Observable
final class OtUpload {
    struct Failure: Error { let text: String }
    enum Source { case data(Data), file(URL) }

    let name: String
    let mime: String
    let size: Int
    /// 사진 · 동영상 첫 장면
    let image: UIImage?
    private(set) var progress = 0.0
    @ObservationIgnored private let source: Source
    @ObservationIgnored private var pixels: CGSize?
    @ObservationIgnored private var seconds: Double?
    @ObservationIgnored private var running: Task<OtAttachment, Error>?
    @ObservationIgnored private let localPath = "local:" + UUID().uuidString

    init(name: String, mime: String, size: Int, image: UIImage?, source: Source, pixels: CGSize? = nil, seconds: Double? = nil) {
        self.name = name; self.mime = mime; self.size = size; self.image = image; self.source = source; self.pixels = pixels; self.seconds = seconds
    }
    convenience init(_ p: FTPicked) {
        let px = CGSize(width: p.image.size.width * p.image.scale, height: p.image.size.height * p.image.scale)
        if p.isVideo, let url = p.fileURL {
            self.init(name: p.name, mime: p.mime, size: p.bytes, image: p.image, source: .file(url), pixels: px, seconds: p.seconds > 0 ? p.seconds : nil)
        } else { self.init(name: p.name, mime: p.mime, size: p.data.count, image: p.image, source: .data(p.data), pixels: px) }
    }

    /// 보내는 동안 그릴 첨부
    var preview: OtAttachment { attachment(localPath) }
    private func attachment(_ path: String) -> OtAttachment {
        let ok = pixels.map { (1...20000).contains(Int($0.width)) && (1...20000).contains(Int($0.height)) } ?? false
        return OtAttachment(kind: mime.hasPrefix("image/") ? .image : .file, path: path, name: name.isEmpty ? "file" : name, size: size, mime: mime,
                            w: ok ? Int(pixels!.width) : nil, h: ok ? Int(pixels!.height) : nil, dur: seconds.map { ($0 * 10).rounded() / 10 })
    }

    func run() async throws -> OtAttachment {
        if let running { return try await running.value }
        let task = Task { try await self.work() }
        running = task
        do { return try await task.value } catch { running = nil; throw error }
    }
    func cancel() { running?.cancel() }

    private func work() async throws -> OtAttachment {
        guard size <= OtLimit.fileBytes else { throw Failure(text: "50MB 까지 올릴 수 있어요") }
        progress = 0
        if case .file(let url) = source, mime.hasPrefix("video/") { await readVideo(url) }
        let r = await OfficeAPI.call("upload_url", ["name": name, "size": size, "mime": mime], timeout: 15)
        guard let j = r.j, let path = j.path.text, let to = j.signedUrl.text.flatMap(URL.init(string:)) else { throw Failure(text: r.fail?.say("업로드 주소를 못 받았어요") ?? "업로드 주소를 못 받았어요") }
        var request = URLRequest(url: to, timeoutInterval: 300)
        request.httpMethod = "PUT"
        request.setValue(mime, forHTTPHeaderField: "Content-Type")
        let watcher = Watcher { [weak self] v in Task { @MainActor in self?.progress = max(self?.progress ?? 0, v) } }
        let status: Int
        do {
            let response: URLResponse
            switch source {
            case .data(let d): (_, response) = try await Self.session.upload(for: request, from: d, delegate: watcher)
            case .file(let u): (_, response) = try await Self.session.upload(for: request, fromFile: u, delegate: watcher)
            }
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch { throw Failure(text: "파일을 올리지 못했어요") }
        guard (200..<300).contains(status) else { throw Failure(text: "파일을 올리지 못했어요") }
        progress = 1
        // 방금 보낸 사진을 다시 내려받지 않게
        if let image { OtPictures.shared.put(image, path: path) }
        return attachment(path)
    }
    private func readVideo(_ url: URL) async {
        let asset = AVURLAsset(url: url)
        if seconds == nil, let d = try? await asset.load(.duration).seconds, d.isFinite, d > 0 { seconds = d }
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let (natural, turn) = try? await track.load(.naturalSize, .preferredTransform) else { return }
        let r = CGRect(origin: .zero, size: natural).applying(turn)
        pixels = CGSize(width: abs(r.width).rounded(), height: abs(r.height).rounded())
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 900
        return URLSession(configuration: c)
    }()
    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        let tell: @Sendable (Double) -> Void
        init(_ tell: @escaping @Sendable (Double) -> Void) { self.tell = tell }
        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData n: Int64, totalBytesSent: Int64, totalBytesExpectedToSend total: Int64) {
            if total > 0 { tell(Double(totalBytesSent) / Double(total)) }
        }
    }
}

/// 이 폰에서 최근에 보낸 파일(파일 시트) — 기기 기록 30개, 로그아웃하면 지워진다
@MainActor
enum OtRecentFiles {
    struct Item: Identifiable, Hashable { let file: OtAttachment; let at: Date; var id: String { file.path } }
    private static let key = "office.recentFiles"
    static var list: [Item] {
        (FTCache.shared.read(key, user: true, maxAge: 86400 * 365)?.j.arr ?? []).compactMap { j in OtAttachment(j).map { Item(file: $0, at: j.at.date ?? Date()) } }
    }
    static func remember(_ a: OtAttachment) {
        guard a.kind != .gif else { return }
        write([Item(file: a, at: Date())] + list.filter { $0.file.path != a.path })
    }
    static func clear() { FTCache.shared.remove(key, user: true) }
    private static func write(_ items: [Item]) {
        let rows = items.prefix(30).map { i -> [String: Any] in var d = i.file.dict; d["at"] = FTDate.isoString(i.at); return d }
        FTCache.shared.write(key, J(Array(rows)), user: true)
    }
}

/// 첨부 서명 주소(1시간) — 같은 파일은 한 주소를 오래 써서 그림이 다시 받아지지 않게 하고, 모자라면 새로 받는다
@MainActor
enum OtSigned {
    private static var best: [String: (url: String, until: Date)] = [:]
    private static var asked: [String: Date] = [:]

    /// need = 앞으로 이만큼은 살아 있어야 한다
    static func url(_ a: OtAttachment, _ incoming: String?, need: TimeInterval = 120) -> URL? {
        if a.kind == .gif { return (a.url ?? incoming).flatMap(URL.init(string:)) }
        let hit = best[a.path]
        if let hit, hit.until.timeIntervalSinceNow > need { return URL(string: hit.url) }
        guard let incoming, !incoming.isEmpty else { return hit.flatMap { URL(string: $0.url) } }
        let until = expiry(incoming)
        if let hit, hit.until >= until { return URL(string: hit.url) }
        best[a.path] = (incoming, until)
        return URL(string: incoming)
    }
    /// 지금 든 주소가 얼마나 더 사는지(초)
    static func left(_ a: OtAttachment) -> TimeInterval { best[a.path]?.until.timeIntervalSinceNow ?? 0 }
    /// 주소에 적힌 끝 시각(e=초). 없으면 55분으로 본다
    private static func expiry(_ url: String) -> Date {
        if let e = URLComponents(string: url)?.queryItems?.first(where: { $0.name == "e" })?.value.flatMap(Double.init), e > 1_000_000_000 { return Date(timeIntervalSince1970: e) }
        return Date().addingTimeInterval(55 * 60)
    }
    /// 끝난 주소를 새로(같은 파일은 15초에 한 번까지)
    static func renew(_ m: OtMessage) async -> URL? {
        guard let a = m.attachment, a.kind != .gif, !m.id.hasPrefix("local-") else { return nil }
        if let last = asked[a.path], Date().timeIntervalSince(last) < 15 { return nil }
        asked[a.path] = Date()
        guard let fresh = await OfficeAPI.call("file_url", ["id": m.id, "inline": true], timeout: 15).j?.url.text else { return nil }
        best[a.path] = (fresh, expiry(fresh))
        return URL(string: fresh)
    }
}

/// 첨부 그림 — 파일 자리(path)는 절대 바뀌지 않으므로 주소가 달라져도 같은 그림을 쓴다(메모리 + 디스크)
final class OtPictures: @unchecked Sendable {
    static let shared = OtPictures()
    private let memory = NSCache<NSString, UIImage>()
    private let dir: URL
    private let io = DispatchQueue(label: "ot.pictures", qos: .userInitiated, attributes: .concurrent)
    private let lock = NSLock()
    private var running: [String: Task<UIImage?, Never>] = [:]

    private init() {
        memory.totalCostLimit = 90 << 20
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ot-pic", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // 오래 안 본 그림은 버린다(200MB 넘으면 옛것부터)
        io.asyncAfter(deadline: .now() + 20) { [dir] in Self.trim(dir) }
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in if !FTSession.shared.isLoggedIn { self.clear() } }
        }
    }
    private func clear() {
        memory.removeAllObjects()
        io.async(flags: .barrier) { [dir] in
            for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
        }
    }
    private static func trim(_ dir: URL) {
        let keys: Set<URLResourceKey> = [.contentAccessDateKey, .fileSizeKey]
        var files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys))) ?? []).map { url -> (URL, Date, Int) in
            let v = try? url.resourceValues(forKeys: keys)
            return (url, v?.contentAccessDate ?? .distantPast, v?.fileSize ?? 0)
        }
        var total = files.reduce(0) { $0 + $1.2 }
        files.sort { $0.1 < $1.1 }
        for f in files where total > 200 << 20 { try? FileManager.default.removeItem(at: f.0); total -= f.2 }
    }

    private func file(_ path: String) -> URL {
        dir.appendingPathComponent(String(path.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") ? $0 : "_" }.suffix(180)))
    }
    private func key(_ path: String, _ px: Int) -> NSString { "\(px)|\(path)" as NSString }

    func cached(_ path: String, px: Int) -> UIImage? { memory.object(forKey: key(path, px)) ?? memory.object(forKey: key(path, 0)) }
    /// 내가 올린 그림 — 서버 것을 받기 전에도 같은 그림
    func put(_ image: UIImage, path: String) { memory.setObject(image, forKey: key(path, 0), cost: Self.cost(image)) }
    private static func cost(_ i: UIImage) -> Int { Int(i.size.width * i.scale * i.size.height * i.scale * 4) }

    /// px = 화면에 그릴 긴 변(픽셀). url 은 기억에 없을 때만 부른다
    func load(_ path: String, px: Int, url: @escaping @Sendable () async -> URL?) async -> UIImage? {
        if let hit = cached(path, px: px) { return hit }
        let k = key(path, px) as String
        lock.lock()
        if let task = running[k] { lock.unlock(); return await task.value }
        let task = Task<UIImage?, Never> { [self] in
            let disk = file(path)
            var data = await withCheckedContinuation { done in io.async { done.resume(returning: try? Data(contentsOf: disk)) } }
            if data == nil, let from = await url(), let (got, res) = try? await FTAPI.session.data(from: from), ((res as? HTTPURLResponse)?.statusCode ?? 200) < 400, !got.isEmpty {
                data = got
                io.async { try? got.write(to: disk, options: .atomic) }
            }
            guard let data else { return nil }
            let image: UIImage? = await withCheckedContinuation { done in io.async { done.resume(returning: FTImageLoader.downsample(data, px: px)) } }
            if let image { memory.setObject(image, forKey: k as NSString, cost: Self.cost(image)) }
            return image
        }
        running[k] = task
        lock.unlock()
        let image = await task.value
        lock.withLock { running[k] = nil }
        return image
    }
    /// 원본 바이트(크게 보기 · 저장) — 있으면 디스크 것
    func data(_ path: String) -> Data? { try? Data(contentsOf: file(path)) }
}
