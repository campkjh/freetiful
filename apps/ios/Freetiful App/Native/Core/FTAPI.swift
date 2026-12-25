import Foundation

/// 서버 호출 — 웹 apiClient 와 같은 길(https://freetiful.com/api/v1 · Bearer · x-platform: ios · 15초).
///   let j = try await FTAPI.get("/chat/rooms", ["limit": 20])
///   try await FTAPI.post("/chat/rooms/\(id)/read")
/// 401 이면 토큰을 한 번만 갱신해 다시 부르고(동시에 여러 개여도 갱신은 하나), 그래도 안 되면 로그아웃 처리한다.
enum FTAPI {
    struct Failure: LocalizedError {
        let status: Int
        let message: String
        let body: J
        var errorDescription: String? { message }
        var isOffline: Bool { status == 0 }
    }

    /// 웹 주소 · API 주소. DEBUG 에서만 실행 인자로 가짜 서버를 쓸 수 있다(-mockAPI http://127.0.0.1:47930)
    static let webBase = "https://freetiful.com"
    static let base: String = {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "-mockAPI"), i + 1 < CommandLine.arguments.count {
            return CommandLine.arguments[i + 1] + "/api/v1"
        }
        #endif
        return webBase + "/api/v1"
    }()
    static var isMock: Bool { !base.hasPrefix(webBase) }

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 120
        c.httpMaximumConnectionsPerHost = 8
        c.waitsForConnectivity = false
        c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 40 << 20)
        return URLSession(configuration: c)
    }()

    typealias Query = [String: Any?]
    /// 'Internal server error' 같은 영어 까닭은 보여 주지 않는다(원문은 body 에 남는다)
    private static func korean(_ s: String) -> Bool { s.range(of: "[가-힣]", options: .regularExpression) != nil }

    @discardableResult
    static func get(_ path: String, _ query: Query = [:], fresh: Bool = false) async throws -> J {
        try await send("GET", path, query: query, fresh: fresh)
    }
    @discardableResult
    static func post(_ path: String, _ body: Any? = [String: Any](), query: Query = [:], timeout: TimeInterval = 15) async throws -> J {
        try await send("POST", path, query: query, body: body, timeout: timeout)
    }
    @discardableResult
    static func put(_ path: String, _ body: Any? = [String: Any](), timeout: TimeInterval = 15) async throws -> J {
        try await send("PUT", path, body: body, timeout: timeout)
    }
    @discardableResult
    static func patch(_ path: String, _ body: Any? = [String: Any](), timeout: TimeInterval = 15) async throws -> J {
        try await send("PATCH", path, body: body, timeout: timeout)
    }
    @discardableResult
    static func delete(_ path: String, _ body: Any? = nil, query: Query = [:]) async throws -> J {
        try await send("DELETE", path, query: query, body: body)
    }

    static func url(_ path: String, _ query: Query = [:]) -> URL? {
        let full: String
        if path.hasPrefix("http") { full = path }
        else if path.hasPrefix("/api/") { full = base.replacingOccurrences(of: "/api/v1", with: "") + path }
        else { full = base + (path.hasPrefix("/") ? path : "/" + path) }
        guard var parts = URLComponents(string: full) else { return nil }
        var items = parts.queryItems ?? []
        for key in query.keys.sorted() {
            guard let value = query[key] ?? nil else { continue }
            if let list = value as? [Any] { list.forEach { items.append(URLQueryItem(name: key, value: "\($0)")) } }
            else { items.append(URLQueryItem(name: key, value: "\(value)")) }
        }
        if !items.isEmpty {
            parts.queryItems = items
            // '+' 는 서버가 빈칸으로 읽는다
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        return parts.url
    }

    static func send(_ method: String, _ path: String, query: Query = [:], body: Any? = nil, fresh: Bool = false,
                     timeout: TimeInterval = 15, auth: Bool = true, bearer: String? = nil) async throws -> J {
        guard let url = url(path, query) else { throw Failure(status: 0, message: "주소가 올바르지 않아요", body: .null) }
        var req = URLRequest(url: url, cachePolicy: fresh ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("ios", forHTTPHeaderField: "x-platform")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [.fragmentsAllowed])
        }
        // bearer = 지금 로그인이 아닌 출입증을 직접 달 때(갱신 · 로그아웃한 계정의 세션 끊기)
        if let bearer { req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let result = try await run(req, auth: auth && bearer == nil)
        FTMission.sent(method, path)   // 견적 요청 · 글쓰기는 신규가입 미션 한 칸
        return result
    }

    /// 토큰을 달아 보내고, 401 이면 한 번 갱신해 다시.
    /// 기다리는 사이 로그아웃하거나 다른 계정으로 바꿨으면 취소로 끝난다 — 앞 계정의 답이 새 계정 화면 · 기억에 들어가거나 새 계정 이름으로 다시 나가지 않게
    static func run(_ request: URLRequest, auth: Bool = true) async throws -> J {
        var req = request
        let auth = auth && ours(request.url)   // 로그인 토큰은 우리 서버에만
        guard auth, let pass = await FTTokenBox.shared.pass else {
            let (data, status) = try await raw(req)
            return try finish(data, status)
        }
        req.setValue("Bearer \(pass.access)", forHTTPHeaderField: "Authorization")
        var (data, status) = try await raw(req)
        if status == 401 {
            req.setValue("Bearer \(try await FTTokenBox.shared.refresh(after: pass))", forHTTPHeaderField: "Authorization")
            (data, status) = try await raw(req)
        }
        try await FTTokenBox.shared.check(pass)
        return try finish(data, status)
    }

    private static func ours(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return host == "freetiful.com" || host.hasSuffix(".freetiful.com") || host == URL(string: base)?.host || host == URL(string: directBase)?.host
    }

    static func raw(_ req: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: req)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let code = (error as? URLError)?.code
            let text = code == .timedOut ? "응답이 늦어지고 있어요. 잠시 후 다시 시도해 주세요" : "인터넷 연결을 확인해 주세요"
            throw Failure(status: 0, message: text, body: .null)
        }
    }

    private static func finish(_ data: Data, _ status: Int) throws -> J {
        let j = J.parse(data)
        guard (200..<300).contains(status) else {
            // Nest 오류: { message: "…" } 또는 { message: ["…"] }
            let text = j.message.isArray ? j.message.strings.joined(separator: "\n") : j.message.text
            throw Failure(status: status, message: [text, j.error.text].compactMap { $0 }.first(where: Self.korean) ?? "요청을 처리하지 못했어요 (\(status))", body: j)
        }
        return j
    }

    /// 파일 올리기(multipart). 진행률이 필요하면 onProgress. 큰 파일은 웹처럼 서버로 바로(direct) — 앞단 프록시가 큰 요청을 막는다
    static let directBase = "https://affectionate-smile-production-6535.up.railway.app"
    static func upload(_ path: String, file: Data, name: String, mime: String, field: String = "file",
                       fields: [String: String] = [:], direct: Bool = false, onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> J {
        let root = direct && !isMock ? directBase + "/api/v1" : base
        guard let url = URL(string: root + path) else { throw Failure(status: 0, message: "주소가 올바르지 않아요", body: .null) }
        let boundary = "ft-\(UUID().uuidString)"
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        for (key, value) in fields {
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n")
        }
        let safe = name.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(safe)\"\r\nContent-Type: \(mime)\r\n\r\n")
        body.append(file)
        add("\r\n--\(boundary)--\r\n")

        func request(_ token: String?) -> URLRequest {
            var r = URLRequest(url: url, timeoutInterval: 180)
            r.httpMethod = "POST"
            r.setValue("ios", forHTTPHeaderField: "x-platform")
            r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            return r
        }
        func once(_ token: String?) async throws -> (Data, Int) {
            let watcher = onProgress.map(UploadWatcher.init)
            do {
                let (data, res) = try await session.upload(for: request(token), from: body, delegate: watcher)
                return (data, (res as? HTTPURLResponse)?.statusCode ?? 0)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw Failure(status: 0, message: "파일을 올리지 못했어요. 인터넷 연결을 확인해 주세요", body: .null)
            }
        }
        let pass = await FTTokenBox.shared.pass
        var (data, status) = try await once(pass?.access)
        if status == 401, let pass { (data, status) = try await once(try await FTTokenBox.shared.refresh(after: pass)) }
        if let pass { try await FTTokenBox.shared.check(pass) }
        return try finish(data, status)
    }

    /// 웹(Next)의 양식 받는 길로 보내기 — 문의 접수(/api/inquiry)처럼 formData 를 읽는 곳. 로그인 토큰은 붙이지 않는다
    @discardableResult
    static func form(_ address: String, fields: [String: String], file: (data: Data, name: String, mime: String)? = nil, timeout: TimeInterval = 40) async throws -> J {
        guard let url = url(address) else { throw Failure(status: 0, message: "주소가 올바르지 않아요", body: .null) }
        let boundary = "ft-\(UUID().uuidString)"
        var body = Data()
        for (key, value) in fields { body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n".utf8)) }
        if let file {
            let safe = file.name.filter { $0 != "\"" && !$0.isNewline }
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safe)\"\r\nContent-Type: \(file.mime)\r\n\r\n".utf8))
            body.append(file.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = "POST"
        req.setValue("ios", forHTTPHeaderField: "x-platform")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return try await run(req, auth: false)
    }

    /// 큰 파일(영상 · 음성 · 문서)을 메모리에 올리지 않고 파일에서 바로 올린다 — 본문을 임시 파일로 만들어 흘려보낸다
    static func upload(_ path: String, fileURL: URL, name: String, mime: String, field: String = "file", fields: [String: String] = [:],
                       direct: Bool = false, timeout: TimeInterval = 300, onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> J {
        let root = direct && !isMock ? directBase + "/api/v1" : base
        guard let url = URL(string: root + path) else { throw Failure(status: 0, message: "주소가 올바르지 않아요", body: .null) }
        let boundary = "ft-\(UUID().uuidString)"
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("up-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temp) }
        try await Task.detached(priority: .userInitiated) {
            FileManager.default.createFile(atPath: temp.path, contents: nil)
            let out = try FileHandle(forWritingTo: temp), input = try FileHandle(forReadingFrom: fileURL)
            defer { try? out.close(); try? input.close() }
            for (key, value) in fields { try out.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n".utf8)) }
            let safe = name.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
            try out.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(safe)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
            while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty { try out.write(contentsOf: chunk) }
            try out.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        }.value
        func once(_ token: String?) async throws -> (Data, Int) {
            var r = URLRequest(url: url, timeoutInterval: timeout)
            r.httpMethod = "POST"
            r.setValue("ios", forHTTPHeaderField: "x-platform")
            r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            do {
                let (data, res) = try await big.upload(for: r, fromFile: temp, delegate: onProgress.map(UploadWatcher.init))
                return (data, (res as? HTTPURLResponse)?.statusCode ?? 0)
            } catch let error as URLError where error.code == .cancelled { throw CancellationError()
            } catch is CancellationError { throw CancellationError()
            } catch { throw Failure(status: 0, message: "파일을 올리지 못했어요. 인터넷 연결을 확인해 주세요", body: .null) }
        }
        let pass = await FTTokenBox.shared.pass
        var (data, status) = try await once(pass?.access)
        if status == 401, let pass { (data, status) = try await once(try await FTTokenBox.shared.refresh(after: pass)) }
        if let pass { try await FTTokenBox.shared.check(pass) }
        return try finish(data, status)
    }
    /// 큰 파일 전용 — 전체 시간 제한을 넉넉히(기본 세션은 120초에 끊는다)
    private static let big: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 300
        c.timeoutIntervalForResource = 900
        return URLSession(configuration: c)
    }()

    private final class UploadWatcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        let onProgress: @Sendable (Double) -> Void
        init(_ onProgress: @escaping @Sendable (Double) -> Void) { self.onProgress = onProgress }
        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
            guard totalBytesExpectedToSend > 0 else { return }
            onProgress(Double(totalBytesSent) / Double(totalBytesExpectedToSend))
        }
    }

    /// 그림 · 파일 주소를 온전한 주소로(/uploads/… · /images/… → https://freetiful.com/…). http 소셜 사진은 https 로
    static func asset(_ src: String?) -> URL? {
        guard var text = src?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !text.hasPrefix("data:") else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        if text.hasPrefix("/") { text = webBase + text }
        if text.hasPrefix("http://"), let host = URL(string: text)?.host,
           ["kakaocdn.net", "googleusercontent.com", "pstatic.net", "phinf.naver.net", "freetiful.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            text = "https://" + text.dropFirst(7)
        }
        if let url = URL(string: text) { return url }
        return text.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
    }
}

extension Error {
    /// 사용자에게 보여 줄 문장(취소는 nil)
    var ftMessage: String? {
        if self is CancellationError { return nil }
        if let e = self as? FTAPI.Failure { return e.message }
        return "문제가 생겼어요. 잠시 후 다시 시도해 주세요"
    }
}
