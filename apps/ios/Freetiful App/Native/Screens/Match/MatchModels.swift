import Foundation
import SwiftUI

/// 사회자 한 명에게 보낸 문의의 진행 상태
enum MatchStatus: String, CaseIterable, Identifiable {
    case pending = "요청중", approved = "요청승인", done = "거래완료", declined = "거절"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .pending: "co-Pending"
        case .approved: "co-Replied"
        case .done: "co-Done"
        case .declined: "co-Declined"
        }
    }
    var fg: Color {
        switch self {
        case .pending: .ftSub
        case .approved: .ftBlue
        case .done: Color(ft: 0x03A94D)
        case .declined: .ftRed
        }
    }
    var bg: Color {
        switch self {
        case .pending: .ftFill
        case .approved: .ftBlueSoft
        case .done: Color(ft: 0xE6F7EE)
        case .declined: Color(ft: 0xFFEEEF)
        }
    }
}

/// 문의한 사회자 한 줄
struct MatchCard: Identifiable, Equatable {
    let id: String
    let requestId: String
    var roomId: String?
    let name: String
    let image: String?
    let proId: String?
    /// 있을 때만 이 사회자에게 보낸 요청을 취소할 수 있다
    let deliveryId: String?
    let status: MatchStatus
    /// 사회자가 새요청 목록에서 이 요청을 봤는가
    let viewed: Bool
    let reason: String?
}

/// 고객이 보낸 요청(행사) 하나 + 받은 사회자들
struct MatchRequest: Identifiable, Equatable {
    let id: String
    /// 행사 일시(제목)
    let title: String
    let place: String
    let created: String
    let createdAt: Date?
    let tags: [String]
    var cards: [MatchCard]

    /// 취소한 요청은 nil(대화하던 방은 채팅 탭에 그대로 남는다)
    init?(_ j: J) {
        guard j.status.s != "cancelled", let id = j.id.text else { return nil }
        self.id = id
        let day = MatchDate.day(j.eventDate.text), time = MatchDate.clock(j.eventTime.text)
        title = day.map { d in time.map { "\(d) \($0)" } ?? d } ?? "행사일 미정"
        place = j.eventLocation.text ?? "장소 미정"
        createdAt = j.createdAt.date
        created = createdAt.map { FTDate.text($0, "M월 d일 (E)") } ?? "일자 미정"
        tags = Self.tags(j.rawUserInput)

        let rooms = j.chatRooms.arr
        let sent = j.deliveries.arr.filter { $0.status.s != "cancelled" }
        cards = sent.map { d in
            let room = rooms.first { $0.proProfileId.s == d.proProfileId.s }
            let pro = d.proProfile.exists ? d.proProfile : room?.proProfile ?? .null
            let status: MatchStatus = Self.paid(room) ? .done : d.status.s == "replied" ? .approved : d.status.s == "declined" ? .declined : .pending
            return MatchCard(id: d.id.str, requestId: id, roomId: room?.id.text, name: pro.user.name.text ?? "사회자",
                             image: pro.images[0].imageUrl.text ?? pro.user.profileImageUrl.text, proId: d.proProfileId.text ?? pro.id.text,
                             deliveryId: d.id.text, status: status, viewed: d.viewedAt.exists, reason: status == .declined ? d.declineReason.text : nil)
        }
        if cards.isEmpty {
            // 전달 기록이 없는 옛 요청 — 방 하나로 한 줄
            let room = rooms.first, pro = room?.proProfile ?? .null
            cards = [MatchCard(id: id, requestId: id, roomId: room?.id.text, name: pro.user.name.text ?? "사회자",
                               image: pro.images[0].imageUrl.text ?? pro.user.profileImageUrl.text, proId: room?.proProfileId.text ?? pro.id.text,
                               deliveryId: nil, status: Self.paid(room) ? .done : room?.id.text != nil ? .approved : .pending, viewed: false, reason: nil)]
        }
    }

    private static func paid(_ room: J?) -> Bool {
        guard let quote = room?.quotations[0] else { return false }
        return quote.payment.status.s == "completed" || quote.status.s == "paid"
    }

