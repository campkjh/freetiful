import SwiftUI

/// 이사진 기여도 숫자(웹 board/ContribView) — **금액은 여기서 걸러 화면까지 가지 않는다**(261222 사장 "기여도는 일단 금액은 숨겨줘")
struct ObContrib {
    struct Person: Identifiable {
        var id: String { name }
        let name: String, role: String, title: String, period: String
        let msgs: Int, days: Int, first: String, last: String
        let monthly: [Int], area: [Int]
        let done: Int, doing: Int, open: Int, dropped: Int
        /// 남에게 맡긴 일 · 타임라인 사건 · 일한 날
        let asked: Int, events: Int
        let work: String
        let kpis: [(label: String, value: String, note: String)]
    }
    let asOf: String, basis: String, summary: String
    let total: Int
    let months: [String], areas: [String]
    let people: [Person]

    init?(_ j: J) {
        people = j.people.arr.map(Person.init)
        guard !people.isEmpty else { return nil }
        asOf = ObDay.long(j.as_of.text)
        basis = j.basis.str
        summary = Self.withoutWon(j.summary.str)
        total = j.msgs_total.int
        months = j.months.strings
        areas = j.areas.strings
    }

    private static let money = #/\d[\d,.]*\s*(?:억|천만|만|천)\s*원?|\d[\d,.]*\s*원/#
    /// ' · ' 로 나뉜 조각 중 금액 조각을 뺀다
    fileprivate static func dropWon(_ text: String) -> String {
        text.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && !$0.contains(money) }.joined(separator: " · ")
    }
    /// 요약 — '인력금' 문단부터 끝까지 빼고, 금액이 든 괄호는 지우고, 남은 금액은 가린다
    private static func withoutWon(_ text: String) -> String {
        var s = text
        if let cut = s.firstRange(of: #/\n\s*인력금/#) { s = String(s[..<cut.lowerBound]) }
        s = s.replacing(#/\s*\([^()]*\)/#) { m in m.output.contains(money) ? "" : String(m.output) }
        return s.replacing(money, with: "••").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension ObContrib.Person {
    init(_ j: J) {
        name = j.person.str; role = j.role.str; title = j.title.str; period = j.period.str
        msgs = j.msgs.int; days = j.days.int
        first = ObDay.long(j.first.text); last = ObDay.long(j.last.text)
        monthly = j.monthly.arr.map(\.int); area = j.area.arr.map(\.int)
        done = j.todo.done.int; doing = j.todo.doing.int; open = j.todo.open.int; dropped = j.todo.dropped.int
        asked = j.asked.int; events = j.events.int
        work = j.labor.work_days.s ?? "\(j.days.int)"
        kpis = j.kpis.arr.compactMap { k in
            let value = ObContrib.dropWon(k.value.str)
            return value.isEmpty ? nil : (k.label.str, value, [k["date"].str, ObContrib.dropWon(k.note.str)].filter { !$0.isEmpty }.joined(separator: " · "))
        }
    }
}

struct ObContribPage: View {
    let c: ObContrib?
    var body: some View {
        if let c {
            if !c.summary.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ObHead("기여도 요약 · \(c.asOf) 기준")
                    Text(c.summary).ft(14, .regular, .ftInk, lh: 1.65).padding(.top, 8)
                    Text("근거 · \(c.basis)").ft(12, .regular, .ftHint, lh: 1.45).padding(.top, 10)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 16).obCard()
            }
            HStack(alignment: .top, spacing: 8) {
                ObTile(name: "끝낸 일", value: "\(c.people.reduce(0) { $0 + $1.done }.comma)건", note: "할 일 판 완료 기준", size: 17)
                ObTile(name: "이사진 글", value: "\(c.people.reduce(0) { $0 + $1.msgs }.comma)개", note: c.total > 0 ? "단톡방 전체 \(c.total.comma)개 중" : "이사진 \(c.people.count)명", size: 17)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(12).obCard()
            ObWorkCard(c: c)
            ObActiveCard(c: c)
            ObMonthlyCard(c: c)
            ObAreaCard(c: c)
            ObKpiCard(c: c)
            ObNumbersCard(c: c)
        } else {
            ObBlank("아직 계산된 기여도가 없어요")
        }
    }
}

// MARK: - 그래프 조각

private enum ObViz {
    static let done = Color(ft: 0x1F9E6E)
    static let bar = Color.ftBlue
    static func heat(_ step: Int) -> Color {
        switch step { case 1: Color(ft: 0xCCE3FD); case 2: Color(ft: 0x84B9F3); case 3: Color(ft: 0x338CED); case 4: Color(ft: 0x1B64BE); case 5: Color(ft: 0x0E3D7E); default: .ftFill }
    }
    /// 달마다 글 수 → 단계. 대표가 달 700개 넘게 쓰고 신입은 한 자리라 넓게 자른다
    static func month(_ n: Int) -> Int { n <= 0 ? 0 : n < 20 ? 1 : n < 80 ? 2 : n < 200 ? 3 : n < 400 ? 4 : 5 }
    static func area(_ n: Int) -> Int { n <= 0 ? 0 : n < 5 ? 1 : n < 15 ? 2 : n < 30 ? 3 : n < 60 ? 4 : 5 }
}

/// 고른 것의 숫자를 말로 읽어 주는 칸 — **굵은 곳**만 진하게
private struct ObReadout: View {
    let text: String
    var body: some View {
        Text((try? AttributedString(markdown: text)) ?? AttributedString(text)).ft(12.5, .regular, .ftInk3, lh: 1.45)
            .contentTransition(.opacity)
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.top, 8)
    }
}

/// 이름 · 막대 · 숫자 한 줄
private struct ObBarRow: View {
    let person: ObContrib.Person
    let parts: [(n: Int, color: Color)]
    let most: Int
    let number: String
    let on: Bool
    let tap: () -> Void
    @State private var grown = false
    var body: some View {
        Button { FTHaptic.select(); tap() } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(person.name).ft(13.5, .semibold, .ftInk, ls: -0.3).lineLimit(1)
                    Text(person.role).ft(11, .semibold, .ftHint, ls: 0).lineLimit(1)
                }
                .frame(width: 62, alignment: .leading)
                GeometryReader { box in
                    let live = parts.filter { $0.n > 0 }
                    HStack(spacing: 2) {
                        ForEach(Array(live.enumerated()), id: \.offset) { i, p in
                            UnevenRoundedRectangle(bottomTrailingRadius: i == live.count - 1 ? 4 : 0, topTrailingRadius: i == live.count - 1 ? 4 : 0, style: .continuous)
                                .fill(p.color).frame(width: grown ? max(2, box.size.width * CGFloat(p.n) / CGFloat(max(1, most)) - 2) : 2)
                        }
                    }
                }
                .frame(height: 10)
                Text(number).ft(12.5, .semibold, .ftInk3, ls: 0).monospacedDigit().fixedSize()
            }
            .padding(.vertical, 6).padding(.horizontal, 6)
            .background(on ? Color.ftFill : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
        .onAppear { withAnimation(.ftOut(0.7)) { grown = true } }
        .animation(.ftOut(0.45), value: most)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private extension View {
    func obViz() -> some View { frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 14).obCard() }
}

/// 이사진별 일 처리 — 완료 · 진행 중 막대
private struct ObWorkCard: View {
    let c: ObContrib
    @State private var on: String?
    var body: some View {
        let list = c.people.sorted { $0.done + $0.doing > $1.done + $1.doing }
        let most = list.first.map { max(1, $0.done + $0.doing) } ?? 1
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("이사진별 일 처리").ft(15, .bold, .ftInk, ls: -0.3)
                Spacer(minLength: 0)
                legend("완료", ObViz.done)
                legend("진행 중", ObViz.bar)
            }
            .padding(.bottom, 8)
            ForEach(list) { p in
                ObBarRow(person: p, parts: [(p.done, ObViz.done), (p.doing, ObViz.bar)], most: most, number: p.doing > 0 ? "\(p.done) · \(p.doing)" : "\(p.done)", on: on == p.id) { on = p.id }
                    .accessibilityLabel("\(p.name) 완료 \(p.done)건, 진행 중 \(p.doing)건")
            }
            ObReadout(text: list.first { $0.id == on }.map { "**\($0.name)** · 완료 **\($0.done)** · 진행 중 **\($0.doing)** · 요청 \($0.open) · 보류 \($0.dropped) · 남에게 맡긴 일 \($0.asked)" } ?? "막대를 누르면 요청·보류·맡긴 일까지 보여요")
        }
        .obViz()
    }
    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(text).ft(12.5, .semibold, .ftInk3)
        }
    }
}

