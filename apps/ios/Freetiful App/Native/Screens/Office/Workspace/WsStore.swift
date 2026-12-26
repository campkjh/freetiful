import Observation
import SwiftUI

/// 워크스페이스 홈 자료 — 칩을 옮겨 다녀도 고른 직함과 받아 둔 것이 남는다
@MainActor
@Observable
final class WsStore {
    static let shared = WsStore()
    private(set) var home: WsHome?
    private(set) var homeError: String?
    private(set) var role: String?
    private(set) var views: [String: WsRoleView] = [:]
    private(set) var viewError: String?
    private(set) var loading = false
    /// 사진첩 요약(연결 id → 장 수 · 표지)
    private(set) var albums: [String: WsAlbum] = [:]

    @ObservationIgnored private var user = ""
    @ObservationIgnored private var seq = 0
    @ObservationIgnored private var poll: Task<Void, Never>?

    var me: WsMe { home?.me ?? WsMe() }
    var view: WsRoleView? { role.flatMap { views[$0] } }
    /// 볼 수 있는 직함만 — 사람도 시트도 없는 빈 직함은 뺀다
    var tabs: [WsRoleCard] { (home?.roles ?? []).filter { $0.canView && (!$0.names.isEmpty || $0.files > 0 || $0.role == role) } }

    func begin() {
        let id = FTSession.shared.user?.id ?? ""
        guard id != user else { return }
        home = nil; homeError = nil; role = nil; views = [:]; albums = [:]; user = id
        // 지난번 것을 먼저 그린다
        if let hit = FTCache.shared.read("office.ws", user: true) {
            home = WsHome(hit.j)
            choose()
            if let role, let old = FTCache.shared.read("office.ws.\(role)", user: true) { views[role] = WsRoleView(old.j) }
        }
    }

    /// 홈 → 직함. 볼 수 있는 직함이 바뀌었으면 다시 고른다
    func open() async {
        begin()
        async let content: Void = role == nil ? () : loadRole(quiet: view != nil)
        await loadHome()
        await content
        if let role, views[role] == nil, !loading { await loadRole() }
    }
    func loadHome() async {
        let r = await OfficeAPI.call("ws_home", timeout: 15)
        guard !r.cancelled else { return }
        if let j = r.j {
            homeError = nil; home = WsHome(j)
            FTCache.shared.write("office.ws", j, user: true)
            choose()
        } else if home == nil, let f = r.fail { homeError = f.code == "FORBIDDEN" ? "이사진 계정만 쓸 수 있어요" : f.say("워크스페이스를 불러오지 못했어요") }
    }
    /// 저장해 둔 것 > 내 직함 > 볼 수 있는 첫 직함
    private func choose() {
        let can = (home?.roles ?? []).filter(\.canView).map(\.role)
        if let role, can.contains(role) { return }
        let saved = FTStore.string("office.ws.role")
        role = can.first { $0 == saved } ?? can.first { $0 == me.role } ?? can.first
    }
    func pick(_ next: String) {
        guard next != role else { return }
        role = next; viewError = nil
        FTStore.set("office.ws.role", next)
        Task { await loadRole(quiet: views[next] != nil) }
    }

    /// quiet = 이미 그린 화면을 조용히 바꾼다. 서버가 구글과 맞춰 보는 중이면 3.5초 뒤 다시(최대 6번)
    func loadRole(quiet: Bool = false, tries: Int = 0) async {
        guard let role else { return }
        seq += 1
        let mine = seq
        poll?.cancel()
        if !quiet { loading = true }
        let r = await OfficeAPI.call("ws_role", ["role": role, "refresh": false], timeout: 45)
        guard mine == seq else { return }
        loading = false
        guard let j = r.j else { if !quiet, !r.cancelled { viewError = r.fail?.say("불러오지 못했어요") }; return }
        viewError = nil
        let next = WsRoleView(j)
        if views[role] != next { withAnimation(.ftOut(0.3)) { views[role] = next } }
        FTCache.shared.write("office.ws.\(role)", j, user: true)
        if !next.albums.isEmpty, tries == 0 { Task { await loadAlbums(role) } }
        if next.checking, tries < 6 {
            poll = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3.5))
                if !Task.isCancelled { await self?.loadRole(quiet: true, tries: tries + 1) }
            }
        }
    }
    private func loadAlbums(_ role: String) async {
        guard let j = await OfficeAPI.call("ws_media", ["role": role], timeout: 45).j else { return }
        for a in j.albums.arr { albums[a.source_id.str] = WsAlbum(a) }
    }
    func stop() { poll?.cancel() }
    @ObservationIgnored private var later: Task<Void, Never>?
    /// 줄을 고쳤다 — 목록도 뒤에서 조용히 맞춘다
    func soon() {
        later?.cancel()
        later = Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { await loadRole(quiet: true) } }
    }
}
