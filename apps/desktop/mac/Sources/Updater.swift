import AppKit
import CryptoKit
import Security
import SwiftUI

/// 새 버전 — 켤 때와 6시간마다 https://freetiful.com/download/version.json 을 본다. 있으면 조용히 알리고(왼쪽 메뉴 [업데이트]), 누르면 받아서 바꾼다.
/// 받은 파일은 https + 크기 + sha256(version.json)이 맞고, 안의 프로그램이 이 프로그램(번들 이름·버전·서명 온전)일 때만 쓴다.
final class Updater: ObservableObject {
    static let shared = Updater()

    struct Release { let version, sha256: String; let url: URL; let size: Int; let notes: String }
    enum Phase: Equatable { case idle, checking, latest, available, loading(Double), installing, failed(String) }

    @Published private(set) var phase: Phase = .idle { didSet { NotificationCenter.default.post(name: .deskChanged, object: nil) } }
    private(set) var release: Release?
    private var timer: Timer?
    private var progress: NSKeyValueObservation?

    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpCookieStorage = nil
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c, delegate: Guard(), delegateQueue: .main)
    }()

    /// 다른 사이트로 넘기는 이동은 안 따라간다
    private final class Guard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(Site.isOurs(q.url) ? q : nil)
        }
    }

    func setUp() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { if Prefs.autoCheck { self.check(quiet: true) } }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in if Prefs.autoCheck { self.check(quiet: true) } }
        timer?.tolerance = 600
    }

    /// quiet = 저절로 보는 것(못 봐도 조용)
    func check(quiet: Bool) {
        switch phase { case .checking, .loading, .installing: return; default: break }
        if !quiet { phase = .checking }
        session.dataTask(with: Site.url("/download/version.json")) { data, resp, _ in
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let data, data.count < 100_000,
                  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let m = root["mac"] as? [String: Any],
                  let r = Self.release(m, notes: root["notes"]) else {
                if !quiet { self.phase = .failed("새 버전을 확인하지 못했어요. 잠시 뒤 다시 해 주세요.") }
                return
            }
            if Self.newer(r.version, than: App.version) {
                self.release = r
                self.phase = .available
            } else if !quiet || self.phase == .available { self.phase = .latest }
        }.resume()
    }

    static func release(_ m: [String: Any], notes: Any?) -> Release? {
        guard let v = m["version"] as? String, v.range(of: #"^\d{1,4}(\.\d{1,4}){1,3}$"#, options: .regularExpression) != nil,
              let sha = (m["sha256"] as? String)?.lowercased(), sha.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
              let size = m["size"] as? Int, size > 0, size < 60_000_000,
              let path = m["url"] as? String else { return nil }
        let url = Site.url(path)
        guard Site.isOurs(url), url.path.hasPrefix("/download/"), url.pathExtension == "zip" else { return nil }
        if let min = m["min"] as? String, newer(min, than: osVersion) { return nil } // 이 맥에서 안 도는 판은 안 알린다
        return Release(version: v, sha256: sha, url: url, size: size, notes: Clean.text(notes, 200))
    }
    private static var osVersion: String { let v = ProcessInfo.processInfo.operatingSystemVersion; return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" }

    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// 지금 자리에서 바꿔 끼울 수 있나 — 받은 그대로 다운로드 폴더에서 열면 맥이 숨은 자리에서 돌린다(그땐 새로 받게 안내)
    private var canReplace: Bool {
        let p = Bundle.main.bundleURL
        return !p.path.contains("/AppTranslocation/") && FileManager.default.isWritableFile(atPath: p.deletingLastPathComponent().path) && FileManager.default.isWritableFile(atPath: p.path)
    }

    func install() {
        guard let r = release else { return check(quiet: false) }
        guard canReplace else {
            NSWorkspace.shared.open(Site.url("/download"))
            phase = .failed("프로그램을 '응용 프로그램' 폴더로 옮긴 뒤 열면 여기서 바로 바꿀 수 있어요. 지금은 내려받기 화면을 열었어요.")
            return
        }
        phase = .loading(0)
        let t = session.downloadTask(with: r.url) { file, resp, _ in
            self.progress = nil
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let file else { self.phase = .failed("새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요."); return }
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("freetiful-desk-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let zip = work.appendingPathComponent("new.zip")
                try FileManager.default.moveItem(at: file, to: zip)
                self.phase = .installing
                DispatchQueue.global(qos: .userInitiated).async {
                    let e = self.swap(zip: zip, work: work, r: r)
                    DispatchQueue.main.async { if let e { try? FileManager.default.removeItem(at: work); self.phase = .failed(e) } }
                }
            } catch { self.phase = .failed("새 버전을 저장하지 못했어요. 디스크 자리를 확인해 주세요.") }
        }
        progress = t.progress.observe(\.fractionCompleted) { p, _ in
            let f = p.fractionCompleted
            DispatchQueue.main.async { if case .loading = self.phase { self.phase = .loading(f) } }
        }
        t.resume()
    }

    /// 확인 → 풀기 → 다시 확인 → 바꿔 끼우기 → 다시 켜기. 안 되면 까닭(한국어)
    private func swap(zip: URL, work: URL, r: Release) -> String? {
        let bad = "받은 파일이 온전하지 않아 바꾸지 않았어요. 잠시 뒤 다시 해 주세요."
        guard let data = try? Data(contentsOf: zip, options: .mappedIfSafe), data.count == r.size else { return bad }
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == r.sha256 else { return bad }
        let out = work.appendingPathComponent("out", isDirectory: true)
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path]) == 0 else { return bad }
        guard let app = (try? FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" }),
              let b = Bundle(url: app), b.bundleIdentifier == Bundle.main.bundleIdentifier,
              b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == r.version,
              Self.sealed(app) else { return bad }
        let here = Bundle.main.bundleURL
        do {
            _ = try FileManager.default.replaceItemAt(here, withItemAt: app, backupItemName: "\(App.name) 이전.app", options: [])
        } catch { return "프로그램을 바꾸지 못했어요. 내려받기 화면에서 새로 받아 주세요." }
        try? FileManager.default.removeItem(at: work)
        // 내가 다 꺼진 다음 새 판을 연다
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"", "sh", String(ProcessInfo.processInfo.processIdentifier), here.path]
        do { try p.run() } catch { return "새 버전으로 바꿨어요. 프로그램을 껐다 켜 주세요." }
        DispatchQueue.main.async { NSApp.terminate(nil) }
        return nil
    }

    /// 서명(봉인)이 온전한가 — 파일이 하나라도 바뀌었으면 거짓
    private static func sealed(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), nil) == errSecSuccess
    }

    private func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