/// 활동량 — 글 수 / 활동일(한 번에 한 가지 잣대)
private struct ObActiveCard: View {
    let c: ObContrib
    @State private var days = false
    @State private var on: String?
    var body: some View {
        let value: (ObContrib.Person) -> Int = { days ? $0.days : $0.msgs }
        let list = c.people.sorted { value($0) > value($1) }
        let most = max(1, list.first.map(value) ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("활동량").ft(15, .bold, .ftInk, ls: -0.3)
                Spacer(minLength: 0)
                pick("글 수", !days) { days = false }
                pick("활동일", days) { days = true }
            }
            .padding(.bottom, 8)
            ForEach(list) { p in
                ObBarRow(person: p, parts: [(value(p), ObViz.bar)], most: most, number: value(p).comma + (days ? "일" : "개"), on: on == p.id) { on = p.id }
                    .accessibilityLabel(days ? "\(p.name) 활동일 \(p.days)일" : "\(p.name) 글 \(p.msgs)개")
            }
            ObReadout(text: list.first { $0.id == on }.map { "**\($0.name)** · 글 **\($0.msgs.comma)**개 · 활동일 **\($0.days)**일 · \($0.first) ~ \($0.last) · 타임라인 사건 \($0.events)건" } ?? "활동일 = 단톡방에 글을 쓴 날 수")
        }
        .obViz()
    }
    private func pick(_ title: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); withAnimation(.ftOut(0.4), run) } label: {
            Text(title).ft(13, on ? .bold : .semibold, on ? .white : .ftInk3, ls: -0.2).padding(.horizontal, 12).frame(height: 30)
                .ftButtonGlass(on ? Color.ftInk : .ftFill, in: Capsule())
        }
        .buttonStyle(FTPress(scale: 0.95)).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct ObSpot: Equatable { let p: Int; let i: Int }

