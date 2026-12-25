import UIKit

/// 말풍선 한 줄의 배치 — 높이를 미리 정확히 셈해 두므로 수천 개라도 스크롤이 튀지 않는다
struct ChatBubble {
    var message: ChatMessage
    var mine: Bool
    var top: CGFloat = 4
    var avatar = false
    var showsTime = false
    var tail = false
    var read = false
    var size = CGSize.zero
    /// 글을 잰 말풍선 최대 폭
    var limit: CGFloat?
    /// 답장이 달린 말 위의 원래 말
    var replyName: String?
    var replyHeight: CGFloat { replyName == nil ? 0 : 54 }
    var bottom: CGFloat { message.reactions.isEmpty ? 0 : 13 }
    var height: CGFloat { top + size.height + bottom }
}

struct ChatRow {
    enum Body {
        case day(String)
        case safety
        case bubble(ChatBubble)
        case card(ChatMessage, latest: Bool)
        case phone(senderIsPro: Bool, viewerIsSender: Bool)
        case typing
    }
    let id: String
    let body: Body
    let height: CGFloat
    /// 달라지면 그 줄을 다시 그린다
    let stamp: Int
    var isBubble: Bool { if case .bubble = body { true } else { false } }
    var bubble: ChatBubble? { if case .bubble(let b) = body { b } else { nil } }
    var message: ChatMessage? {
        switch body { case .bubble(let b): b.message; case .card(let m, _): m; default: nil }
    }
}

/// 글 목록 → 줄 목록(날짜 줄 · 묶음 · 시각 · 꼬리 · 안전결제 안내 · 전화번호 주의)
@MainActor
final class ChatRowBuilder {
    /// 글 폭(좌우 여백 뺀 안쪽)
    var width: CGFloat = 340
    var term = ""
    var currentHit: String?
    /// 시스템 카드 · 안내 카드의 높이(SwiftUI 로 재서 기억)
    var cardHeight: (ChatRow.Body, String) -> CGFloat = { _, _ in 60 }

    private var sizes: [String: (text: String, width: CGFloat, size: CGSize, phone: Bool)] = [:]
    /// 안전결제 안내를 끼우는 자리의 기준 글 — 옛 글을 이어 받아도 자리가 바뀌지 않게
    private var origin: String?

    /// 시각이 붙을 자리를 뺀 말풍선 최대 폭
    var bubbleMax: CGFloat { min(width * 0.72, width - 112, 480) }

