import SwiftUI

/// 알림톡 한 건(GET /admin/alimtalk) — 대행사(NCP · Solapi) 기록 그대로
struct OpsAlim: Identifiable {
    let id: String
    let provider: String
    let code: String
    let label: String
    let audience: String
    let title: String?
    let to: String
    let sent: Date?
    let done: Date?
    let result: String
    let resultCode: String?
    let reason: String?
    let content: String
    let userId: String?
    let userName: String?
    let userRole: String?
    let accounts: Int
    let adminPhone: Bool

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; provider = j.provider.str; code = j.templateCode.str; label = j.label.str; audience = j.audience.str; title = j.title.text; to = j.to.str
        sent = j.requestedAt.date; done = j.completedAt.date; result = j.result.str; resultCode = j.code.text; reason = j.reason.text; content = j.content.str
        userId = j.user.id.text; userName = j.user.name.text; userRole = j.user.role.text; accounts = j.accounts.int; adminPhone = j.adminPhone.bool
    }

    static let providers = ["ncp": "NCP", "solapi": "Solapi", "none": "보내기 전"]
    static let audiences = ["customer": "고객", "pro": "사회자", "admin": "운영자"]
    static let results: [(String, String, AdTone)] = [("success", "도착", .green), ("fail", "못 받음", .red), ("pending", "확인 중", .orange)]

    var who: String { userName ?? (adminPhone ? "운영자 번호" : "회원이 아니에요") }
    var providerName: String { Self.providers[provider] ?? provider }
    var tag: AdTag { let r = Self.results.first { $0.0 == result }; return AdTag(r?.1 ?? result, r?.2 ?? .gray) }
    var phone: String { to.isEmpty ? "번호 없음" : AdText.phone(to) }
    /// 이름 옆 덧글 — 카톡 제목이 이름과 다르면 제목, 아니면 누구에게 가는 것인지
    var kindNote: String { title.flatMap { $0 != label ? $0 : nil } ?? Self.audiences[audience].map { "\($0)에게" } ?? code }
    var outcome: String { result == "success" ? "\(OpsText.clock(done)) 도착" : result == "fail" ? reason ?? "" : "카카오 결과를 기다려요" }

    /// 못 받은 까닭 → 운영자가 할 일
    static func hint(_ reason: String) -> String? {
        func has(_ words: String...) -> Bool { words.contains { reason.contains($0) } }
        if has("72시간", "미사용") { return "최근 3일 카카오톡을 안 썼거나 알림톡을 막았어요. 앱 알림으로만 받아요" }
        if has("수신 차단") { return "카카오톡에서 알림톡 받기를 막아 뒀어요. 앱 알림으로만 받아요" }
        if has("차단") { return "프리티풀 카카오 채널을 차단했어요. 앱 알림으로만 받아요" }
        if has("전화번호 형식") { return "휴대폰 번호가 아니에요. 회원 정보에서 번호를 고쳐 주세요" }
        if has("전송경로 없음") { return "카카오톡을 쓰지 않는 번호예요" }
        if has("템플릿", "설정", "대행사", "오류") { return "우리 쪽 설정이나 템플릿 문제예요. 개발 확인이 필요해요" }
        return nil
    }
}

/// 알림톡 발송 — 누구에게 무엇이 갔고, 카카오톡에 닿았는지, 못 받았으면 왜인지
struct AlimtalkPage: View {
    @State private var list = AdList<OpsAlim>(limit: 50)
    @State private var result: String
    @State private var kind: String
    @State private var reason: String
    @State private var query: String
    @State private var range: AdRange
    private let opening: String
    private static var presets: [OpsRange.Preset] { [OpsRange.today, OpsRange.yesterday, OpsRange.d7, OpsRange.d30, OpsRange.month] }

    init(_ open: AdOpen) {
        _result = State(initialValue: open.or("result", "all"))
        _kind = State(initialValue: open["kind"])
        _reason = State(initialValue: open["reason"])
        _query = State(initialValue: open["q"])
        _range = State(initialValue: OpsRange.of(open, Self.presets, OpsRange.today))
        opening = open["open"]
    }

    private var meta: J? { list.loaded ? list.extra : nil }
    private var filtered: Bool { result != "all" || !kind.isEmpty || !reason.isEmpty || !query.isEmpty }
    /// 까닭은 '못 받음' 에만 있다
    private var resultPick: Binding<String> { Binding(get: { result }, set: { result = $0; if $0 != "fail" { reason = "" } }) }
    private var reasonPick: Binding<String> { Binding(get: { reason }, set: { reason = $0; if !$0.isEmpty { result = "fail" } }) }