/// 달마다 얼마나 움직였나 — 사람 × 달. 칸이 작아 가까운 칸을 잡아 준다
private struct ObMonthlyCard: View {
    let c: ObContrib
    @State private var on: ObSpot?
    @State private var width: CGFloat = 0
    private let name: CGFloat = 46, gap: CGFloat = 2
    var body: some View {
        let n = max(1, c.months.count), cell = max(0, (width - name - gap * CGFloat(n)) / CGFloat(n))
        VStack(alignment: .leading, spacing: 0) {
            Text("달마다 얼마나 움직였나").ft(15, .bold, .ftInk, ls: -0.3)
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Array(c.people.enumerated()), id: \.offset) { pi, p in
                    HStack(spacing: gap) {
                        Text(p.name).ft(12, .semibold, .ftInk3, ls: -0.3).lineLimit(1).frame(width: name, alignment: .leading)
                        ForEach(Array(p.monthly.prefix(n).enumerated()), id: \.offset) { i, v in
                            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(ObViz.heat(ObViz.month(v))).frame(width: cell, height: cell)
                                .overlay { if on == ObSpot(p: pi, i: i) { RoundedRectangle(cornerRadius: 4, style: .continuous).inset(by: -2).stroke(Color.ftInk, lineWidth: 2) } }
                                .accessibilityLabel("\(p.name) \(ym(i)) 글 \(v)개")
                        }
                    }
                    .zIndex(on?.p == pi ? 1 : 0)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { at in
                let i = Int((at.x - name - gap) / (cell + gap)), p = Int(at.y / (cell + gap))
                guard at.x >= name, c.people.indices.contains(p), c.people[p].monthly.indices.contains(i), c.months.indices.contains(i) else { return }
                FTHaptic.select()
                on = ObSpot(p: p, i: i)
            }
            .padding(.top, 10)
            // 눈금은 처음 · 해가 바뀌는 달 · 끝에만
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(marks, id: \.self) { i in
                    let last = i == n - 1 && i > 0
                    Text(ym(i)).ft(10, .regular, .ftHint, ls: 0).fixedSize()
                        .frame(width: 0, alignment: last ? .trailing : .leading)
                        .offset(x: name + gap + CGFloat(i) * (cell + gap) + (last ? cell : 0))
                }
            }
            .frame(height: 14).padding(.top, 3)
            HStack(spacing: 4) {
                Text("글 적음")
                ForEach(0..<6, id: \.self) { RoundedRectangle(cornerRadius: 3, style: .continuous).fill(ObViz.heat($0)).frame(width: 12, height: 12) }
                Text("많음(달 400개+)")
            }
            .ft(11.5, .regular, .ftHint).padding(.top, 10)
            ObReadout(text: read)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .obViz()
    }
    private var marks: [Int] { c.months.indices.filter { $0 == 0 || c.months[$0].hasSuffix("-01") || $0 == c.months.count - 1 } }
    private func ym(_ i: Int) -> String {
        guard c.months.indices.contains(i) else { return "" }
        return "\(c.months[i].dropFirst(2).prefix(2)).\(Int(c.months[i].suffix(2)) ?? 0)"
    }
    private var read: String {
        guard let on, c.people.indices.contains(on.p), c.months.indices.contains(on.i) else { return "칸을 누르면 그 달 글 수가 보여요" }
        let p = c.people[on.p], m = c.months[on.i]
        return "**\(p.name)** · \(m.prefix(4))년 \(Int(m.suffix(2)) ?? 0)월 · 글 **\(p.monthly[on.i].comma)**개"
    }
}

