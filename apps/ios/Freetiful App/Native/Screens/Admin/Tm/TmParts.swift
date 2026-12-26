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

/// 한 화면 안의 두 칸(운영 현황 | 페이지별 유입 …) — 맥은 판 머리의 탭이 대신한다(TmTab)
struct TmSegment: View {
    let items: [(id: String, title: String)]
    @Binding var value: String
    init(_ value: Binding<String>, _ items: [(String, String)]) { _value = value; self.items = items.map { (id: $0.0, title: $0.1) } }
    var body: some View {
        if AdLook.desk { EmptyView() } else { phone }
    }
    private var phone: some View {
        Picker("보기", selection: Binding(get: { value }, set: { next in FTHaptic.select(); withAnimation(.easeOut(duration: 0.18)) { value = next } })) {
            ForEach(items, id: \.id) { Text($0.title).tag($0.id) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 420)
        .padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 6)
    }
}

/// 맥 — 판 머리의 탭과 화면 안의 칸을 잇는다. 탭 주소의 ?t= 뒤가 칸 이름이고, 화면은 새로 만들지 않고 칸만 바뀐다(← 로 되돌아갈 자리가 늘지 않게)
@MainActor @Observable
final class TmTab {
    static let shared = TmTab()
    /// 두 칸짜리 메뉴 — 웹 nav 의 TM 탭과 같은 이름 · 차례
    nonisolated static let all: [String: [(String, String)]] = [
        "/admin/tm": [("", "운영 현황"), ("traffic", "페이지별 유입")],
        "/admin/tm/customers": [("", "고객"), ("mc", "사회자")],
        "/admin/tm/settlements": [("", "사회자별"), ("deal", "계약별")],
        "/admin/tm/alimtalk": [("", "발송"), ("tpl", "템플릿")],
        "/admin/tm/mcs": [("", "응대 관리"), ("people", "현황")],
    ]
    struct Wish: Equatable { let path: String; let t: String; let n: Int }
    /// 판에 보이는 화면의 지금 칸(메뉴 주소 → 칸)
    private(set) var now: [String: String] = [:]
    /// 머리에서 누른 탭 — 보이는 그 화면이 받아 간다
    private(set) var wish: Wish?
    fileprivate func show(_ path: String, _ t: String) { if now[path] != t { withAnimation(DA.ease) { now[path] = t } } }

    private static func split(_ tab: String) -> (path: String, t: String) {
        guard let r = tab.range(of: "?t=") else { return (tab, "") }
        return (String(tab[..<r.lowerBound]), String(tab[r.upperBound...]))
    }
    /// 이 탭이 켜져 있나(now = 지금 메뉴 주소)
    static func on(_ tab: String, _ now: String) -> Bool { let s = split(tab); return s.path == now && (shared.now[s.path] ?? "") == s.t }
    /// 보이는 화면 안의 칸이면 그 칸으로 바꾸고 true
    static func tap(_ tab: String, _ now: String) -> Bool {
        let s = split(tab)
        guard s.path == now, shared.now[s.path] != nil else { return false }
        shared.wish = Wish(path: s.path, t: s.t, n: (shared.wish?.n ?? 0) + 1)
        return true
    }
    /// 따로 띄운 창에는 판 머리가 없다 — 도구 막대의 메뉴로
    static func items(_ alone: Bool, _ path: String, _ t: String, _ set: @escaping (String) -> Void) -> [FTBarItem] {
        guard alone, let all = all[path] else { return [] }
        return [FTBarItem("tab", .text(all.first { $0.0 == t }?.1 ?? all[0].1), "보기", menu: all.map { x in FTMenuItem(x.1, on: x.0 == t) { set(x.0) } })]
    }
}
extension View {
    /// 두 칸짜리 TM 화면 — 맥의 머리 탭과 잇는다. alone = 따로 띄운 창(판 머리가 없다)
    func tmTabs(_ path: String, _ t: String, _ alone: Binding<Bool>, _ set: @escaping (String) -> Void) -> some View { modifier(TmTabLink(path: path, t: t, alone: alone, set: set)) }
}
private struct TmTabLink: ViewModifier {
    let path: String
    let t: String
    @Binding var alone: Bool
    let set: (String) -> Void
    @Environment(\.ftScreen) private var screen
    private struct Seen: Equatable { let on: Bool; let t: String }
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
            .onChange(of: Seen(on: screen?.isVisible ?? false, t: t), initial: true) { _, seen in
                guard seen.on else { return }
                let framed = FTNav.shared.root?.adminTop?.model === screen
                if alone == framed { alone = !framed }
                if framed { TmTab.shared.show(path, seen.t) }
            }
            .onChange(of: TmTab.shared.wish) { _, w in
                guard let w, w.path == path, w.t != t, !alone, screen?.isVisible == true else { return }
                withAnimation(DA.ease) { set(w.t) }
            }
        #else
        content
        #endif
    }
}

