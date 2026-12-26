import Foundation
import Security

struct FTTokens: Codable, Equatable, Sendable {
    var access: String
    var refresh: String
}

/// 요청 하나가 들고 나간 출입증 — 로그인한 사람이 바뀌면(era) 그 답도, 다시 부르기도 쓰지 않는다
struct FTPass: Sendable {
    let access: String
    let era: Int
}

/// 로그인 토큰 보관함. 갱신 토큰은 **한 번 쓰면 버려진다**(서버가 옛 세션을 지움) →
/// 갱신은 앱 전체에서 여기 한 곳에서만 하고, 웹 화면(FTWebController)도 이 길을 쓴다.
actor FTTokenBox {
    static let shared = FTTokenBox()

    private var tokens: FTTokens?
    /// 로그인 · 로그아웃 · 계정 전환마다 오른다(같은 사람의 토큰 갱신은 그대로)
    private var era = 0
    private var refreshing: (key: String, task: Task<String, Error>)?

    init() { tokens = FTKeychain.read(FTTokens.self, "tokens") }

    var current: FTTokens? { tokens }
    var access: String? { tokens?.access }
    var pass: FTPass? { tokens.map { FTPass(access: $0.access, era: era) } }

    func set(_ next: FTTokens?) {
        if next != tokens { era += 1 }   // 같은 토큰을 다시 넣는 것(합쳐진 계정)은 사람이 바뀐 게 아니다
        tokens = next
        FTKeychain.write(next, "tokens")
    }

    /// 그 출입증으로 보낸 뒤 로그인한 사람이 바뀌었으면 취소로 끝낸다
    func check(_ pass: FTPass) throws { if pass.era != era { throw CancellationError() } }

    func refresh(after pass: FTPass) async throws -> String {
        try check(pass)
        return try await refresh(after: pass.access)
    }

    /// 토큰 갱신. `after` 로 쓴 토큰이 그 사이 이미 바뀌었으면 새 것을 바로 준다(동시에 401 이 여러 번 나도 갱신은 한 번)
    func refresh(after used: String?) async throws -> String {
        if let access = tokens?.access, access != used { return access }
        guard let old = tokens, !old.refresh.isEmpty else {
            await FTSession.shared.expired()
            throw FTAPI.Failure(status: 401, message: "로그인이 필요해요", body: .null)
        }
        if let refreshing, refreshing.key == old.refresh { return try await refreshing.task.value }
        let task = Task { try await self.renew(old) }
        refreshing = (old.refresh, task)
        defer { if refreshing?.key == old.refresh { refreshing = nil } }
        return try await task.value
    }

    private func renew(_ old: FTTokens) async throws -> String {
        let next: FTTokens
        do {
            // 끝난 출입증도 같이 보낸다 — 서버가 그 사람의 세션만 보고 바로 찾는다
            let j = try await FTAPI.send("POST", "/auth/refresh", body: ["refreshToken": old.refresh], timeout: 30, auth: false, bearer: old.access)
            let box = j.tokens.isObject ? j.tokens : j
            guard let access = box.accessToken.text else { throw FTAPI.Failure(status: 502, message: "잠시 후 다시 시도해 주세요", body: j) }
            next = FTTokens(access: access, refresh: box.refreshToken.text ?? old.refresh)
        } catch let error as FTAPI.Failure where [400, 401, 403].contains(error.status) {
            // 세션이 끝났다 — 로그아웃 상태로(네트워크 오류는 여기로 안 온다: 로그인 유지)
            if tokens == old { await FTSession.shared.expired() }
            throw FTAPI.Failure(status: 401, message: "로그인이 만료됐어요. 다시 로그인해 주세요", body: error.body)
        }
        // 받는 사이 로그아웃했거나 다른 계정으로 바꿨으면 지금 로그인을 덮지 않는다 — 저장해 둔 앞 계정 칸만 새것으로
        let mine = tokens == old
        if mine {
            tokens = next
            FTKeychain.write(next, "tokens")
        }
        await FTSession.shared.tokensRotated(old, to: next)
        guard mine else { throw CancellationError() }
        return next.access
    }
}

/// 키체인 — 토큰 · 저장한 계정. 기기 잠금을 한 번 푼 뒤 읽을 수 있고, 다른 기기로 옮겨지지 않는다
enum FTKeychain {
    private static let service = "freetiful.native.session"

    /// 지웠다가 다시 깐 앱 — 키체인은 앱을 지워도 남아 있다. 옛 로그인이 섞이지 않게 처음 한 번 비운다.
    /// 표시는 파일로 둔다: 재부팅하고 잠금을 풀기 전에는 UserDefaults 가 비어 보여서, 그걸로 따지면 멀쩡한 로그인을 지울 수 있다
    private static let settled: Void = {
        let files = FileManager.default
        guard !FTAPI.isMock, let dir = try? files.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return }
        let mark = dir.appendingPathComponent("ft.installed").path
        guard !files.fileExists(atPath: mark), files.createFile(atPath: mark, contents: Data(), attributes: [.protectionKey: FileProtectionType.none]) else { return }
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
    }()

    #if targetEnvironment(macCatalyst)
    // 맥 프로그램은 개발자 인증서 없이 서명해 데이터 보호 키체인을 못 쓴다(-34018) → 이 계정만 읽을 수 있는 파일(0600)
    private static func file(_ key: String) -> URL? {
        let files = FileManager.default
        guard let base = try? files.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
        let dir = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.freetiful.desk", isDirectory: true)
        try? files.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return dir.appendingPathComponent("s.\(key).json")
    }
    static func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let url = file(key) else { return }
        guard let value, let data = try? JSONEncoder().encode(value) else { try? FileManager.default.removeItem(at: url); return }
        // 처음부터 0600 으로 만든 임시 파일을 바꿔 끼운다 — 잠깐이라도 남이 읽을 수 있는 순간이 없고, 쓰다 꺼져도 앞것이 남는다
        let next = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: next.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        if rename(next.path, url.path) != 0 { try? FileManager.default.removeItem(at: next) }
    }
    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let url = file(key), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    #else
    static func write<T: Encodable>(_ value: T?, _ key: String) {
        _ = settled
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        guard let value, let data = try? JSONEncoder().encode(value) else {
            SecItemDelete(query as CFDictionary)
            return
        }
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            SecItemAdd(query.merging(attrs) { $1 } as CFDictionary, nil)
        }
    }

    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        _ = settled
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    #endif
}
