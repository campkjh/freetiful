import SwiftUI

/// 워크스페이스 — 폰은 날짜로 묶은 할 일 목록 하나(누르면 그 줄이 바로 열린다) + 시트 · 사진.
/// 넓은 화면(맥 · 펼친 듀오)은 왼쪽에 할 일 · 시트 · 사진, 가운데에 할 일이나 시트 표/보드, 오른쪽에 줄 판
struct WorkspaceScreen: View {
    let query: [String: String]
    @Environment(\.ftScreen) private var screen
    @State private var width: CGFloat = 0
    /// 넓은 화면에서 연 줄 · 시트
    @State private var at: WsAt?
    @State private var file: WsFileModel?
    @State private var fileTitle = ""
    @State private var side = false
    private var store: WsStore { .shared }
    private var wide: Bool { width >= WsLook.wide }

    var body: some View {
        VStack(spacing: 0) {
            OfficeChipBar()
            Group { if width == 0 { Color.white } else if wide { desk } else { phone } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.white)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .officeFullWidth()
        .task(id: screen?.isVisible) { if screen?.isVisible != false { await store.open() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            if screen?.isVisible != false { Task { await store.loadRole(quiet: true) } }
        }
        .onChange(of: query, initial: true) { follow(query) }
        .onChange(of: wide) { _, now in if !now { fold() } }
        .onDisappear { store.stop() }
    }

    // MARK: 폰

    private var phone: some View {
        VStack(spacing: 0) {
            roles(inset: 20)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        notices
                        todo
                        if let view = store.view { WsShelf(view: view, now: nil, slim: false, open: open) }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 36)
                }
                .scrollIndicators(.hidden)
                .ftRefresh { await store.loadHome(); await store.loadRole(quiet: true) }
                .onChange(of: screen?.scrollToTop) { withAnimation(.ftSlide()) { reader.scrollTo("top", anchor: .top) } }
                .onChange(of: store.role) { reader.scrollTo("top", anchor: .top) }
            }
        }
    }

    // MARK: 넓은 화면

    private var desk: some View {
        let tight = width < 1080 && (at != nil || side)   // 좁으면 줄 판이 열린 동안 왼쪽 목록을 접는다
        return HStack(spacing: 0) {
            if !tight {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        roleHead.padding(.bottom, 8)
                        WsSideItem(icon: "checkCircleLine", title: "할 일", on: file == nil) { withAnimation(.ftOut(0.25)) { file = nil; at = nil } }
                        if let view = store.view { WsShelf(view: view, now: file?.id, slim: true, open: open) }
                    }
                    .padding(.vertical, 10)
                }
                .scrollIndicators(.hidden)
                .frame(width: 248).transition(.move(edge: .leading).combined(with: .opacity))
                line
            }
            if let file {
                WsSheetPane(model: file, wide: true, embed: true, hint: fileTitle) { side = $0 }.id(file.id).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("할 일").ft(20, .bold, .ftInk, ls: -0.4).padding(.top, 20)
                        notices
                        todo
                    }
                    .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 28).padding(.bottom, 36)
                }
                .ftRefresh { await store.loadHome(); await store.loadRole(quiet: true) }
                if let at {
                    line
                    row(at, side: true) { shut() }.id(at.id).frame(width: WsLook.side(width)).transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .clipped()
        .animation(.ftOut(0.28), value: tight)
    }
    private var line: some View { Color(ft: 0xEEF0F3).frame(width: 1).ignoresSafeArea(.container, edges: .bottom) }

    // MARK: 여는 일

    private enum Goal { case row(WsRef), file(WsFile), album(WsSource) }
    private func open(_ f: WsFile) { sheet(f.id, f.title, nil) }
    private func open(_ m: WsSource) { FTNav.shared.push(FTRoutes.path("/office/album/\(m.id)", ["title": m.title])) }
    private func open(_ any: WsShelf.Item) { switch any { case .file(let f): open(f); case .album(let m): open(m) } }
    private func sheet(_ id: String, _ title: String, _ tab: String?) {
        guard wide else { FTNav.shared.push(FTRoutes.path("/office/sheet/\(id)", ["title": title.ofNil, "sheet": tab])); return }
        guard file?.id != id || (tab != nil && file?.tab != tab) else { return }
        let next = WsFileModel(id, tab: tab)
        next.changed = { WsStore.shared.soon() }
        withAnimation(.ftOut(0.25)) { at = nil; side = false; fileTitle = title; file = next }
    }
    private func show(_ next: WsAt) {
        if wide { withAnimation(.ftOut(0.28)) { file = nil; at = next }; return }
        // 창이 다 내려간 뒤에 할 일 — 시트로 넘어가거나 캘린더로 돌아간다
        let then = WsThen()
        FTDialog.present(onDismiss: { if let go = then.go { go() } else if next.back { calendar() } }) { close in
            row(next, side: false, sheet: { f, tab in then.go = { sheet(f.id, f.title, tab) }; close(nil) }) { close(nil) }
        }
    }
    private func row(_ a: WsAt, side: Bool, sheet go: ((WsFile, String) -> Void)? = nil, close: @escaping () -> Void) -> some View {
        WsHomeRow(at: a, side: side, openSheet: { f, tab in if let go { go(f, tab) } else { sheet(f.id, f.title, tab) } }, changed: { store.soon() }, close: close)
    }
    private func shut() {
        let back = at?.back == true
        withAnimation(.ftOut(0.28)) { at = nil }
        if back { calendar() }
    }
    private func calendar() { ChatOffice.shared.open(["office": "schedule"]) }
    /// 펼친 화면을 접었다 — 보던 시트는 화면으로, 보던 줄은 아래 시트로 이어 간다
    private func fold() {
        let f = file, a = at
        file = nil; at = nil; side = false
        if let f { FTNav.shared.push(FTRoutes.path("/office/sheet/\(f.id)", ["title": fileTitle.ofNil, "sheet": f.tab])) } else if let a { Task { try? await Task.sleep(for: .milliseconds(450)); show(a) } }
    }
    private func setup() { FTNav.shared.push(FTRoutes.path("/office/setup", ["role": store.role])) }

    /// 캘린더 · 채팅 [바로가기] · 푸시가 가리키는 시트 줄이나 사진첩을 연다
    private func follow(_ q: [String: String]) {
        if let id = q["ws_file"]?.ofNil {
            Task {
                // 다 밀려 들어오고 화면 크기가 자리 잡은 다음에(펼친 듀오는 처음에 좁게 재진다)
                var last: CGFloat = 0, calm = 0
                for _ in 0..<120 where calm < 8 {
                    calm = width > 0 && width == last && screen?.isVisible != false ? calm + 1 : 0
                    last = width
                    try? await Task.sleep(for: .milliseconds(25))
                }
                if let tab = q["ws_sheet"]?.ofNil, let r = Int(q["ws_r"] ?? ""), r > 0 { show(WsAt(file: id, sheet: tab, r: r, title: "일정", back: q["ws_back"] == "1")) } else { sheet(id, "", q["ws_sheet"]) }
            }
        } else if let id = q["ws_m"], UUID(uuidString: id) != nil { Task { await album(id, q) } }
    }
    /// 볼 수 있는지 먼저 확인하고 연다. 폴더를 가리켰으면 사진첩 맨 위를 밑에 깔아 ← 로 돌아갈 수 있게
    private func album(_ id: String, _ q: [String: String]) async {
        let folder = q["ws_f"]?.ofNil.flatMap { f in q["ws_t"]?.ofNil.map { (id: f, ft: $0) } }
        let r = await WsAlbumModel.fetch(id, folder)
        guard let j = r.j else {
            if !r.cancelled { ofToast(r.fail?.code == "FORBIDDEN" ? "이 사진첩을 볼 권한이 없어요" : r.fail?.say("사진첩을 열지 못했어요") ?? "사진첩을 열지 못했어요", error: true) }
            return
        }
        let top = FTRoutes.path("/office/album/\(id)", ["title": j.source.title.text])
        guard let folder else { FTNav.shared.push(top, seed: j); return }
        FTNav.shared.push(top, animated: false)
        FTNav.shared.push(FTRoutes.path("/office/album/\(id)", ["f": folder.id, "t": folder.ft, "title": j.folder_name.text ?? "폴더", "up": j.source.title.text]))
    }

    // MARK: 직함 · 안내 · 할 일

    @ViewBuilder private func roles(inset: CGFloat) -> some View {
        let list = store.tabs
        if list.count > 1 || store.me.canSetup {
            HStack(spacing: 0) {
                if list.count > 1, let role = store.role {
                    FTUnderTabs(items: list.map { ($0.role, $0.role) }, now: role, size: 17, height: 46, inset: inset, pick: pick)
                } else { Spacer(minLength: 0) }
                gear
            }
            .padding(.trailing, 8)
        }
    }
    /// 넓은 화면 — 왼쪽 칸이 좁아 탭이 잘리므로 제목을 눌러 고른다
    @ViewBuilder private var roleHead: some View {
        if let role = store.role {
            let list = store.tabs
            HStack(spacing: 0) {
                if list.count > 1 {
                    Menu {
                        Picker("직함", selection: Binding { role } set: { pick($0) }) { ForEach(list) { r in Text(([r.role] + r.names).joined(separator: "  ")).tag(r.role) } }.pickerStyle(.inline).labelsHidden()
                    } label: {
                        HStack(spacing: 4) { Text(role).ft(20, .bold, .ftInk, ls: -0.4); OfIcon("arrowDown", 16, .ftHint) }.frame(height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("직함 \(role)")
                } else { Text(role).ft(20, .bold, .ftInk, ls: -0.4).frame(height: 44) }
                Spacer(minLength: 0)
                gear
            }
            .padding(.leading, 20).padding(.trailing, 8)
        }
    }
    private func pick(_ r: String) {
        guard r != store.role else { return }
        FTHaptic.select()
        withAnimation(.ftOut(0.25)) { at = nil; file = nil; side = false; store.pick(r) }
    }
    @ViewBuilder private var gear: some View {
        if store.me.canSetup {
            Button { FTHaptic.tap(); setup() } label: { OfIcon("setting", 22, .ftHint).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("구글 드라이브 연결 설정").help("구글 드라이브 연결 설정")
        }
    }
    @ViewBuilder private var notices: some View {
        if let e = store.homeError {
            OfEmpty("lock", e, "이사 직함이 있는 사내 계정만 워크스페이스를 써요.\nCTO에게 직함 등록을 부탁해 주세요.")
        } else if let home = store.home {
            if !home.bridge.connected {
                WsNotice(title: "구글 드라이브가 아직 연결 전이에요", text: home.me.canSetup ? "업무용 구글 계정을 한 번만 연결하면 시트를 여기서 보고 고칠 수 있어요." : home.bridge.error ?? "CTO가 연결하면 시트가 여기에 떠요.", button: home.me.canSetup ? "연결하기" : nil, action: setup)
            }
            if store.role == nil { OfEmpty("briefcase", "볼 수 있는 워크스페이스가 없어요", "이사 직함이 정해지면 그 직함 업무가 여기에 떠요.") }
        }
        if let view = store.view {
            if view.files.isEmpty, view.sources.isEmpty {
                WsNotice(title: "연결된 시트가 없어요", text: store.me.canSetup ? "구글 드라이브에서 \(view.role) 폴더나 시트를 고르면 그 안 시트가 전부 여기에 떠요." : "CTO에게 \(view.role) 폴더 연결을 부탁해 주세요.", button: store.me.canSetup ? "\(view.role) 폴더 연결하기" : nil, action: setup)
            } else if view.files.isEmpty, view.assigned.isEmpty, view.albums.isEmpty { none("아직 시트가 없어요", "연결한 폴더에 시트를 넣으면 여기에 모여요") }
        } else if store.role != nil, let e = store.viewError, !store.loading {
            WsNotice(title: e, text: nil, button: "다시 불러오기") { Task { await store.loadRole() } }
        }
    }
    @ViewBuilder private var todo: some View {
        if let view = store.view {
            if !view.files.isEmpty || !view.assigned.isEmpty {
                WsTodo(view: view, wide: wide, selected: wide ? at?.id : nil) { it in show(WsAt(file: it.file, sheet: it.sheet, r: it.r, title: it.title.ofNil ?? "\(it.sheet) \(it.r)행")) }.id("\(view.role)\(wide)")
            }
        } else if store.homeError == nil, store.viewError == nil, store.home == nil || store.role != nil {
            VStack(alignment: .leading, spacing: 0) { ForEach([0.34, 0.88, 0.76, 0.92, 0.3, 0.84, 0.7], id: \.self) { w in FTSkeleton(330 * w, 22, radius: 7).padding(.vertical, 12) } }.padding(.top, 14)
        }
    }
    private func none(_ title: String, _ text: String) -> some View {
        VStack(spacing: 6) { Text(title).ft(17, .semibold, .ftInk2); Text(text).ft(14.5, .regular, .ftHint).multilineTextAlignment(.center) }.frame(maxWidth: .infinity).padding(.top, 64).padding(.bottom, 40)
    }
}
/// 시트를 닫은 다음에 할 일을 쥐는 자리
@MainActor private final class WsThen { var go: (() -> Void)? }

private struct WsNotice: View {
    let title: String
    let text: String?
    var button: String?
    let action: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).ft(17, .bold, .ftInk, ls: -0.3)
            if let text { Text(text).ft(14.5, .regular, .ftHint, lh: 1.55).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            if let button { FTButton(button, action: action).padding(.top, 16) }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.top, 20)
    }
}