    /// 고객이 고른 조건 → 칩(진행 부 · 분위기 · 선호 성별 · 권역 · 시간 협의)
    private static func tags(_ raw: J) -> [String] {
        var out: [String] = []
        func add(_ value: String?) {
            guard let text = value?.trimmingCharacters(in: .whitespaces), !text.isEmpty, !out.contains(text) else { return }
            out.append(text)
        }
        for part in [raw.eventPart.text, raw.part.text].compactMap({ $0 }).joined(separator: ", ").split(separator: ",") {
            add(part.trimmingCharacters(in: .whitespaces).replacing(/^(\d부)\s*(예식)$/) { "\($0.output.1) \($0.output.2)" })
        }
        add(raw.mood.text)
        if raw.genderPref.s == "female" { add("여성 사회자 선호") } else if raw.genderPref.s == "male" { add("남성 사회자 선호") }
        add(raw.region.text)
        if raw.timeStart.text?.trimmingCharacters(in: .whitespaces) == "협의" { add("시간 협의") }
        return out
    }

    /// 일주일이 지나도록 답이 없는 '요청중'은 내린다(결과가 난 것은 기간과 상관없이 남긴다)
    var fresh: MatchRequest? {
        guard let createdAt, Date().timeIntervalSince(createdAt) >= 7 * 86400 else { return self }
        return keeping { $0.status != .pending }
    }
    func keeping(_ test: (MatchCard) -> Bool) -> MatchRequest? {
        var next = self
        next.cards = cards.filter(test)
        return next.cards.isEmpty ? nil : next
    }

    // MARK: 진행 칸(카드 덱 + 굴러 바뀌는 문구)

    struct Hero: Equatable {
        var deck: [MatchDeck.Card] = []
        let lines: [String]
        let sub: String
        var allDeclined = false
    }
    /// 문구는 실제 상태로만: 수락 · 아직 답 전 · 그중 요청을 본 사람. 결제까지 끝난 행사는 없다
    var hero: Hero? {
        guard !cards.contains(where: { $0.status == .done }) else { return nil }
        let active = cards.filter { $0.status != .declined }
        guard !active.isEmpty else {
            return Hero(lines: ["아쉽게도 이번엔 모두 일정이 어려워요"], sub: "퀵매칭으로 조건에 맞는 사회자를 바로 다시 찾아 드려요", allDeclined: true)
        }
        let waiting = active.filter { $0.status == .pending }, replied = active.filter { $0.status == .approved }, seen = waiting.filter(\.viewed)
        var lines: [String] = []
        if let first = replied.first {
            lines.append("\(first.name) 사회자가 요청을 수락했어요")
            if replied.count > 1 { lines.append("수락한 사회자가 \(replied.count)명이에요") }
        }
        if let first = waiting.first {
            lines.append(waiting.count == 1 ? "\(first.name) 사회자가 요청을 확인하고 있어요" : "사회자들이 요청을 확인하고 있어요")
            if seen.count == 1 { lines.append("\(seen[0].name) 사회자가 요청을 봤어요") } else if seen.count > 1 { lines.append("요청을 본 사회자가 \(seen.count)명 있어요") }
        }
        return Hero(deck: active.map { MatchDeck.Card(id: $0.id, name: $0.name, image: FTAvatar.resolved($0.image, seed: $0.name)) }, lines: lines,
                    sub: replied.isEmpty ? "답변이 오면 알림으로 바로 알려드릴게요" : "채팅으로 일정과 견적을 맞춰 보세요")
    }
}

/// 고객 매칭 목록 — 요청 4개씩. 기억해 둔 것을 먼저 보이고 뒤에서 새로 받는다
@MainActor
@Observable
final class MatchStore {
    static let all = "전체"
    /// 고른 상태 이름 또는 '전체' — 펼친 듀오 오른쪽 요약과 같이 쓴다
    var filter = MatchStore.all
    private static let page = 4
    private(set) var requests: [MatchRequest] = []
    /// 보여 줄 값을 한 번이라도 받았는가(기억해 둔 것 포함)
    private(set) var loaded = false
    private(set) var error: String?
    private(set) var hasMore = true
    private(set) var loadingMore = false
    /// 방을 여는 중인 사회자 줄
    private(set) var opening: String?
    @ObservationIgnored private var skip = 0
    @ObservationIgnored private var seen = Set<String>()
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var running: Task<Void, Never>?

    init() {
        if let hit = FTCache.shared.read("match.requests.v1", user: true) { apply(hit.j.arr); loaded = true }
    }

