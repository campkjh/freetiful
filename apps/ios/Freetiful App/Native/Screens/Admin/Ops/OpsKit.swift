import Charts
import SwiftUI

// 운영 · 분석 화면이 함께 쓰는 조각 — 기간 · 고르기 칩 · 앞뒤 줄로 넘기기 · 꾹 누르기와 줄 밀기 · 반려 창

enum OpsText {
    static let roles = ["general": "고객", "user": "고객", "pro": "사회자", "business": "비즈", "admin": "관리자", "planner": "플래너"]
    static func role(_ r: String?) -> String { roles[r ?? ""] ?? r.flatMap { $0.isEmpty ? nil : $0 } ?? "고객" }
    static func clock(_ d: Date?) -> String { FTDate.text(d, "HH:mm") }
    /// 12.4%
    static func pct1(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    static func won(_ v: Double) -> String { AdText.won(Int(v.rounded())) }
    /// 12월 25일
    static func md(_ ymd: String) -> String { let p = ymd.prefix(10).split(separator: "-").compactMap { Int($0) }; return p.count == 3 ? "\(p[1])월 \(p[2])일" : ymd }
    static func dot(_ ymd: String) -> String { let p = ymd.prefix(10).split(separator: "-").compactMap { Int($0) }; return p.count == 3 ? "\(p[1]).\(p[2])" : ymd }
    static func add(_ ymd: String, _ days: Int) -> String { AdText.date(ymd).map { AdText.ymd($0.addingTimeInterval(Double(days) * 86_400)) } ?? ymd }
    /// 찾기 — 빈칸 · 하이픈 · @ 를 빼고 견준다
    static func flat(_ s: String?) -> String { (s ?? "").replacingOccurrences(of: "[\\s@-]+", with: "", options: .regularExpression).lowercased() }
    @MainActor static func copy(_ text: String, _ done: String) { UIPasteboard.general.string = text; FTHaptic.success(); FTToast.show(done) }
    /// 서버가 한국말로 까닭을 주면 그 글, 아니면 정해 둔 글
    static func fail(_ error: Error, _ fallback: String) -> String? {
        guard let text = error.ftMessage else { return nil }
        return text.range(of: "[가-힣]", options: .regularExpression) != nil ? text : fallback
    }
    /// 서버에 보낼 기간(한국 날짜 경계) — 오늘까지면 끝은 안 보낸다(지금까지)
    static func query(_ r: AdRange) -> AdAPI.Query {
        var q: AdAPI.Query = [:]
        if let from = AdText.date(r.from) { q["from"] = FTDate.isoString(from) }
        if !r.to.isEmpty, r.to < AdText.ymd(), let to = AdText.date(r.to) { q["to"] = FTDate.isoString(to.addingTimeInterval(86_400 - 0.001)) }
        return q
    }
}

// MARK: - 기간

enum OpsRange {
    typealias Preset = (key: String, name: String, range: AdRange)
    static var today: Preset { ("today", "오늘", .day(AdText.ymd())) }
    static var yesterday: Preset { ("yesterday", "어제", .day(AdText.ymd(daysAgo: 1))) }
    static var d7: Preset { ("d7", "최근 7일", .last(7)) }
    static var d30: Preset { ("d30", "최근 30일", .last(30)) }
    static var d90: Preset { ("d90", "최근 90일", .last(90)) }
    static var month: Preset { ("thisMonth", "이번 달", .month(0)) }
    static var all: Preset { ("all", "전체", .all) }
    /// 주소의 from · to(직접 고른 날) 또는 r(바로가기) — 하루만 있으면 그날 하루
    static func of(_ open: AdOpen, _ presets: [Preset], _ base: Preset) -> AdRange {
        let from = open["from"], to = open["to"]
        if !from.isEmpty || !to.isEmpty { return AdRange(from: from.isEmpty ? to : from, to: to.isEmpty ? from : to) }
        return (presets.first { $0.key == open["r"] } ?? base).range
    }
    static func text(_ r: AdRange, _ presets: [Preset]) -> String {
        if let hit = presets.first(where: { $0.range == r }) { return hit.name }
        guard AdLook.desk, !r.isAll else { return r.text }
        func md(_ s: String) -> String { AdText.date(s).map { FTDate.text($0, "M.d") } ?? "" }
        return r.day.map(md) ?? "\(md(r.from))~\(md(r.to))"
    }
}

/// 기간 칩 — 화면마다 바로가기와 기본 기간이 다르다(늘 지금 기간을 보여 준다)
struct OpsRangeChip: View {
    @Binding var range: AdRange
    let presets: [OpsRange.Preset]
    let base: OpsRange.Preset
    var note: String?
    /// 맥 조절 칸의 묶음 이름과 ⓘ
    var name = "기간"
    var help: String?
    @State private var picking = false
    @Environment(\.adFilterLook) private var look

