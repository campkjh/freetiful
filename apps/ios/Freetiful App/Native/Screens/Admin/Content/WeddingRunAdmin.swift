import SwiftUI

/// 웨딩런 한 판(GET /game/wedding-run/admin/scores)
struct CnRun: Identifiable {
    let id: String
    let nickname: String
    let who: String
    let score: Int
    let segment: Int
    let arrived: Bool
    let laps: Int
    let ms: Int
    let hearts: Int
    let envelopes: Int
    let rate: Double
    let rateText: String
    let createdAt: Date?
    var hidden: Bool
    var reason: String
    var playerHidden: Bool
    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; nickname = j.nickname.str; who = j.playerNickname.text ?? j.nickname.str; score = j.score.int; segment = j.segment.int; arrived = j.arrived.bool; laps = j.laps.int
        ms = j.durationMs.int; hearts = j.hearts.int; envelopes = j.envelopes.int; rate = j.scorePerSec.d ?? 0; rateText = j.scorePerSec.str; createdAt = j.createdAt.date
        hidden = j.hiddenAt.text != nil; reason = j.hiddenReason.str; playerHidden = j.playerHiddenAt.text != nil
    }
    private static let places = ["서울", "종로", "경복궁", "상견례", "드레스 매장", "가전 매장", "웨딩플래너 상담", "빈 웨딩홀", "하객 웨딩홀", "비행기", "발리", "신혼집"]
    private static let whys: [String: (String, String)] = [
        "auto:many-laps": ("완주 3번 이상", "한 판에 세 번 넘게 완주했어요"),
        "auto:long-run": ("12분 넘게 무사고", "12분이 넘도록 한 번도 부딪히지 않았어요"),
        "auto:high-collect": ("너무 많이 모음", "달린 거리에 비해 하트와 봉투를 너무 많이 모았어요"),
        "auto:high-rate": ("초당 점수가 너무 높음", "1초에 얻을 수 있는 점수보다 높아요"),
    ]
    /// 저절로 보류된 판
    var held: Bool { hidden && reason.hasPrefix("auto:") }
    var tag: AdTag { playerHidden ? AdTag("플레이어 숨김", .red) : held ? AdTag("보류", .orange) : hidden ? AdTag("숨김") : AdTag("순위에 있음", .green) }
    var why: String { Self.whys[reason]?.0 ?? reason.replacingOccurrences(of: "^(admin|auto):?", with: "", options: .regularExpression) }
    var whyMore: String? { Self.whys[reason]?.1 }
    var road: String { (laps > 0 ? "완주 \(laps)번 · " : "") + (Self.places.indices.contains(segment) ? Self.places[segment] : "\(segment + 1)번째 구간") }
    var time: String { let s = Int((Double(ms) / 1000).rounded()); return String(format: "%d분 %02d초", s / 60, s % 60) }
}

/// 웨딩런 기록 확인 — 사람이 내기 어려운 판은 저절로 보류된다. 순위에 반영 · 보류 유지 · 플레이어 숨기기
struct CnRunPage: View {
    private static let about = "사람이 내기 어려운 기록은 저절로 보류돼요. 확인해서 순위에 반영하거나 계속 숨겨 두면 돼요."
    static let tabs: [(id: String, title: String, q: AdAPI.Query)] = [
        ("auto", "확인할 판", ["hidden": "auto", "sort": "recent"]), ("hidden", "숨긴 판", ["hidden": "1", "sort": "recent"]), ("top", "점수 높은 판", ["hidden": "0", "sort": "top"]),
        ("long", "오래 달린 판", ["hidden": "0", "sort": "long"]), ("recent", "최근 판", ["sort": "recent"]),
    ]
    @State private var desk = CnRunDesk()
    @State private var tab: String
    private let opening: String

    init(_ open: AdOpen) { _tab = State(initialValue: open.or("tab", "auto")); opening = open["open"] }

