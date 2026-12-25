import Observation
import SwiftUI

/// 시트 한 장의 자료 — 보관본으로 바로 그리고, 서버가 구글과 맞춰 보는 동안 조용히 다시 읽는다
@MainActor
@Observable
final class WsFileModel {
    /// 이번에 앱을 켠 뒤 연 시트 — 다시 열면 바로 그린다
    private static var kept: (user: String, files: [String: WsFileView]) = ("", [:])

    let id: String
    private(set) var view: WsFileView?
    private(set) var error: String?
    /// 이번에 새로 읽었는지(아니면 앞서 보관해 둔 내용이다)
    private(set) var fresh = false
    /// 찾기 · 상태 · 끝난 줄 거르기를 거친 줄
    private(set) var rows: [WsRow] = []
    private(set) var doneCount = 0
    var tab: String? { didSet { if tab != oldValue { status = nil; filter() } } }
    var q = "" { didSet { if q != oldValue { filter() } } }
    var status: String? { didSet { if status != oldValue { filter() } } }
    var showDone = FTStore.string("office.ws.done") != "0" { didSet { FTStore.set("office.ws.done", showDone ? "1" : "0"); filter() } }
    /// 방금 고쳤거나 찾아온 줄 — 테두리가 잠깐 빛난다
    private(set) var flash: Int?
    /// 주소가 가리킨 탭 — 보관본에 아직 없으면 새로 읽은 다음에 고른다
    @ObservationIgnored private var want: String?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var glow: Task<Void, Never>?

    init(_ id: String, tab: String?) {
        self.id = id
        self.tab = tab
        want = tab
        let user = FTSession.shared.user?.id ?? ""
        if Self.kept.user != user { Self.kept = (user, [:]) }
        if let old = Self.kept.files[id] { set(old) }
    }

    var sheet: WsSheet? { view?.sheets.first { $0.name == tab } }

    /// 처음 못 읽었을 때만 화면을 바꾼다 — 이미 보고 있으면 첫 시도 때 한 줄로만 알린다
    func load(tries: Int = 0) async {
        poll?.cancel()
        let r = await OfficeAPI.call("ws_file", ["file_id": id, "refresh": false], timeout: 45)
        guard let j = r.j else {
            guard let f = r.fail, !r.cancelled else { return }
            let say = f.code == "FORBIDDEN" ? "이 시트는 볼 수 없어요" : f.say("시트를 불러오지 못했어요")
            if view == nil { error = say } else if tries == 0 { ofToast(say, error: true) }
            return
        }
        error = nil
        let next = WsFileView(j)
        if tries == 0 || view == nil || view?.file.fetched != next.file.fetched { withAnimation(view == nil ? .ftOut(0.3) : nil) { set(next) } }
        want = nil
        fresh = true
        guard next.checking, tries < 6 else { return }
        poll = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { await self?.load(tries: tries + 1) }
        }
    }
    func stop() { poll?.cancel() }
    func retry() async { error = nil; await load() }

    private func set(_ next: WsFileView) {
        view = next
        Self.kept.files[id] = next
        if let want, next.sheets.contains(where: { $0.name == want }) { tab = want } else if !next.sheets.contains(where: { $0.name == tab }) { tab = next.sheets.first?.name }
        filter()
    }
    private func filter() {
        guard let sheet else { rows = []; doneCount = 0; return }
        let term = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), sc = sheet.col(.status)
        doneCount = sc.map { c in sheet.rows.count { WsText.isDone($0.cell(c)) } } ?? 0
        rows = sheet.rows.filter { row in
            if !term.isEmpty, !row.cells.contains(where: { $0.lowercased().contains(term) }) { return false }
            let st = sc.map(row.trimmed) ?? ""
            if let status { return st == status }
            return showDone || st.isEmpty || !WsText.isDone(st)
        }
    }

    /// 담당 칸에 내 이름이나 직함이 있는 줄 — 남의 직함 시트라도 고칠 수 있다(서버가 다시 막는다)
    func mine(_ row: WsRow) -> Bool {
        guard let c = sheet?.col(.owner) else { return false }
        let v = row.cell(c).lowercased(), me = WsStore.shared.me
        guard !v.isEmpty else { return false }
        let name = me.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), role = (me.role ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (!name.isEmpty && v.contains(name)) || (!role.isEmpty && v.split { $0.isWhitespace || ",·/".contains($0) }.contains { $0 == role })
    }

    /// 저장된 줄로 바꾼다(없던 줄이면 맨 아래에)
    func patch(_ name: String, _ row: WsRow) {
        guard var next = view, let s = next.sheets.firstIndex(where: { $0.name == name }) else { return }
        if let i = next.sheets[s].rows.firstIndex(where: { $0.r == row.r }) { next.sheets[s].rows[i] = row } else { next.sheets[s].rows.append(row) }
        withAnimation(.ftSnappy) { set(next) }
    }
    func shine(_ r: Int) {
        glow?.cancel()
        withAnimation(.easeOut(duration: 0.3)) { flash = r }
        glow = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.3)) { self?.flash = nil } }
        }
    }
}
