import SwiftUI

/// 약관 본문(/terms/:slug) — 서버가 준 글을 웹 뷰 없이 글 · 번호 목록 · 표로 그린다
struct MyPolicyScreen: View {
    struct Doc { let title: String, date: String, blocks: [PolicyBlock] }

    private let seedTitle: String
    @State private var data: FTResource<Doc>

    init(_ c: FTRoutes.Context) {
        let slug = c["slug"]
        seedTitle = c.seed as? String ?? ""
        _data = State(initialValue: FTResource("policy.\(slug)", fetch: { try await FTAPI.get("/policies/\(slug)") }, map: { j in
            Doc(title: j.title.str, date: FTDate.text(j.effectiveDate.date ?? j.updatedAt.date, "yyyy. MM. dd."), blocks: PolicyBlock.read(j.contentHtml.str))
        }))
    }

    var body: some View {
        FTLoad(resource: data) { doc in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(doc.date.isEmpty ? "약관 및 정책" : "마지막 업데이트 \(doc.date)").ft(12, .regular, .ftHint).padding(.bottom, 24)
                    ForEach(Array(doc.blocks.enumerated()), id: \.offset) { _, block in PolicyBlockView(block: block) }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 12).padding(.bottom, 48)
                .ftReadable(720)
            }
        } skeleton: {
            VStack(alignment: .leading, spacing: 12) {
                FTSkeleton(150, 13).padding(.bottom, 16)
                ForEach(0 ..< 3, id: \.self) { _ in
                    FTSkeleton(130, 17)
                    ForEach([1, 0.94, 0.6], id: \.self) { w in FTSkeleton(nil, 13).containerRelativeFrame(.horizontal, alignment: .leading) { full, _ in (min(full, 720) - 32) * w } }
                    Color.clear.frame(height: 12)
                }
            }
            .padding(.horizontal, FT.gutter).padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar(data.value?.title ?? seedTitle)
        .task { await data.load() }
    }
}

/// 약관 글에 나오는 것은 몇 가지뿐이다: 제목 · 작은 제목 · 문단(부제 · 안내 상자 · 끝말) · 번호 목록 · 표 · 금
enum PolicyBlock {
    case title(String)
    case subtitle(String)
    case heading(String)
    case text(String)
    case note(String)
    case foot(String)
    case list([String])
    case table(head: [String], rows: [[String]])
    case rule

    static func read(_ html: String) -> [PolicyBlock] {
        var out: [PolicyBlock] = []
        var text = "", kind = "", items: [String] = [], head: [String] = [], rows: [[String]] = [], row: [String] = []
        func clean() -> String {
            defer { text = "" }
            var s = text.replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
            for (a, b) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] { s = s.replacingOccurrences(of: a, with: b) }
            return s.replacingOccurrences(of: " ?\u{2028} ?", with: "\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let scanner = Scanner(string: html)
        scanner.charactersToBeSkipped = nil
        while !scanner.isAtEnd {
            text += scanner.scanUpToString("<") ?? ""
            guard scanner.scanString("<") != nil, let raw = scanner.scanUpToString(">") else { continue }
            _ = scanner.scanString(">")
            let name = raw.split(whereSeparator: { $0 == " " || $0 == "\n" }).first.map { $0.lowercased() } ?? ""
            switch name {
            case "br", "br/": text += "\u{2028}"
            case "p", "div":
                let loose = clean()   // 태그 밖에 떨어져 있던 글
                if !loose.isEmpty { out.append(.text(loose)) }
                kind = ["policy-subtitle", "policy-notice", "policy-footnote"].first { raw.contains($0) } ?? ""
            case "/p", "/div":
                let s = clean()
                if !s.isEmpty { out.append(kind == "policy-subtitle" ? .subtitle(s) : kind == "policy-notice" ? .note(s) : kind == "policy-footnote" ? .foot(s) : .text(s)) }
                if name == "/div" { kind = "" }
            case "h1", "h2", "h3", "h4", "li", "th", "td": text = ""
            case "/h1", "/h2": out.append(.title(clean()))
            case "/h3", "/h4": out.append(.heading(clean()))
            case "ol", "ul": items = []
            case "/li": items.append(clean())
            case "/ol", "/ul": if !items.isEmpty { out.append(.list(items)) }; items = []
            case "table": head = []; rows = []; row = []
            case "tr": row = []
            case "/th": head.append(clean())
            case "/td": row.append(clean())
            case "/tr": if !row.isEmpty { rows.append(row) }; row = []
            case "/table": out.append(.table(head: head, rows: rows))
            case "hr", "hr/": out.append(.rule)
            default: break   // section · thead · strong 등은 모양만 — 글은 이어 붙는다
            }
        }
        let rest = clean()
        if !rest.isEmpty { out.append(.text(rest)) }
        return out.isEmpty ? [.text("현재 게시 중인 약관 문서가 없습니다.")] : out
    }
}

private struct PolicyBlockView: View {
    let block: PolicyBlock
    private static let ink = Color(ft: 0x111827), body = Color(ft: 0x4B5563)

