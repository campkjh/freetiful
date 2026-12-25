import Foundation
import Security

struct FTTokens: Codable, Equatable, Sendable {
    var access: String
    var refresh: String
}

/// 로그인 토큰 보관함. 갱신 토큰은 **한 번 쓰면 버려진다**(서버가 옛 세션을 지움) →
/// 갱신은 앱 전체에서 여기 한 곳에서만 하고, 웹 화면(FTWebController)도 이 길을 쓴다.
actor FTTokenBox {
    static let shared = FTTokenBox()

    private var tokens: FTTokens?
    private var refreshing: Task<String, Error>?

    init() { tokens = FTKeychain.read(FTTokens.self, "tokens") }

    var current: FTTokens? { tokens }
    var access: String? { tokens?.access }

    func set(_ next: FTTokens?) {
        tokens = next
        FTKeychain.write(next, "tokens")
    }

    /// 토큰 갱신. `after` 로 쓴 토큰이 그 사이 이미 바뀌었으면 새 것을 바로 준다(동시에 401 이 여러 번 나도 갱신은 한 번)
    func refresh(after used: String?) async throws -> String {
        if let access = tokens?.access, access != used { return access }
        if let refreshing { return try await refreshing.value }
        guard let refresh = tokens?.refresh, !refresh.isEmpty else {
            await FTSession.shared.expired()
            throw FTAPI.Failure(status: 401, message: "로그인이 필요해요", body: .null)
        }
        let task = Task<String, Error> {
            let j = try await FTAPI.send("POST", "/auth/refresh", body: ["refreshToken": refresh], auth: false)
            let box = j.tokens.isObject ? j.tokens : j
            guard let access = box.accessToken.text else {
                throw FTAPI.Failure(status: 401, message: "로그인이 필요해요", body: j)
            }
            return self.accept(access: access, refresh: box.refreshToken.text ?? refresh)
        }
        refreshing = task
        defer { refreshing = nil }
        do {
            let access = try await task.value
            await FTSession.shared.tokensRotated()
            return access
        } catch let error as FTAPI.Failure where error.status == 401 || error.status == 400 || error.status == 403 {
            // 세션이 끝났다 — 로그아웃 상태로(네트워크 오류는 여기로 안 온다: 로그인 유지)
            if tokens?.refresh == refresh { await FTSession.shared.expired() }
            throw FTAPI.Failure(status: 401, message: "로그인이 만료됐어요. 다시 로그인해 주세요", body: error.body)
        }
    }

    private func accept(access: String, refresh: String) -> String {
        set(FTTokens(access: access, refresh: refresh))
        return access
    }
}

/// 키체인 — 토큰 · 저장한 계정. 기기 잠금을 한 번 푼 뒤 읽을 수 있고, 다른 기기로 옮겨지지 않는다
enum FTKeychain {
    private static let service = "freetiful.native.session"

    static func write<T: Encodable>(_ value: T?, _ key: String) {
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
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
