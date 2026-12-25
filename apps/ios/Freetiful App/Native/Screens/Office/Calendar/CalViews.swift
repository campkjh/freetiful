import SwiftUI

/// 하루 · 한 주씩 옆으로 넘기는 판 — 손가락을 따라오고, 화면에 보이는 장만 만든다
private struct CalStrip<Page: View>: View {
    /// 지금 장(날짜 번호 또는 주 번호)
    let index: Int
    let span: Int
    let turn: (Int) -> Void
    @ViewBuilder let page: (Int) -> Page
    @State private var at: Int?
    @State private var middle: Int

    init(index: Int, span: Int, turn: @escaping (Int) -> Void, @ViewBuilder page: @escaping (Int) -> Page) {
        self.index = index; self.span = span; self.turn = turn; self.page = page
        _at = State(initialValue: index); _middle = State(initialValue: index)
    }
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(middle - span...middle + span, id: \.self) { i in page(i).containerRelativeFrame(.horizontal) }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $at)
        .scrollIndicators(.hidden)
        .clipShape(CalSides())
        .onChange(of: at) { _, next in if let next, next != index { FTHaptic.select(); turn(next) } }
        .onChange(of: index) { old, next in
            guard next != at else { return }
            // 바퀴로 먼 곳을 고르면 그 자리에서 다시 시작하고, 가까우면 미끄러진다
            if abs(next - middle) > span - 2 { middle = next; at = next } else if abs(next - old) <= 1 { withAnimation(.ftSlide()) { at = next } } else { at = next }
        }
    }
}

/// 양옆만 자른다 — 옆 장이 듀오 기둥 밑으로 비치지 않게(아래는 화면 끝까지)
private struct CalSides: Shape {
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + 200)) }
}

/// 요일 + 날짜 띠
private struct CalWeekStrip: View {
    var gutter: CGFloat = 0
    let pick: (CalDay) -> Void
    @Namespace private var ring

    var body: some View {
        let store = CalStore.shared, first = store.selected.weekStart(store.weekStart)
        HStack(spacing: 0) {
            if gutter > 0 { Color.clear.frame(width: gutter, height: 1) }
            ForEach(0..<7, id: \.self) { i in
                let d = first + i, on = d == store.selected, today = d == store.today
                let red = d.dow == 0 || store.holidays.contains(d)
                Button { FTHaptic.select(); withAnimation(.ftSnappy) { pick(d) } } label: {
                    VStack(spacing: 4) {
                        Text(CalDate.dow[d.dow]).ft(11, .regular, red ? .ftRed : .ftHint)
                        Text("\(d.d)").ft(15, today || on ? .bold : .medium, today ? .white : red ? .ftRed : .ftInk2, ls: -0.3)
                            .frame(width: 30, height: 30)
                            .background { if today { Circle().fill(Color.ftBlue) } }
                            .background { if on, !today { Circle().strokeBorder(Color.ftHint, lineWidth: 1.3).matchedGeometryEffect(id: "ring", in: ring) } }
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.9))
                .accessibilityLabel(d.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.top, 6).padding(.bottom, 8)
        .overlay(alignment: .bottom) { Color(ft: 0xF0F1F3).frame(height: 1) }
    }
}

/// 시간 있는 일정을 겹치는 묶음마다 나란히
private struct CalPlaced: Identifiable {
    let item: CalItem
    let top: Int
    let end: Int
    var col = 0
    var cols = 1
    var id: String { item.id }

    static func place(_ items: [CalItem]) -> [CalPlaced] {
        var all = items.compactMap { it -> CalPlaced? in
            guard let t = it.time, it.kind != .todo, it.start == it.end else { return nil }
            let s = CalTime.min(t), e = it.endTime.map { max(s + 20, CalTime.min($0)) } ?? s + 60
            return CalPlaced(item: it, top: s, end: min(24 * 60, e))
        }
        .sorted { ($0.top, -$0.end) < ($1.top, -$1.end) }
        var from = 0
        while from < all.count {
            var to = from, last = all[from].end
            while to + 1 < all.count, all[to + 1].top < last { to += 1; last = max(last, all[to].end) }
            var ends: [Int] = []
            for i in from...to {
                if let c = ends.firstIndex(where: { $0 <= all[i].top }) { ends[c] = all[i].end; all[i].col = c } else { all[i].col = ends.count; ends.append(all[i].end) }
            }
            for i in from...to { all[i].cols = ends.count }
            from = to + 1
        }
        return all
    }
}

/// 24시간 바탕 + 지금 줄. 처음 보일 자리는 열릴 때 한 번 맞춘다
private struct CalHours<Blocks: View>: View {
    let hour: CGFloat
    let start: CGFloat
    /// 오늘이면 지금 줄을 왼쪽 어디부터 그을지
    let now: CGFloat?
    var columns: CGFloat?
    @ViewBuilder let blocks: () -> Blocks
    @State private var at = ScrollPosition(idType: Int.self)

    var body: some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { h in
                        ZStack(alignment: .topLeading) {
                            Color(ft: 0xF0F1F3).frame(height: 1).padding(.leading, columns ?? 52)
                            Text(h == 0 ? "" : h < 12 ? "오전 \(h)시" : h == 12 ? "오후 12시" : "오후 \(h - 12)시")
                                .ft(10, .regular, .ftHint, ls: -0.3).lineLimit(1).fixedSize().frame(width: columns.map { $0 - 4 } ?? 46, alignment: .trailing).offset(y: -6)
                        }
                        .frame(height: hour, alignment: .top)
                    }
                }
                if let columns {
                    GeometryReader { geo in
                        ForEach(0..<7, id: \.self) { i in Color(ft: 0xF0F1F3).frame(width: 1).offset(x: columns + (geo.size.width - columns) * CGFloat(i) / 7) }
                    }
                }
                blocks()
                if let now {
                    TimelineView(.periodic(from: .now, by: 60)) { t in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.ftRed).frame(height: 2)
                            Circle().fill(Color.ftRed).frame(width: 8, height: 8).offset(x: -4)
                        }
                        .padding(.leading, now)
                        .offset(y: CGFloat(CalTime.min(CalTime.of(t.date))) / 60 * hour - 4)
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(height: hour * 24).padding(.vertical, 8).padding(.bottom, 96)
        }
        .scrollPosition($at)
        .scrollIndicators(.hidden)
        .onAppear { at.scrollTo(y: max(0, start)) }
    }
}

