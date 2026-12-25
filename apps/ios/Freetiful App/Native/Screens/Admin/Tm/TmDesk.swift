import SwiftUI

/// 보냈지만 아직 답을 기다리는(또는 못 보낸) 말
struct TmWait: Identifiable, Equatable {
    enum State { case sending, failed, unsure }
    let id: Int
    let room: Int
    let text: String
    var state = State.sending
    /// 보낼 때 이미 있던 말 — 새로 온 같은 글이면 도착한 것
    let had: Set<String>
}

/// 상담 책상 — 쓰던 말은 상담마다 따로 남고(엉뚱한 고객에게 가지 않게), 보내기는 한 줄로 차례대로.
/// 방을 나갔다 와도 못 보낸 말이 그 자리에 있게 화면이 아니라 여기에 둔다
@MainActor @Observable
final class TmDesk {
    static let shared = TmDesk()
    var drafts: [Int: String] = [:]
    private(set) var waits: [TmWait] = []
    @ObservationIgnored private var line: Task<Void, Never>?
    @ObservationIgnored private var n = 0

    func clear() { drafts = [:]; waits = [] }

    func send(_ room: J, _ feed: TmFeed) {
        let to = room.id.int, text = (drafts[to] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard to > 0, !text.isEmpty, !room.closed.isObject else { return }
        n += 1
        let key = n, token = TmStore.shared.token, before = line
        waits.append(TmWait(id: key, room: to, text: text, had: Set(room.msgs.arr.map(\.id.str))))
        drafts[to] = ""
        line = Task {
            await before?.value
            // 기다리는 사이 계정이 바뀌었으면 보내지 않는다
            guard token == TmStore.shared.token else { return }
            var bad: TmWait.State?
            let done = await feed.act(["action": "reply", "room": to, "text": text]) { error in
                let code = TmStore.code(error)
                bad = code.isEmpty || code == "unsure" ? .unsure : .failed
            }
            if done == nil { set(key, bad ?? .unsure) } else { drop(key) }
        }
    }
    private func set(_ key: Int, _ state: TmWait.State) {
        guard let i = waits.firstIndex(where: { $0.id == key }) else { return }
        withAnimation(.ftSpring) { waits[i].state = state }
    }
    func drop(_ key: Int) { waits.removeAll { $0.id == key } }
    /// 못 보낸 말을 입력창으로
    func back(_ w: TmWait) {
        let now = drafts[w.room] ?? ""
        drafts[w.room] = now.isEmpty ? w.text : now + "\n" + w.text
        drop(w.id)
    }

    /// 이 방에 아직 안 보이는 말 — 대화에 같은 글이 새로 와 있으면 도착한 것
    func pending(_ room: J) -> [TmWait] {
        let id = room.id.int
        guard waits.contains(where: { $0.room == id }) else { return [] }
        let msgs = room.msgs.arr
        var used = Set<String>()
        return waits.filter { w in
            guard w.room == id else { return false }
            guard let hit = msgs.first(where: { $0.from.str == "staff" && $0["text"].str == w.text && !w.had.contains($0.id.str) && !used.contains($0.id.str) }) else { return true }
            used.insert(hit.id.str)
            return false
        }
    }
}