    var body: some View {
        let list = desk.list, q = Self.tabs.first { $0.id == tab }?.q ?? Self.tabs[0].q
        AdListPage("웨딩런 기록", list: list, key: tab,
                   fetch: { page, limit in AdPart(try await FTAPI.get("/game/wedding-run/admin/scores", q.merging(["page": page, "limit": limit]) { a, _ in a }, fresh: true), CnRun.init) },
                   unit: "판", open: opening, empty: tab == "auto" ? "확인할 판이 없어요" : "기록이 없어요",
                   blank: AdLook.desk && tab == "auto" ? FTEmpty("확인할 판이 없어요", "이상한 기록이 오면 여기에 모여요", button: "점수 높은 판 보기") { tab = "top" } : nil,
                   cols: AdLook.desk ? ContentCols.runs(desk, leaving: tab == "auto") : []) {
            AdFilterBar {
                CnChoices(options: Self.tabs.map { ($0.id, $0.title, $0.id == tab && list.loaded && !list.busy ? list.total : nil) }, value: $tab, title: "볼 기록", help: Self.about, base: "auto")
                CnChipHelp(Self.about)
            }
        } row: { r in
            row(r).cnActs([
                r.hidden ? CnAct("순위에 반영하기", "checkmark.circle", swipe: true) { run { await desk.publish(r, leaving: tab == "auto") } } : CnAct("순위에서 빼기", "eye.slash", swipe: true) { run { await desk.pull(r) } },
                r.held ? CnAct("보류 유지", "pause.circle", swipe: true) { run { await desk.keep(r, leaving: tab == "auto") } } : nil,
                CnAct(r.playerHidden ? "플레이어 다시 보이기" : "플레이어 숨기기", r.playerHidden ? "person" : "person.slash") { run { await desk.player(r) } },
            ])
        } detail: { id in
            CnRowDetail(id, list: list, title: "웨딩런 판", missing: "이 판을 찾지 못했어요") { r, at in CnRunDetail(run: r, desk: desk, leaving: tab == "auto", at: at) }
        }
            .cnSwipes()
    }
    private func run(_ job: @escaping () async -> Bool) { Task { _ = await job() } }

    private func row(_ r: CnRun) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) { Text(r.who).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1); r.tag }
                Text("\(r.road) · \(r.time)").ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1)
                Text("하트 \(r.hearts.comma) · 봉투 \(r.envelopes.comma) · \(CnText.stamp(r.createdAt))").ft(13, .medium, .ftHint, lh: 1.4).monospacedDigit().lineLimit(1)
                if r.hidden, !r.why.isEmpty { Text(r.why).ft(13, .semibold, r.held ? AdTone.orange.fg : .ftSub, lh: 1.4).lineLimit(1) }
                if r.hidden {
                    HStack(spacing: 8) {
                        FTPill(title: "반영", height: 34) { run { await desk.publish(r, leaving: tab == "auto") } }
                        if r.held { FTPill(title: "보류 유지", fg: .ftInk3, bg: .ftFill, height: 34) { run { await desk.keep(r, leaving: tab == "auto") } } }
                    }
                    .disabled(desk.busy).padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Text(r.score.comma).ft(16, .bold, .ftInk).monospacedDigit()
                Text("초당 \(r.rateText)").ft(13, .medium, .ftHint).monospacedDigit()
            }
            .fixedSize()
        }
    }
}

/// 처리 — 목록과 상세가 같은 것을 쓴다. 됐으면 true
@MainActor @Observable
final class CnRunDesk {
    let list = AdList<CnRun>(limit: 50)
    private(set) var busy = false

