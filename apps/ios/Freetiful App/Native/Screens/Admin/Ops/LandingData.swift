import SwiftUI

/// 유입을 보는 세 화면
enum OpsLanding: String, CaseIterable {
    case quick = "quick-match", wedding = "wedding-mc", corporate = "corporate-mc"
    /// 신청을 부르는 말
    var conv: String { self == .quick ? "견적 요청" : "견적 신청" }
    var asked: String { self == .corporate ? "문의 접수" : "의뢰 완료" }
}

struct OpsBucket { let key: String; let visits: Int; let conversions: Int }
/// 한 기간의 유입(GET /admin/landing-analytics) — 화면 하나만 물으니 pages 는 한 줄
struct OpsInflow {
    let visits: Int
    let conversions: Int
    let rate: Double
    let bySource: [OpsBucket]
    let byMedium: [OpsBucket]
    let byCampaign: [OpsBucket]
    let daily: [String: (visits: Int, conversions: Int)]

    init(_ j: J) {
        func buckets(_ rows: J) -> [OpsBucket] { rows.arr.map { OpsBucket(key: $0.key.str, visits: $0.visits.int, conversions: $0.conversions.int) } }
        let page = j.pages[0]
        visits = j.totalVisits.int; conversions = j.totalConversions.int; rate = page.rate.d ?? 0
        bySource = buckets(page.bySource); byMedium = buckets(page.byMedium); byCampaign = buckets(page.byCampaign)
        daily = Dictionary(j.daily.arr.map { ($0["date"].str, ($0.visits.int, $0.conversions.int)) }, uniquingKeysWith: { a, _ in a })
    }
    var cvr: String { visits > 0 ? OpsText.pct1(Double(conversions) / Double(visits)) : "—" }
}

/// 방문 한 건(GET /admin/landing-analytics/recent)
struct OpsVisit: Identifiable {
    let id: String
    let source: String
    let from: String
    let name: String
    let contact: Bool
    let at: Date?
    let day: String
    let converted: Bool
    /// 의뢰 · 연결 · 결제 — nil 이면 이어진 기록을 찾지 못한 것
    let steps: [(yes: String, no: String, on: Bool?, tone: AdTone)]

    init?(_ j: J, asked: String) {
        guard let id = j.id.text else { return nil }
        func flag(_ v: J) -> Bool? { v.b }
        self.id = id
        source = j.source.text ?? j.referrerHost.text ?? ""
        from = [source.isEmpty ? "바로 들어옴" : OpsSource.name(source), j.medium.text, j.campaign.text].compactMap { $0 }.joined(separator: " · ")
        name = j.visitor.name.text ?? "모르는 방문자"; contact = j.visitor.kind.str == "contact"
        at = j.createdAt.date; day = AdText.ymd(j.createdAt.date ?? .distantPast); converted = j.converted.bool
        steps = [(asked, "\(asked.prefix(2)) 전", flag(j.requested) ?? converted, .blue), ("사회자 연결", "연결 전", flag(j.connected), .green), ("결제 완료", "결제 전", flag(j.paid), .dark)]
    }
}

