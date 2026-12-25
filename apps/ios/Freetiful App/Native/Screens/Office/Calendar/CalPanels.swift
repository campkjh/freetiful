import SwiftUI

/// + 판 — 할 일 · 일정 · 구글 시트 일정이 + 위로 튀어나온다
struct CalDial: View {
    enum Pick { case todo, event, sheet }
    /// + 단추 자리(창 좌표)
    let at: CGRect
    let sheets: Bool
    /// 고른 것(그냥 닫으면 nil)
    let done: (Pick?) -> Void
    @State private var on = false

    var body: some View {
        GeometryReader { geo in
            let box = geo.frame(in: .global)
            ZStack(alignment: .bottomTrailing) {
                Color.black.opacity(on ? 0.42 : 0).contentShape(Rectangle()).onTapGesture { finish(nil) }
                    .accessibilityLabel("닫기").accessibilityAddTraits(.isButton)
                VStack(alignment: .trailing, spacing: 16) {
                    item("할 일", "checkCircleLine", 26, CalKind.todo.hex, sheets ? 0.07 : 0.045, .todo)
                    item("일정", "calendarCheck", 24, CalKind.manual.hex, sheets ? 0.035 : 0, .event)
                    if sheets { item("구글 시트 일정", "excel", 24, 0x0F9D58, 0, .sheet) }
                    Button { finish(nil) } label: {
                        OfIcon("plus", 26).rotationEffect(.degrees(on ? 45 : 0)).frame(width: 52, height: 52).ftGlass(Circle(), tint: .white.opacity(0.85), interactive: true).contentShape(Circle())
                    }
                    .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel("닫기").padding(.top, 4)
                }
                .padding(.trailing, max(0, box.maxX - at.maxX)).padding(.bottom, max(0, box.maxY - at.maxY))
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) { on = true } }
    }
    private func item(_ title: String, _ icon: String, _ size: CGFloat, _ hex: UInt32, _ delay: Double, _ pick: Pick) -> some View {
        Button { FTHaptic.tap(); finish(pick) } label: {
            HStack(spacing: 14) {
                Text(title).ft(15.5, .bold, .white, ls: -0.3).shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                OfIcon(icon, size, .white).frame(width: 52, height: 52).background(Color(ft: hex), in: Circle()).shadow(color: .black.opacity(0.25), radius: 9, y: 6)
            }
        }
        .buttonStyle(FTPress(scale: 0.94))
        .scaleEffect(on ? 1 : 0.6, anchor: UnitPoint(x: 0.88, y: 0.5)).offset(y: on ? 0 : 24).opacity(on ? 1 : 0)
        .animation(.spring(response: 0.34, dampingFraction: 0.72).delay(on ? delay : 0), value: on)
    }
    private func finish(_ pick: Pick?) {
        guard on else { return }
        withAnimation(.easeOut(duration: 0.2)) { on = false }
        Task { try? await Task.sleep(for: .milliseconds(200)); done(pick) }
    }
}

/// 고르기 시트 — 날짜 · 시각 · 하나 고르기
@MainActor
enum CalPick {
    static func date(_ day: CalDay, _ pick: @escaping (CalDay) -> Void) {
        FTDialog.present { close in DateWheel(date: day.date) { d in close { pick(CalDay(d)) } } }
    }
    /// clear 가 있으면 '없음' 단추
    static func time(_ time: String, clear: String? = nil, _ pick: @escaping (String?) -> Void) {
        FTDialog.present { close in TimeWheel(date: CalDay.today.at(time), clear: clear) { t in close { pick(t) } } }
    }
    struct Choice<V: Hashable> { let value: V; let title: String; var sub: String?; var hex: UInt32? }
    static func one<V: Hashable>(_ title: String, _ items: [Choice<V>], _ now: V, _ pick: @escaping (V) -> Void) {
        FTDialog.present { close in
            FTSheet(title, inset: 0) {
                VStack(spacing: 0) {
                    ForEach(items, id: \.value) { it in
                        Button { FTHaptic.select(); close { pick(it.value) } } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(it.title).ft(16, it.value == now ? .bold : .medium, .ftInk)
                                    if let sub = it.sub { Text(sub).ft(12.5, .regular, .ftHint) }
                                }
                                Spacer(minLength: 8)
                                if let hex = it.hex { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(ft: hex)).frame(width: 20, height: 20) }
                                OfIcon("check", 20, .ftBlue).opacity(it.value == now ? 1 : 0)
                            }
                            .padding(.horizontal, 24).padding(.vertical, 8).frame(minHeight: 52)
                        }
                        .buttonStyle(FTRowPress())
                        .accessibilityAddTraits(it.value == now ? .isSelected : [])
                    }
                }
            }
        }
    }

    private struct DateWheel: View {
        @State var date: Date
        let done: (Date) -> Void
        var body: some View {
            let y = CalDay.today.parts.y
            FTSheet {
                FTDatePicker(date: $date, mode: .date, style: .wheels, range: CalDay(y - 30, 1, 1).date...CalDay(y + 30, 12, 31).date).frame(height: 212).frame(maxWidth: 380).frame(maxWidth: .infinity)
            } footer: { FTButton("확인") { done(date) } }
        }
    }
    private struct TimeWheel: View {
        @State var date: Date
        let clear: String?
        let done: (String?) -> Void
        var body: some View {
            FTSheet {
                FTDatePicker(date: $date, mode: .time, style: .wheels, minuteStep: 5).frame(height: 212).frame(maxWidth: 320).frame(maxWidth: .infinity)
            } footer: {
                HStack(spacing: FT.buttonGap) {
                    if let clear { FTButton(clear, .secondary) { done(nil) } }
                    FTButton("확인") { done(CalTime.of(date)) }
                }
            }
        }
    }
}

