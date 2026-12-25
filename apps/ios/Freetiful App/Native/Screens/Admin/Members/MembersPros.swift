import SwiftUI

/// 사회자 한 줄(GET /admin/pros)
struct MbPro: Identifiable {
    let id: String
    var name: String
    var email: String?
    var status: String
    var photo: String?
    let rating: Double
    let reviews: Int
    var logo: Bool
    var featured: Bool
    var hidden: Bool
    /// 퀵매칭 첫 화면 지정 — 아직 모르면 nil
    var prime: Bool?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.name.text ?? j.user.name.text ?? "사회자"; email = j.email.text ?? j.user.email.text; status = j.status.str
        photo = j.image.text ?? j.images.arr.first { $0.isPrimary.bool }?.imageUrl.text ?? j.images[0].imageUrl.text
        rating = j.avgRating.d ?? 0; reviews = j.reviewCount.int; logo = j.showPartnersLogo.bool; featured = j.isFeatured.bool; hidden = j.isProfileHidden.bool; prime = j.quickMatchDesignated.b
    }
    var tag: AdTag { MbText.proState(status) }
    /// 켜 두어도 첫 화면은 승인 · 노출 중인 사회자만 보여 준다
    var primeNote: String? { prime == true && (status != "approved" || hidden) ? (hidden ? "숨겨서 안 보여요" : "승인 전이라 안 보여요") : nil }

    enum Flag { case featured, logo, hidden }
    subscript(_ flag: Flag) -> Bool {
        get { switch flag { case .featured: featured; case .logo: logo; case .hidden: hidden } }
        set { switch flag { case .featured: featured = newValue; case .logo: logo = newValue; case .hidden: hidden = newValue } }
    }
}

/// 목록과 상세가 같이 쓰는 사회자 처리 — 프라임 · 추천 · 로고 · 숨김 · 승인 · 반려
@MainActor @Observable
final class MbPros {
    let list = AdList<MbPro>()
    /// 링크로 바로 열어 목록에 없는 사회자
    private var extra: [String: MbPro] = [:]
    private(set) var primeCount: Int?
    /// 서버가 명단 표가 있다고 할 때만 바꿀 수 있다(없으면 보기만)
    private(set) var primeEditable = false
    private(set) var saving: Set<String> = []
    private(set) var judging: Set<String> = []

    @ObservationIgnored private var pending: [String: Bool] = [:]
    @ObservationIgnored private var settled: [String: (on: Bool, at: Date)] = [:]
    @ObservationIgnored private var flying: Set<String> = []

    subscript(_ id: String) -> MbPro? { list[id] ?? extra[id] }
    func keep(_ pro: MbPro) { if list[pro.id] == nil { extra[pro.id] = pro } }
    func patch(_ id: String, _ change: (inout MbPro) -> Void) {
        list.patch(id, change)
        if extra[id] != nil { change(&extra[id]!) }
    }

    /// 한 쪽 받기 — 프라임 저장이 끝나기 전에 목록이 다시 와도 누른 값을 지킨다
    func page(_ q: AdAPI.Query, prime: Bool) async throws -> AdPart<MbPro> {
        let began = Date()
        var part = try await AdAPI.page("/pros", q, MbPro.init)
        var raced = !saving.isEmpty || settled.values.contains { $0.at >= began }
        for i in part.rows.indices {
            let id = part.rows[i].id
            if saving.contains(id) { part.rows[i].prime = pending[id] ?? part.rows[i].prime }
            else if let s = settled[id], s.at >= began { raced = true; part.rows[i].prime = s.on }
        }
        if let n = part.extra.quickMatchCount.i, !raced { primeCount = n }
        primeEditable = part.extra.quickMatchEditable.bool
        if prime, let primeCount { part.total = min(part.total, primeCount) }
        return part
    }

    // MARK: 프라임