    func rows(_ thread: ChatThread) -> [ChatRow] {
        let me = thread.me
        let list = Self.withoutTwinQuotes(thread.messages)
        var out: [ChatRow] = []
        out.reserveCapacity(list.count + 32)
        if origin == nil || !list.contains(where: { $0.key == origin }) { origin = list.first?.key }
        let start = list.firstIndex { $0.key == origin } ?? 0
        let latestQuote = list.last { $0.isQuote && $0.system.quotationId.text != nil }?.key
        let lastKey = list.last?.key

        func day(_ d: Date) -> Int { Int(((d.timeIntervalSince1970 + 32400) / 86400).rounded(.down)) }
        func minute(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 60).rounded(.down)) }

        for (i, m) in list.enumerated() {
            let before = i > 0 ? list[i - 1] : nil, after = i + 1 < list.count ? list[i + 1] : nil
            if i > 0, (i - start) % 20 == 0 { out.append(card(.safety, id: "safe-\(m.key)", 0)) }
            let newDay = before.map { day($0.at) != day(m.at) } ?? true
            if newDay { out.append(ChatRow(id: "day-\(day(m.at))", body: .day(FTDate.text(m.at, "yyyy년 M월 d일")), height: 50, stamp: 0)) }

            if m.kind == .system {
                out.append(card(.card(m, latest: m.key == latestQuote), id: m.key, m.key == latestQuote ? 1 : 0))
                continue
            }
            func same(_ o: ChatMessage?) -> Bool { o.map { $0.kind != .system && $0.senderId == m.senderId } ?? false }
            let mine = m.senderId == me
            let first = newDay || !same(before) || m.at.timeIntervalSince(before!.at) > 180
            let last = !same(after) || day(after!.at) != day(m.at) || after!.at.timeIntervalSince(m.at) > 180
            var b = ChatBubble(message: m, mine: mine)
            b.top = first && i > 0 ? 14 : 4
            b.avatar = !mine && first
            b.showsTime = !same(after) || minute(after!.at) != minute(m.at)
            b.tail = last && m.kind != .image && m.kind != .video && m.kind != .sticker
            b.read = mine && m.key == lastKey && m.phase == .sent && (thread.readUpTo.map { $0 >= m.at } ?? false)
            b.replyName = Self.asked(m, thread)
            b.limit = bubbleMax
            b.size = size(b)
            let marked = !term.isEmpty && m.kind == .text
            var h = Hasher()
            h.combine(m.id); h.combine(m.content); h.combine(b.top); h.combine(b.avatar); h.combine(b.showsTime); h.combine(b.tail); h.combine(b.read)
            h.combine(b.size.width); h.combine(b.size.height); h.combine(b.replyName); h.combine(m.reactions.map(\.emoji)); h.combine(marked ? term : ""); h.combine(marked && currentHit == m.id)
            h.combine(b.avatar ? thread.partner.image : nil)
            switch m.phase { case .sent: h.combine(0); case .sending: h.combine(1); case .failed: h.combine(2); case .uploading: h.combine(3) }
            out.append(ChatRow(id: m.key, body: .bubble(b), height: b.height, stamp: h.finalize()))

            if m.kind == .text, sizes[m.key]?.phone == true {
                out.append(card(.phone(senderIsPro: mine ? thread.isPro : !thread.isPro, viewerIsSender: mine), id: "phone-\(m.key)", thread.isPro ? 1 : 0))
            }
        }
        if thread.partnerTyping { out.append(ChatRow(id: "typing", body: .typing, height: 14 + 35, stamp: 0)) }
        return out
    }

    private static func asked(_ m: ChatMessage, _ thread: ChatThread) -> String? {
        m.reply.map { $0.senderId == thread.me ? "나" : (thread.partner.name.isEmpty ? "상대방" : thread.partner.name) }
    }

    /// 이어 받은 글을 붙이기 전에 조금씩 나눠 재 둔다 — 한꺼번에 재면 밀던 화면이 한 번 멈칫한다
    func warm(_ list: [ChatMessage], _ thread: ChatThread) async {
        await ChatMediaSize.ready(list)
        var began = CACurrentMediaTime()
        for m in list.reversed() {
            if m.kind == .system { _ = cardHeight(.card(m, latest: false), m.key) } else {
                var b = ChatBubble(message: m, mine: m.senderId == thread.me)
                b.replyName = Self.asked(m, thread)
                _ = size(b)
            }
            guard CACurrentMediaTime() - began > 0.003 else { continue }
            try? await Task.sleep(for: .milliseconds(6))
            began = CACurrentMediaTime()
        }
    }

    private func card(_ body: ChatRow.Body, id: String, _ flag: Int) -> ChatRow {
        let height = cardHeight(body, id)
        var h = Hasher()
        h.combine(height); h.combine(flag); h.combine(width)
        if case .card(let m, _) = body { h.combine(m.id); h.combine(m.content) }
        return ChatRow(id: id, body: body, height: height, stamp: h.finalize())
    }

    /// 견적서를 먼저 그린 것과 서버 것이 함께 있으면 하나만
    private static func withoutTwinQuotes(_ list: [ChatMessage]) -> [ChatMessage] {
        var seen: [String: Int] = [:], out: [ChatMessage] = []
        out.reserveCapacity(list.count)
        for m in list {
            guard m.isQuote, let id = m.system.quotationId.text else { out.append(m); continue }
            if let at = seen[id] { if out[at].isPending, !m.isPending { out[at] = m } } else { seen[id] = out.count; out.append(m) }
        }
        return out
    }

    // MARK: 말풍선 크기

    private func size(_ b: ChatBubble) -> CGSize {
        let m = b.message, limit = bubbleMax
        switch m.kind {
        case .sticker: return CGSize(width: 150, height: 150)
        case .image, .video: return ChatMediaSize.fit(m, limit: limit)
        case .voice: return CGSize(width: min(210, limit), height: 56)
        case .location: return ChatPlaceCard.size(m, limit: limit)
        case .file: return measured(b, limit) { ChatFileView.size(m, limit: limit) }
        default:
            return measured(b, limit) {
                let text = ChatTextLayout.make(m.content, mine: b.mine, width: limit - 32).size
                var w = text.width
                if let name = b.replyName {
                    w = max(w, ceil((name as NSString).size(withAttributes: [.font: UIFont.ft(11, .bold)]).width), min(limit - 32, ceil(((m.reply?.content ?? "") as NSString).size(withAttributes: [.font: UIFont.ft(12)]).width)))
                }
                return CGSize(width: max(42, w + 32), height: text.height + 20 + b.replyHeight)
            }
        }
    }
    private func measured(_ b: ChatBubble, _ limit: CGFloat, _ make: () -> CGSize) -> CGSize {
        let key = b.message.key, tag = b.message.content + "\u{1}" + (b.replyName ?? "") + "\u{1}" + b.message.fileName
        if let hit = sizes[key], hit.width == limit, hit.text == tag { return hit.size }
        let size = make()
        sizes[key] = (tag, limit, size, b.message.kind == .text && ChatText.hasPhone(b.message.content))
        return size
    }
}

