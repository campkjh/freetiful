import SwiftUI

// 맥 — 알림톡 발송. 웹 admin/alimtalk 의 조절 칸 · 숫자 · 막대 두 칸

/// 조절 칸(보낸 날 → 찾기 → 결과 → 종류)과 걸린 칩(기간 → 결과 → 종류 → 까닭 → 찾는 말)
struct AlimRail: View {
    @Binding var range: AdRange
    @Binding var result: String
    @Binding var kind: String
    @Binding var reason: String
    @Binding var query: String
    let meta: J?
    let presets: [OpsRange.Preset]
    @Environment(\.adFilterLook) private var look

    private var results: [(id: String, title: String, n: Int?)] {
        let c = meta?.counts
        return [("all", "전체", c?.all.i)] + OpsAlim.results.map { ($0.0, $0.1, c?[$0.0].i) }
    }
    private var kinds: [(String, String)] {
        [("", "모든 알림톡")] + (meta?.kinds.arr ?? []).map { k in
            let who = OpsAlim.audiences[k.audience.str].map { " · \($0)" } ?? ""
            return (k.code.str, "\(k.label.str)\(who) (\(OpsAlim.providers[k.provider.str] ?? k.provider.str))")
        }
    }
    private var kindName: String { meta?.kinds.arr.first { $0.code.str == kind }?.label.text ?? "알림톡" }

    var body: some View {
        OpsRangeChip(range: $range, presets: presets, base: OpsRange.today, name: "보낸 날", help: "한 번에 31일까지 볼 수 있어요.")
        if look == .rail {
            DAGroup("찾기") { DASearch("이름 · 번호 뒷자리 · 내용", $query) }
            DAGroup("결과") { OpsPicks(options: results, value: $result) }
            DAGroup("종류") { DASelect("알림톡 종류", kinds, kind) { kind = $0 }.tall() }
        } else {
            if result != "all", let hit = OpsAlim.results.first(where: { $0.0 == result }) { DASetChip(hit.1) { result = "all" } }
            if !kind.isEmpty { DASetChip(kindName) { kind = "" } }
            if !reason.isEmpty { DASetChip(reason) { reason = "" } }
            if !query.isEmpty { DASetChip("‘\(query)’") { query = "" } }
        }
    }
}

/// 숫자 넷 → 알릴 것 → [종류별 도착 | 못 받은 까닭]
struct AlimDesk: View {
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
        VStack(alignment: .leading, spacing: 0) {
            if failed { OpsErr(what: "알림톡 기록을", retry: retry) }
            numbers.padding(.top, 1).padding(.bottom, 20)
            ForEach(notes, id: \.self) { OpsSay(text: $0) }
            DACols { kinds } b: { reasons }
        }
        // 묶음이 이미 아래 30 을 띄운다
        .padding(.bottom, -20)
    }
    private var numbers: some View {
        let s = meta?.summary, total = s?.total.int ?? 0, fail = s?.fail.int ?? 0, wait = s?.pending.int ?? 0
        return AdStats([
            AdStat("보낸 알림톡", s?.total.int, unit: "건", sub: days),
            AdStat("도착", s?.success.int, unit: "건", sub: s.map { "도착률 \(percent(rate($0.success.int, $0.total.int)))" }, tone: total > 0 ? AdTone.green.fg : .ftInk),
            AdStat("못 받음", s?.fail.int, unit: "건", sub: meta?.reasons[0].reason.text ?? (total > 0 ? "모두 닿았어요" : nil), tone: fail > 0 ? AdTone.red.fg : .ftInk),
            AdStat("확인 중", s?.pending.int, unit: "건", help: "카카오가 결과를 알려 주기를 기다리고 있어요.", tone: wait > 0 ? AdTone.orange.fg : .ftInk),
        ])
    }
    private var kinds: some View {
        DABlock("종류별 도착") {
            if let m = meta {
                if m.kinds.arr.isEmpty { OpsNone("이 기간에 보낸 알림톡이 없어요") } else {
                    OpsDeskBars(rows: m.kinds.arr.map { k in
                        let fail = k.fail.int, wait = k.pending.int
                        return OpsBar(id: k.code.str, title: k.label.str, sub: [OpsAlim.audiences[k.audience.str], OpsAlim.providers[k.provider.str]].compactMap { $0 }.joined(separator: " · "),
                                      value: k.total.int.comma, note: fail > 0 ? "못 받음 \(fail.comma)" : wait > 0 ? "확인 중 \(wait.comma)" : "모두 도착", bad: fail > 0, rate: rate(k.success.int, k.total.int))
                    }, color: Color(ft: 0x35B47E), help: "이 알림톡만 보기", picked: $kind)
                }
            } else { FTSkeleton(nil, 150, radius: 16) }
        }
    }
    private var reasons: some View {
        DABlock("못 받은 까닭") {
            if let m = meta {
                if m.reasons.arr.isEmpty { OpsNone(m.summary.total.int > 0 ? "모두 잘 도착했어요" : "이 기간에 보낸 알림톡이 없어요") } else {
                    OpsDeskBars(rows: m.reasons.arr.map { r in
                        let share = rate(r.count.int, m.summary.fail.int)
                        return OpsBar(id: r.reason.str, title: r.reason.str, sub: OpsAlim.hint(r.reason.str), value: r.count.int.comma, note: percent(share), rate: share)
                    }, color: Color(ft: 0xF08A8D), help: "이 까닭만 보기", picked: $reason)
                }
            } else { FTSkeleton(nil, 150, radius: 16) }
        }
    }
}

/// 누르면 그것만 보는 막대 줄(ad3-bars) — 고르면 옅은 회색, 막대 4
struct OpsDeskBars: View {
    let rows: [OpsBar]
    let color: Color
    let help: String
    @Binding var picked: String
    @State private var grown = false
    @State private var over: String?
    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                let on = picked == row.id
                Button { FTHaptic.select(); picked = on ? "" : row.id } label: { line(row).background(on ? Color(ft: 0xF4F4F7) : over == row.id ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }
                    .buttonStyle(DAPress(scale: 0.99)).onHover { over = $0 ? row.id : over == row.id ? nil : over }.help(help).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, -10)
        .onAppear { withAnimation(.ftSlide(0.8)) { grown = true } }
    }
    private func line(_ row: OpsBar) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title).ft(14, .medium, DA.ink, lh: 1.4).frame(minHeight: 19.6)
                if let sub = row.sub, !sub.isEmpty { Text(sub).ft(12, .medium, DA.mute, lh: 1.4).frame(minHeight: 16.8) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(row.value).ft(14, .semibold, DA.ink, lh: 1.4).frame(minHeight: 19.6)
                if !row.note.isEmpty { Text(row.note).ft(12, .medium, row.bad ? AdTone.red.fg : DA.mute, lh: 1.4).frame(minHeight: 16.8) }
            }
            .monospacedDigit().lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 10).padding(.top, 9).padding(.bottom, 14)
        .overlay(alignment: .bottom) {
            GeometryReader { box in Capsule().fill(DA.frame).overlay(alignment: .leading) { Capsule().fill(color).frame(width: grown ? box.size.width * min(1, max(0, row.rate)) : 0) } }
                .frame(height: 4).padding(.horizontal, 10).padding(.bottom, 5).animation(.ftSlide(0.7), value: row.rate)
        }
    }
}
