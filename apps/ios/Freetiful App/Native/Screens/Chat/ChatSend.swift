import SwiftUI
import UIKit

/// 보내기 — 먼저 그리고 뒤에서 보낸다. 실패해도 말풍선은 남아 다시 보낼 수 있다
extension ChatThread {
    static func newKey() -> String { "cm-\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(8).lowercased())" }
    static let mediaLimit = 100 << 20
    static let fileLimit = 30 << 20

    // MARK: 글

    /// restore = 서버가 막은 글을 입력칸에 되돌리는 길
    func send(text: String, reply: ChatMessage.Reply? = nil, restore: @escaping (String) -> Void) {
        let key = Self.newKey()
        add(ChatMessage(key: key, senderId: me, kind: .text, content: text, meta: ["clientMessageId": key], reply: reply))
        suggestionUsed = true
        remember(key, type: "text")
        Task { await push(key, restore: restore) }
    }

    /// 이모티콘은 사진 주소 그대로 보낸다
    func sendSticker(_ path: String) {
        let key = Self.newKey()
        add(ChatMessage(key: key, senderId: me, kind: .sticker, content: path, meta: ["clientMessageId": key]))
        remember(key, type: "image")
        Task { await push(key) }
    }

    /// 다시 보내기
    func retry(_ key: String) {
        guard let m = message(key), m.phase == .failed else { return }
        if needsUpload(m) {
            update(key) { $0.phase = .uploading(0) }
            Task { await upload(key) }
        } else {
            update(key) { $0.phase = .sending }
            Task { await push(key) }
        }
    }

    private func needsUpload(_ m: ChatMessage) -> Bool { m.local != nil && m.content.isEmpty }

    /// 목록 미리보기도 함께
    private func remember(_ key: String, type: String) {
        guard let m = message(key) else { return }
        let content = m.kind == .file ? "파일: \(m.fileName)" : m.content
        // 파일은 이름을 보여 주려고 글로 넣는다
        ChatStore.shared.sent(roomId, .init(id: key, senderId: me, type: m.kind == .file ? "text" : type, content: content, at: m.at), system: m.kind == .system)
    }

    private func push(_ key: String, restore: ((String) -> Void)? = nil) async {
        guard let m = message(key) else { return }
        do {
            let saved = try await deliver(m)
            place(saved, mine: true)
            ChatStore.shared.refreshSoon()
        } catch {
            guard m.senderId == me else { return }
            if let info = ChatGuard.read(error) {
                removed(key)
                restore?(m.content)
                ChatGuard.show(info)
                ChatStore.shared.refreshSoon()
                return
            }
            update(key) { $0.phase = .failed }
            FTHaptic.error()
            if m.kind == .sticker { FTToast.show("이모티콘 전송 실패", error: true) }
        }
    }

    /// 소켓으로 먼저(1.2초), 안 되면 REST. 같은 clientMessageId 라 두 번 가도 서버가 하나로 본다.
    /// 기다리는 사이 계정을 바꿨으면 그만둔다 — 앞 사람의 글이 새 사람 이름으로 나가지 않게
    func deliver(_ m: ChatMessage) async throws -> ChatMessage {
        guard m.senderId == me else { throw CancellationError() }
        let type = m.json["type"] as? String ?? "text"
        var body: [String: Any] = ["type": type, "content": m.content, "metadata": m.meta.raw ?? [String: Any]()]
        if let reply = m.reply?.id, UUID(uuidString: reply) != nil || FTAPI.isMock { body["replyToId"] = reply }
        if let socket = ChatStore.shared.socket, socket.isConnected {
            var out = body
            out["roomId"] = roomId
            if let ack = await socket.ask("sendMessage", out, within: 1.2) {
                if ack.ok.bool, let saved = ChatMessage(ack.message) { return saved }
                if let info = ChatGuard.read(ack) { throw info }
            }
            // 답이 늦었어도 방송이 먼저 와 있으면 그것
            if let hit = message(m.key), hit.id != m.key { return hit }
            guard m.senderId == me else { throw CancellationError() }
        }
        let j = try await FTAPI.post("/chat/rooms/\(roomId)/messages", body)
        guard let saved = ChatMessage(j) else { throw FTAPI.Failure(status: 500, message: "메시지 전송에 실패했습니다", body: j) }
        return saved
    }

    // MARK: 사진 · 영상 · 파일 · 음성

