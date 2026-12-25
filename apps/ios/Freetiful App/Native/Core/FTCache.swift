import Foundation
import Observation
import SwiftUI

/// 응답 기억(메모리 + 디스크) — 다시 열면 지난번 내용이 바로 보이고 뒤에서 새로 받는다(웹 clientCache 와 같은 결).
/// 사람마다 다른 값은 `user: true` 로 — 로그아웃 · 계정 전환 때 지워진다.
final class FTCache: @unchecked Sendable {
    static let shared = FTCache()
    private let lock = NSLock()
    private var memory: [String: (j: J, at: Date)] = [:]
    private let dir: URL
    private let io = DispatchQueue(label: "ft.cache", qos: .utility)

    private init() {
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ft-json", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func file(_ key: String) -> URL {
        let safe = key.map { $0.isLetter && $0.isASCII || $0.isNumber || "-_.".contains($0) ? String($0) : String(format: "%%%02X", $0.unicodeScalars.first!.value) }.joined()
        return dir.appendingPathComponent(String(safe.suffix(180)) + ".json")
    }
    private func full(_ key: String, _ user: Bool) -> String { (user ? "u." : "p.") + key }

    func read(_ key: String, user: Bool = false, maxAge: TimeInterval = 86400 * 14) -> (j: J, age: TimeInterval)? {
        let k = full(key, user)
        lock.lock(); let hit = memory[k]; lock.unlock()
        if let hit { return (hit.j, Date().timeIntervalSince(hit.at)) }
        let url = file(k)
        guard let at = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              Date().timeIntervalSince(at) < maxAge, let data = try? Data(contentsOf: url) else { return nil }
        let j = J.parse(data)
        lock.lock(); memory[k] = (j, at); lock.unlock()
        return (j, Date().timeIntervalSince(at))
    }

    func write(_ key: String, _ j: J, user: Bool = false) {
        let k = full(key, user)
        lock.lock(); memory[k] = (j, Date()); lock.unlock()
        let url = file(k)
        io.async { if let data = j.jsonData { try? data.write(to: url, options: .atomic) } }
    }

    func remove(_ key: String, user: Bool = false) {
        let k = full(key, user)
        lock.lock(); memory[k] = nil; lock.unlock()
        try? FileManager.default.removeItem(at: file(k))
    }

    func clearUser() {
        lock.lock(); memory = memory.filter { !$0.key.hasPrefix("u.") }; lock.unlock()
        for url in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where url.lastPathComponent.hasPrefix("u.") {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// 화면 하나가 보여 줄 값 — 기억해 둔 것 먼저 → 새로 받기 → 실패하면 있던 것 유지.
///   @State private var pros = FTResource<[ProItem]>("pros.list") { try await FTAPI.get("/discovery/pros", ["limit": 50]) } map: { $0.rows.map(ProItem.init) }
///   .task { await pros.load() }   .refreshable { await pros.load(force: true) }
@MainActor
@Observable
final class FTResource<Value> {
    private(set) var value: Value?
    private(set) var isLoading = false
    private(set) var error: String?
    /// 첫 값도 없고 실패도 아직 아닌 때 = 뼈대를 보여 준다
    var showsSkeleton: Bool { value == nil && error == nil }

    @ObservationIgnored private let key: String?
    @ObservationIgnored private let user: Bool
    @ObservationIgnored private let fetch: () async throws -> J
    @ObservationIgnored private let map: (J) -> Value
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var running: Task<Void, Never>?

    /// key = 기억해 둘 이름(nil 이면 기억 안 함) · user = 로그인한 사람 것인가
    init(_ key: String? = nil, user: Bool = false, fetch: @escaping () async throws -> J, map: @escaping (J) -> Value) {
        self.key = key; self.user = user; self.fetch = fetch; self.map = map
        if let key, let hit = FTCache.shared.read(key, user: user) { value = map(hit.j) }
    }

    /// 새로 받은 지 `fresh` 초가 안 지났으면 건너뛴다
    func load(force: Bool = false, fresh: TimeInterval = 20) async {
        if !force, value != nil, let loadedAt, Date().timeIntervalSince(loadedAt) < fresh { return }
        if let running { await running.value; return }
        let owner = FTSession.shared.user?.id
        let task = Task { @MainActor in
            isLoading = true
            defer { isLoading = false; running = nil }
            do {
                let j = try await fetch()
                if user, owner != FTSession.shared.user?.id { return }   // 그 사이 계정이 바뀌었다 — 앞사람 것을 적어 두지 않는다
                if let key { FTCache.shared.write(key, j, user: user) }
                value = map(j)
                error = nil
                loadedAt = Date()
            } catch {
                if let text = error.ftMessage { self.error = text }
            }
        }
        running = task
        await task.value
    }

    /// 화면에서 먼저 바꾸기(좋아요 · 읽음 등). 서버 응답이 오면 load 로 맞춘다
    func mutate(_ change: (inout Value) -> Void) {
        guard var v = value else { return }
        change(&v)
        value = v
    }
    func set(_ next: Value) { value = next; error = nil }
}

/// 작은 저장(웹 localStorage 같은 것) — 기기에만
enum FTStore {
    private static let d = UserDefaults.standard
    static func string(_ key: String) -> String? { d.string(forKey: "ft." + key) }
    static func bool(_ key: String) -> Bool { d.bool(forKey: "ft." + key) }
    static func double(_ key: String) -> Double { d.double(forKey: "ft." + key) }
    static func list(_ key: String) -> [String] { d.stringArray(forKey: "ft." + key) ?? [] }
    static func set(_ key: String, _ value: Any?) { d.set(value, forKey: "ft." + key) }
}