/// 어떤 분야 일을 했나 — 숫자가 든 칸
private struct ObAreaCard: View {
    let c: ObContrib
    @State private var on: ObSpot?
    private let heads = ["개발", "기획", "마케팅", "영업", "행사", "운영", "재무", "기타"]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("어떤 분야 일을 했나").ft(15, .bold, .ftInk, ls: -0.3)
            Text("할 일 판의 완료·진행·요청 건수(보류 뺌)").ft(12, .regular, .ftHint).padding(.top, 4)
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    Color.clear.frame(width: 50, height: 14)
                    ForEach(heads, id: \.self) { Text($0).ft(10.5, .bold, .ftHint, ls: -0.4).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity) }
                }
                ForEach(Array(c.people.enumerated()), id: \.offset) { pi, p in
                    HStack(spacing: 2) {
                        Text(p.name).ft(12, .semibold, .ftInk3, ls: -0.3).lineLimit(1).frame(width: 50, alignment: .leading)
                        ForEach(Array(p.area.prefix(heads.count).enumerated()), id: \.offset) { i, v in
                            let step = ObViz.area(v), hit = on == ObSpot(p: pi, i: i)
                            Button { FTHaptic.select(); on = ObSpot(p: pi, i: i) } label: {
                                Text(v > 0 ? "\(v)" : " ").ft(12, .bold, step >= 3 ? .white : .ftInk, ls: 0).monospacedDigit()
                                    .frame(maxWidth: .infinity).frame(height: 30)
                                    .background(ObViz.heat(step), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay { if hit { RoundedRectangle(cornerRadius: 6, style: .continuous).inset(by: -2).stroke(Color.ftInk, lineWidth: 2) } }
                            }
                            .buttonStyle(.plain).zIndex(hit ? 1 : 0)
                            .accessibilityLabel("\(p.name) \(area(i)) \(v)건")
                        }
                    }
                    .zIndex(on?.p == pi ? 1 : 0)
                }
            }
            .padding(.top, 10)
            ObReadout(text: read)
        }
        .obViz()
    }
    private func area(_ i: Int) -> String { c.areas.indices.contains(i) ? c.areas[i] : heads[i] }
    private var read: String {
        guard let on, c.people.indices.contains(on.p), c.people[on.p].area.indices.contains(on.i) else { return "분야: \(c.areas.joined(separator: " · "))" }
        let p = c.people[on.p], n = p.area[on.i], all = max(1, p.area.reduce(0, +))
        return "**\(p.name)** · \(area(on.i)) **\(n)**건 (이 사람 일의 \(Int((Double(n) / Double(all) * 100).rounded()))%)"
    }
}