    /// 화면에 보이는 요청(취소 · 오래된 '요청중' 뺀 것)
    var visible: [MatchRequest] { requests.compactMap(\.fresh) }

    private func apply(_ rows: [J]) {
        seen = Set(rows.map(\.id.str))
        requests = rows.compactMap(MatchRequest.init)
    }

    /// `loud` = 손으로 새로고침 · 다시 시도. 저절로 받는 것은 끊겼을 때 한 번만 알리고 조용히 되풀이한다
    func load(force: Bool = false, loud: Bool = false) async {
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 15 { return }
        if loud, !loaded { error = nil }
        // 받는 중이면 같이 기다린다. 방금 바꾼 뒤(force)엔 그 전에 떠난 답이라 한 번 더 받는다
        while let now = running { await now.value; if !force { return } }
        let task = Task { @MainActor in
            defer { running = nil }
            // 더 내려 본 만큼 한 번에 — 보던 자리가 줄어들지 않게
            let take = min(50, max(Self.page, skip))
            do {
                let j = try await FTAPI.get("/match/requests", ["skip": 0, "take": take], fresh: true)
                let rows = j.arr
                FTCache.shared.write("match.requests.v1", J(rows.prefix(Self.page).compactMap(\.raw)), user: true)
                withAnimation(loaded ? .ftSnappy : nil) { apply(rows); loaded = true }
                skip = rows.count
                hasMore = rows.count >= take
                error = nil
                loadedAt = Date()
            } catch {
                guard error.ftMessage != nil else { return }
                let text = "매칭 목록을 불러오지 못했습니다", told = self.error != nil
                self.error = text
                if loaded, loud || !told { FTToast.show(text, error: true) }
            }
        }
        running = task
        await task.value
        // 첫 쪽이 통째로 숨는 요청(취소 · 오래된 것)뿐이면 뒤쪽을 마저 본다
        while loaded, visible.isEmpty, hasMore, !Task.isCancelled { guard await more() else { break } }
    }

    /// 더 받았는가 — 받을 수 없는 때(아직 첫 쪽을 못 받음 · 이미 받는 중)면 false
    @discardableResult
    func more() async -> Bool {
        guard loaded, hasMore, !loadingMore, running == nil, loadedAt != nil else { return false }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let rows = try await FTAPI.get("/match/requests", ["skip": skip, "take": Self.page], fresh: true).arr
            skip += rows.count
            let next = rows.filter { !seen.contains($0.id.str) }
            if next.isEmpty || rows.count < Self.page { hasMore = false }
            next.forEach { seen.insert($0.id.str) }
            requests += next.compactMap(MatchRequest.init)
        } catch { hasMore = false }
        return true
    }

    /// 사회자 한 명에게 보낸 요청만 거둔다 — 줄을 먼저 빼고, 안 되면 되돌린다
    func cancel(_ card: MatchCard) async {
        guard let delivery = card.deliveryId else { return }
        let before = requests
        withAnimation(.ftSpring) { requests = requests.compactMap { $0.id == card.requestId ? $0.keeping { $0.id != card.id } : $0 } }
        do {
            _ = try await FTAPI.post("/match/deliveries/\(delivery)/cancel")
            FTToast.show("요청을 취소했어요")
            await load(force: true)
        } catch {
            withAnimation(.ftSpring) { requests = before }
            if let text = error.ftMessage { FTToast.show(text, error: true) }
        }
    }

    /// 대화방 주소 — 방이 없으면 이 요청으로 연다(상태는 사회자가 수락해야 '요청승인')
    func room(for card: MatchCard) async -> String? {
        if let room = card.roomId { return room }
        guard let pro = card.proId, opening == nil else { return nil }
        opening = card.id
        defer { opening = nil }
        do {
            let j = try await FTAPI.post("/chat/rooms", ["proProfileId": pro, "matchRequestId": card.requestId])
            guard let room = j.id.text ?? j.roomId.text ?? j.data.id.text else { FTToast.show("채팅방을 열지 못했어요", error: true); return nil }
            for r in requests.indices where requests[r].id == card.requestId {
                for c in requests[r].cards.indices where requests[r].cards[c].id == card.id { requests[r].cards[c].roomId = room }
            }
            return room
        } catch {
            if let text = error.ftMessage { FTToast.show(text, error: true) }
            return nil
        }
    }
}