    /// 성별이 비어 있으면 `edit` 로 보낸다(첫 화면 남 · 여 묶음을 정할 수 없다)
    func setPrime(_ p: MbPro, _ next: Bool, edit: () -> Void) async {
        guard !saving.contains(p.id) else { return }
        saving.insert(p.id); pending[p.id] = next
        let free = { self.saving.remove(p.id); self.pending[p.id] = nil }
        func bump(_ n: Int) { primeCount = primeCount.map { max(0, $0 + n) } }
        patch(p.id) { $0.prime = next }
        bump(next ? 1 : -1)
        do {
            let r = try await AdAPI.patch("/pros/\(p.id)/quick-match", ["designated": next])
            let got = r.quickMatchDesignated.b ?? next
            settled[p.id] = (got, Date())
            patch(p.id) { $0.prime = got }
            if let n = r.quickMatchCount.i { primeCount = n } else if got != next { bump(got ? 1 : -1) }
            _ = free()
            FTToast.show(got ? "\(p.name)님을 프라임 사회자로 넣었어요" : "\(p.name)님을 프라임 사회자에서 뺐어요")
        } catch {
            patch(p.id) { $0.prime = !next }
            bump(next ? -1 : 1)
            _ = free()
            if (error as? FTAPI.Failure)?.body.code.str == "QUICK_MATCH_GENDER_REQUIRED" {
                if await FTDialog.ask("성별을 먼저 정해 주세요", "프라임 사회자는 퀵매칭 첫 화면에 남녀로 나눠 보여 줘요. \(p.name)님 프로필에 성별이 비어 있어요.", ok: "정하러 가기", cancel: "닫기") { edit() }
                return
            }
            MbText.toast(error, "프라임 사회자를 바꾸지 못했어요")
        }
    }

    // MARK: 추천 · 로고 · 숨김 — 바로 뒤집어 보이고, 안 되면 되돌린다

    func flip(_ p: MbPro, _ flag: MbPro.Flag, _ next: Bool, quiet: Bool = false) async {
        let tag = "\(p.id):\(flag)"
        guard flying.insert(tag).inserted else { return }
        defer { flying.remove(tag) }
        patch(p.id) { $0[flag] = next }
        do {
            switch flag {
            case .hidden: _ = try await AdAPI.patch("/pros/\(p.id)", ["isProfileHidden": next])
            case .featured: _ = try await AdAPI.patch("/pros/\(p.id)/featured", nil)
            case .logo: _ = try await AdAPI.patch("/pros/\(p.id)/toggle-logo", nil)
            }
            if quiet { FTToast.show("되돌렸어요"); return }
            let text = switch flag {
            case .featured: next ? "추천 사회자로 올렸어요" : "추천에서 내렸어요"
            case .logo: next ? "파트너 로고를 달았어요" : "파트너 로고를 뗐어요"
            case .hidden: next ? "프로필을 숨겼어요" : "프로필을 다시 보여요"
            }
            MbUndo.show("\(p.name)님 \(text)") { await self.flip(p, flag, !next, quiet: true) }
        } catch {
            patch(p.id) { $0[flag] = !next }
            MbText.toast(error, "바꾸지 못했어요")
        }
    }

    // MARK: 승인 · 반려

    func approve(_ p: MbPro) async {
        guard judging.insert(p.id).inserted else { return }
        defer { judging.remove(p.id) }
        do {
            _ = try await AdAPI.patch("/pros/\(p.id)/approve", nil)
            patch(p.id) { $0.status = "approved" }
            AdBadge.shared.recount()
            FTToast.show("\(p.name)님을 승인했어요")
        } catch { MbText.toast(error, "승인하지 못했어요") }
    }
    func askReject(_ p: MbPro) {
        FTDialog.present { close in
            MbRejectSheet(name: p.name) { close(nil) } send: { reason in
                do {
                    _ = try await AdAPI.patch("/pros/\(p.id)/reject", reason.isEmpty ? [:] : ["reason": reason])
                    self.patch(p.id) { $0.status = "rejected" }
                    AdBadge.shared.recount()
                    close { FTToast.show("\(p.name)님을 반려했어요") }
                } catch { MbText.toast(error, "반려하지 못했어요") }
            }
        }
    }
}

private struct MbRejectSheet: View {
    let name: String
    let close: () -> Void
    let send: (String) async -> Void
    @State private var reason = ""
    @State private var busy = false
    var body: some View {
        FTSheet("\(name)님을 반려할까요?", desc: "적은 까닭이 사회자에게 알림으로 가요") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) { FTLabel("반려하는 까닭"); AdHelp("비워 두면 ‘신청 조건을 재확인 후 다시 신청해 주세요’로 가요.") }
                FTTextArea(nil, "예) 프로필 사진이 흐려요", text: $reason, minLines: 3, limit: 300)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy, action: close)
                FTButton("반려하기", loading: busy) { Task { busy = true; await send(reason.trimmingCharacters(in: .whitespacesAndNewlines)); busy = false } }
            }
        }
    }
}
