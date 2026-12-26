import SwiftUI

// 맥 — 운영 · 분석 화면의 조각. 웹 ad3.css 의 치수 그대로(아이폰에서는 쓰지 않는다)

/// 조절 칸의 줄 고르기(CtlRows) — 이름 … 수
struct OpsPicks: View {
    let options: [(id: String, title: String, n: Int?)]
    @Binding var value: String
    var body: some View {
        VStack(spacing: 6) {
            ForEach(options, id: \.id) { o in
                DAPickRow(title: o.title, count: o.n?.comma, on: o.id == value) {
                    guard o.id != value else { return }
                    FTHaptic.select(); withAnimation(DA.ease) { value = o.id }
                }
            }
        }
    }
}

/// 알림 칸(ad3-note) — 굵은 첫 줄 + 설명
struct OpsSay: View {
    var title: String?
    var text: String?
    var bad = false
    var body: some View {
        let ink = Color(ft: bad ? 0xC53B40 : 0xA84B06)
        VStack(alignment: .leading, spacing: 0) {
            if let title { Text(title).ft(13.5, .semibold, ink, lh: 1.6) }
            if let text, !text.isEmpty { Text(text).ft(13.5, .regular, ink, lh: 1.6) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(ft: bad ? 0xFFF5F5 : 0xFFF2E6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
/// 불러오지 못했을 때(ad3-err)
struct OpsErr: View {
    let what: String
    let retry: () async -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 4) {
            Text("\(what) 불러오지 못했어요").ft(14, .semibold, DA.ink)
            Text("잠시 뒤 다시 시도해 주세요.").ft(13, .regular, DA.sub, lh: 1.55)
            DAButton("다시 시도", small: true) { Task { await retry() } }.padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xFFF9F9), in: shape).overlay { shape.strokeBorder(Color(ft: 0xFBD9DB), lineWidth: 1) }
        .padding(.bottom, 14)
    }
}

/// 누르면 복사되는 글(ad3-copy)
struct OpsCopy: View {
    let text: String
    let done: String
    @State private var over = false
    var body: some View {
        Button { OpsText.copy(text, done) } label: {
            HStack(spacing: 5) { DA1(text).monospacedDigit(); Mo("copy", 13, over ? DA.sub : DA.dis) }
                .padding(.horizontal, 6).padding(.vertical, 4)
                .background(over ? Color(ft: 0xF4F4F6) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.help("눌러서 복사").padding(.horizontal, -6).padding(.vertical, -4)
    }
}
/// 파란 글 — 올리면 밑줄(ad3-link)
struct OpsLink: View {
    let text: String
    var bold = false
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) { Text(text).ft(14, bold ? .semibold : .medium, .ftBlue).underline(over).lineLimit(1).truncationMode(.tail).frame(minHeight: 20) }
            .buttonStyle(.plain).onHover { over = $0 }
    }
}

/// 여러 줄 글 칸(ad3-in area)
struct OpsArea: View {
    let placeholder: String
    @Binding var text: String
    var lines = 3
    /// 창이 뜨면 바로 적을 수 있게
    var first = false
    var leave: (() -> Void)?
    @FocusState private var on: Bool
    init(_ placeholder: String, _ text: Binding<String>, lines: Int = 3, first: Bool = false, leave: (() -> Void)? = nil) { self.placeholder = placeholder; _text = text; self.lines = lines; self.first = first; self.leave = leave }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(DA.dis), axis: .vertical)
            .textFieldStyle(.plain).font(.ft(14, .medium)).foregroundStyle(DA.ink).lineSpacing(5).lineLimit(lines...20).focused($on)
            .frame(minHeight: max(56, CGFloat(lines) * 21.7 + 2), alignment: .topLeading)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
            .contentShape(shape).onTapGesture { on = true }.animation(.easeOut(duration: 0.18), value: on)
            .onChange(of: on) { _, now in if !now { leave?() } }
            .task { if first { try? await Task.sleep(for: .milliseconds(350)); on = true } }
    }
}
/// 미리 적어 둔 까닭 칩(ad3-picks)
struct OpsPickChip: View {
    let title: String
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: tap) {
            Text(title).ft(13.5, on ? .semibold : .medium, on ? DA.dark : DA.text).lineLimit(1).fixedSize().padding(.horizontal, 12).frame(height: 34)
                .background(over ? Color(ft: 0xFAFAFB) : .white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(DAPress()).onHover { over = $0 }
    }
}

