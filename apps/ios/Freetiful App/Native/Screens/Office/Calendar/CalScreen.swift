import SwiftUI

/// 사내 캘린더 — 채팅 탭 [캘린더] 칩. 보던 달 · 날 · 펼침은 CalStore 가 쥐고 있어 시트 줄에 갔다 와도 그대로다
struct CalScreen: View {
    let query: [String: String]
    @Environment(\.ftScreen) private var screen
    @State private var plus = CGRect.zero
    @State private var dial = false
    /// 시트 줄을 보러 가 있다 — 돌아오면 한 번 더 읽는다
    @State private var gone = false

    private var store: CalStore { .shared }
    private var wide: Bool { FTLayout.shared.isWide }
    /// 날 시트가 올라와 있는 동안은 아래 탭 막대를 내려 둔다
    private var tucked: Bool { store.open && store.mode == .month && !wide && !store.notReady }

    var body: some View {
        VStack(spacing: 0) {
            OfficeChipBar()
            head
            if store.notReady {
                ScrollView { OfNotReady(what: "사내 캘린더") }
            } else {
                content.overlay(alignment: .bottom) { floating }
            }
        }
        .background(Color.white)
        .officeFullWidth()
        .officeEvery(15, id: store.anchor) { store.begin(); await store.load() }
        .task { await store.loadTargets() }
        .onAppear { store.begin() }
        .onChange(of: tucked, initial: true) { tuck(tucked) }
        // 다른 탭으로 나가면 막대를 돌려놓는다(위에 화면을 민 동안은 그대로 — 돌아올 때 깜빡이지 않게)
        .onChange(of: screen?.isVisible) { _, on in
            if on == true {
                tuck(tucked)
                // 시트에서 고친 것은 서버가 1.5초 뒤 캘린더에 맞춘다
                if gone { gone = false; store.refreshLater([2.5]) }
            } else if FTNav.shared.root?.tabs.page?.info.id != "chat" { tuck(false) }
        }
        .onChange(of: screen?.scrollToTop) { store.pick(store.today) }
        .onDisappear { tuck(false) }
    }
    private func tuck(_ on: Bool) { FTNav.shared.root?.tabs.setBarHidden(on) }

    // MARK: 머리