    var body: some View {
        if AdLook.desk, look == .rail { DARange(title: name, help: help, range: $range, presets: presets.map { ($0.name, $0.range) }) }
        else if AdLook.desk, look == .set { DASetChip(range.isAll ? "전체 기간" : OpsRange.text(range, presets), range == base.range ? nil : { range = base.range }) }
        else { chip }
    }
    private var chip: some View {
        Menu {
            Picker("기간", selection: Binding(get: { presets.firstIndex { $0.range == range } ?? -1 }, set: { i in if presets.indices.contains(i) { FTHaptic.select(); range = presets[i].range } })) {
                ForEach(presets.indices, id: \.self) { Text(presets[$0].name).tag($0) }
            }
            Divider()
            Button("날짜 직접 고르기", systemImage: "calendar") { picking = true }
        } label: { AdChipLabel(text: OpsRange.text(range, presets), on: range != base.range, arrow: true) }
            .accessibilityLabel("기간").accessibilityValue(OpsRange.text(range, presets))
            .ftSheet(isPresented: $picking) { OpsRangeSheet(range: range, note: note) { range = $0 } }
    }
}
private struct OpsRangeSheet: View {
    @State private var from: Date
    @State private var to: Date
    let note: String?
    let done: (AdRange) -> Void
    @Environment(\.ftDismissSheet) private var dismiss
    init(range: AdRange, note: String?, done: @escaping (AdRange) -> Void) {
        _from = State(initialValue: AdText.date(range.from) ?? AdText.date(AdText.ymd(daysAgo: 6)) ?? Date())
        _to = State(initialValue: AdText.date(range.to) ?? Date())
        self.note = note; self.done = done
    }
    var body: some View {
        FTSheet("기간 고르기", desc: note) {
            VStack(spacing: 4) {
                DatePicker("시작한 날", selection: $from, in: ...Date(), displayedComponents: .date)
                DatePicker("끝난 날", selection: $to, in: min(from, Date())...Date(), displayedComponents: .date)
            }
            .font(.ft(16, .semibold)).foregroundStyle(Color.ftInk2)
            .environment(\.locale, Locale(identifier: "ko_KR")).environment(\.timeZone, FTDate.seoul)
            .frame(minHeight: 100)
            .onChange(of: from) { _, day in if to < day { to = day } }
        } footer: {
            FTButton("보기") { done(AdRange(from: AdText.ymd(from), to: AdText.ymd(max(from, to)))); dismiss() }
        }
    }
}

// MARK: - 고르기 칩

struct OpsOption: Identifiable, Equatable {
    let id: String
    let title: String
    /// 칩에 쓰는 짧은 이름
    var short: String?
    /// 메뉴 안의 회색 한 줄
    var sub: String?
    init(_ id: String, _ title: String, short: String? = nil, sub: String? = nil) { self.id = id; self.title = title; self.short = short; self.sub = sub }
}
/// 하나 고르기(시스템 메뉴 · 줄마다 회색 설명을 달 수 있다). 첫 값이 고르지 않은 상태
struct OpsMenuChip: View {
    let title: String
    @Binding var value: String
    let options: [OpsOption]
    /// 고르지 않은 때에도 첫 값의 이름을 보인다
    var always = false
    private var now: OpsOption? { options.first { $0.id == value } }
    private var on: Bool { value != options.first?.id }
    var body: some View {
        Menu {
            ForEach(options) { option in
                Toggle(isOn: Binding(get: { value == option.id }, set: { _ in FTHaptic.select(); value = option.id })) {
                    Text(option.title)
                    if let sub = option.sub { Text(sub) }
                }
            }
        } label: { AdChipLabel(text: on || always ? now?.short ?? now?.title ?? title : title, on: on, arrow: true) }
            .accessibilityLabel(title).accessibilityValue(now?.title ?? "")
    }
}
/// 상태처럼 몇 개 안 되는 것 — 칩을 바로 누른다(이름 옆에 수)
struct OpsChoices: View {
    let options: [(id: String, title: String, count: Int?)]
    @Binding var value: String
    var body: some View {
        ForEach(options, id: \.id) { option in
            Button { guard value != option.id else { return }; FTHaptic.select(); value = option.id } label: {
                AdChipLabel(text: option.title + (option.count.map { " \($0.comma)" } ?? ""), on: value == option.id)
            }
            .buttonStyle(.plain).accessibilityAddTraits(value == option.id ? .isSelected : [])
        }
    }
}

// MARK: - 상세

/// 상세 맨 위 — 큰 글 한 줄 · 회색 한 줄 … 이름표
struct OpsHero: View {
    let title: String
    var sub: String?
    var tag: AdTag?
    /// 맥 — 회색 한 줄이 큰 글 위에
    var under = false
    var body: some View {
        if AdLook.desk { desk } else { phone }
    }
    /// 맥 — 웹 ad3-hero(19/700 · 13)
    private var desk: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if under, let sub { Text(sub).ft(13, .regular, DA.mute) }
                Text(title).ft(19, .bold, DA.ink, lh: 1.35, ls: -0.57).monospacedDigit()
                if !under, let sub, !sub.isEmpty { Text(sub).ft(13, .regular, DA.mute, lh: 1.4) }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            tag
        }
    }
    private var phone: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).ft(24, .bold, .ftInk, lh: 1.33)
                if let sub, !sub.isEmpty { Text(sub).ft(15, .medium, .ftSub, lh: 1.47) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            tag.padding(.top, 6)
        }
    }
}
/// 까닭을 굵게 적은 알림 칸
struct OpsReason: View {
    let title: String
    var text: String?
    var tone: AdTone = .orange
    var body: some View {
        if AdLook.desk { OpsSay(title: title, text: text, bad: tone == .red) } else { phone }
    }
    private var phone: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).ft(15, .bold, tone.fg, lh: 1.47)
            if let text, !text.isEmpty { Text(text).ft(14, .medium, tone.fg, lh: 1.5) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(tone.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
/// 있던 줄은 그대로인데 새로 받지 못했을 때
struct OpsRetry: View {
    let what: String
    let retry: () async -> Void
    var body: some View {
        if AdLook.desk { OpsErr(what: what, retry: retry) } else { phone }
    }
    private var phone: some View {
        HStack(spacing: 10) {
            Text("\(what) 새로 불러오지 못했어요").ft(14, .semibold, AdTone.orange.fg, lh: 1.43)
            Spacer(minLength: 0)
            FTPill(title: "다시 불러오기") { Task { await retry() } }
        }
        .padding(14).background(AdTone.orange.bg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

@MainActor
enum OpsStep {
    /// 상세 머리의 ⌃ ⌄ — 목록으로 돌아가지 않고 앞뒤 줄로
    static func items<Row>(_ list: AdList<Row>, _ at: Binding<String>) -> [FTBarItem] {
        // 맥은 상세 머리에 ↑ ↓ 가 이미 있다
        guard !AdLook.desk, list.rows.count > 1, let i = list.rows.firstIndex(where: { $0.id == at.wrappedValue }) else { return [] }
        func go(_ n: Int) {
            guard list.rows.indices.contains(n) else { return }
            withAnimation(.easeOut(duration: 0.2)) { at.wrappedValue = list.rows[n].id }
            if n >= list.rows.count - 3 { Task { await list.more() } }
        }
        return [FTBarItem("prev", .symbol("chevron.up"), "앞 줄", enabled: i > 0) { go(i - 1) },
                FTBarItem("next", .symbol("chevron.down"), "다음 줄", enabled: i < list.rows.count - 1) { go(i + 1) }]
    }
}

// MARK: - 줄에서 바로 하기

struct OpsAct: Identifiable {
    let id: String
    let symbol: String
    var main = false
    /// 줄을 밀었을 때도 나오는가(아니면 꾹 누르기에만)
    var swipe = true
    let run: () -> Void
    init(_ title: String, _ symbol: String, main: Bool = false, swipe: Bool = true, run: @escaping () -> Void) { id = title; self.symbol = symbol; self.main = main; self.swipe = swipe; self.run = run }
}
extension View {
    /// 줄을 꾹 누르면 시스템 메뉴, 왼쪽으로 밀면(iOS 27) 시스템 단추
    @ViewBuilder func opsActs(_ acts: [OpsAct]) -> some View {
        // 줄에는 바탕이 없어 그대로 들어 올리면 뒤가 비친다 — 미리보기는 흰 판에
        let held = contextMenu { ForEach(acts) { act in Button(act.id, systemImage: act.symbol, action: act.run) } } preview: { padding(16).frame(width: 360).background(Color.white) }
        if #available(iOS 27.0, *) {
            held.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                ForEach(acts.filter(\.swipe)) { act in Button(act.id, systemImage: act.symbol, action: act.run).tint(act.main ? Color.ftBlue : .ftHint) }
            }
        } else { held }
    }
    /// 위 줄 밀기가 통하는 자리(목록 화면 바깥에 한 번)
    @ViewBuilder func opsSwipes() -> some View {
        if #available(iOS 27.0, *) { swipeActionsContainer() } else { self }
    }
}

// MARK: - 그래프

extension View {
    /// 막대를 누르거나 옆으로 끌면 그 막대를 고른다 — 시스템 고르기(chartXSelection)는 가볍게 누르거나 바로 끌면 잡히지 않아 직접 붙였다. 위아래로 밀면 화면이 그대로 움직인다
    func opsScrub(_ chosen: Binding<String?>) -> some View {
        chartOverlay { chart in
            GeometryReader { box in
                let pick: (CGFloat) -> Void = { x in
                    guard let plot = chart.plotFrame, let id = chart.value(atX: x - box[plot].minX, as: String.self), id != chosen.wrappedValue else { return }
                    FTHaptic.select()
                    chosen.wrappedValue = id
                }
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { pick($0.x) }
                    .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { g in if abs(g.translation.width) > abs(g.translation.height) { pick(g.location.x) } })
            }
        }
    }
}

// MARK: - 모두 받아 앱에서 거르는 목록(미션 신청 · 화면별 방문)

/// 서버가 한 번에 다 주는 목록 — 거르기 · 찾기를 바꾸면 받아 둔 것에서 바로 고르고, 당기거나 기간이 바뀌면 새로 받는다
@MainActor @Observable
final class OpsAll<Row: Identifiable> where Row.ID == String {
    private(set) var rows: [Row] = []
    private(set) var extra = J.null
    private(set) var loaded = false
    @ObservationIgnored private var net: String?
    @ObservationIgnored private var view: String?

    func part(net: String = "", view: String, load: () async throws -> (rows: [Row], extra: J), keep: (Row) -> Bool) async throws -> AdPart<Row> {
        if self.net != net || self.view == view {
            let got = try await load()
            try Task.checkCancellation()
            rows = got.rows; extra = got.extra; loaded = true; self.net = net
        }
        self.view = view
        let shown = rows.filter(keep)
        return AdPart(rows: shown, total: shown.count, extra: extra)
    }
    subscript(_ id: String) -> Row? { rows.first { $0.id == id } }
    func patch(_ id: String, _ change: (inout Row) -> Void) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[i])
    }
}