/// 종 · 검색 · 설정
@MainActor
enum CalPanels {
    static func bell(open: @escaping (OfficeEvent) -> Void) {
        FTDialog.present { close in CalBell { e in close { open(e) } } source: { m in close { ChatOffice.shared.open(["office": "chat", "m": m]) } } }
    }
    static func search(open: @escaping (OfficeEvent) -> Void) {
        FTDialog.present(large: true) { close in CalSearch { e in close { open(e) } } }
    }
    static func settings() { FTDialog.present { _ in CalSettings() } }
}

/// 묶음 이름(지난 할 일 3)
struct CalGroup: View {
    let title: String
    var count: Int?
    var body: some View {
        HStack(spacing: 4) {
            Text(title).ft(13, .semibold, .ftHint, ls: -0.3)
            if let count { Text("\(count)").ft(13, .semibold, .ftMute) }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 16, leading: 20, bottom: 6, trailing: 20))
        .accessibilityElement(children: .combine)
    }
}
/// 다가오는 7일 + AI 가 채팅에서 올린 일정(최근 2주)
private struct CalBell: View {
    let open: (OfficeEvent) -> Void
    let source: (String) -> Void
    @State private var events: [OfficeEvent]?

    var body: some View {
        let today = CalDay.today
        FTSheet("알림", inset: 0) {
            VStack(spacing: 0) {
                if let events {
                    let soon = upcoming(events, today), ai = fromChat(events)
                    CalGroup(title: "다가오는 7일")
                    if soon.isEmpty { none("7일 안에 일정이 없어요") }
                    ForEach(Array(soon.enumerated()), id: \.element.id) { i, it in row(it, i, today) }
                    CalGroup(title: "AI가 채팅에서 추가").padding(.top, 8)
                    if ai.isEmpty { none("최근 2주 동안 채팅에서 온 일정이 없어요") }
                    ForEach(Array(ai.enumerated()), id: \.element.id) { i, e in aiRow(e, i) }
                } else {
                    none("불러오는 중…").padding(.top, 14)
                }
            }
        }
        .task {
            let r = await OfficeAPI.call("events", ["from": (today - 45).ymd, "to": (today + 60).ymd, "open_todos": true])
            if !r.cancelled { withAnimation(.ftOut(0.3)) { events = r.j?.events.arr.compactMap(OfficeEvent.init) ?? [] } }
        }
    }
    private func upcoming(_ events: [OfficeEvent], _ today: CalDay) -> [CalItem] {
        CalBuild.items(events, from: today, to: today + 7, CalFilters()).filter { !$0.done && $0.end >= today }
            .sorted { (max($0.start, today), $0.order, $0.time ?? "") < (max($1.start, today), $1.order, $1.time ?? "") }
    }
    private func fromChat(_ events: [OfficeEvent]) -> [OfficeEvent] {
        Array(events.filter { e in e.source != "manual" && !e.isSheet && e.createdAt.map { Date().timeIntervalSince($0) < 14 * 86400 } == true }
            .sorted { $0.createdAt! > $1.createdAt! }.prefix(12))
    }
    private func none(_ text: String) -> some View {
        Text(text).ft(14, .regular, .ftHint).padding(EdgeInsets(top: 6, leading: 20, bottom: 14, trailing: 20)).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func rel(_ d: CalDay, _ today: CalDay) -> String { switch d - today { case 0: "오늘"; case 1: "내일"; case -1: "어제"; default: d.short } }

    private func row(_ it: CalItem, _ i: Int, _ today: CalDay) -> some View {
        let label = rel(max(it.start, today), today)
        let sub = (it.isHoliday ? "대한민국 공휴일" : it.kind == .todo ? "할 일" + (it.time.map { " · 알림 \(CalTime.label($0))" } ?? "") : CalTime.label(it.time)) + (it.ev?.remind != nil ? " · 알림 설정됨" : "")
        return line(it.isHoliday ? nil : { if let e = it.ev { open(e) } }, [label, it.title, sub], i) { CalFill(item: it) } content: {
            Text(label).ft(12.5, .bold, label == "오늘" ? .ftBlue : .ftInk2, ls: -0.3).lineLimit(1).minimumScaleFactor(0.8).frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(it.title).ft(16, .semibold, it.isHoliday ? .ftRed : .ftInk, ls: -0.4).lineLimit(1)
                    if it.ai { OfTag(text: "AI", icon: "twinkle") }
                    if let e = it.ev, e.isSheet { OfTag(text: e.row?.role.ofNil ?? "시트", icon: "excel", fg: Color(ft: 0x03A66A), bg: Color(ft: 0x03A66A, 0.14)) }
                }
                Text(sub).ft(12.5, .regular, .ftHint, ls: -0.3).lineLimit(1)
            }
        }
    }
    private func aiRow(_ e: OfficeEvent, _ i: Int) -> some View {
        let color = Color(ft: e.hex)
        let sub = e.start.short + (e.start != e.end ? " - \(e.end.short)" : "") + " · " + CalTime.label(e.startTime) + (e.approximate ? " · 대략" : "")
        return line({ open(e) }, [e.title, sub], i) { color } content: {
            OfIcon("twinkle", 15, color).frame(width: 26, height: 26).background(color.opacity(0.22), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title).ft(16, .semibold, .ftInk, ls: -0.4).lineLimit(1)
                Text(sub).ft(12.5, .regular, .ftHint, ls: -0.3).lineLimit(1)
                OfTag(text: "AI가 채팅에서 추가", icon: "twinkle").padding(.top, 3)
            }
        } pill: {
            if let m = e.messageId { OfLinePill(title: "원문", icon: "chat", trailing: true) { source(m) } }
        }
    }
    private func line<Bar: View, C: View, P: View>(_ action: (() -> Void)?, _ words: [String], _ i: Int, @ViewBuilder bar: () -> Bar, @ViewBuilder content: () -> C, @ViewBuilder pill: () -> P = { EmptyView() }) -> some View {
        ZStack {
            Button { FTHaptic.tap(); action?() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(FTRowPress()).disabled(action == nil).accessibilityLabel(words.joined(separator: ", "))
            HStack(spacing: 10) {
                HStack(spacing: 10) { content(); Spacer(minLength: 0) }.allowsHitTesting(false).accessibilityHidden(true)
                pill()
            }
            .padding(.leading, 40).padding(.trailing, 16).padding(.vertical, 8)
        }
        .frame(minHeight: 68).fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .leading) { bar().frame(width: 4.5).clipShape(Capsule()).padding(.vertical, 4).padding(.leading, 18).allowsHitTesting(false) }
        .ftRise(Double(min(i, 8)) * 0.03, distance: 8)
    }
}