/// 사진 크기 — 보낼 때 적어 둔 크기 · 기기에 있는 그림 · 한 번 본 크기(기억) 순서로 안다
@MainActor
enum ChatMediaSize {
    private static var known: [String: CGSize] = {
        var out: [String: CGSize] = [:]
        for (key, value) in FTCache.shared.read("chat.sizes")?.j.dict ?? [:] { if let w = value[0].d, let h = value[1].d { out[key] = CGSize(width: w, height: h) } }
        return out
    }()
    private static var saving = false

    private static var tried: Set<String> = []
    /// 크기를 모르는 사진은 줄을 붙이기 전에 미리 받아 둔다 — 보는 앞에서 키가 바뀌며 밀리지 않게(오래 걸리면 그냥 붙인다)
    static func ready(_ list: [ChatMessage]) async {
        let todo = list.filter { $0.kind == .image && natural($0) == nil && !tried.contains($0.content) }.suffix(12).map(\.content)
        guard !todo.isEmpty else { return }
        for src in todo {
            Task {
                if let url = FTAPI.asset(src), let got = await FTImageLoader.shared.load(url, px: 1020) { _ = learn(src, got.size) }
                tried.insert(src)
            }
        }
        let until = Date().addingTimeInterval(0.6)
        while Date() < until, !tried.isSuperset(of: todo) { try? await Task.sleep(for: .milliseconds(25)) }
    }

    static func natural(_ m: ChatMessage) -> CGSize? {
        if let w = m.meta.width.d, let h = m.meta.height.d, w > 0, h > 0 { return CGSize(width: w, height: h) }
        if let s = m.local?.image?.size, s.width > 0 { return s }
        return known[m.content]
    }
    static func learn(_ src: String, _ size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0, known[src] == nil else { return false }
        known[src] = size
        if !saving {
            saving = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                saving = false
                if known.count > 2000 { known = Dictionary(uniqueKeysWithValues: known.shuffled().prefix(1500).map { ($0.key, $0.value) }) }
                FTCache.shared.write("chat.sizes", J(known.mapValues { [Double($0.width), Double($0.height)] }))
            }
        }
        return true
    }
    static func fit(_ m: ChatMessage, limit: CGFloat) -> CGSize {
        let box = CGSize(width: min(260, limit), height: 340)
        guard let s = natural(m) else { return m.kind == .video ? CGSize(width: min(220, box.width), height: 220) : CGSize(width: min(220, box.width), height: 220) }
        let k = min(box.width / s.width, box.height / s.height)
        // 아주 길쭉한 사진은 잘라서라도 누를 만한 크기로
        return CGSize(width: max(96, (s.width * k).rounded()), height: max(72, (s.height * k).rounded()))
    }
}