    private func post(_ id: String, _ what: String, _ hidden: Bool, _ reason: String) async throws {
        _ = try await FTAPI.post("/game/wedding-run/admin/scores/\(FTRoutes.escape(id))/\(what)", ["hidden": hidden, "reason": reason] as [String: Any])
    }
    private func done(refresh: Bool = true) async {
        AdBadge.shared.recount()
        if refresh { await list.refresh(first: 50) }
    }
    private func job(_ run: () async throws -> Bool) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do { return try await run() } catch { CnText.oops(error, "처리하지 못했어요. 잠시 뒤 다시 눌러 주세요"); return false }
    }
    private func back(_ run: @escaping () async throws -> Void) -> () async -> Void {
        { do { try await run(); FTToast.show("되돌렸어요"); AdBadge.shared.recount(); await self.list.again() } catch { CnText.oops(error, "되돌리지 못했어요") } }
    }
    private func leave(_ r: CnRun) async {
        withAnimation(.ftSpring) { list.remove(r.id) }
        await done(refresh: list.rows.isEmpty)
    }

    func publish(_ r: CnRun, leaving: Bool) async -> Bool {
        await job {
            try await post(r.id, "hide", false, "운영 확인: 반영")
            CnUndo.show("\(r.who)님 \(r.score.comma)점을 순위에 반영했어요", undo: back { try await self.post(r.id, "hide", true, "운영 확인: 반영 되돌림") })
            list.patch(r.id) { $0.hidden = false; $0.reason = "" }
            if leaving { await leave(r) } else { await done() }
            return true
        }
    }
    func keep(_ r: CnRun, leaving: Bool) async -> Bool {
        await job {
            try await post(r.id, "hide", true, "운영 확인: 보류 유지")
            FTToast.show("계속 숨겨 둘게요. 숨긴 판에서 다시 볼 수 있어요")
            list.patch(r.id) { $0.hidden = true; $0.reason = "운영 확인: 보류 유지" }
            if leaving { await leave(r) } else { await done() }
            return true
        }
    }
    func pull(_ r: CnRun) async -> Bool {
        await job {
            try await post(r.id, "hide", true, "운영 확인: 숨김")
            CnUndo.show("이 판을 순위에서 뺐어요", undo: back { try await self.post(r.id, "hide", false, "운영 확인: 되돌림") })
            list.patch(r.id) { $0.hidden = true; $0.reason = "운영 확인: 숨김" }
            await done()
            return true
        }
    }
    func player(_ r: CnRun) async -> Bool {
        let on = !r.playerHidden
        if on { guard await FTDialog.ask("\(r.who)님을 숨길까요?", "이 사람의 모든 기록이 순위에서 빠져요.", ok: "플레이어 숨기기") else { return false } }
        return await job {
            try await post(r.id, "player", on, on ? "운영 확인: 웨딩런 기록 이상" : "운영 확인: 숨김 풀기")
            CnUndo.show(on ? "플레이어를 숨겼어요" : "플레이어를 다시 보이게 했어요", undo: back { try await self.post(r.id, "player", !on, "운영 확인: 되돌림") })
            list.patch(r.id) { $0.playerHidden = on }
            await done()
            return true
        }
    }
}

private struct CnRunDetail: View {
    let run: CnRun
    let desk: CnRunDesk
    /// 확인할 판 — 처리하면 목록에서 빠지고 다음 판으로
    let leaving: Bool
    @Binding var at: String
    @State private var others: [CnRun]?
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav

