import SwiftUI

// 어드민 조각 — 이름표 · ⓘ · 흰 판 · 숫자 · 이름과 값 · 두 줄 칸 · 엑셀

enum AdTone { case gray, blue, green, red, orange, dark
    var fg: Color {
        switch self {
        case .gray: .ftSub
        case .blue: .ftBlueDeep
        case .green: Color(ft: 0x13875B)
        case .red: Color(ft: 0xE5484D)
        case .orange: Color(ft: 0xD9620B)
        case .dark: .white
        }
    }
    var bg: Color {
        switch self {
        case .gray: .ftFill
        case .blue: .ftBlueSoft
        case .green: Color(ft: 0xE7F7EF)
        case .red: Color(ft: 0xFFEEEF)
        case .orange: Color(ft: 0xFFF2E6)
        case .dark: .ftInk2
        }
    }
}

/// 상태 이름표
struct AdTag: View {
    let text: String
    var tone: AdTone = .gray
    init(_ text: String, _ tone: AdTone = .gray) { self.text = text; self.tone = tone }
    var body: some View {
        Text(text).ft(12, .semibold, tone.fg).lineLimit(1).fixedSize()
            .padding(.horizontal, 7).frame(height: 22)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// 제목 옆 ⓘ — 설명은 여기로(화면에 대놓고 깔지 않는다)
struct AdHelp: View {
    let text: String
    @State private var on = false
    init(_ text: String) { self.text = text }
    var body: some View {
        Button { on = true } label: {
            Image(systemName: "info.circle").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.ftMute).padding(6).contentShape(Rectangle())
        }
        .padding(-6)
        .accessibilityLabel("설명")
        .popover(isPresented: $on, attachmentAnchor: .rect(.bounds)) {
            Text(text).ft(14, .medium, .ftInk2, lh: 1.5).fixedSize(horizontal: false, vertical: true)
                .frame(idealWidth: 260, maxWidth: 260, alignment: .leading)
                .padding(16)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// 흰 판 — 제목(+ⓘ · 회색 덧글) · 오른쪽 단추 · 내용
struct AdCard<Content: View, Trailing: View>: View {
    var title: String?
    var note: String?
    var help: String?
    var inset: CGFloat = 18
    let trailing: Trailing
    let content: Content

    init(_ title: String? = nil, note: String? = nil, help: String? = nil, inset: CGFloat = 18,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.note = note; self.help = help; self.inset = inset
        self.trailing = trailing(); self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 6) {
                    Text(title).ft(17, .bold, .ftInk)
                    if let note { Text(note).ft(13, .medium, .ftHint).lineLimit(1) }
                    if let help { AdHelp(help) }
                    Spacer(minLength: 8)
                    trailing
                }
                .padding(.horizontal, 18)
            }
            content.padding(.horizontal, inset)
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// 상세 안의 한 묶음 — 제목 · 숫자 · ⓘ · 오른쪽 작은 것
struct AdSec<Content: View, Trailing: View>: View {
    var title: String?
    var count: String?
    var help: String?
    let trailing: Trailing
    let content: Content
    init(_ title: String? = nil, count: String? = nil, help: String? = nil,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.count = count; self.help = help; self.trailing = trailing(); self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 6) {
                    Text(title).ft(16, .bold, .ftInk)
                    if let count { Text(count).ft(14, .semibold, .ftBlue) }
                    if let help { AdHelp(help) }
                    Spacer(minLength: 8)
                    trailing
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 이름 — 값 줄. 값이 비면 그 줄은 뺀다. 누르면 할 일이 있으면(전화 등) 파랗게, 길게 누르면 복사
struct AdInfo: View {
    struct Line: Identifiable {
        let id: String
        var value: String?
        var tone: AdTone?
        var action: (() -> Void)?
        init(_ name: String, _ value: String?, tone: AdTone? = nil, action: (() -> Void)? = nil) { id = name; self.value = value; self.tone = tone; self.action = action }
        /// 전화 줄 — 누르면 전화 앱
        @MainActor static func phone(_ name: String = "전화번호", _ number: String?) -> Line {
            guard let number, !FTPhone.digits(number).isEmpty else { return Line(name, nil) }
            return Line(name, AdText.phone(number)) { FTNav.shared.openExternal("tel:" + FTPhone.digits(number)) }
        }
        static func won(_ name: String, _ n: Int?) -> Line { Line(name, n.map(AdText.won)) }
        static func time(_ name: String, _ d: Date?) -> Line { Line(name, d == nil ? nil : AdText.time(d)) }
    }
    let lines: [Line]
    init(_ lines: [Line?]) { self.lines = lines.compactMap { $0 }.filter { !($0.value ?? "").isEmpty } }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines) { line in
                HStack(alignment: .top, spacing: 14) {
                    Text(line.id).ft(15, .medium, .ftSub, lh: 1.47).frame(width: 92, alignment: .leading)
                    Group {
                        if let action = line.action {
                            Button(action: action) { Text(line.value ?? "").ft(15, .semibold, .ftBlueDeep, lh: 1.47) }.buttonStyle(FTPress())
                        } else if let tone = line.tone {
                            AdTag(line.value ?? "", tone)
                        } else {
                            Text(line.value ?? "").ft(15, .medium, .ftInk2, lh: 1.47)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .contextMenu { Button("복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = line.value; FTToast.show("복사했어요") } }
            }
        }
    }
}

/// 숫자 한 칸
struct AdStat: Identifiable {
    let id: String
    /// nil = 아직 모름(—)
    var value: Double?
    var unit = ""
    var pre = ""
    var decimals = 0
    var sub: String?
    var help: String?
    var tone: Color = .ftInk
    var path: String?
    init(_ label: String, _ value: Double?, unit: String = "", pre: String = "", decimals: Int = 0, sub: String? = nil, help: String? = nil, tone: Color = .ftInk, path: String? = nil) {
        id = label; self.value = value; self.unit = unit; self.pre = pre; self.decimals = decimals; self.sub = sub; self.help = help; self.tone = tone; self.path = path
    }
    init(_ label: String, _ value: Int?, unit: String = "", pre: String = "", sub: String? = nil, help: String? = nil, tone: Color = .ftInk, path: String? = nil) {
        self.init(label, value.map(Double.init), unit: unit, pre: pre, sub: sub, help: help, tone: tone, path: path)
    }
    var text: String { value.map { pre + $0.formatted(.number.precision(.fractionLength(decimals)).locale(Locale(identifier: "ko_KR"))) } ?? "—" }
}

/// 숫자 여러 칸 — 자리마다 굴러가 멈춘다
struct AdStats: View {
    let items: [AdStat]
    /// 한 줄에 몇 칸(nil = 폭에 맞춰 2~3칸)
    var columns: Int?
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav
    init(_ items: [AdStat], columns: Int? = nil) { self.items = items; self.columns = columns }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: columns ?? (wide ? 3 : 2)), alignment: .leading, spacing: 20) {
            ForEach(items) { item in
                if let path = item.path { Button { nav.push(path) } label: { cell(item) }.buttonStyle(FTPress()) } else { cell(item) }
            }
        }
    }
    private func cell(_ item: AdStat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) { Text(item.id).ft(13, .medium, .ftSub).lineLimit(1); if let help = item.help { AdHelp(help) } }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(item.text).ft(22, .bold, item.tone).contentTransition(.numericText(value: item.value ?? 0)).monospacedDigit()
                if item.value != nil, !item.unit.isEmpty { Text(item.unit).ft(15, .semibold, item.tone) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            if let sub = item.sub, !sub.isEmpty { Text(sub).ft(12, .medium, .ftHint).lineLimit(1).minimumScaleFactor(0.85) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .animation(.ftOut(0.7), value: item.value)
    }
}

/// 목록 줄 하나 — [사진] 제목 + 이름표 / 회색 한두 줄 … 오른쪽 값 / 덧글
struct AdRow: View {
    var photo: String??
    var title: String
    var tags: [AdTag] = []
    var lines: [String] = []
    var right: String?
    var rightSub: String?
    var rightTone: Color = .ftInk
    /// 흐리게(숨긴 것 · 취소된 것)
    var off = false

    init(_ title: String, photo: String?? = nil, tags: [AdTag] = [], lines: [String?] = [], right: String? = nil, rightSub: String? = nil, rightTone: Color = .ftInk, off: Bool = false) {
        self.title = title; self.photo = photo; self.tags = tags; self.lines = lines.compactMap { $0 }.filter { !$0.isEmpty }
        self.right = right; self.rightSub = rightSub; self.rightTone = rightTone; self.off = off
    }
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let photo { FTAvatar(photo, seed: title, size: 44) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).ft(16, .semibold, .ftInk).lineLimit(1).layoutPriority(1)
                    ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in tag }
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if right != nil || rightSub != nil {
                VStack(alignment: .trailing, spacing: 3) {
                    if let right { Text(right).ft(16, .semibold, rightTone).monospacedDigit() }
                    if let rightSub { Text(rightSub).ft(13, .medium, .ftHint) }
                }
                .lineLimit(1).fixedSize()
            }
        }
        .opacity(off ? 0.5 : 1)
    }
}

/// 순위 · 짧은 목록(홈 · 분석) — 다섯 줄 먼저, 더 있으면 펼치기
struct AdTopRow: Identifiable {
    let id: String
    var no: Int?
    var title: String
    var tags: [AdTag] = []
    var sub: String?
    var right: String?
    var rightSub: String?
    var path: String?
}
struct AdTopRows: View {
    let rows: [AdTopRow]
    var first = 5
    @State private var all = false
    @Environment(\.ftNav) private var nav
    var body: some View {
        VStack(spacing: 0) {
            ForEach(all ? rows : Array(rows.prefix(first))) { row in
                Button { if let path = row.path { nav.push(path) } } label: { line(row) }
                    .buttonStyle(FTRowPress()).disabled(row.path == nil)
            }
            if rows.count > first {
                Button { withAnimation(.ftSpring) { all.toggle() } } label: {
                    Text(all ? "접기" : "\(rows.count - first)개 더 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
        }
    }
    private func line(_ row: AdTopRow) -> some View {
        HStack(spacing: 12) {
            if let no = row.no { Text("\(no)").ft(15, .bold, no <= 3 ? .ftBlue : .ftHint).monospacedDigit().frame(width: 20) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(row.title).ft(15, .semibold, .ftInk).lineLimit(1).layoutPriority(1)
                    ForEach(Array(row.tags.enumerated()), id: \.offset) { _, tag in tag }
                }
                if let sub = row.sub { Text(sub).ft(13, .medium, .ftHint).lineLimit(1) }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let right = row.right { Text(right).ft(15, .semibold, .ftInk).monospacedDigit() }
                if let sub = row.rightSub { Text(sub).ft(12, .medium, .ftHint) }
            }
            .lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
/// 회색 바탕에 놓이는 카드 자리 — 뼈대만 두면 바탕과 같은 색이라 빈자리처럼 보인다
struct AdCardSkeleton: View {
    let height: CGFloat
    init(_ height: CGFloat) { self.height = height }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { FTSkeleton(118, 18); FTSkeleton(nil, max(20, height - 68), radius: 14) }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
struct AdTopSkeleton: View {
    var n = 5
    var body: some View {
        VStack(spacing: 10) { ForEach(0..<n, id: \.self) { _ in FTSkeleton(nil, 44, radius: 12) } }.padding(.horizontal, 18)
    }
}

/// 짧은 알림 칸
struct AdNote: View {
    let text: String
    var tone: AdTone = .gray
    init(_ text: String, _ tone: AdTone = .gray) { self.text = text; self.tone = tone }
    var body: some View {
        Text(text).ft(14, .medium, tone == .gray ? .ftInk3 : tone.fg, lh: 1.5)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 엑셀

/// 지금 거르기 그대로 표 파일(.xls)로 만들어 시스템 공유 창을 연다 — 파일 모양은 웹과 같다
enum AdExcel {
    struct Column<Row> { let head: String; let value: (Row) -> String?
        init(_ head: String, _ value: @escaping (Row) -> String?) { self.head = head; self.value = value } }

    @MainActor static func share<Row>(_ name: String, _ rows: [Row], _ columns: [Column<Row>]) {
        guard !rows.isEmpty else { FTToast.show("내려받을 내용이 없어요"); return }
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
        let head = columns.map { "<th>\(esc($0.head))</th>" }.joined()
        let body = rows.map { row in "<tr>" + columns.map { "<td>\(esc($0.value(row) ?? ""))</td>" }.joined() + "</tr>" }.joined()
        let html = """
        \u{FEFF}<html><head><meta charset="UTF-8" /><style>table{border-collapse:collapse;font-family:Arial,sans-serif;font-size:12px}th{background:#f2f4f6;font-weight:700}th,td{border:1px solid #d9dde3;padding:6px 8px;mso-number-format:'\\@'}</style></head><body><table><thead><tr>\(head)</tr></thead><tbody>\(body)</tbody></table></body></html>
        """
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(AdText.ymd()).xls")
        do { try Data(html.utf8).write(to: file, options: .atomic); FTNav.shared.share([file]) }
        catch { FTToast.show("파일을 만들지 못했어요") }
    }
}
