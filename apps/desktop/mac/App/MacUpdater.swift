import Observation
import UIKit

/// 새 버전 — 켤 때와 6시간마다 https://freetiful.com/download/version.json 을 본다. 있으면 조용히 알리고(사이드바 아래 단추), 누르면 받아서 바꾼다.
/// 받은 파일은 https + 크기 + sha256 이 맞고, 안의 프로그램이 이 프로그램(번들 이름 · 버전 · 서명 온전)일 때만 쓴다(DeskKit.swap)
@MainActor
@Observable
final class MacUpdater {
    static let shared = MacUpdater()
    struct Release { let version, sha256: String; let url: URL; let size: Int; let notes: String }
    enum Phase: Equatable { case idle, checking, latest, available, loading(Double), installing, failed(String) }

    private(set) var phase = Phase.idle
    private(set) var release: Release?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var progress: NSKeyValueObservation?
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// 받을 새 판이 있으면 그 번호
    var waiting: String? { release?.version }
    var busy: Bool { switch phase { case .loading, .installing: true; default: false } }

    /// 다른 사이트로 넘기는 이동은 안 따라간다
    private final class Gate: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(MacUpdater.ours(q.url) ? q : nil)
        }
    }
    @ObservationIgnored private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c, delegate: Gate(), delegateQueue: .main)
    }()
    nonisolated static func ours(_ u: URL?) -> Bool { u?.scheme == "https" && ["freetiful.com", "www.freetiful.com"].contains(u?.host ?? "") && u?.user == nil && [nil, 443].contains(u?.port) }

    func start() {
        #if DEBUG
        if MacDebug.on { return }
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { if MacPrefs.autoCheck { self.check(quiet: true) } }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in MainActor.assumeIsolated { if MacPrefs.autoCheck { MacUpdater.shared.check(quiet: true) } } }
        timer?.tolerance = 600
    }

    /// quiet = 저절로 보는 것(못 봐도 조용)
    func check(quiet: Bool) {
        if busy || phase == .checking { return }
        if !quiet { phase = .checking }
        Task {
            let hit = try? await session.data(from: URL(string: "https://freetiful.com/download/version.json")!)
            guard let hit, (hit.1 as? HTTPURLResponse)?.statusCode == 200, hit.0.count < 100_000,
                  let root = (try? JSONSerialization.jsonObject(with: hit.0)) as? [String: Any], let m = root["mac"] as? [String: Any], let r = Self.read(m, notes: root["notes"]) else {
                if !quiet { phase = .failed("새 버전을 확인하지 못했어요. 잠시 뒤 다시 해 주세요.") }
                return
            }
            if Self.newer(r.version, than: Self.version) { release = r; phase = .available }
            else { release = nil; if !quiet || phase == .available { phase = .latest } }
        }
    }
    static func read(_ m: [String: Any], notes: Any?) -> Release? {
        guard let v = m["version"] as? String, v.range(of: #"^\d{1,4}(\.\d{1,4}){1,3}$"#, options: .regularExpression) != nil,
              let sha = (m["sha256"] as? String)?.lowercased(), sha.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
              let size = m["size"] as? Int, size > 0, size < 200_000_000,
              let path = m["url"] as? String, let url = URL(string: path, relativeTo: URL(string: "https://freetiful.com"))?.absoluteURL,
              ours(url), url.path.hasPrefix("/download/"), url.pathExtension == "zip" else { return nil }
        let o = ProcessInfo.processInfo.operatingSystemVersion
        if let min = m["min"] as? String, newer(min, than: "\(o.majorVersion).\(o.minorVersion).\(o.patchVersion)") { return nil }   // 이 맥에서 안 도는 판은 안 알린다
        return Release(version: v, sha256: sha, url: url, size: size, notes: String((notes as? String ?? "").prefix(200)))
    }
    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    func install() {
        guard let r = release else { return check(quiet: false) }
        guard !busy, let kit = MacDesk.shared.kit else { return }
        guard kit.canReplace else {
            if let u = URL(string: "https://freetiful.com/download") { UIApplication.shared.open(u) }
            phase = .failed("프로그램을 '응용 프로그램' 폴더로 옮긴 뒤 열면 여기서 바로 바꿀 수 있어요. 지금은 내려받기 화면을 열었어요.")
            return
        }
        phase = .loading(0)
        let t = session.downloadTask(with: r.url) { file, resp, _ in
            // 이 자리를 벗어나면 받은 파일이 지워진다 → 먼저 옮긴다
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("freetiful-desk-\(UUID().uuidString)", isDirectory: true)
            let zip = work.appendingPathComponent("new.zip")
            let got = (resp as? HTTPURLResponse)?.statusCode == 200 && file != nil
            let saved = got && (try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)) != nil && (try? FileManager.default.moveItem(at: file!, to: zip)) != nil
            MainActor.assumeIsolated {
                self.progress = nil
                guard saved else { self.phase = .failed(got ? "새 버전을 저장하지 못했어요. 디스크 자리를 확인해 주세요." : "새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요."); return }
                self.phase = .installing
                DispatchQueue.global(qos: .userInitiated).async {
                    let e = kit.swap(zip: zip, work: work, size: r.size, sha256: r.sha256, version: r.version)
                    DispatchQueue.main.async { if let e { try? FileManager.default.removeItem(at: work); self.phase = .failed(e) } }
                }
            }
        }
        progress = t.progress.observe(\.fractionCompleted) { p, _ in
            let f = p.fractionCompleted
            DispatchQueue.main.async { if case .loading = self.phase { self.phase = .loading(f) } }
        }
        t.resume()
    }
}