    func send(media list: [FTPicked]) {
        guard !isPending else { FTToast.show("채팅방을 준비 중입니다. 잠시 후 다시 시도해주세요", error: true); return }
        for item in list {
            let bytes = item.isVideo ? item.bytes : item.data.count
            guard bytes <= Self.mediaLimit else {
                FTToast.show("\(item.isVideo ? "동영상" : "이미지")은 100MB 이하만 전송할 수 있습니다", error: true)
                continue
            }
            let key = Self.newKey(), size = item.image.size
            var meta: [String: Any] = ["clientMessageId": key]
            if size.width > 0, size.height > 0 { meta["width"] = Int(size.width); meta["height"] = Int(size.height) }
            if item.isVideo, item.seconds > 0 { meta["duration"] = item.seconds.rounded() }
            let local = ChatMessage.Local(image: item.image, data: item.isVideo ? nil : item.data, file: item.fileURL, name: item.name, mime: item.mime, bytes: bytes)
            enqueue(ChatMessage(key: key, senderId: me, kind: item.isVideo ? .video : .image, content: "", meta: meta, phase: .uploading(0), local: local), type: item.isVideo ? "video" : "image")
        }
    }

    func send(file url: URL, name: String, mime: String, bytes: Int) {
        guard bytes <= Self.fileLimit else { FTToast.show("파일은 30MB 이하만 전송할 수 있습니다", error: true); return }
        let key = Self.newKey()
        let meta: [String: Any] = ["clientMessageId": key, "fileName": name, "fileSize": bytes, "mimeType": mime]
        enqueue(ChatMessage(key: key, senderId: me, kind: .file, content: "", meta: meta, phase: .uploading(0),
                            local: .init(file: url, name: name, mime: mime, bytes: bytes)), type: "file")
    }

    func send(voice url: URL, seconds: Int) {
        guard !isPending else { FTToast.show("대화방이 아직 준비되지 않았어요. 잠시 후 다시 녹음해 주세요.", error: true); return }
        let key = Self.newKey()
        enqueue(ChatMessage(key: key, senderId: me, kind: .voice, content: "", meta: ["clientMessageId": key, "duration": seconds], phase: .uploading(0),
                            local: .init(file: url, name: "voice.m4a", mime: "audio/mp4", bytes: 0)), type: "voice")
    }

    private func enqueue(_ m: ChatMessage, type: String) {
        add(m)
        remember(m.key, type: type)
        Task { await upload(m.key) }
    }

    /// 올리기는 함께, 글로 남기는 것은 고른 순서대로
    private func upload(_ key: String) async {
        let before = lastPost
        let task = Task { await self.uploadNow(key, after: before) }
        lastPost = task
        await task.value
    }

    private func uploadNow(_ key: String, after before: Task<Void, Never>?) async {
        guard let m = message(key), let local = m.local else { await before?.value; return }
        let hold = UIApplication.shared.beginBackgroundTask(withName: "chat-upload")
        defer { UIApplication.shared.endBackgroundTask(hold) }
        let label: String = switch m.kind { case .video: "동영상"; case .file: "파일"; case .voice: "음성"; default: "이미지" }
        do {
            let url = try await store(m, local) { [weak self] p in
                Task { @MainActor in self?.update(key) { if case .uploading(let was) = $0.phase, p > was { $0.phase = .uploading(min(p, 0.99)) } } }
            }
            await before?.value
            guard m.senderId == me else { return }
            update(key) { $0.content = url }
            guard let ready = message(key) else { return }
            place(try await deliver(ready), mine: true)
            ChatStore.shared.refreshSoon()
            if m.kind == .file { FTToast.show("\(local.name) 전송 완료") }
        } catch {
            await before?.value
            guard m.senderId == me, message(key) != nil else { return }
            if ChatGuard.show(error) { removed(key); return }
            update(key) { $0.phase = .failed }
            guard let why = error.ftMessage else { return }
            FTToast.show(m.kind == .voice ? "음성 전송 실패\(why.isEmpty ? "" : " (\(why.prefix(60)))")" : "\(label) 전송 실패: \(why)", error: true)
        }
    }