/// 글 두 줄 + 오른쪽 것 / 회색 안내 — 작은 빈 칸(ad3-empty mini)
struct OpsNone: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(15, .semibold, DA.ink).frame(maxWidth: .infinity).padding(.vertical, 26).padding(.horizontal, 12) }
}

/// 묶음 제목 오른쪽의 작은 단추 — 맥은 웹 Hb sm, 아이폰은 유리 알약
struct OpsSmall: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View { if AdLook.desk { DAButton(title, small: true, action: action) } else { FTPill(title: title, action: action) } }
}

/// 하나씩 처리하는 신청의 조절 칸(찾기 → 상태)과 걸린 칩(상태 → 찾는 말)
struct OpsCaseRail: View {
    let placeholder: String
    @Binding var query: String
    @Binding var status: String
    let options: [(id: String, title: String, count: Int?)]
    /// 늘 칩으로 보이는 기본 상태(보낼 차례) — nil 이면 '전체'가 안 고른 상태
    var base: String?
    @Environment(\.adFilterLook) private var look
    var body: some View {
        if look == .rail {
            DAGroup("찾기") { DASearch(placeholder, $query) }
            DAGroup("상태") { OpsPicks(options: options.map { ($0.id, $0.title, $0.count) }, value: $status) }
        } else {
            let rest = base ?? "all"
            if base != nil || status != rest, let hit = options.first(where: { $0.id == status }) { DASetChip(hit.title, status == rest ? nil : { status = rest }) }
            if !query.isEmpty { DASetChip("‘\(query)’") { query = "" } }
        }
    }
}

/// 웹 어드민의 별(ad3 IcStar) — 같은 경로 그대로
struct OpsStar: View {
    let size: CGFloat
    var on = true
    init(_ size: CGFloat, on: Bool = true) { self.size = size; self.on = on }
    private struct Mark: Shape {
        func path(in r: CGRect) -> Path {
            let k = r.width / 24
            var p = Path(), at = CGPoint(x: 12, y: 3.3)
            p.move(to: CGPoint(x: at.x * k, y: at.y * k))
            for (dx, dy) in [(2.7, 5.5), (6, 0.9), (-4.4, 4.2), (1.1, 6), (-5.4, -2.9), (-5.4, 2.9), (1.1, -6), (-4.4, -4.2), (6, -0.9)] as [(CGFloat, CGFloat)] {
                at = CGPoint(x: at.x + dx, y: at.y + dy); p.addLine(to: CGPoint(x: at.x * k, y: at.y * k))
            }
            p.closeSubpath(); return p
        }
    }
    var body: some View { Mark().fill(Color(ft: on ? 0xFFC342 : 0xE5E5EB)).frame(width: size, height: size).accessibilityHidden(true) }
}

/// 돈 칸 — 치는 동안 바로 콤마가 붙는다(웹 num). 맥의 글 칸은 바인딩이 돌려준 글을 칸을 벗어날 때까지 다시 그리지 않아, 보이는 글을 여기서 쥔다.
struct OpsWon: View {
    @Binding var won: Int
    let digits: Int
    @State private var text: String
    init(_ won: Binding<Int>, digits: Int) { _won = won; self.digits = digits; _text = State(initialValue: Self.show(won.wrappedValue)) }
    private static func show(_ n: Int) -> String { n > 0 ? n.comma : "" }
    var body: some View {
        DAInput("0", $text, unit: "원")
            .onChange(of: text) { _, now in
                let n = Int(now.filter(\.isNumber).prefix(digits)) ?? 0
                if n != won { won = n }
                if Self.show(n) != now { text = Self.show(n) }
            }
            .onChange(of: won) { _, now in if Self.show(now) != text { text = Self.show(now) } }
    }
}