private struct CalBlock: View {
    let item: CalItem
    var small = false
    let open: (CalItem) -> Void
    var body: some View {
        Button { FTHaptic.tap(); open(item) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).ft(small ? 10.5 : 11.5, .semibold, .white, ls: -0.3).lineLimit(small ? nil : 1)
                if !small { Text(CalTime.label(item.time) + (item.ev?.location.map { " · \($0)" } ?? "")).ft(11.5, .medium, .white.opacity(0.85), ls: -0.3).lineLimit(1) }
            }
            .padding(.horizontal, small ? 3 : 5).padding(.vertical, small ? 2 : 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { CalFill(item: item) }
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.97))
        .accessibilityLabel("\(item.title), \(CalTime.label(item.time))")
    }
}

// MARK: - 일

struct CalDayView: View {
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void

    var body: some View {
        let store = CalStore.shared
        VStack(spacing: 0) {
            CalWeekStrip { store.pick($0) }
            CalStrip(index: store.selected.n, span: 200) { store.pick(CalDay($0)) } page: { page(CalDay($0)) }
        }
    }
    private func page(_ day: CalDay) -> some View {
        let store = CalStore.shared, list = CalBuild.on(store.items, day), hour: CGFloat = 56
        let placed = CalPlaced.place(list)
        // 여러 날 걸친 일정은 시각이 있어도 종일 줄에(몇 시부터인지는 줄 아래 글로)
        let whole = list.filter { $0.time == nil || $0.kind == .todo || $0.start != $0.end }
        let first = day == store.today ? CalTime.min(CalTime.of(Date())) / 60 * 60 : placed.first?.top ?? 8 * 60
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(day.title).ft(17, .bold, .ftInk, ls: -0.5)
                if let l = store.lunarText(day) { Text("음 \(l)").ft(13, .regular, .ftHint) }
                Spacer(minLength: 0)
            }
            .padding(EdgeInsets(top: 12, leading: 20, bottom: 8, trailing: 20))
            if !whole.isEmpty {
                ScrollView {
                    VStack(spacing: 0) { ForEach(Array(whole.enumerated()), id: \.element.id) { i, it in CalRow(item: it, index: i, open: open, toggle: toggle) } }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(200, CGFloat(whole.count) * 68))
                .overlay(alignment: .bottom) { Color(ft: 0xF0F1F3).frame(height: 1) }
            }
            CalHours(hour: hour, start: CGFloat(first) / 60 * hour - 80, now: day == store.today ? 52 : nil) {
                GeometryReader { geo in
                    let w = geo.size.width - 62
                    ForEach(placed) { p in
                        CalBlock(item: p.item, open: open)
                            .frame(width: max(10, w / CGFloat(p.cols) - 2), height: max(22, CGFloat(p.end - p.top) / 60 * hour - 2))
                            .offset(x: 54 + w * CGFloat(p.col) / CGFloat(p.cols), y: CGFloat(p.top) / 60 * hour + 1)
                    }
                }
            }
        }
    }
}

