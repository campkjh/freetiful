import SwiftUI

/// 제휴 웨딩플래너 업체(고르기용 짧은 값)
struct MbPartner: Identifiable {
    let id: String
    let name: String
    let isActive: Bool
    let rate: String
    let planners: Int
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; name = j.name.str; isActive = j.isActive.bool; planners = j.plannerCount.int
        rate = j.commissionRate.d.map { $0 == $0.rounded() ? "\(Int($0))" : "\($0)" } ?? "0"
    }
    static func all() async throws -> [MbPartner] { try await AdAPI.get("/planner-sales/partners").partners.arr.compactMap(MbPartner.init) }
    /// 배정하고 업체 이름을 돌려받는다
    static func assign(_ user: String, to partner: String) async throws -> String {
        try await AdAPI.post("/planner-sales/users/\(user)/assign", ["partnerId": partner, "setRole": true]).partnerName.str
    }
}

/// 권한을 '플래너'로 고를 때 — 어느 업체 소속인지 묻는 창
struct MbPlannerSheet: View {
    let id: String
    let name: String
    let close: (String?) -> Void
    @State private var partners: [MbPartner]?
    @State private var picked = ""
    @State private var busy = false

    @MainActor static func open(id: String, name: String, done: @escaping (String) -> Void) {
        FTDialog.present { close in MbPlannerSheet(id: id, name: name) { partner in close { if let partner { done(partner) } } } }
    }
    private var live: [MbPartner] { (partners ?? []).filter(\.isActive) }
    /// 하나뿐이면 저절로 고른다
    private var chosen: String { picked.isEmpty && live.count == 1 ? live[0].id : picked }

    var body: some View {
        FTSheet("\(name)님을 어느 업체 플래너로 둘까요?", desc: "앱 하단 플래너 탭에서 견적서를 쓰고 고객을 관리해요", inset: 0) {
            VStack(spacing: 0) {
                if partners == nil {
                    VStack(spacing: 10) { ForEach(0..<2, id: \.self) { _ in FTSkeleton(nil, 48, radius: 12) } }.padding(.horizontal, 24)
                } else if live.isEmpty {
                    FTEmpty("쓰고 있는 플래너 업체가 없어요", "플래너 업체 화면에서 먼저 만들어 주세요", paper: 64).frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(live) { p in
                        Button { FTHaptic.select(); withAnimation(.ftSnappy) { picked = p.id } } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(p.name).ft(17, .semibold, .ftInk)
                                    Text("수수료 \(p.rate)% · \(p.planners)명").ft(14, .medium, .ftSub)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: chosen == p.id ? "checkmark.circle.fill" : "circle").font(.system(size: 23)).foregroundStyle(chosen == p.id ? Color.ftBlue : .ftDash)
                            }
                            .padding(.horizontal, 24).padding(.vertical, 11)
                        }
                        .buttonStyle(FTRowPress())
                        .accessibilityAddTraits(chosen == p.id ? .isSelected : [])
                    }
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { close(nil) }
                FTButton("플래너로 배정", loading: busy, enabled: !chosen.isEmpty) { Task { await submit() } }
            }
        }
        .task { partners = (try? await MbPartner.all()) ?? [] }
    }
    private func submit() async {
        guard !chosen.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }
        do { close(try await MbPartner.assign(id, to: chosen)) } catch { MbText.toast(error, "배정하지 못했어요") }
    }
}

/// 회원 상세의 '플래너 업체' 칸 — 배정 · 옮기기 · 풀기
struct MbPlannerPanel: View {
    let userId: String
    let userName: String
    /// 바깥에서 권한이 바뀌면 는다 — 배정을 다시 받는다
    var stamp = 0
    let changed: () async -> Void
    @Environment(\.ftNav) private var nav
    @State private var partners: [MbPartner] = []
    @State private var now: J?
    @State private var failed = false
    @State private var picked = ""
    @State private var busy = false

    private var current: String { now?.partnerId.str ?? "" }
    private var options: [(String, String)] {
        [("", "업체를 골라 주세요")] + partners.filter { $0.isActive || $0.id == current }.map { ($0.id, $0.isActive ? $0.name : "\($0.name) (쉬는 중)") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if now == nil, !failed { FTSkeleton(nil, 38, radius: 12) } else {
                HStack(spacing: 8) {
                    MbMenu(title: "플래너 업체", value: picked, options: options) { next in withAnimation(.ftSnappy) { picked = next } }.disabled(busy)
                    if now?.id.text != nil, now?.isActive.b == false { AdTag("견적서 쓰기 꺼 둠") }
                }
                FTFlow(gap: 8, lineGap: 8) {
                    if !picked.isEmpty, picked != current {
                        FTPill(title: current.isEmpty ? "플래너로 배정" : "이 업체로 옮기기", height: 38) { Task { await assign() } }
                    }
                    if !current.isEmpty { FTPill(title: "배정 풀기", height: 38) { Task { await unassign() } } }
                    FTPill(title: "업체 보기", height: 38) { nav.push(current.isEmpty ? "/admin/planner-partners" : "/admin/planner-partners?p=\(current)") }
                }
                .disabled(busy).opacity(busy ? 0.5 : 1)
            }
        }
        .task(id: stamp) {
            async let list = try? MbPartner.all()
            await load()
            partners = await list ?? []
        }
    }

    private func load() async {
        do { now = try await AdAPI.get("/planner-sales/users/\(userId)/planner").planner; failed = false } catch { if now == nil { failed = true } }
        picked = current
    }
    private func assign() async {
        let to = picked, name = partners.first { $0.id == to }?.name ?? ""
        await run("\(userName)님을 \(name) 플래너로 배정했어요", "배정하지 못했어요") { _ = try await MbPartner.assign(userId, to: to) }
    }
    private func unassign() async {
        guard await FTDialog.ask("플래너 배정을 풀까요?", "플래너 권한이면 일반 회원으로 돌아가고 견적서 화면을 못 써요. 쓴 견적서와 판매 기록은 그대로예요.", ok: "배정 풀기") else { return }
        await run("배정을 풀었어요", "배정을 풀지 못했어요") { _ = try await AdAPI.post("/planner-sales/users/\(userId)/unassign") }
    }
    private func run(_ done: String, _ fail: String, _ work: () async throws -> Void) async {
        busy = true
        defer { busy = false }
        do {
            try await work()
            await load()
            await changed()
            FTToast.show(done)
        } catch { MbText.toast(error, fail) }
    }
}