// MARK: 할 일

/// 날짜로 묶은 목록 하나 — 오늘 · 지난 일 · 나에게 온 일 · 내일 · 날짜별
private struct WsTodo: View {
    struct Item: Identifiable { let ref: WsRef, from: String?, twin: String?; var id: String { ref.id } }
    let selected: String?
    let open: (WsRef) -> Void
    private let late: [Item], loose: [Item], days: [Item], today = CalDay.today
    @State private var past = 3
    @State private var count: Int

    init(view: WsRoleView, wide: Bool, selected: String?, open: @escaping (WsRef) -> Void) {
        self.selected = selected; self.open = open
        // 폰은 아래 시트 · 사진까지 금방 닿게 짧게 접는다
        _count = State(initialValue: wide ? 20 : 8)
        var seen = Set<String>(), list: [(ref: WsRef, from: String?)] = []
        for it in view.assigned where seen.insert(it.id).inserted { list.append((it, it.role)) }
        for it in view.overdue + view.upcoming where seen.insert(it.id).inserted { list.append((it, nil)) }
        // 같은 날 같은 이름이 여러 시트에 있으면 시트 이름(한 시트 안이면 탭 이름)을 붙여 구분한다
        let twins = Dictionary(grouping: list.map(\.ref)) { "\($0.date?.ymd ?? "")|\($0.title)" }
        let items = list.map { x in
            let same = (twins["\(x.ref.date?.ymd ?? "")|\(x.ref.title)"] ?? []).filter { $0.id != x.ref.id }
            return Item(ref: x.ref, from: x.from, twin: same.contains { $0.file == x.ref.file } ? x.ref.sheet : same.isEmpty ? nil : x.ref.fileTitle)
        }
        let key = { (i: Item) in "\(i.ref.date?.ymd ?? "")\(i.ref.time ?? "99")" }, today = CalDay.today
        late = items.filter { $0.ref.date.map { $0 < today } == true }.sorted { key($0) > key($1) }
        days = items.filter { $0.ref.date.map { $0 >= today } == true }.sorted { key($0) < key($1) }
        loose = items.filter { $0.ref.date == nil }
    }