    var body: some View {
        switch block {
        case .title(let s): Text(s).ft(16, .bold, Self.ink, lh: 1.45).padding(.top, 18).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
        case .subtitle(let s): Text(s).ft(12, .regular, .ftHint, lh: 1.5).padding(.top, -4).padding(.bottom, 8)
        case .heading(let s): Text(s).ft(14, .bold, Self.ink, lh: 1.5).padding(.top, 10).padding(.bottom, 6)
        case .text(let s): Text(s).ft(14, .regular, Self.body, lh: 1.75).padding(.bottom, 8)
        case .foot(let s): Text(s).ft(13, .regular, .ftHint, lh: 1.7).padding(.bottom, 4)
        case .rule: Color.ftLine.frame(height: 1).padding(.top, 24).padding(.bottom, 14)
        case .note(let s):
            Text(s).ft(13, .regular, .ftSub, lh: 1.65)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ftFillSoft, in: .rect(cornerRadius: 12, style: .continuous))
                .padding(.vertical, 10)
        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(i + 1).").ft(14, .regular, .ftHint, lh: 1.7).monospacedDigit().frame(minWidth: 18, alignment: .trailing)
                        Text(s).ft(14, .regular, Self.body, lh: 1.7)
                    }
                }
            }
            .padding(.top, 2).padding(.bottom, 10)
        case .table(let head, let rows): PolicyTable(head: head, rows: rows).padding(.top, 6).padding(.bottom, 14)
        }
    }
}

/// 칸 너비는 글 길이에 맞게 나누고(가장 좁아도 22%), 한 줄의 칸 높이는 같게
private struct PolicyTable: View {
    let head: [String]
    let rows: [[String]]

    private var shares: [CGFloat] {
        let count = max(head.count, rows.map(\.count).max() ?? 1)
        let all = head.isEmpty ? rows : [head] + rows
        let weights = (0 ..< count).map { c in sqrt(CGFloat(all.map { c < $0.count ? $0[c].count : 0 }.max() ?? 1) + 2) }
        let sum = weights.reduce(0, +)
        let least = min(0.22, 1 / CGFloat(count))
        let raised = weights.map { max(least, $0 / sum) }
        return raised.map { $0 / raised.reduce(0, +) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !head.isEmpty { line(head, header: true) }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                line(row, header: false)
                if i < rows.count - 1 { Color.ftFill.frame(height: 1) }
            }
        }
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1))
    }
    private func line(_ cells: [String], header: Bool) -> some View {
        PolicyRow(shares: shares) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, s in
                Text(s).ft(13, header ? .bold : .regular, header ? Color(ft: 0x374151) : Color(ft: 0x4B5563), lh: 1.6)
                    .padding(.horizontal, 11).padding(.vertical, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .background(header ? Color.ftFillSoft : .white)
        .accessibilityElement(children: .combine)
    }
}

private struct PolicyRow: Layout {
    let shares: [CGFloat]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: height(width, subviews))
    }
    private func height(_ width: CGFloat, _ subviews: Subviews) -> CGFloat {
        zip(subviews, shares).map { $0.sizeThatFits(.init(width: width * $1, height: nil)).height }.max() ?? 0
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX
        for (view, share) in zip(subviews, shares) {
            view.place(at: CGPoint(x: x, y: b.minY), proposal: .init(width: b.width * share, height: b.height))
            x += b.width * share
        }
    }
}