    private var resultOptions: [OpsOption] {
        let c = meta?.counts
        func option(_ id: String, _ name: String, _ n: Int?) -> OpsOption { OpsOption(id, name, sub: n.map { "\($0.comma)건" }) }
        return [option("all", "전체", c?.all.i)] + OpsAlim.results.map { option($0.0, $0.1, c?[$0.0].i) }
    }
    private var kindOptions: [OpsOption] {
        [OpsOption("", "모든 알림톡")] + (meta?.kinds.arr ?? []).map { k in
            OpsOption(k.code.str, k.label.str, sub: [OpsAlim.audiences[k.audience.str], OpsAlim.providers[k.provider.str], "\(k.total.int.comma)건"].compactMap { $0 }.joined(separator: " · "))
        }
    }
    private var reasonOptions: [OpsOption] { [OpsOption("", "모든 까닭")] + (meta?.reasons.arr ?? []).map { OpsOption($0.reason.str, $0.reason.str, sub: "\($0.count.int.comma)건") } }

    var body: some View {
        let q: AdAPI.Query = ["startDate": range.from, "endDate": range.to, "result": result == "all" ? nil : result, "template": kind.isEmpty ? nil : kind,
                              "reason": reason.isEmpty ? nil : reason, "q": query.isEmpty ? nil : query]
        AdListPage("알림톡 발송", list: list, key: [result, kind, reason, range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await AdAPI.page("/alimtalk", q.merging(["page": page, "limit": limit]) { a, _ in a }, OpsAlim.init) },
                   search: AdLook.desk ? nil : ("이름 · 번호 뒷자리 · 내용", $query), open: opening, empty: filtered ? "여기에 맞는 알림톡이 없어요" : "이 기간에 보낸 알림톡이 없어요",
                   blank: AdLook.desk ? blank : nil, cols: AdLook.desk ? OpsCols.alim : []) {
            if AdLook.desk { AlimRail(range: $range, result: resultPick, kind: $kind, reason: reasonPick, query: $query, meta: meta, presets: Self.presets) } else { AdFilterBar {
                OpsRangeChip(range: $range, presets: Self.presets, base: OpsRange.today, note: "한 번에 31일까지 볼 수 있어요.")
                OpsMenuChip(title: "결과", value: resultPick, options: resultOptions)
                OpsMenuChip(title: "종류", value: $kind, options: kindOptions)
                if reasonOptions.count > 1 || !reason.isEmpty { OpsMenuChip(title: "못 받은 까닭", value: reasonPick, options: reasonOptions) }
            } }
        } summary: {
            if AdLook.desk { AlimDesk(meta: meta, failed: list.error != nil && list.loaded, kind: $kind, reason: reasonPick) { await list.again() } }
            else { AlimSummary(meta: meta, failed: list.error != nil && list.loaded, kind: $kind, reason: reasonPick) { await list.again() } }
        } row: { a in
            AdRow(a.who, tags: [a.tag] + (a.userRole.map { [AdTag(OpsText.role($0))] } ?? []),
                  lines: ["\(a.label) · \(a.kindNote)", a.phone + (a.accounts > 1 ? " · 같은 번호 계정 \(a.accounts)개" : ""), a.outcome],
                  rightSub: FTDate.text(a.sent, range.day == nil ? "MM.dd HH:mm" : "HH:mm"))
        } detail: { id in AlimDetail(id, list: list) }
            .desk(counted: true)
    }
    /// 맥의 빈 화면
    private var blank: FTEmpty {
        filtered ? FTEmpty("여기에 맞는 알림톡이 없어요", "거르기를 풀면 모두 볼 수 있어요", button: "모두 보기") { result = "all"; kind = ""; reason = ""; query = "" }
            : FTEmpty("이 기간에 보낸 알림톡이 없어요", "기간을 넓혀 볼까요?", button: "최근 7일 보기") { range = OpsRange.d7.range }
    }
}

// MARK: - 요약

private struct AlimSummary: View {
    let meta: J?
    let failed: Bool
    @Binding var kind: String
    @Binding var reason: String
    let retry: () async -> Void