// MARK: - 시간표(한 주)

struct CalWeekView: View {
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void
    private static let gutter: CGFloat = 44

    /// 주 시작 요일에 맞춘 주 번호 ↔ 그 주 첫날
    private func number(_ d: CalDay) -> Int { let s = d.weekStart(CalStore.shared.weekStart); return Int((Double(s.n) / 7).rounded(.down)) }
    private func first(_ n: Int) -> CalDay { (CalDay(n * 7) + 6).weekStart(CalStore.shared.weekStart) }

    var body: some View {
        let store = CalStore.shared
        VStack(spacing: 0) {
            CalWeekStrip(gutter: Self.gutter) { store.pick($0) }
            CalStrip(index: number(store.selected), span: 60) { n in store.pick(store.selected + (n - number(store.selected)) * 7) } page: { page(first($0)) }
                .id(store.weekStart)
        }
    }
    private func page(_ first: CalDay) -> some View {
        let store = CalStore.shared, hour: CGFloat = 48, days = (0..<7).map { first + $0 }
        let whole = store.items.filter { $0.time == nil || $0.kind == .todo || $0.start != $0.end }
        let r = CalWeek.layout(first, whole, lanes: 3)
        let lanes = max(r.segs.map { $0.lane + 1 }.max() ?? 0, r.more.contains { $0 > 0 } ? 3 : 0)
        return VStack(spacing: 0) {
            if lanes > 0 { allDay(r.segs, r.more, lanes) }
            CalHours(hour: hour, start: 8 * hour - 20, now: days.contains(store.today) ? Self.gutter : nil, columns: Self.gutter) {
                GeometryReader { geo in
                    let cw = (geo.size.width - Self.gutter) / 7
                    ForEach(Array(days.enumerated()), id: \.element) { i, d in
                        ForEach(CalPlaced.place(CalBuild.on(store.items, d))) { p in
                            CalBlock(item: p.item, small: true, open: open)
                                .frame(width: max(6, cw / CGFloat(p.cols) - 2), height: max(18, CGFloat(p.end - p.top) / 60 * hour - 2))
                                .offset(x: Self.gutter + cw * (CGFloat(i) + CGFloat(p.col) / CGFloat(p.cols)) + 1, y: CGFloat(p.top) / 60 * hour + 1)
                        }
                    }
                }
            }
        }
    }
    private func allDay(_ segs: [CalWeek.Seg], _ more: [Int], _ lanes: Int) -> some View {
        GeometryReader { geo in
            let cw = geo.size.width / 7
            Canvas { ctx, _ in ctx.withCGContext { c in UIGraphicsPushContext(c); for s in segs { CalBar.paint(s, in: c, column: cw, y: 4 + CGFloat(s.lane) * 18, inset: 2, icons: false) }; UIGraphicsPopContext() } }
            ForEach(Array(segs.enumerated()), id: \.offset) { _, s in
                if !s.item.isHoliday {
                    Button { FTHaptic.tap(); open(s.item) } label: { Color.clear.contentShape(Rectangle()) }.buttonStyle(.plain)
                        .frame(width: cw * CGFloat(s.c1 - s.c0 + 1), height: 18).offset(x: cw * CGFloat(s.c0), y: 3 + CGFloat(s.lane) * 18)
                        .accessibilityLabel(s.item.title)
                }
            }
            ForEach(0..<7, id: \.self) { i in
                if more[i] > 0 { Text("+\(more[i])").ft(10.5, .semibold, .ftHint).frame(width: cw, height: 16).offset(x: cw * CGFloat(i), y: 40) }
            }
        }
        .frame(height: CGFloat(lanes) * 18 + 8)
        .padding(.leading, Self.gutter)
        .overlay(alignment: .bottom) { Color(ft: 0xF0F1F3).frame(height: 1) }
    }
}