/// 제목 · 설명 · 장소로 찾기
private struct CalSearch: View {
    let open: (OfficeEvent) -> Void
    @State private var text = ""
    @State private var found: [OfficeEvent]?

    private var term: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            FTSearchField("일정 검색", text: $text, autofocus: true).padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if term.isEmpty || found == nil { note("제목 · 설명 · 장소로 찾아요") }
                    else if let found, found.isEmpty { note("‘\(term)’ 일정이 없어요") }
                    else if let found {
                        ForEach(Array(found.enumerated()), id: \.element.id) { i, e in
                            let y = e.start.parts.y
                            CalGroup(title: e.start.short + (y != CalDay.today.parts.y ? " · \(y)" : "")).padding(.top, i == 0 ? -10 : -4).padding(.bottom, -6)
                            CalRow(item: single(e), index: i, open: { _ in open(e) }, toggle: { _ in open(e) })
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task(id: term) {
            guard !term.isEmpty else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            let r = await OfficeAPI.call("event_search", ["q": term])
            if !r.cancelled { found = r.j?.events.arr.compactMap(OfficeEvent.init) ?? [] }
        }
    }
    /// 찾은 줄은 되풀이가 아니라 일정 하나
    private func single(_ e: OfficeEvent) -> CalItem { var one = e; one.rule = .none; return CalItem(one, on: e.start) }
    private func note(_ s: String) -> some View { Text(s).ft(14, .regular, .ftHint).padding(.horizontal, 20).padding(.vertical, 18) }
}

private struct CalSettings: View {
    @Namespace private var pill
    var body: some View {
        let store = CalStore.shared
        FTSheet("캘린더 설정") {
            VStack(spacing: 0) {
                HStack {
                    Text("한 주 시작").ft(16, .medium, .ftInk)
                    Spacer(minLength: 12)
                    HStack(spacing: 0) {
                        ForEach([0, 1], id: \.self) { i in
                            let on = store.weekStart == i
                            Button { FTHaptic.select(); withAnimation(.ftSnappy) { store.weekStart = i } } label: {
                                Text(i == 0 ? "일요일" : "월요일").ft(13.5, on ? .bold : .medium, on ? .ftInk : .ftHint, ls: -0.3)
                                    .frame(width: 64, height: 32)
                                    .background { if on { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white).shadow(color: .black.opacity(0.15), radius: 2, y: 1).matchedGeometryEffect(id: "week", in: pill) } }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(3).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .frame(minHeight: 56)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("음력 날짜 보기").ft(16, .medium, .ftInk)
                        Text("날 제목 옆 ‘음 10.18’").ft(12.5, .regular, .ftHint)
                    }
                    Spacer(minLength: 12)
                    FTToggle(isOn: Binding { store.lunar } set: { store.lunar = $0 }).accessibilityLabel("음력 날짜 보기")
                }
                .frame(minHeight: 60)
            }
        }
    }
}