    private var days: String {
        guard let r = meta?.range else { return "" }
        let a = AdText.day(AdText.date(r.startDate.str)), b = AdText.day(AdText.date(r.endDate.str))
        return a == b ? a : "\(a) ~ \(b)"
    }
    private var notes: [String] {
        guard let m = meta else { return [] }
        var out: [String] = []
        if !m.providers.ncp.bool, !m.providers.solapi.bool { out.append("알림톡 대행사 키가 서버에 없어서 기록을 볼 수 없어요") }
        out += m.warnings.strings
        if m.range.clamped.bool { out.append("한 번에 \(m.range.maxDays.int)일까지 볼 수 있어서 \(days)만 보여요") }
        return out
    }
    private func rate(_ a: Int, _ b: Int) -> Double { b > 0 ? Double(a) / Double(b) : 0 }
    private func percent(_ v: Double) -> String { (v * 100).formatted(.number.precision(.fractionLength(0...1))) + "%" }

    var body: some View {
        VStack(spacing: 12) {
            if failed { OpsRetry(what: "알림톡 기록을", retry: retry) }
            let s = meta?.summary
            AdCard {
                AdStats([
                    AdStat("보낸 알림톡", s?.total.int, unit: "건", sub: days),
                    AdStat("도착", s?.success.int, unit: "건", sub: s.map { "도착률 \(percent(rate($0.success.int, $0.total.int)))" }, tone: (s?.total.int ?? 0) > 0 ? AdTone.green.fg : .ftInk),
                    AdStat("못 받음", s?.fail.int, unit: "건", sub: meta?.reasons[0].reason.text ?? ((s?.total.int ?? 0) > 0 ? "모두 닿았어요" : nil), tone: (s?.fail.int ?? 0) > 0 ? AdTone.red.fg : .ftInk),
                    AdStat("확인 중", s?.pending.int, unit: "건", help: "카카오가 결과를 알려 주기를 기다리고 있어요.", tone: (s?.pending.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
                ], columns: 2)
            }
            ForEach(notes, id: \.self) { AdNote($0, .orange) }
            AdCard("종류별 도착", inset: 0) {
                if let m = meta {
                    if m.kinds.arr.isEmpty { none("이 기간에 보낸 알림톡이 없어요") } else {
                        OpsBars(rows: m.kinds.arr.map { k in
                            let fail = k.fail.int, wait = k.pending.int
                            return OpsBar(id: k.code.str, title: k.label.str, sub: [OpsAlim.audiences[k.audience.str], OpsAlim.providers[k.provider.str]].compactMap { $0 }.joined(separator: " · "),
                                          value: k.total.int.comma, note: fail > 0 ? "못 받음 \(fail.comma)" : wait > 0 ? "확인 중 \(wait.comma)" : "모두 도착", bad: fail > 0, rate: rate(k.success.int, k.total.int))
                        }, color: Color(ft: 0x35B47E), picked: $kind)
                    }
                } else { AdTopSkeleton(n: 3) }
            }
            AdCard("못 받은 까닭", inset: 0) {
                if let m = meta {
                    if m.reasons.arr.isEmpty { none(m.summary.total.int > 0 ? "모두 잘 도착했어요" : "이 기간에 보낸 알림톡이 없어요") } else {
                        OpsBars(rows: m.reasons.arr.map { r in
                            let share = rate(r.count.int, m.summary.fail.int)
                            return OpsBar(id: r.reason.str, title: r.reason.str, sub: OpsAlim.hint(r.reason.str), value: r.count.int.comma, note: percent(share), rate: share)
                        }, color: Color(ft: 0xF08A8D), picked: $reason)
                    }
                } else { AdTopSkeleton(n: 2) }
            }
        }
    }
    private func none(_ text: String) -> some View { Text(text).ft(15, .medium, .ftHint).padding(.horizontal, 18) }
}

/// 누르면 그것만 보는 막대 줄 — 세 줄 먼저, 나머지는 펼친다
struct OpsBar: Identifiable {
    let id: String
    let title: String
    var sub: String?
    let value: String
    var note = ""
    var bad = false
    /// 막대 0~1
    let rate: Double
}
struct OpsBars: View {
    let rows: [OpsBar]
    let color: Color
    @Binding var picked: String
    @State private var all = false
    @State private var grown = false
    private var shown: [OpsBar] { all ? rows : rows.enumerated().filter { $0.offset < 3 || $0.element.id == picked }.map(\.element) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(shown) { row in
                let on = picked == row.id
                Button { FTHaptic.select(); picked = on ? "" : row.id } label: { line(row, on) }
                    .buttonStyle(FTRowPress()).accessibilityAddTraits(on ? .isSelected : [])
            }
            if rows.count > 3 {
                Button { withAnimation(.ftSpring) { all.toggle() } } label: {
                    Text(all ? "접기" : "\(rows.count - 3)개 더 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
        }
        .onAppear { withAnimation(.ftOut(0.8)) { grown = true } }
    }
    private func line(_ row: OpsBar, _ on: Bool) -> some View {
        VStack(spacing: 7) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).ft(15, .semibold, on ? .ftBlueDeep : .ftInk).lineLimit(1)
                    if let sub = row.sub, !sub.isEmpty { Text(sub).ft(13, .medium, .ftHint, lh: 1.4).lineLimit(2) }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(row.value).ft(15, .semibold, .ftInk).monospacedDigit()
                    if !row.note.isEmpty { Text(row.note).ft(13, .medium, row.bad ? AdTone.red.fg : .ftHint) }
                }
                .lineLimit(1).fixedSize()
            }
            GeometryReader { box in
                Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(color).frame(width: grown ? max(4, box.size.width * min(1, row.rate)) : 0).opacity(row.rate > 0 ? 1 : 0) }
            }
            .frame(height: 4)
            .animation(.ftOut(0.7), value: row.rate)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 18).padding(.vertical, 9)
        .background(on ? Color.ftBlueSoft.opacity(0.7) : .clear)
        .contentShape(Rectangle())
    }
}