    private var head: some View {
        HStack(spacing: 0) {
            if query["from"] == "chat" {
                headIcon("close", "닫기", 22) { ChatOffice.shared.open(["office": "chat"]) }.padding(.leading, -8)
            }
            Button { FTHaptic.tap(); pickDate() } label: {
                HStack(spacing: 3) {
                    Text(store.title).ft(21, .bold, .ftInk, ls: -0.6).id(store.title).transition(.opacity)
                    OfIcon("arrowDown", 18)
                }
                .frame(height: 44).contentShape(Rectangle())
                .animation(.easeOut(duration: 0.3), value: store.title)
            }
            .buttonStyle(FTPress(scale: 0.97))
            .accessibilityLabel("\(store.title) — 날짜 고르기")
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                if !(wide && store.mode == .month) {
                    let folded = store.mode == .month && store.open
                    headIcon(folded ? "calendarClock" : "tableHorizontal", store.mode != .month ? "달력으로" : folded ? "달력 펼치기" : "날 일정 보기") { store.toggle() }
                }
                headIcon("bell", "알림") { CalPanels.bell(open: openEvent) }
                headIcon("menu", "메뉴") { CalDrawer.show(search: search, settings: CalPanels.settings, add: { edit(OfficeEvent(todo: false, day: store.newDay)) }) }
            }
            .padding(.trailing, -8)
        }
        .padding(.horizontal, 20).frame(height: 60)
    }
    private func headIcon(_ icon: String, _ label: String, _ size: CGFloat = 24, action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            OfIcon(icon, size).id(icon).transition(.scale(scale: 0.6).combined(with: .opacity))
                .frame(width: 40, height: 44).contentShape(Rectangle())
                .animation(.spring(response: 0.28, dampingFraction: 0.7), value: icon)
        }
        .buttonStyle(FTPress(scale: 0.86))
        .accessibilityLabel(label)
    }

    // MARK: 본문

    private var content: some View { ZStack { mode }.frame(maxWidth: .infinity, maxHeight: .infinity).animation(.easeOut(duration: 0.2), value: store.mode) }
    @ViewBuilder private var mode: some View {
        switch store.mode {
        case .month:
            CalMonthBoard(snap: CalSnap(month: store.month, selected: store.selected, today: store.today, weekStart: store.weekStart, version: store.version, open: store.open, lunar: store.lunar, wide: wide),
                          open: openItem, toggle: toggle, add: { edit(OfficeEvent(todo: false, day: $0)) })
                .ignoresSafeArea(edges: .bottom)
                .transition(.opacity)
        case .day: CalDayView(open: openItem, toggle: toggle).transition(.opacity)
        case .week: CalWeekView(open: openItem, toggle: toggle).transition(.opacity)
        case .list: CalListView(open: openItem, toggle: toggle).transition(.opacity)
        case .todo: CalTodoView(open: openItem, toggle: toggle, add: { edit(OfficeEvent(todo: true, day: store.today)) }).transition(.opacity)
        }
    }

    private var floating: some View {
        // 두 칸이면 '오늘'은 달력 일정을 가리지 않게 날 목록 칸 가운데에 선다
        let split = wide && store.mode == .month
        return ZStack(alignment: .bottom) {
            Button { FTHaptic.tap(); withAnimation(.ftSnappy) { store.pick(store.today) } } label: {
                Text("오늘").ft(14, .semibold, .ftInk2, ls: -0.3).padding(.horizontal, 15).frame(height: 32).ftGlass(Capsule(), interactive: true)
            }
            .buttonStyle(FTPress(scale: 0.92))
            .accessibilityLabel("오늘로")
            .padding(.bottom, 26)
            .frame(width: split ? CalMonthController.side(FTLayout.shared.width) : nil)
            .frame(maxWidth: .infinity, alignment: split ? .trailing : .center)
            adder
            .accessibilityLabel("할 일·일정 추가")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { plus = $0 }
            .opacity(dial ? 0 : 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 16).padding(.bottom, 16)
        }
        .shadow(color: .black.opacity(0.08), radius: 9, y: 4)
    }

    private var addFace: some View { OfIcon("plus", 26).frame(width: 52, height: 52).ftGlass(Circle(), interactive: true).contentShape(Circle()) }
    @ViewBuilder private var adder: some View {
        #if targetEnvironment(macCatalyst)
        Menu {
            Button("할 일") { add(.todo, store.newDay) }
            Button("일정") { add(.event, store.newDay) }
            if !store.targets.isEmpty { Button("구글 시트 일정") { add(.sheet, store.newDay) } }
        } label: { addFace }
        #else
        Button { FTHaptic.tap(); openDial() } label: { addFace }.buttonStyle(FTPress(scale: 0.9))
        #endif
    }

    // MARK: 하는 일

    private func add(_ pick: CalDial.Pick?, _ day: CalDay) {
        switch pick {
        case .todo: edit(OfficeEvent(todo: true, day: day))
        case .event: edit(OfficeEvent(todo: false, day: day))
        case .sheet: WsCalSheetAdd.show(day: day, targets: store.targets) { store.refreshLater([2.5, 7]) }
        case nil: break
        }
    }
    private func openDial() {
        let day = store.newDay
        dial = FTOverlay.present { close in
            CalDial(at: plus, sheets: !store.targets.isEmpty) { pick in
                dial = false
                close { add(pick, day) }
            }
        }
    }
    private func pickDate() {
        let start = store.mode == .month && store.selected.month != store.month ? store.month.first : store.selected
        CalPick.date(start) { store.pick($0) }
    }
    private func search() { CalPanels.search { store.pick($0.start); openEvent($0) } }

    private func toggle(_ it: CalItem) {
        if let e = it.ev, e.isSheet { openRow(e) } else { Task { await store.toggleTodo(it) } }
    }
    private func openItem(_ it: CalItem) { if let e = it.ev { openEvent(e) } }
    private func openEvent(_ e: OfficeEvent) { if e.isSheet { openRow(e) } else { edit(e) } }

    /// 워크스페이스 구글 시트에서 온 일정 — 폼 대신 그 줄로. 닫으면 이 화면이 그대로 다시 나온다
    private func openRow(_ e: OfficeEvent) {
        guard let row = e.row else { ofToast("워크스페이스 시트에서 온 일정이에요"); return }
        gone = true
        FTNav.shared.push(FTRoutes.path("/office/sheet/\(row.file)", ["sheet": row.sheet, "r": "\(row.r)", "back": "1"]))
    }

    private func edit(_ e: OfficeEvent) {
        FTDialog.present { close in
            CalForm(e) { act in
                close {
                    switch act {
                    // 화면에 먼저 얹고, 저장하지 못하면 쓰던 폼을 그대로 다시 연다
                    case .save(let next): Task { if await !store.save(next) { edit(next) } }
                    case .delete: Task { await store.delete(e) }
                    case .source(let m): ChatOffice.shared.open(["office": "chat", "m": m])
                    case .close: break
                    }
                }
            }
        }
    }
}