/// 들어온 곳 이름 · 아이콘(AdminIcons.xcassets)
enum OpsSource {
    private static let names = ["instagram": "인스타그램", "facebook": "페이스북", "meta": "메타", "threads": "스레드", "naver": "네이버", "youtube": "유튜브", "tiktok": "틱톡", "kakao": "카카오",
                                "google": "구글", "daum": "다음", "직접/기타": "바로 들어옴", "(없음)": "표시 없음"]
    static func name(_ key: String) -> String { names[key.lowercased()] ?? key }
    static func icon(_ key: String) -> String? {
        let k = key.lowercased().trimmingCharacters(in: .whitespaces)
        if ["insta", "ig"].contains(k) { return "src-instagram" }
        if k == "fb" { return "src-facebook" }
        return ["instagram", "facebook", "threads", "naver", "google", "kakao", "tiktok", "meta"].first { k.contains($0) }.map { "src-\($0)" }
    }
}
struct OpsSourceIcon: View {
    let key: String
    var size: CGFloat = 28
    var body: some View {
        Group {
            if let icon = OpsSource.icon(key) { Image(icon).resizable().scaledToFit() } else {
                Text(OpsSource.name(key).prefix(1)).ft(size * 0.46, .bold, .ftSub).frame(width: size, height: size).background(Color.ftFill, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// 광고 채널 — 들어온 곳을 광고비 단위로 묶는다(메타 = 인스타 · 페북 · 스레드 한 계정)
struct OpsChannel: Identifiable {
    let id: String
    let name: String
    let sources: [String]
    static let all = [OpsChannel(id: "meta", name: "메타", sources: ["meta", "instagram", "insta", "ig", "facebook", "fb", "threads"]), OpsChannel(id: "naver", name: "네이버", sources: ["naver"]),
                      OpsChannel(id: "google", name: "구글", sources: ["google"]), OpsChannel(id: "kakao", name: "카카오", sources: ["kakao"]), OpsChannel(id: "tiktok", name: "틱톡", sources: ["tiktok"])]
}
struct OpsAdRow: Identifiable {
    let id: String
    let name: String
    var daily = 0, visits = 0, conversions = 0, spend = 0
    /// 신청 1건 · 방문 1회에 든 돈
    var perConversion: Double? { conversions > 0 && spend > 0 ? Double(spend) / Double(conversions) : nil }
    var perVisit: Double? { visits > 0 && spend > 0 ? Double(spend) / Double(visits) : nil }
}

/// 달력 — 그달 1일 · 말일, 앞뒤 달 칸을 채운 날들
struct OpsMonth {
    let id: String
    let no: Int
    let first: String
    let last: String
    let cells: [String]
    init(_ m: String) {
        let cal = FTDate.calendar, start = AdText.date("\(m)-01") ?? Date()
        let count = cal.range(of: .day, in: .month, for: start)?.count ?? 30, lead = cal.component(.weekday, from: start) - 1
        id = m; no = cal.component(.month, from: start); first = "\(m)-01"; last = "\(m)-\(String(format: "%02d", count))"
        let begin = OpsText.add(first, -lead)
        cells = (0..<((lead + count + 6) / 7 * 7)).map { OpsText.add(begin, $0) }
    }
    var before: OpsMonth { OpsMonth(String(OpsText.add(first, -1).prefix(7))) }
}

// MARK: - 자료

@MainActor @Observable
final class LandingModel {
    struct Now { let today: OpsInflow; let yesterday: OpsInflow }
    /// 달력 칸(앞뒤 달 포함) · 1일~말일 · 지난달 같은 기간 · 하루 광고비
    struct Month { let days: [String: (visits: Int, conversions: Int)]; let exact: OpsInflow; let before: OpsInflow; var spend: [String: Int] }
    struct Span { let key: AdRange; let stat: OpsInflow; let visits: [OpsVisit] }

    let page: OpsLanding
    var month: String
    private(set) var range: AdRange
    private(set) var now: Now?
    private(set) var span: Span?
    private(set) var errors: Set<String> = []
    private(set) var saving = false
    /// 쓰는 대로 비용이 다시 계산된다. 저장 전에는 이 화면에서만
    private var drafts: [String: [String: Int]] = [:]
    private var months: [String: Month] = [:]
    /// 달력에서 하루를 골랐다 풀면 돌아갈 기간
    @ObservationIgnored private var wideRange: AdRange

    static var presets: [OpsRange.Preset] { [OpsRange.d7, OpsRange.d30, OpsRange.d90, OpsRange.all] }

    init(_ page: OpsLanding, _ open: AdOpen) {
        self.page = page
        month = open["m"].count == 7 ? open["m"] : AdMonthChip.now
        let first = OpsRange.of(open, Self.presets, OpsRange.d30)
        range = first; wideRange = first.day == nil ? first : OpsRange.d30.range
    }

    // MARK: 받기

    private func inflow(_ r: AdRange) async throws -> OpsInflow { OpsInflow(try await AdAPI.get("/landing-analytics", query(r))) }
    private func query(_ r: AdRange) -> AdAPI.Query { OpsText.query(r).merging(["page": page.rawValue]) { a, _ in a } }
    private func run(_ what: String, _ job: () async throws -> Void) async {
        do { try await job(); errors.remove(what) } catch { if error.ftMessage != nil { errors.insert(what) } }
    }
    func loadNow() async {
        await run("now") {
            async let a = inflow(.day(AdText.ymd()))
            async let b = inflow(.day(AdText.ymd(daysAgo: 1)))
            now = try await Now(today: a, yesterday: b)
        }
    }
    func loadMonth() async {
        let c = OpsMonth(month), before = c.before, today = AdText.ymd()
        // 이번 달은 며칠치뿐이라 지난달도 같은 날까지만 견준다
        let days = month == AdMonthChip.now ? Int(today.suffix(2)) ?? 31 : 31
        let end = "\(before.id)-\(String(format: "%02d", min(days, Int(before.last.suffix(2)) ?? 28)))"
        await run("month") {
            async let grid = inflow(AdRange(from: c.cells.first ?? c.first, to: c.cells.last ?? c.last))
            async let exact = inflow(AdRange(from: c.first, to: c.last))
            async let was = inflow(AdRange(from: before.first, to: end))
            async let spend = try? AdAPI.get("/landing-analytics/ad-spend", ["month": c.id])
            let money = Dictionary((await spend ?? .null).items.arr.map { ($0.channel.str, $0.amount.int) }, uniquingKeysWith: { a, _ in a })
            months[c.id] = try await Month(days: grid.daily, exact: exact, before: was, spend: money)
        }
    }
    func loadSpan() async {
        let r = range
        await run("span") {
            async let stat = inflow(r)
            async let log = AdAPI.get("/landing-analytics/recent", query(r).merging(["limit": 150]) { a, _ in a })
            let got = try await Span(key: r, stat: stat, visits: log.data.arr.compactMap { OpsVisit($0, asked: page.asked) })
            if r == range { span = got }
        }
    }
    func reload() async {
        async let a: Void = loadNow()
        async let b: Void = loadMonth()
        async let c: Void = loadSpan()
        _ = await (a, b, c)
    }

    // MARK: 보이는 값

    var cur: OpsMonth { OpsMonth(month) }
    var data: Month? { months[month] }
    /// 지금 기간의 것만(기간을 바꾼 직후에는 아직 없다)
    var shown: Span? { span?.key == range ? span : nil }
    var picked: String? { range.day }
    var day: OpsInflow? { picked == nil ? now?.today : shown?.stat }
    var dayName: String { picked.map(OpsText.md) ?? "오늘" }
    var period: String { range.isAll ? "전체 기간" : OpsRange.text(range, Self.presets) }

    func pick(_ r: AdRange) { if r.day == nil { wideRange = r }; range = r }
    func toggle(_ day: String) { pick(picked == day ? wideRange : .day(day)) }
    func backToToday() { pick(wideRange) }

    /// 광고비는 '하루에 쓰는 돈'이라 달 누적은 날수를 곱한다. 이번 달은 오늘까지만(아직 안 온 날은 안 쓴 돈)
    var spendDays: Int {
        let c = cur, end = min(c.last, AdText.ymd())
        return end < c.first ? 0 : Int(end.suffix(2)) ?? 0
    }
    func daily(_ channel: String) -> Int { drafts[month]?[channel] ?? data?.spend[channel] ?? 0 }
    func setDaily(_ channel: String, _ amount: Int) { drafts[month, default: [:]][channel] = amount }
    private var changed: [OpsChannel] { OpsChannel.all.filter { daily($0.id) != data?.spend[$0.id] ?? 0 } }
    var dirty: Bool { data != nil && !changed.isEmpty }
    func undoSpend() { drafts[month] = nil }

    var ads: [OpsAdRow] {
        let hits = Dictionary((data?.exact.bySource ?? []).map { ($0.key.lowercased().trimmingCharacters(in: .whitespaces), $0) }, uniquingKeysWith: { a, _ in a }), days = spendDays
        return OpsChannel.all.map { c in
            let got = c.sources.compactMap { hits[$0] }
            return OpsAdRow(id: c.id, name: c.name, daily: daily(c.id), visits: got.reduce(0) { $0 + $1.visits }, conversions: got.reduce(0) { $0 + $1.conversions }, spend: daily(c.id) * days)
        }
    }
    var total: OpsAdRow { ads.reduce(into: OpsAdRow(id: "all", name: "합계")) { sum, r in sum.daily += r.daily; sum.visits += r.visits; sum.conversions += r.conversions; sum.spend += r.spend } }

    /// 저장했으면 true
    @discardableResult func save() async -> Bool {
        guard dirty, !saving, data != nil else { return false }
        saving = true
        defer { saving = false }
        let m = month, no = cur.no, jobs = changed.map { ($0.id, daily($0.id)) }
        do {
            for (channel, amount) in jobs { _ = try await AdAPI.post("/landing-analytics/ad-spend", ["month": m, "channel": channel, "amount": amount]); months[m]?.spend[channel] = amount }
            drafts[m] = nil
            FTHaptic.success(); FTToast.show("\(no)월 하루 광고비를 저장했어요")
            return true
        } catch {
            if let text = OpsText.fail(error, "저장하지 못했어요. 잠시 뒤 다시 눌러 주세요") { FTToast.show(text, error: true) }
            return false
        }
    }
}