    var body: some View {
        if late.isEmpty, days.isEmpty, loose.isEmpty {
            VStack(spacing: 6) { Text("할 일이 없어요").ft(17, .semibold, .ftInk2); Text("45일 안에 날짜가 적힌 줄이 여기에 모여요").ft(14.5, .regular, .ftHint) }.frame(maxWidth: .infinity).padding(.top, 64).padding(.bottom, 40)
        } else {
            let shown = Array(days.prefix(count)), now = shown.filter { $0.ref.date == today }
            let later = Dictionary(grouping: shown.filter { $0.ref.date != today }) { $0.ref.date! }
            VStack(alignment: .leading, spacing: 0) {
                if !now.isEmpty { group("오늘", now.count, .ftPrimary, now) }
                if !late.isEmpty {
                    group("지난 일", late.count, .ftRed, Array(late.prefix(past)), dated: true)
                    if late.count > past { more(late.count - past) { past += 30 } }
                }
                if !loose.isEmpty { group("나에게 온 일", loose.count, .ftMute, loose) }
                ForEach(later.keys.sorted(), id: \.self) { d in group(d == today + 1 ? "내일" : "\(d.parts.m)월 \(d.parts.d)일 (\(CalDate.dow[d.dow]))", nil, .ftMute, later[d] ?? []) }
                if days.count > count { more(days.count - count) { count += 40 } }
            }
        }
    }
    private func group(_ title: String, _ n: Int?, _ color: Color, _ items: [Item], dated: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WsGroupHead(title: title, count: n, color: color)
            ForEach(items) { it in WsTodoLine(item: it, dated: dated, on: selected == it.id) { open(it.ref) } }
        }
    }
    private func more(_ n: Int, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); withAnimation(.ftOut(0.3)) { run() } } label: { Text("\(n)개 더 보기").ft(15, .semibold, .ftHint).frame(maxWidth: .infinity).frame(height: 48).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.98))
    }
}
private struct WsGroupHead: View {
    let title: String
    var count: Int?
    var color: Color = .ftMute
    var body: some View {
        HStack(spacing: 6) {
            Text(title).ft(17, .bold, .ftInk, ls: -0.3)
            if let count { Text("\(count)").ft(16, .semibold, color).contentTransition(.numericText()) }
        }
        .padding(.top, 26).padding(.bottom, 4)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}
private struct WsTodoLine: View {
    let item: WsTodo.Item
    let dated: Bool
    let on: Bool
    let action: () -> Void
    var body: some View {
        let it = item.ref, done = it.steps.count(where: \.done)
        let sub = [dated ? it.date.map { "\($0.dot) (\(WsText.rel($0)))" } : nil, WsText.time(it.time), item.twin ?? it.place, item.from.map { "\($0)에서" } ?? it.owner].compactMap { $0?.ofNil }
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(it.title.ofNil ?? "\(it.sheet) \(it.r)행").ft(16.5, .semibold, .ftInk, lh: 1.4, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                    Text(sub.isEmpty ? it.fileTitle : sub.joined(separator: " · ")).ft(14, .regular, .ftHint).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !it.steps.isEmpty { steps(it.steps, done) } else if let s = it.status?.ofNil { WsState(text: s) }
            }
            .frame(minHeight: 44).padding(.vertical, 11).padding(.horizontal, 12)
            .background(on ? Color(ft: 0xEDF4FF) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(WsLinePress()).padding(.horizontal, -12)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder private func steps(_ list: [WsStep], _ done: Int) -> some View {
        if done == list.count { OfIcon("checkCircle", 22, .ftPrimary).accessibilityLabel("모두 끝") } else {
            HStack(spacing: 3) {
                ForEach(list) { s in Capsule().fill(s.done ? Color.ftPrimary : .ftLine).frame(width: 14, height: 5) }
                Text("\(done)/\(list.count)").ft(14, .semibold, .ftHint).monospacedDigit().padding(.leading, 3)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(list.count)개 중 \(done)개 끝")
        }
    }
}
/// 목록 줄 누름 — 옅은 둥근 바탕(맥은 가리키기만 해도)
private struct WsLinePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration) }
    private struct Look: View {
        let configuration: Configuration
        @State private var hot = false
        var body: some View {
            configuration.label
                .background(configuration.isPressed ? Color.ftFill : hot ? Color(ft: 0xF7F8FA) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.2), value: configuration.isPressed)
                .onHover { hot = $0 }
        }
    }
}