@MainActor
enum TmAccount {
    /// 모든 TM 화면의 ⋯ 끝에 붙는 줄 — 맥은 웹처럼 접속 줄(TmNow)의 ⋯ 에만 있다
    static func menu(separated: Bool = false) -> [FTMenuItem] { AdLook.desk ? [] : rows(separated: separated) }
    static func rows(separated: Bool = false) -> [FTMenuItem] {
        guard !TmStore.shared.token.isEmpty else { return [] }
        let out = FTMenuItem("다른 TM 계정으로", symbol: "person.crop.circle.badge.minus", separated: separated && TmStore.shared.isCommon) { TmStore.shared.signOut() }
        // 함께 쓰는 연결의 비밀번호는 바꿀 수 없다
        return TmStore.shared.isCommon ? [out] : [FTMenuItem("비밀번호 바꾸기", symbol: "key", separated: separated) { TmPasswordForm.open() }, out]
    }
}

/// 지금 접속 · 근무 중
struct TmNow: View {
    /// 맥 — 아래 여백(채팅은 10)
    var gap: CGFloat = 16
    @State private var over = false
    private let fresh = FTFresh()
    var body: some View {
        let store = TmStore.shared
        if let me = store.me {
            if AdLook.desk { desk(me) } else { AdCard {
                VStack(alignment: .leading, spacing: 10) {
                    line("지금 접속", ["\(me.label) (나)"] + store.online.map { store.label($0.who) })
                    line("근무 중", store.duty.isEmpty ? ["없음"] : store.duty.map(store.label))
                }
            } }
        }
    }
    /// 옅은 회색 한 줄(ad3-tm-now) — 끝의 ⋯ 가 내 TM 계정
    private func desk(_ me: TmMe) -> some View {
        let store = TmStore.shared
        let on = words("지금 접속", ["\(me.label) (나)"] + store.online.map { store.label($0.who) })
        let duty = words("근무 중", store.duty.isEmpty ? ["없음"] : store.duty.map(store.label))
        // 한 줄에 안 들어가면 '근무 중'이 둘째 줄로 내려가고 ⋯ 도 그 줄 끝에 선다(웹의 줄바꿈 그대로)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { on.lineLimit(1).fixedSize(); duty.lineLimit(1).fixedSize(); Spacer(minLength: 0); account(me) }
            VStack(alignment: .leading, spacing: 4) {
                on.fixedSize(horizontal: false, vertical: true).frame(minHeight: 19)
                HStack(spacing: 18) { duty.fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0); account(me) }
            }
        }
        .padding(.vertical, 6).padding(.leading, 14).padding(.trailing, 6).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .background(Color(ft: 0xF8F8FA), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.bottom, gap)
    }
    private func account(_ me: TmMe) -> some View {
        Menu { Section(me.email) { FTMenuRows(TmAccount.rows()) } } label: { DAIconFace(icon: "dots", over: over) }
            .buttonStyle(.plain).menuIndicator(.hidden).onHover { over = $0 }.help("내 TM 계정").accessibilityLabel("내 TM 계정")
    }
    private func words(_ name: String, _ people: [String]) -> Text {
        people.reduce(Text(name).font(.ft(13)).foregroundStyle(DA.mute)) { $0 + Text("\u{2002}").font(.ft(15)) + Text($1.replacingOccurrences(of: " ", with: "\u{00A0}")).font(.ft(13, .semibold)).foregroundStyle(DA.ink) }.tracking(-0.26)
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
            if AdLook.desk { desk(text) } else if feed.data == nil {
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
    /// 옅은 붉은 칸(ad3-err)
    private func desk(_ text: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(what) 불러오지 못했어요").ft(14, .semibold, DA.ink, lh: 1.45)
            Text(text).ft(13, .regular, DA.sub, lh: 1.55)
            DAButton("다시 시도", small: true) { Task { await feed.pull() } }.padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xFFF9F9), in: shape).overlay { shape.strokeBorder(Color(ft: 0xFBD9DB), lineWidth: 1).allowsHitTesting(false) }
        .padding(.bottom, 14)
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
            if AdLook.desk { desk(item) } else { HStack(spacing: 14) {
                Text(item.text).ft(15, .semibold, .ftInk2).lineLimit(2)
                Button { FTHaptic.tap(); TmUndo.shared.close(); item.run() } label: {
                    Text("되돌리기").ft(15, .bold, .ftBlueDeep).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
            .padding(.leading, 20).padding(.trailing, 18).frame(minHeight: 50)
            .ftGlass(Capsule(), tint: .white.opacity(0.7), interactive: true)
            .padding(.horizontal, FT.gutter).padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
    }
    private func desk(_ item: TmUndo.Item) -> some View {
        HStack(spacing: 12) {
            Text(item.text).ft(14, .medium, DA.ink, lh: 1.45).lineLimit(2)
            Button { TmUndo.shared.close(); item.run() } label: {
                Text("되돌리기").ft(14, .semibold, .ftBlueDeep).padding(.horizontal, 10).frame(height: 32).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
            }
            .buttonStyle(DAPress())
        }
        .padding(.leading, 18).padding(.trailing, 8).frame(minHeight: 48)
        .ftGlass(RoundedRectangle(cornerRadius: 16, style: .continuous), tint: .white.opacity(0.9))
        .shadow(color: Color(ft: 0x14183C).opacity(0.12), radius: 18, y: 8)
        .padding(.bottom, 24)
        .transition(.move(edge: .bottom).combined(with: .opacity))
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
    /// 맥 — 이름 옆 ⓘ
    var help: String?
    var off = false
    let save: (String) async -> Bool
    @State private var text = ""
    @State private var bad = false
    @State private var saving = false
    @FocusState private var on: Bool

    var body: some View {
        Group { if AdLook.desk { desk } else { phone } }
        .disabled(off)
        .onAppear { if !on { text = value } }
        .onChange(of: value) { _, next in if !on, !saving { text = next; bad = false } }
        .onChange(of: text) { _, next in if let limit, next.count > limit { text = String(next.prefix(limit)) } }
        .onChange(of: on) { _, now in if !now { commit() } }
        .onDisappear { if on { on = false; commit() } }
    }
    /// 흰 칸 36 · r10(여러 줄은 세 줄부터) — Esc 를 누르면 고치던 것을 버린다
    @ViewBuilder private var desk: some View {
        if let label { DAField(label, help: help) { box } } else { box }
    }
    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return HStack(alignment: lines > 1 ? .top : .center, spacing: 6) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(DA.dis), axis: lines > 1 ? .vertical : .horizontal)
                .textFieldStyle(.plain).font(.ft(14, .medium)).foregroundStyle(off ? DA.mute : DA.ink)
                .lineLimit(lines > 1 ? lines...20 : 1...1).lineSpacing(lines > 1 ? 5 : 0)
                .frame(minHeight: lines > 1 ? CGFloat(lines) * 21.7 : 0, alignment: .topLeading)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .focused($on).onSubmit { on = false }
                .onKeyPress(.escape) { guard on else { return .ignored }; text = value; on = false; return .handled }
            if saving { ProgressView().controlSize(.mini) }
        }
        .padding(.horizontal, 12).padding(.vertical, lines > 1 ? 9 : 0).frame(minHeight: 36)
        .background(off ? Color(ft: 0xF9F9FA) : .white, in: shape)
        .overlay { shape.strokeBorder(bad ? Color(ft: 0xE5484D) : on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
        .contentShape(shape).onTapGesture { if !off { on = true } }
        .animation(.easeOut(duration: 0.18), value: on)
    }
    private var phone: some View {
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
        if AdLook.desk { desk } else { phone }
    }
    private var desk: some View {
        DASelect(label ?? "고르기", options.map { ($0.value, $0.label) }, wish ?? value, set: pick).tall().disabled(off || wish != nil).opacity(off ? 0.5 : 1)
    }
    private var phone: some View {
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
