import Observation
import SwiftUI

/// 시트 한 장의 자료 — 보관본으로 바로 그리고, 서버가 구글과 맞춰 보는 동안 조용히 다시 읽는다. 칸 저장은 saver 가 맡는다
@MainActor
@Observable
final class WsFileModel {
    /// 이번에 앱을 켠 뒤 연 시트 — 다시 열면 바로 그린다
    private static var kept: (user: String, files: [String: WsFileView]) = ("", [:])

    let id: String
    private(set) var view: WsFileView?
    private(set) var error: String?
    /// 찾기 · 거르기를 거친 줄(표에서 고른 차례대로)
    private(set) var rows: [WsRow] = []
    /// 순번만 매겨 둔 빈 줄을 뺀 전부
    private(set) var live: [WsRow] = []
    private(set) var done: Set<Int> = []
    /// 거르기 · 보드에 쓸 고르기 칸(지금 상태를 말해 주는 칸이 먼저)
    private(set) var choices: [Int] = []
    private(set) var main: Int?
    var tab: String? { didSet { if tab != oldValue { pick = [:]; q = ""; sort = nil; boardBy = nil; filter() } } }
    var q = "" { didSet { if q != oldValue { filter() } } }
    /// 거르기 — 칸 → 값(빈 글 = 비어 있음)
    var pick: [Int: String] = [:] { didSet { if pick != oldValue { filter() } } }
    var showDone = false { didSet { if showDone != oldValue { filter() } } }
    struct Sort: Equatable { let c: Int; let up: Bool }
    var sort: Sort? { didSet { if sort != oldValue { filter() } } }
    var boardBy: Int?
    /// 무엇을 고치면 부르는 자리(홈 목록을 맞춘다)
    @ObservationIgnored var changed: () -> Void = {}
    let saver = WsSaver()
    /// 주소가 가리킨 탭 — 보관본에 아직 없으면 새로 읽은 다음에 고른다
    @ObservationIgnored private var want: String?
    @ObservationIgnored private var poll: Task<Void, Never>?

    init(_ id: String, tab: String?) {
        self.id = id
        self.tab = tab
        want = tab
        let user = FTSession.shared.user?.id ?? ""
        if Self.kept.user != user { Self.kept = (user, [:]) }
        if let old = Self.kept.files[id] { set(old) }
        saver.onRow = { [weak self] sheet, row in self?.patch(sheet, row); self?.changed() }
        saver.onReload = { [weak self] in Task { await self?.load() } }
    }

    var sheet: WsSheet? { view?.sheets.first { $0.name == tab } }
    /// 줄을 넣고 지울 수 있나(내 담당 줄만 받았으면 못 한다)
    var canAdd: Bool { sheet?.canEdit == true && view?.limited == false }
    func put(_ row: WsRow, _ c: Int, _ v: String) { if let sheet { saver.put(id, sheet, row, c, v) } }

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
        // 저장하는 중에 온 옛 자료로는 덮지 않는다
        if saver.idle, tries == 0 || view == nil || view?.file.fetched != next.file.fetched { withAnimation(view == nil ? .ftOut(0.3) : nil) { set(next) } }
        want = nil
        guard next.checking || !saver.idle, tries < 6 else { return }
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
        guard let sheet else { rows = []; live = []; done = []; choices = []; main = nil; return }
        let today = CalDay.today
        main = sheet.mainChoice
        choices = sheet.shown.filter { sheet.op($0) == .choice && !sheet.options($0).isEmpty }.sorted { a, b in a == main && b != main }
        live = sheet.rows.filter { r in r.cells.indices.contains { c in let t = r.trimmed(c); return !t.isEmpty && t.lowercased() != "false" && sheet.op(c) != .auto } }
        // 끝난 줄 = 상태가 끝남 · 상태 칸이 없는 시트(배정표)는 날짜가 지났고 체크도 다 된 줄
        if let sc = sheet.col(.status) { done = Set(live.filter { WsText.isDone($0.cell(sc)) }.map(\.r)) }
        else if let dc = sheet.col(.date) {
            let checks = sheet.headers.indices.filter { sheet.op($0) == .check }
            done = Set(live.filter { r in CalDay(sheet.day(r, dc, today)).map { $0 < today } == true && checks.allSatisfy { sheet.isOn($0, r.cell($0)) } }.map(\.r))
        } else { done = [] }

        let term = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), number = term.filter(\.isNumber)
        let digits = number.count >= 4 && number.count == term.filter { !$0.isWhitespace && $0 != "-" }.count
        rows = live.filter { r in
            if !term.isEmpty, !r.cells.contains(where: { $0.lowercased().contains(term) || (digits && $0.filter(\.isNumber).contains(number)) }) { return false }
            if pick.contains(where: { r.trimmed($0.key) != $0.value }) { return false }
            return showDone || !pick.isEmpty || !term.isEmpty || !done.contains(r.r)
        }
        if let sort {
            let c = sort.c, op = sheet.op(c)
            let keyed = rows.map { r in (r, op == .day ? sheet.day(r, c, today) ?? "" : op == .check ? (sheet.isOn(c, r.cell(c)) ? "1" : "0") : r.trimmed(c)) }
            rows = keyed.sorted { a, b in
                if a.1.isEmpty != b.1.isEmpty { return !a.1.isEmpty }   // 빈 칸은 늘 맨 아래
                let o = a.1.localizedStandardCompare(b.1)
                return o == .orderedSame ? a.0.r < b.0.r : (o == .orderedAscending) == sort.up
            }.map(\.0)
        }
    }

    /// 저장된 줄로 바꾼다(없던 줄이면 맨 아래에)
    func patch(_ name: String, _ row: WsRow) {
        guard var next = view, let s = next.sheets.firstIndex(where: { $0.name == name }) else { return }
        if let i = next.sheets[s].rows.firstIndex(where: { $0.r == row.r }) { next.sheets[s].rows[i] = row } else { next.sheets[s].rows.append(row) }
        set(next)
    }
}