// MARK: 시트 · 사진

/// 폰은 아래 목록, 넓은 화면은 왼쪽 줄(slim)
private struct WsShelf: View {
    enum Item { case file(WsFile), album(WsSource) }
    let view: WsRoleView
    let now: String?
    let slim: Bool
    let open: (Item) -> Void
    @State private var q = ""

    var body: some View {
        let term = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let files = view.files.filter { term.isEmpty || "\($0.title) \($0.folder ?? "")".lowercased().contains(term) }
        VStack(alignment: .leading, spacing: 0) {
            if slim { side(files) } else { list(files) }
        }
    }
    @ViewBuilder private func find(_ files: [WsFile]) -> some View {
        if view.files.count > 8 { WsSearch(hint: "시트 찾기", text: $q, height: slim ? 38 : 46).padding(.horizontal, slim ? 12 : 0).padding(.top, slim ? 12 : 4).padding(.bottom, 4) }
        if files.isEmpty, !q.isEmpty { Text("찾는 시트가 없어요").ft(14, .regular, .ftHint).padding(.horizontal, slim ? 20 : 0).padding(.vertical, 14) }
    }

    @ViewBuilder private func list(_ files: [WsFile]) -> some View {
        if !view.files.isEmpty {
            WsGroupHead(title: "시트", count: view.files.count)
            find(files)
            ForEach(files) { f in
                line(f.title, f.error ?? [f.folder, WsText.ago(f.updated).map { "\($0) 수정" }].compactMap { $0 }.joined(separator: " · ").ofNil ?? "구글 시트", bad: f.error != nil) { open(.file(f)) } lead: { EmptyView() }
            }
        }
        if !view.albums.isEmpty {
            WsGroupHead(title: "사진", count: view.albums.count)
            ForEach(view.albums) { m in
                let a = WsStore.shared.albums[m.id]
                line(m.title, WsCover.line(a), bad: a?.error != nil) { open(.album(m)) } lead: { WsCover(album: a) }
            }
        }
    }
    private func line<Lead: View>(_ title: String, _ sub: String, bad: Bool, _ run: @escaping () -> Void, @ViewBuilder lead: () -> Lead) -> some View {
        let lead = lead()
        return Button { FTHaptic.tap(); run() } label: {
            HStack(spacing: 14) {
                lead
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).ft(16.5, .semibold, .ftInk, lh: 1.4, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                    Text(sub).ft(14, .regular, bad ? .ftRed : .ftHint).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                OfIcon("arrowRight", 18, .ftMute)
            }
            .frame(minHeight: 44).padding(.vertical, 11).padding(.horizontal, 12).contentShape(Rectangle())
        }
        .buttonStyle(WsLinePress()).padding(.horizontal, -12)
    }

