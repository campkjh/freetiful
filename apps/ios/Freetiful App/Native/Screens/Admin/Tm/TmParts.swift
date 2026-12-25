import SwiftUI

// TM 화면들이 같이 쓰는 조각 — 이름표 · 시각 · 접속 줄 · 저장되는 칸 · 되돌리기

extension AdTone {
    static func tm(_ name: String) -> AdTone {
        switch name { case "blue": .blue; case "green": .green; case "red": .red; case "orange": .orange; default: .gray }
    }
}
extension AdTag {
    /// 서버가 준 이름표 { text, tone }
    init(tm t: J) { self.init(t["text"].str, .tm(t.tone.str)) }
}

/// 자료 한 줄 — 서버 모양 그대로 들고 다닌다
struct TmRow: Identifiable {
    let id: String
    let j: J
    init(_ j: J, id: String? = nil) { self.j = j; self.id = id ?? j.id.str }
}

enum TmText {
    /// 12.25 (금) 14:30 — 올해가 아니면 해를 붙인다
    static func when(_ at: J) -> String { stamp(at.d, " HH:mm") }
    /// 12.25 (금)
    static func day(_ at: J) -> String { stamp(at.d, "") }
    private static func stamp(_ ms: Double?, _ tail: String) -> String {
        guard let ms, ms > 0 else { return "—" }
        let d = Date(timeIntervalSince1970: ms / 1000)
        let same = FTDate.calendar.component(.year, from: d) == FTDate.calendar.component(.year, from: Date())
        return FTDate.text(d, (same ? "" : "yyyy.") + "M.d (E)" + tail)
    }
    static func ago(_ at: J) -> String {
        let m = Int((Date().timeIntervalSince1970 * 1000 - (at.d ?? 0)) / 60000)
        return m < 1 ? "방금" : m < 60 ? "\(m)분 전" : m < 1440 ? "\(m / 60)시간 전" : "\(m / 1440)일 전"
    }
    static func ymd(_ at: J) -> String { (at.d ?? 0) > 0 ? AdText.ymd(at.date ?? Date()) : "" }
    static func inside(_ at: J, _ r: AdRange) -> Bool {
        if r.isAll { return true }
        let d = ymd(at)
        return !d.isEmpty && (r.from.isEmpty || d >= r.from) && (r.to.isEmpty || d <= r.to)
    }
    /// 찾기용 — 띄어쓰기 · 하이픈 없이
    static func flat(_ s: String) -> String { s.lowercased().filter { !$0.isWhitespace && $0 != "-" } }
    static func hit(_ q: String, _ parts: String...) -> Bool {
        let q = flat(q)
        return q.isEmpty || parts.contains { flat($0).contains(q) }
    }
    static func percent(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f%%", v) }
}

/// 한 화면 안의 두 칸(운영 현황 | 페이지별 유입 …)
struct TmSegment: View {
    let items: [(id: String, title: String)]
    @Binding var value: String
    init(_ value: Binding<String>, _ items: [(String, String)]) { _value = value; self.items = items.map { (id: $0.0, title: $0.1) } }
    var body: some View {
        Picker("보기", selection: Binding(get: { value }, set: { next in FTHaptic.select(); withAnimation(.easeOut(duration: 0.18)) { value = next } })) {
            ForEach(items, id: \.id) { Text($0.title).tag($0.id) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 420)
        .padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 6)
    }
}

@MainActor
enum TmAccount {
    /// 모든 TM 화면의 ⋯ 끝에 붙는 줄
    static func menu(separated: Bool = false) -> [FTMenuItem] {
        guard !TmStore.shared.token.isEmpty else { return [] }
        return [FTMenuItem("비밀번호 바꾸기", symbol: "key", separated: separated) { TmPasswordForm.open() },
                FTMenuItem("다른 TM 계정으로", symbol: "person.crop.circle.badge.minus") { TmStore.shared.signOut() }]
    }
}

/// 지금 접속 · 근무 중
struct TmNow: View {
    var body: some View {
        let store = TmStore.shared
        if let me = store.me {
            AdCard {
                VStack(alignment: .leading, spacing: 10) {
                    line("지금 접속", ["\(me.label) (나)"] + store.online.map { store.label($0.who) })
                    line("근무 중", store.duty.isEmpty ? ["없음"] : store.duty.map(store.label))
                }
            }
        }
    }
    private func line(_ name: String, _ people: [String]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(name).ft(14, .medium, .ftSub).frame(width: 64, alignment: .leading)
            Text(people.joined(separator: " · ")).ft(15, .semibold, .ftInk2, lh: 1.45).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 자료를 못 받았을 때 — 보던 것이 있으면 위에 한 칸, 없으면 화면 가득
struct TmFail: View {
    let feed: TmFeed
    let what: String
    var body: some View {
        if let error = feed.error {
            let text = TmStore.fail(error, "잠시 뒤 다시 시도해 주세요.")
            if feed.data == nil {
                FTEmpty("\(what) 불러오지 못했어요", text, icon: "lu-CloudOff", button: "다시 시도") { Task { await feed.pull() } }.frame(minHeight: 300)
            } else {
                HStack(spacing: 10) {
                    Text("\(what) 불러오지 못했어요").ft(14, .semibold, AdTone.orange.fg).frame(maxWidth: .infinity, alignment: .leading)
                    FTPill(title: "다시 시도") { Task { await feed.pull() } }
                }
                .padding(12).background(AdTone.orange.bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

extension View {
    /// 밀려 들어온 상세 — 뒤의 목록이 멈춰 있으니 여기서 이어 받는다. TM 로그인이 끊기면 목록(로그인 카드)으로
    /// own = 이 상세만의 자료(두 칸 배치에서도 목록과 따로 받는다)
    func tmDetail(_ feed: TmFeed, own: Bool = false) -> some View { modifier(TmDetailLive(feed: feed, own: own)) }
}
private struct TmDetailLive: ViewModifier {
    let feed: TmFeed
    let own: Bool
    @Environment(\.adPane) private var pane
    @Environment(\.ftNav) private var nav
    func body(content: Content) -> some View {
        if pane != nil { content.tmLive(feed, on: own) } else {
            content.overlay(alignment: .bottom) { TmUndoBar() }
                .tmLive(feed).tmPresence()
                .onChange(of: TmStore.shared.token.isEmpty) { _, gone in if gone { nav.pop() } }
        }
    }
}

// MARK: - 되돌리기

/// 바꾼 뒤 6초 동안 뜨는 '되돌리기' 막대
@MainActor @Observable
final class TmUndo {
    static let shared = TmUndo()
    struct Item: Equatable {
        let id = UUID()
        let text: String
        let run: () -> Void
        static func == (a: Item, b: Item) -> Bool { a.id == b.id }
    }
    private(set) var item: Item?
    func show(_ text: String, _ run: @escaping () -> Void) {
        let next = Item(text: text, run: run)
        withAnimation(.ftSpring) { item = next }
        UIAccessibility.post(notification: .announcement, argument: text)
        Task {
            try? await Task.sleep(for: .seconds(6))
            if item == next { close() }
        }
    }
    func close() { withAnimation(.ftSpring) { item = nil } }
}
struct TmUndoBar: View {
    @Environment(\.adActive) private var active
    var body: some View {
        if active, let item = TmUndo.shared.item {
            HStack(spacing: 14) {
                Text(item.text).ft(15, .semibold, .ftInk2).lineLimit(2)
                Button { FTHaptic.tap(); TmUndo.shared.close(); item.run() } label: {
                    Text("되돌리기").ft(15, .bold, .ftBlueDeep).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
            .padding(.leading, 20).padding(.trailing, 18).frame(minHeight: 50)
            .ftGlass(Capsule(), tint: .white.opacity(0.7), interactive: true)
            .padding(.horizontal, FT.gutter).padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - 저장되는 칸

/// 바꾸면 바로 저장되는 칸 — 칸을 떠나거나 완료를 누르면 저장. 쓰는 동안엔 새로 받은 값이 덮지 않는다
struct TmSaveField: View {
    var label: String?
    var placeholder = ""
    let value: String
    var keyboard: UIKeyboardType = .default
    /// 못 바꾸면 앞 값으로
    var back = false
    var lines = 1
    var limit: Int?
    var off = false
    let save: (String) async -> Bool
    @State private var text = ""
    @State private var bad = false
    @State private var saving = false
    @FocusState private var on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { FTLabel(label) }
            HStack(spacing: 8) {
                TextField("", text: $text, prompt: Text(placeholder).font(.ft(16)).foregroundStyle(Color.ftMute), axis: lines > 1 ? .vertical : .horizontal)
                    .font(.ft(16, .medium)).foregroundStyle(off ? Color.ftHint : .ftInk)
                    .lineLimit(lines > 1 ? lines...12 : 1...1).lineSpacing(lines > 1 ? 4 : 0)
                    .keyboardType(keyboard)
                    .autocorrectionDisabled(keyboard != .default).textInputAutocapitalization(.never)
                    .submitLabel(.done).focused($on)
                    .onSubmit { on = false }
                if saving { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14).padding(.vertical, lines > 1 ? 13 : 0)
            .frame(minHeight: 48)
            .background(off ? Color.ftFillSoft : .white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(bad ? Color.ftRed : on ? .ftBlue : .ftLine, lineWidth: 1.5))
            .contentShape(Rectangle())
            .onTapGesture { if !off { on = true } }
            .animation(.easeOut(duration: 0.15), value: on)
        }
        .disabled(off)
        .onAppear { if !on { text = value } }
        .onChange(of: value) { _, next in if !on, !saving { text = next; bad = false } }
        .onChange(of: text) { _, next in if let limit, next.count > limit { text = String(next.prefix(limit)) } }
        .onChange(of: on) { _, now in if !now { commit() } }
        .onDisappear { if on { on = false; commit() } }
    }
    private func commit() {
        let next = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = next
        guard next != value else { bad = false; return }
        saving = true
        Task {
            let ok = await save(next)
            saving = false
            guard !on else { return }
            if !ok, back { text = value; bad = false } else { bad = !ok }
        }
    }
}

/// 고르면 바로 저장되는 칸(시스템 메뉴)
struct TmPickField: View {
    var label: String?
    let value: String
    let options: [(value: String, label: String)]
    var off = false
    let save: (String) async -> Bool
    /// 저장하는 동안 고른 것을 먼저 보여 준다
    @State private var wish: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { FTLabel(label) }
            Menu {
                Picker(label ?? "고르기", selection: Binding(get: { wish ?? value }, set: pick)) { ForEach(options, id: \.value) { Text($0.label).tag($0.value) } }
            } label: {
                HStack(spacing: 8) {
                    let now = wish ?? value, text = options.first { $0.value == now }?.label ?? now
                    Text(text).ft(16, .medium, off ? .ftHint : now.isEmpty ? .ftMute : .ftInk).lineLimit(1)
                    Spacer(minLength: 0)
                    if wish != nil { ProgressView().controlSize(.small) } else { Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftMute) }
                }
                .padding(.horizontal, 14).frame(height: 48)
                .background(off ? Color.ftFillSoft : .white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .disabled(off || wish != nil)
            .accessibilityLabel(label ?? "고르기")
        }
    }
    private func pick(_ next: String) {
        guard next != value, wish == nil else { return }
        FTHaptic.select()
        wish = next
        Task { _ = await save(next); wish = nil }
    }
}
