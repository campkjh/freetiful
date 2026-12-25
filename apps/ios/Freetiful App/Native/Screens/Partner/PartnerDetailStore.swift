import Observation
import SwiftUI

/// 업체 상세 자료 — 기억해 둔 것을 먼저 놓고 새 값으로 바꾼다. 글자 다듬기(정규식)는 화면 밖에서 한다
@MainActor
@Observable
final class PartnerDetailStore {
    /// 지도에 찍을 자리
    enum Spot: Equatable { case none, finding, at(lat: Double, lng: Double), missing }

    let id: String
    private(set) var view: PartnerView?
    /// 없는 업체이거나 보여 줄 사진이 없는 업체
    private(set) var missing = false
    private(set) var error: String?
    private(set) var spot: Spot = .none
    @ObservationIgnored private static var seen: [String: PartnerView] = [:]
    @ObservationIgnored private static var loadedAt: [String: Date] = [:]

    init(_ id: String) {
        self.id = id
        if let hit = Self.seen[id] { view = hit; if let lat = hit.lat, let lng = hit.lng { spot = .at(lat: lat, lng: lng) } }
    }

    func load(force: Bool = false) async {
        let id = id, key = "partner." + id
        if view == nil, let kept = await Task.detached(priority: .userInitiated, operation: { FTCache.shared.read(key).flatMap { PartnerView($0.j) } }).value { place(kept) }
        if !force, view != nil, let at = Self.loadedAt[id], Date().timeIntervalSince(at) < 60 { return await locate() }
        do {
            let j = try await FTAPI.get("/business/" + id)
            let next = await Task.detached(priority: .userInitiated) { PartnerView(j) }.value
            error = nil
            guard let next else { missing = true; view = nil; FTCache.shared.remove(key); return }
            missing = false
            Self.loadedAt[id] = Date()
            FTCache.shared.write(key, j)
            place(next)
        } catch let e as FTAPI.Failure where e.status == 404 || e.status == 400 {
            missing = true; view = nil
        } catch { if let text = error.ftMessage { self.error = text } }
        await locate()
    }

    private func place(_ next: PartnerView) {
        Self.seen[id] = next
        if let lat = next.lat, let lng = next.lng { spot = .at(lat: lat, lng: lng) }
        guard next != view else { return }
        withAnimation(.easeOut(duration: 0.35)) { view = next }
    }

    /// 좌표가 없는 업체는 주소로 찾는다(지역만 적힌 곳은 묻지 않는다). 한 번 끊기면 2.5초 뒤 한 번 더
    private func locate() async {
        guard let view, spot == .none || spot == .missing else { return }
        let query = PartnerView.geocodeQuery(view.rawAddress)
        guard !query.isEmpty else { return }
        let key = "partner.geo." + query
        if let hit = FTCache.shared.read(key), let at = Self.spot(hit.j) { spot = at; return }
        spot = .finding
        for wait in [0, 2.5] {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let j = try? await FTAPI.send("GET", "/api/naver-map/geocode", query: ["query": query], timeout: 8, auth: false) else { continue }
            if let at = Self.spot(j) { FTCache.shared.write(key, j); spot = at } else { spot = .missing }
            return
        }
        spot = .missing
    }
    private static func spot(_ j: J) -> Spot? {
        guard let first = j.results.arr.first, let lat = first.lat.d, let lng = first.lng.d, PartnerView.inKorea(lat, lng) else { return nil }
        return .at(lat: lat, lng: lng)
    }
}

/// 문의 시트에 적은 것 — 닫았다 열어도 그대로 남는다
@MainActor
@Observable
final class PartnerDraft {
    static let kinds = ["견적 문의", "방문 상담", "일정 확인", "기타"]
    var name = ""
    var phone = ""
    var picked: Set<String> = [kinds[0]]
    var when = ""
    var memo = ""
    /// 질문을 눌러 저절로 채운 글 — 손대지 않았으면 다음 질문으로 바꿔 채운다
    @ObservationIgnored private var filled = ""

    func open(_ question: String?) {
        if let question, memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || memo == filled { memo = question; filled = question }
        guard let me = FTSession.shared.user else { return }
        if name.isEmpty { name = String(me.name.prefix(40)) }
        if phone.isEmpty { phone = FTPhone.pretty(me.phone ?? "") }
    }

    var ready: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (9...12).contains(FTPhone.digits(phone).count) }

    func send(_ partner: PartnerView) async throws {
        let when = when.trimmingCharacters(in: .whitespaces)
        let lines = [picked.isEmpty ? "" : "문의 종류: \(Self.kinds.filter(picked.contains).joined(separator: ", "))", when.isEmpty ? "" : "희망 시기: \(when)", memo.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }
        let meta: [String: Any] = ["businessId": partner.id, "businessName": partner.name, "category": partner.category, "page": "/businesses/\(partner.id)", "userId": FTSession.shared.user?.id ?? NSNull()]
        let body: [String: Any] = ["company": partner.name, "name": name.trimmingCharacters(in: .whitespaces), "phone": phone.trimmingCharacters(in: .whitespaces),
                                   "type": "\(partner.category) 문의", "message": lines.isEmpty ? "상담을 원해요" : lines.joined(separator: "\n"), "source": "wedding_partner", "metadata": meta]
        _ = try await FTAPI.post("/business-inquiries", body)
    }
}
