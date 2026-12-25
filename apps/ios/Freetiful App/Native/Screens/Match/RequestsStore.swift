import SwiftUI

/// 사회자가 받은 요청 한 건(배달) — 웹 pro-dashboard/inquiries mapMatchDeliveries
struct ProRequest: Identifiable, Equatable {
    let id: String
    let matchId: String
    let customerId: String
    let name: String
    let image: String
    /// 나를 골라 보낸 요청(아니면 여러 사회자에게 함께 간 요청)
    let single: Bool
    var archived: Bool
    let date: String?
    let time: String
    let place: String?
    let parts: [String]
    let note: String
    let delivered: Date?
    /// 사회자 쪽 마지막 말이 자동 안내뿐인가(아직 직접 답하지 않음)
    let needsReply: Bool
    /// 퀵매칭 지정 사회자에게 간 요청에만 서버가 싣는다
    let phone: String?
    let contact: String

    init?(_ j: J) {
        guard let id = j.id.text, ["pending", "viewed", "archived"].contains(j.status.str) else { return nil }
        let match = j.matchRequest, raw = match.rawUserInput
        self.id = id
        matchId = j.matchRequestId.text ?? match.id.str
        customerId = match.user.id.str
        name = match.user.name.text ?? "고객"
        image = match.user.profileImageUrl.text ?? "/images/default-profile.png"
        single = match.type.s == "single"
        archived = j.status.s == "archived"
        date = match.eventDate.text ?? raw["date"].text
        time = Self.clock(raw.timeStart.text ?? match.eventTime.text)
        place = match.eventLocation.text ?? raw.location.text
        parts = (raw.eventPart.text ?? "").components(separatedBy: ", ").filter { !$0.isEmpty }
        note = raw.note.str
        delivered = j.deliveredAt.date
        needsReply = j.aiReplying.bool
        phone = j.customerPhone.text
        let way = j.contactMethod.str
        contact = way.contains("전화") ? "전화 원해요" : way.contains("문자") ? "문자 원해요" : way.contains("채팅") ? "채팅 원해요" : ""
    }

    /// '13:00' 그대로 · '1970-01-01T13:00:00Z' → '13:00' · '협의' 같은 글자는 그대로
    private static func clock(_ value: String?) -> String {
        guard let value else { return "" }
        if let hit = value.firstMatch(of: /T(\d{2}:\d{2})/) { return String(hit.1) }
        return value
    }

    var when: String { "\(MatchDate.day(date) ?? date ?? "일시 미정") \(time)".trimmingCharacters(in: .whitespaces) }

    var ago: String {
        guard let delivered else { return "" }
        let minutes = Int(Date().timeIntervalSince(delivered) / 60)
        if minutes < 1 { return "방금" }
        if minutes < 60 { return "\(minutes)분 전" }
        if minutes < 1440 { return "\(minutes / 60)시간 전" }
        if minutes < 10080 { return "\(minutes / 1440)일 전" }
        return FTDate.text(delivered, "M/d")
    }

    struct Reason: Equatable { let label: String; let text: String }
    /// 거절 사유 프리셋 — 서버와 같은 문장. AI 추천이 오기 전에 바로 보여 준다
    var reasons: [Reason] {
        let day = date.flatMap(FTDate.parse).map { FTDate.text($0, "M월 d일(E)") } ?? ""
        var out = [
            Reason(label: "스케줄 안 됨", text: day.isEmpty ? "요청하신 날짜에 이미 다른 행사 일정이 있어 진행이 어려워요. 문의 주셔서 감사합니다." : "\(day)에는 이미 다른 행사 일정이 있어 진행이 어려워요. 문의 주셔서 감사합니다."),
            Reason(label: "선약 있음", text: "선약이 있어 이번 행사는 진행이 어려워요. 좋은 사회자님 만나시길 바랄게요."),
        ]
        if let region = place?.split(whereSeparator: \.isWhitespace).first { out.append(Reason(label: "지역이 멀어요", text: "요청하신 지역(\(region))은 이동이 어려워 진행이 힘들어요. 양해 부탁드려요.")) }
        if time.contains(/\d{1,2}:\d{2}/) { out.append(Reason(label: "시간 안 맞음", text: "\(time) 전후로 다른 일정이 있어 시간을 맞추기 어려워요. 문의 감사합니다.")) }
        out.append(Reason(label: "행사 성격", text: "요청하신 행사와 제 진행 스타일이 잘 맞지 않을 것 같아 정중히 사양할게요. 감사합니다."))
        out.append(Reason(label: "개인 사정", text: "개인 사정으로 이번 행사는 진행이 어려워요. 이해해 주셔서 감사합니다."))
        return out
    }
}