    private func store(_ m: ChatMessage, _ local: ChatMessage.Local, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        let type = m.json["type"] as? String ?? "file"
        let path = "/chat/rooms/\(roomId)/media"
        func read(_ j: J) throws -> String {
            guard let url = j.url.text ?? j.audioUrl.text ?? j.imageUrl.text else { throw FTAPI.Failure(status: 500, message: "업로드 주소를 받지 못했어요", body: j) }
            return url
        }
        if let file = local.file {
            // 큰 영상은 웹 서버를 거치면 크기 제한에 걸려 바로 올린다
            do { return try read(await FTAPI.upload(path, fileURL: file, name: local.name, mime: local.mime, fields: ["type": type], direct: m.kind == .video, onProgress: progress)) } catch {
                guard m.kind == .voice, (error as? FTAPI.Failure)?.status ?? 0 >= 400 else { throw error }
                return try read(await FTAPI.upload("/chat/rooms/\(roomId)/images", fileURL: file, name: local.name, mime: local.mime))
            }
        }
        return try read(await FTAPI.upload(path, file: local.data ?? Data(), name: local.name, mime: local.mime, fields: ["type": type], onProgress: progress))
    }

    /// 보내지 못한 것 지우기
    func discard(_ key: String) {
        removed(key)
        ChatStore.shared.refreshSoon()
    }

    // MARK: 장소 · 견적 카드

    /// 장소는 시트가 '보내는 중'을 보여 준다 — 성공한 뒤 그린다
    func sendPlace(name: String, address: String, lat: Double?, lng: Double?) async throws {
        let key = Self.newKey()
        var meta: [String: Any] = ["clientMessageId": key]
        if let lat, let lng { meta["latitude"] = lat; meta["longitude"] = lng }
        if !name.isEmpty { meta["placeName"] = String(name.prefix(100)) }
        if !address.isEmpty { meta["address"] = String(address.prefix(200)) }
        let text = !name.isEmpty ? name : !address.isEmpty ? address : "내 위치를 공유했습니다"
        let saved = try await deliver(ChatMessage(key: key, senderId: me, kind: .location, content: text, meta: meta))
        place(saved, mine: true)
        remember(saved.key, type: "location")
        ChatStore.shared.refreshSoon()
    }

    /// 시스템 카드(견적서) — 먼저 그리고 뒤에서 보낸다
    func sendSystem(_ text: String, _ system: [String: Any]) {
        let key = Self.newKey()
        add(ChatMessage(key: key, senderId: me, kind: .system, content: text, meta: ["clientMessageId": key, "system": system]))
        remember(key, type: "system")
        Task {
            await push(key)
            await loadInfo()
        }
    }

    // MARK: 고치기 · 지우기 · 공감

    func edit(_ id: String, to text: String) async throws {
        guard let old = message(id)?.content, old != text else { return }
        let user = me
        edited(id, text)
        do {
            _ = try await FTAPI.put("/chat/messages/\(id)", ["content": text])
            ChatStore.shared.socket?.emit("editMessage", ["messageId": id, "roomId": roomId, "content": text])   // 상대 화면에도
            ChatStore.shared.refreshSoon()
        } catch {
            if user == me { edited(id, old) }
            throw error
        }
    }

    func delete(_ id: String) {
        guard let m = message(id) else { return }
        let user = me
        removed(id)
        Task {
            do {
                _ = try await FTAPI.delete("/chat/messages/\(id)")
                ChatStore.shared.socket?.emit("deleteMessage", ["messageId": id, "roomId": roomId])
                ChatStore.shared.refreshSoon()
            } catch {
                guard user == me else { return }
                place(m, mine: true)
                if let text = error.ftMessage { FTToast.show(text, error: true) }
            }
        }
    }

    /// 공감은 한 사람이 하나 — 다른 것을 고르면 앞의 것을 거둔다(서버는 이모지마다 켜고 끈다)
    func react(_ id: String, _ emoji: String) {
        guard let m = message(id), !m.isPending else { return }
        let mine = m.reactions.filter { $0.userId == me }.map(\.emoji)
        for old in mine where old != emoji { reacted(id, by: me, old, added: false); toggle(id, old) }
        reacted(id, by: me, emoji, added: !mine.contains(emoji))
        toggle(id, emoji)
    }
    private func toggle(_ id: String, _ emoji: String) {
        if let socket = ChatStore.shared.socket, socket.isConnected {
            socket.emit("addReaction", ["messageId": id, "roomId": roomId, "emoji": emoji])
        } else {
            Task { _ = try? await FTAPI.post("/chat/messages/\(id)/reactions", ["emoji": emoji]) }
        }
    }
}

extension FTSocket {
    /// 답을 기다리는 보내기 — 시간 안에 안 오면 nil
    func ask(_ event: String, _ body: Any, within limit: TimeInterval) async -> J? {
        await withCheckedContinuation { done in
            var answered = false
            let finish = { (j: J?) in
                guard !answered else { return }
                answered = true
                done.resume(returning: j)
            }
            emit(event, body) { finish($0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + limit) { finish(nil) }
        }
    }
}