// MARK: - 반려

/// 까닭을 적어 반려하는 창 — 성공해야 닫힌다
struct OpsReject: View {
    let title: String
    let desc: String
    let placeholder: String
    let picks: [String]
    /// 됐으면 true
    let send: (String) async -> Bool
    let close: () -> Void
    @State private var note = ""
    @State private var busy = false
    private var clean: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func ask(_ title: String, _ desc: String, placeholder: String, picks: [String], send: @escaping (String) async -> Bool) {
        FTDialog.present { close in OpsReject(title: title, desc: desc, placeholder: placeholder, picks: picks, send: send) { close(nil) } }
    }
    var body: some View {
        FTSheet(title, desc: desc) {
            if AdLook.desk { desk } else { VStack(alignment: .leading, spacing: 14) {
                FTTextArea("반려하는 까닭", placeholder, text: $note, minLines: 3, limit: 300, required: true)
                FTFlow(gap: 8, lineGap: 8) { ForEach(picks, id: \.self) { pick in FTChip(title: pick, on: note == pick) { note = pick } } }
            } }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary, enabled: !busy, action: close)
                FTButton("반려하기", loading: busy, enabled: !clean.isEmpty) { Task { busy = true; let ok = await send(clean); busy = false; if ok { close() } } }
            }
        }
    }
    private var desk: some View {
        VStack(alignment: .leading, spacing: 14) {
            DAField("반려하는 까닭", required: true, count: "\(note.count)/300") { OpsArea(placeholder, Binding(get: { note }, set: { note = String($0.prefix(300)) }), first: true) }
            FTFlow(gap: 6, lineGap: 6) { ForEach(picks, id: \.self) { pick in OpsPickChip(title: pick, on: note == pick) { note = pick } } }
        }
    }
}