/// 사회자 새요청 목록 — 100건씩 받고, 기억해 둔 것을 먼저 보인다
@MainActor
@Observable
final class ProRequestStore {
    private static let page = 100, cacheKey = "pro.requests.v1"
    private(set) var items: [ProRequest] = []
    private(set) var loaded = false
    private(set) var error: String?
    private(set) var hasMore = false
    private(set) var loadingMore = false
    /// 채팅방을 여는 중인 요청
    private(set) var opening: String?
    @ObservationIgnored private var skip = 0
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var running: Task<Void, Never>?

    init() {
        if let hit = FTCache.shared.read(Self.cacheKey, user: true) { items = hit.j.rows.compactMap(ProRequest.init); loaded = true }
    }

    /// `loud` = 손으로 새로고침 · 다시 시도(저절로 받는 것은 실패해도 조용히)
    func load(force: Bool = false, loud: Bool = false) async {
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 5 { return }
        if loud, !loaded { error = nil }
        // 받는 중이면 같이 기다린다. 방금 바꾼 뒤(force)엔 그 전에 떠난 답이라 한 번 더 받는다
        while let now = running { await now.value; if !force { return } }
        let task = Task { @MainActor in
            defer { running = nil }
            do {
                let j = try await FTAPI.get("/match/pro/requests", ["limit": Self.page, "skip": 0], fresh: true)
                FTCache.shared.write(Self.cacheKey, j, user: true)
                let next = j.rows.compactMap(ProRequest.init)
                withAnimation(loaded ? .ftSnappy : nil) { items = next; loaded = true }
                skip = j.rows.count
                hasMore = j.rows.count >= Self.page
                error = nil
                loadedAt = Date()
                seen()
            } catch {
                guard let text = error.ftMessage else { return }
                self.error = text
                if loaded, loud { FTToast.show(text, error: true) }
            }
        }
        running = task
        await task.value
    }

    /// 탭 뱃지는 '마지막으로 이 화면을 본 뒤'에 온 것만 센다
    private func seen() {
        guard let user = FTSession.shared.user else { return }
        FTStore.set("requests.viewedAt.\(user.id)", Date().timeIntervalSince1970)
        FTBadges.shared.requests = 0
    }

    func more() async {
        guard hasMore, !loadingMore, running == nil else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let rows = try await FTAPI.get("/match/pro/requests", ["limit": Self.page, "skip": skip], fresh: true).rows
            skip += rows.count
            let have = Set(items.map(\.id))
            let next = rows.compactMap(ProRequest.init).filter { !have.contains($0.id) }
            if next.isEmpty || rows.count < Self.page { hasMore = false }
            items += next
        } catch { hasMore = false }
    }

    /// 먼저 목록에서 빼고(보관은 옮기고), 안 되면 제자리로
    func respond(_ item: ProRequest, archive: Bool, message: String? = nil) async {
        let before = items
        withAnimation(.ftSpring) {
            if archive { items = items.map { var next = $0; if next.id == item.id { next.archived = true }; return next } } else { items.removeAll { $0.id == item.id } }
        }
        do {
            var body: [String: Any] = ["action": archive ? "archive" : "reject"]
            if let message, !message.isEmpty { body["message"] = message }
            _ = try await FTAPI.post("/match/delivery/\(item.id)/respond", body)
            FTToast.show(archive ? "요청을 보관했습니다" : "요청을 거절했습니다")
            await load(force: true)
        } catch {
            withAnimation(.ftSpring) { items = before }
            if let text = error.ftMessage { FTToast.show("\(archive ? "보관" : "거절") 실패: \(text)", error: true) }
        }
    }

    /// 채팅으로 답하기 = 요청 승인. 연 방 번호를 돌려준다
    func chat(_ item: ProRequest) async -> String? {
        guard opening == nil else { return nil }
        opening = item.id
        defer { opening = nil }
        do {
            let j = try await FTAPI.post("/chat/rooms/pro-initiate", ["customerUserId": item.customerId, "matchRequestId": item.matchId])
            guard let room = j.id.text ?? j.data.id.text else { FTToast.show("채팅방 생성에 실패했습니다", error: true); return nil }
            return room
        } catch {
            if let text = error.ftMessage { FTToast.show("채팅 연결 실패: \(text)", error: true) }
            return nil
        }
    }
    /// 답한 요청은 목록에서 빠진다(대화로 넘어간 뒤에 — 화면이 밀리는 동안 줄이 튀지 않게)
    func answered(_ item: ProRequest) { withAnimation(.ftSpring) { items.removeAll { $0.id == item.id } } }
}
