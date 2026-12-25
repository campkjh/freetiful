import Foundation

/// Socket.IO v4 손님(웹소켓) — 웹 채팅과 같은 서버 · 같은 신호. 패키지 없이 URLSession 만으로.
///   let s = FTSocket(url: "https://…", namespace: "/chat") { await FTTokenBox.shared.access }
///   s.on("newMessage") { j in … }   s.connect()   s.emit("joinRoom", ["roomId": id])
/// 끊기면 0.3초부터 최대 2초(오래 안 되면 15초) 간격으로 다시 붙고, 붙을 때마다 onConnect 가 불린다(방 다시 들어가기).
@MainActor
final class FTSocket: NSObject {
    private let base: String
    private let namespace: String
    private let token: () async -> String?
    private var task: URLSessionWebSocketTask?
    private var handlers: [String: [(id: UUID, run: (J) -> Void)]] = [:]
    private var acks: [Int: (J) -> Void] = [:]
    private var nextAck = 1
    private var wanted = false
    private var tries = 0
    private var joinedAt = Date.distantPast
    private var generation = 0
    private var pingLimit: TimeInterval = 45
    private var lastSeen = Date()
    private var watchdog: Timer?
    private lazy var session = URLSession(configuration: {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        return c
    }())

    private(set) var isConnected = false { didSet { if oldValue != isConnected { onState?(isConnected) } } }
    var onConnect: (() -> Void)?
    var onState: ((Bool) -> Void)?

    init(url: String, namespace: String, token: @escaping () async -> String?) {
        base = url; self.namespace = namespace; self.token = token
        super.init()
    }

    @discardableResult
    func on(_ event: String, _ run: @escaping (J) -> Void) -> UUID {
        let id = UUID()
        handlers[event, default: []].append((id, run))
        return id
    }
    func off(_ id: UUID) { for key in handlers.keys { handlers[key]?.removeAll { $0.id == id } } }

    func connect() {
        wanted = true
        guard task == nil else { return }
        open()
    }

    func disconnect() {
        wanted = false
        close()
    }

    /// 앱이 다시 앞으로 오면 — 죽은 연결을 붙들고 있지 않게 바로 확인
    func wake() {
        guard wanted else { return }
        if task == nil || Date().timeIntervalSince(lastSeen) > 30 { close(); tries = 0; open() }
    }

    func emit(_ event: String, _ body: Any? = nil, ack: ((J) -> Void)? = nil) {
        guard isConnected else { return }
        var payload: [Any] = [event]
        if let body { payload.append(body) }
        guard let data = try? JSONSerialization.data(withJSONObject: payload), let text = String(data: data, encoding: .utf8) else { return }
        var head = "42\(namespace),"
        if let ack { head += "\(nextAck)"; acks[nextAck] = ack; nextAck += 1 }
        task?.send(.string(head + text)) { _ in }
    }

    // MARK: 연결

    private func open() {
        generation += 1
        let mine = generation
        let ws = base.replacingOccurrences(of: "https://", with: "wss://").replacingOccurrences(of: "http://", with: "ws://")
        guard let url = URL(string: ws + "/socket.io/?EIO=4&transport=websocket") else { return }
        let t = session.webSocketTask(with: url)
        t.maximumMessageSize = 4 << 20
        task = t
        lastSeen = Date()
        t.resume()
        listen(t, mine)
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.generation == mine else { return }
                if Date().timeIntervalSince(self.lastSeen) > self.pingLimit { self.lost(mine) }
            }
        }
    }

    private func close() {
        generation += 1
        watchdog?.invalidate()
        watchdog = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        isConnected = false
        acks = [:]
    }

    private func lost(_ mine: Int) {
        guard mine == generation else { return }
        close()
        guard wanted else { return }
        let wait = tries < 6 ? min(2, 0.3 * pow(1.7, Double(tries))) : 15
        tries += 1
        let after = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.wanted, self.generation == after, self.task == nil else { return }
            self.open()
        }
    }

    private func listen(_ t: URLSessionWebSocketTask, _ mine: Int) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.generation == mine else { return }
                switch result {
                case .failure: self.lost(mine)
                case .success(let message):
                    self.lastSeen = Date()
                    if case .string(let text) = message { await self.handle(text, t, mine) }
                    if self.generation == mine { self.listen(t, mine) }
                }
            }
        }
    }

    private func handle(_ text: String, _ t: URLSessionWebSocketTask, _ mine: Int) async {
        guard let type = text.first else { return }
        switch type {
        case "0":   // 열림 → 이름 공간에 들어가기(토큰 실어서)
            let open = J.parse(String(text.dropFirst()))
            let interval: Double = open.pingInterval.d ?? 25000
            let timeout: Double = open.pingTimeout.d ?? 20000
            pingLimit = (interval + timeout) / 1000 + 5
            let access = await token() ?? ""
            guard generation == mine else { return }
            let auth = (try? JSONSerialization.data(withJSONObject: ["token": access])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            t.send(.string("40\(namespace),\(auth)")) { _ in }
        case "2": t.send(.string("3")) { _ in }   // 핑 → 퐁
        case "1": lost(mine)
        case "4": packet(String(text.dropFirst()), mine)
        default: break
        }
    }

    private func packet(_ raw: String, _ mine: Int) {
        guard let kind = raw.first else { return }
        var rest = Substring(raw.dropFirst())
        if rest.hasPrefix("/") {
            guard let comma = rest.firstIndex(of: ",") else { if kind == "0" { joined() }; return }
            guard rest[..<comma] == Substring(namespace) else { return }
            rest = rest[rest.index(after: comma)...]
        }
        switch kind {
        case "0": joined()
        case "1":
            // 들어가자마자 쫓겨남 = 서버가 토큰을 안 받은 것 → 새로 받아 다시. 오래 붙어 있다 끊긴 것은 그냥 다시 붙는다
            if Date().timeIntervalSince(joinedAt) < 5 { renew(mine) } else { lost(mine) }
        case "4":   // 못 들어감(토큰 만료 등) → 토큰을 새로 받아 다시
            renew(mine)
        case "2":
            rest = rest.drop { $0.isNumber }
            let j = J.parse(String(rest))
            let name = j[0].str
            let body = j[1]
            for handler in handlers[name] ?? [] { handler.run(body) }
        case "3":
            let id = Int(rest.prefix { $0.isNumber }) ?? 0
            let j = J.parse(String(rest.drop { $0.isNumber }))
            acks.removeValue(forKey: id)?(j[0])
        default: break
        }
    }

    private func renew(_ mine: Int) {
        let used = tries
        Task {
            if used < 4 { _ = try? await FTTokenBox.shared.refresh(after: await FTTokenBox.shared.access) }
            self.lost(mine)
        }
    }

    private func joined() {
        joinedAt = Date()
        // 5초 넘게 붙어 있어야 '붙었다'로 친다 — 붙자마자 끊기기를 되풀이할 때 쉬는 시간이 늘어나게
        let mine = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in if self?.generation == mine { self?.tries = 0 } }
        isConnected = true
        onConnect?()
    }
}