// MARK: - 목록(그 달 일정 있는 날)

struct CalListView: View {
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void

    var body: some View {
        let store = CalStore.shared, month = store.anchor
        let days = (0..<month.count).map { month.first + $0 }.compactMap { d -> (day: CalDay, list: [CalItem])? in
            let list = CalBuild.on(store.items, d)
            return list.isEmpty ? nil : (d, list)
        }
        ScrollViewReader { reader in
            ScrollView {
                if days.isEmpty {
                    OfBlank("calendar31", "\(month.m)월에는 일정이 없어요", top: 72)
                } else {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(days, id: \.day) { g in
                            Section {
                                // 여러 날 이어지는 일정은 날마다 나오므로 날까지 붙여 구분한다
                                ForEach(g.list.enumerated().map { (key: "\(g.day.n)-\($1.id)", i: $0, item: $1) }, id: \.key) { CalRow(item: $0.item, index: $0.i, open: open, toggle: toggle) }
                            } header: { head(g.day) }
                            .id(g.day)
                        }
                    }
                    .ftReadable()
                    .padding(.bottom, 96)
                }
            }
            .scrollIndicators(.hidden)
            // 오늘이 든 달이면 오늘(없으면 오늘 뒤 첫 날)부터
            .onAppear { jump(reader, days.map(\.day)) }
            .onChange(of: days.isEmpty) { jump(reader, days.map(\.day)) }
        }
        .id(month)
        .transition(.opacity)
    }
    private func jump(_ reader: ScrollViewProxy, _ days: [CalDay]) {
        if let d = days.first(where: { $0 >= CalStore.shared.today }), d != days.first { reader.scrollTo(d, anchor: .top) }
    }
    private func head(_ d: CalDay) -> some View {
        let store = CalStore.shared
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(d.title).ft(14, .bold, d.dow == 0 || store.holidays.contains(d) ? .ftRed : .ftInk, ls: -0.3)
            if d == store.today { OfTag(text: "오늘", fg: .ftInk, bg: .ftFill) }
            if let l = store.lunarText(d) { Text("음 \(l)").ft(12, .medium, .ftHint) }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 8, trailing: 20))
        .background(Color.white)
    }
}

// MARK: - 할 일

struct CalTodoView: View {
    let open: (CalItem) -> Void
    let toggle: (CalItem) -> Void
    let add: () -> Void

    var body: some View {
        let store = CalStore.shared, list = store.todos, today = store.today
        ScrollView {
            LazyVStack(spacing: 0) {
                Button { FTHaptic.tap(); add() } label: {
                    HStack(spacing: 12) {
                        OfIcon("plus", 14, Color(ft: CalKind.todo.hex)).frame(width: 24, height: 24).overlay(Circle().strokeBorder(Color(ft: CalKind.todo.hex), lineWidth: 1.5))
                        Text("할 일 추가").ft(15.5, .regular, .ftInk2, ls: -0.3)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 40).padding(.trailing, 20).frame(height: 52)
                }
                .buttonStyle(FTRowPress()).padding(.top, 4)
                if list.isEmpty {
                    OfBlank("checkCircleLine", "할 일이 없어요", top: 56)
                } else {
                    group("지난 할 일", list.filter { !$0.done && $0.start < today })
                    group("오늘", list.filter { !$0.done && $0.start == today })
                    group("예정", list.filter { !$0.done && $0.start > today })
                    group("완료", list.filter(\.done))
                }
            }
            .ftReadable()
            .padding(.bottom, 96)
            .animation(.ftSnappy, value: list.map { "\($0.id)\($0.done)" })
        }
        .scrollIndicators(.hidden)
    }
    @ViewBuilder private func group(_ title: String, _ list: [CalItem]) -> some View {
        if !list.isEmpty {
            CalGroup(title: title, count: list.count)
            ForEach(Array(list.enumerated()), id: \.element.id) { i, it in CalRow(item: it, index: i, open: open, toggle: toggle) }
        }
    }
}