// MARK: - 상세

private struct AlimDetail: View {
    let list: AdList<OpsAlim>
    @State private var at: String
    @Environment(\.ftNav) private var nav
    init(_ id: String, list: AdList<OpsAlim>) { self.list = list; _at = State(initialValue: id) }

    var body: some View {
        let row = list[at]
        AdDetail("알림톡", items: OpsStep.items(list, $at), follow: at) {
            if let a = row {
                if AdLook.desk {
                    // 이름과 까닭은 금 없이 붙는다
                    VStack(spacing: 18) { OpsHero(title: a.who, sub: a.label, tag: a.tag); if a.result == "fail", let why = a.reason { OpsReason(title: why, text: OpsAlim.hint(why)) } }
                } else {
                    OpsHero(title: a.who, sub: a.label, tag: a.tag)
                    if a.result == "fail", let why = a.reason { OpsReason(title: why, text: OpsAlim.hint(why)) }
                }
                AdSec(a.content.isEmpty ? "보낸 글" : "카카오톡에 보인 모양") {
                    if a.content.isEmpty { Text("대행사까지 가지 않아서 보낸 글이 없어요").ft(AdLook.desk ? 12.5 : 15, AdLook.desk ? .regular : .medium, AdLook.desk ? DA.mute : .ftHint) } else { OpsKakao(title: a.title, text: a.content, time: OpsText.clock(a.done ?? a.sent)) }
                }
                AdSec("보낸 기록") {
                    AdInfo([a.to.isEmpty ? .init("받는 번호", "번호 없음") : .phone("받는 번호", a.to), .init("같은 번호", a.accounts > 1 ? "계정 \(a.accounts)개" : nil),
                            .time("보낸 때", a.sent), .time("닿은 때", a.done), .init("대행사", a.providerName), .init("템플릿", a.code), .init("결과 코드", a.resultCode)])
                }
            } else if list.loaded { FTEmpty("이 알림톡을 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let a = row, AdLook.desk ? a.userId != nil : !a.content.isEmpty || a.userId != nil {
                if !a.content.isEmpty { FTButton("내용 복사", .secondary) { OpsText.copy(a.content, "내용을 복사했어요") } }
                if let id = a.userId { FTButton("회원 보기") { nav.push("/admin/users?open=\(FTRoutes.escape(id))") } }
            }
        }
        .id(at)
    }
}

/// 받은 사람의 카카오톡에 보인 모양
struct OpsKakao: View {
    let title: String?
    let text: String
    let time: String
    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("알림톡 도착").ft(13, .semibold, Color(ft: 0x3C1E1E)).frame(minHeight: AdLook.desk ? 19.5 : nil).padding(.horizontal, 14).padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading).background(Color(ft: 0xFEE500))
                if let title { Text(title).ft(16, .bold, Color(ft: 0x1E1E1E), lh: 1.4).padding(.horizontal, 14).padding(.top, 14) }
                Text(text).ft(14, AdLook.desk ? .regular : .medium, Color(ft: 0x1E1E1E), lh: 1.55).padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 16)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 300, alignment: .leading)
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(time).ft(AdLook.desk ? 11.5 : 12, AdLook.desk ? .regular : .medium, Color(ft: 0x5B6B79)).monospacedDigit()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 18)
        .background(Color(ft: 0xBACEE0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contextMenu { Button("복사", systemImage: "doc.on.doc") { OpsText.copy(text, "내용을 복사했어요") } }
    }
}