    var body: some View {
        let r = run
        AdDetail("웨딩런 판", items: CnStep.items(desk.list, $at),
                 menu: [FTMenuItem(r.playerHidden ? "플레이어 다시 보이기" : "플레이어 숨기기(모든 기록)", symbol: r.playerHidden ? "person" : "person.slash", danger: !r.playerHidden) { Task { _ = await desk.player(r) } }]) {
            CnHero(title: r.who, sub: CnText.stamp(r.createdAt), tag: r.tag)
            if r.hidden, !r.why.isEmpty {
                if AdLook.desk { CnWhyNote(title: r.why, text: r.whyMore).daJoin() } else { AdNote([r.why, r.whyMore].compactMap { $0 }.joined(separator: "\n"), .orange) }
            }
            AdStats([AdStat("점수", r.score, unit: "점"), AdStat("달린 시간", Int((Double(r.ms) / 1000).rounded()), unit: "초", sub: r.time), AdStat("초당 점수", r.rate, decimals: 1)], columns: 3)
                .inLine().daJoin(bottom: 20)
            AdSec("달린 기록") {
                AdInfo([.init("간 곳", r.road), .init("도착", r.arrived ? "신혼집까지 갔어요" : "중간에 멈췄어요"), .init("하트", "\(r.hearts.comma)개"), .init("봉투", "\(r.envelopes.comma)개"),
                        .init("그때 닉네임", r.nickname == r.who ? nil : r.nickname)])
            }
            rest
        } foot: {
            if r.held { FTButton("보류 유지", .secondary, enabled: !desk.busy) { act { await desk.keep(r, leaving: leaving) } } }
            if r.hidden { FTButton("순위에 반영하기", enabled: !desk.busy) { act { await desk.publish(r, leaving: leaving) } } }
            else { FTButton("순위에서 빼기", .secondary, enabled: !desk.busy) { Task { _ = await desk.pull(r) } } }
        }
        .task(id: r.id) {
            others = nil
            let j = try? await FTAPI.get("/game/wedding-run/admin/scores", ["playerOf": r.id, "sort": "top", "limit": 6], fresh: true)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.18)) { others = Array((j?.rows.compactMap(CnRun.init) ?? []).filter { $0.id != r.id }.prefix(5)) } }
        }
    }

    @ViewBuilder private var rest: some View {
        AdSec("이 플레이어의 다른 판", count: others.map { "\($0.count)" }) {
            if let others {
                if others.isEmpty { if AdLook.desk { Text("이 판뿐이에요").ft(13.5, .regular, DA.mute) } else { Text("이 판뿐이에요").ft(15, .medium, .ftHint) } }
                else if AdLook.desk { deskOthers(others) } else {
                    VStack(spacing: 0) {
                        ForEach(others) { x in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) { Text("\(x.score.comma)점").ft(15, .semibold, .ftInk).monospacedDigit(); x.tag; Spacer(minLength: 0); Text(CnText.stamp(x.createdAt)).ft(13, .medium, .ftHint).monospacedDigit() }
                                Text("\(x.road) · \(x.time)").ft(14, .medium, .ftSub, lh: 1.43)
                            }
                            .padding(.vertical, 10)
                        }
                    }
                }
            } else { FTSkeleton(nil, 64, radius: 14) }
        }
    }
    /// 맥 — 점수 · 이름표 / 간 곳 … 때
    private func deskOthers(_ list: [CnRun]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, x in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) { DA1("\(x.score.comma)점").monospacedDigit(); x.tag.small() }
                        DA2("\(x.road) · \(x.time)")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(CnText.stamp(x.createdAt)).ft(12.5, .regular, DA.mute).monospacedDigit().fixedSize()
                }
                .padding(.vertical, 8).frame(minHeight: 48)
                .overlay(alignment: .top) { if i > 0 { Rectangle().fill(DA.line).frame(height: 1) } }
            }
        }
    }
    private func act(_ job: @escaping () async -> Bool) {
        let ids = desk.list.rows.map(\.id), i = ids.firstIndex(of: run.id)
        let next = i.flatMap { i in ids.indices.contains(i + 1) ? ids[i + 1] : i > 0 ? ids[i - 1] : nil }
        Task {
            guard await job(), leaving else { return }
            if let next { withAnimation(.easeOut(duration: 0.2)) { at = next } } else if let pane { pane.close() } else { nav.pop() }
        }
    }
}

/// 맥 — 보류된 까닭(굵은 첫 줄 + 설명)
private struct CnWhyNote: View {
    let title: String
    var text: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).ft(13.5, .semibold, Color(ft: 0xA84B06), lh: 1.6)
            if let text { Text(text).ft(13.5, .regular, Color(ft: 0xA84B06), lh: 1.6) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(ft: 0xFFF2E6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