    /// 폴더가 둘 이상이면 폴더 이름으로 묶는다
    @ViewBuilder private func side(_ files: [WsFile]) -> some View {
        find(files)
        let folders = files.map { $0.folder ?? "" }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        ForEach(folders, id: \.self) { d in
            head(folders.count > 1 ? d.ofNil ?? "그 밖" : "시트")
            ForEach(files.filter { ($0.folder ?? "") == d }) { f in WsSideItem(icon: "document", title: f.title, on: now == f.id) { open(.file(f)) } }
        }
        if !view.albums.isEmpty {
            head("사진")
            ForEach(view.albums) { m in WsSideItem(icon: "picture", title: m.title, on: false) { open(.album(m)) } }
        }
    }
    private func head(_ t: String) -> some View { Text(t).ft(13, .semibold, .ftHint).lineLimit(1).padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 6) }
}
private struct WsSideItem: View {
    let icon: String
    let title: String
    let on: Bool
    let action: () -> Void
    @State private var hot = false
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 10) {
                OfIcon(icon, 19, on ? .ftPrimary : .ftMute)
                Text(title).ft(15, on ? .semibold : .medium, on ? .ftPrimary : .ftInk2, ls: -0.2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10).frame(height: 40)
            .background(on ? Color(ft: 0xEDF4FF) : hot ? Color(ft: 0xF7F8FA) : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98)).padding(.horizontal, 10).padding(.vertical, 1)
        .onHover { hot = $0 }.help(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