/// 이사진별 성과지표
private struct ObKpiCard: View {
    let c: ObContrib
    @State private var who: String?
    var body: some View {
        let p = c.people.first { $0.id == who } ?? c.people[0]
        VStack(alignment: .leading, spacing: 0) {
            Text("이사진별 성과지표").ft(15, .bold, .ftInk, ls: -0.3).padding(.horizontal, 16)
            RmChipRow(items: c.people.map { ($0.id, $0.name, 0) }, selection: p.id, off: .ftFill) { next in withAnimation(.ftOut(0.3)) { who = next } }.padding(.top, 10)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(p.name).ft(17, .bold, .ftInk, ls: -0.3)
                    ObTag(p.role)
                    Text("\(p.title) · \(p.period)").ft(12.5, .regular, .ftHint)
                }
                HStack(alignment: .top, spacing: 6) {
                    ObTile(name: "완료", value: "\(p.done)건", size: 14)
                    ObTile(name: "글", value: p.msgs.comma, size: 14)
                    ObTile(name: "일한 날", value: "\(p.work)일", size: 14)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !p.kpis.isEmpty {
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(Array(stride(from: 0, to: p.kpis.count, by: 2)), id: \.self) { i in
                            GridRow(alignment: .top) {
                                ObTile(name: p.kpis[i].label, value: p.kpis[i].value, note: p.kpis[i].note, size: 15.5)
                                if i + 1 < p.kpis.count { ObTile(name: p.kpis[i + 1].label, value: p.kpis[i + 1].value, note: p.kpis[i + 1].note, size: 15.5) } else { Color.clear.gridCellUnsizedAxes(.vertical) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 12)
            .id(p.id).transition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14).padding(.bottom, 16).obCard()
    }
}

/// 숫자 표로 보기 — 접어 둔 표
private struct ObNumbersCard: View {
    let c: ObContrib
    @State private var open = false
    private let heads = ["이사", "글", "활동일", "완료", "진행", "요청", "보류", "맡김", "일한 날"]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { FTHaptic.tap(); withAnimation(.ftOut(0.35)) { open.toggle() } } label: {
                HStack {
                    Text("숫자 표로 보기").ft(14, .bold, .ftInk, ls: -0.2)
                    Spacer()
                    OfIcon("arrowDown", 14, .ftMute).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.vertical, 12).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ScrollView(.horizontal, showsIndicators: false) {
                    Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 0) {
                        GridRow { ForEach(heads, id: \.self) { h in Text(h).ft(12.5, .bold, .ftHint, ls: 0).padding(.vertical, 6).gridColumnAlignment(h == heads[0] ? .leading : .trailing) } }
                        ForEach(c.people) { p in
                            Color.ftLine.frame(height: 0.5)
                            GridRow {
                                HStack(spacing: 4) { Text(p.name); Text(p.role).foregroundStyle(Color.ftHint) }
                                ForEach(Array([p.msgs.comma, "\(p.days)", "\(p.done)", "\(p.doing)", "\(p.open)", "\(p.dropped)", "\(p.asked)", p.work].enumerated()), id: \.offset) { Text($0.element) }
                            }
                            .ft(12.5, .regular, .ftInk, ls: 0).monospacedDigit().lineLimit(1).fixedSize().padding(.vertical, 7)
                        }
                    }
                }
                .padding(.bottom, 12).transition(.opacity)
            }
        }
        .padding(.horizontal, 16).obCard()
    }
}
