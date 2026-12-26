import SwiftUI

/// 일정 · 할 일 폼 — 새로 만들기와 고치기가 한 장. 저장 · 지우기는 부른 쪽이 화면에 먼저 얹는다
struct CalForm: View {
    enum Act { case close, save(OfficeEvent), delete, source(String) }
    let origin: OfficeEvent
    let done: (Act) -> Void

    @State private var e: OfficeEvent
    @State private var allDay: Bool
    @State private var from: String
    @State private var to: String
    @State private var place: String
    @State private var more: Bool

    /// 열 때의 종일 · 시작 · 끝(고쳤는지 견줄 때)
    private let first: (allDay: Bool, from: String, to: String)

    init(_ e: OfficeEvent, done: @escaping (Act) -> Void) {
        origin = e; self.done = done
        let start = e.startTime ?? "09:00"
        first = (!e.isTodo && e.startTime == nil, start, e.endTime ?? CalTime.hm(min(CalTime.min(start) + 60, 23 * 60 + 55)))
        _e = State(initialValue: e)
        _allDay = State(initialValue: first.allDay)
        _from = State(initialValue: first.from)
        _to = State(initialValue: first.to)
        _place = State(initialValue: e.location ?? "")
        _more = State(initialValue: !e.id.isEmpty && (e.approximate || e.rule != .none))
    }

    private var new: Bool { origin.id.isEmpty }
    private var what: String { origin.isTodo ? "할 일" : "일정" }
    /// 같은 날 끝이 시작보다 앞
    private var timeBad: Bool { !allDay && e.start == e.end && to < from }
    private var touched: Bool { e != origin || place != (origin.location ?? "") || (allDay, from, to) != first }
    private var ready: Bool { !e.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (e.isTodo || (e.end >= e.start && !timeBad)) }

    var body: some View {
        FTSheet(new ? "새 \(what)" : "\(what) 고치기", inset: 0) {
            VStack(spacing: 0) { if origin.isTodo { todo } else { event } }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                if !new { OfTrash(label: "\(what) 지우기") { erase() } }
                FTButton("닫기", .secondary) { done(.close) }
                FTButton(new ? "추가하기" : "저장", enabled: ready) { save() }
            }
        }
        // 쓰던 것이 있을 때 쓸어내려 잃지 않게
        .interactiveDismissDisabled(touched)
    }

    private func save() {
        guard ready else { return }
        var next = e
        next.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if e.isTodo {
            next.end = e.start
            next.remind = e.startTime == nil ? nil : 0
            // 되풀이 할 일은 날마다 따로 체크한다
            if e.rule != .none { next.done = false }
        } else {
            next.startTime = allDay ? nil : from; next.endTime = allDay ? nil : to
            next.location = place.trimmingCharacters(in: .whitespacesAndNewlines).ofNil
        }
        done(.save(next))
    }
    private func erase() {
        ftHide()
        Task { if await FTDialog.ask("이 \(what)을 지울까요?", "지운 \(what)은 캘린더에서 사라져요.", ok: "지우기") { done(.delete) } }
    }
    private func ftHide() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }

    // MARK: 할 일

    @ViewBuilder private var todo: some View {
        titleRow("할 일을 입력해 주세요.") {
            if e.rule == .none {
                Button { FTHaptic.tap(); e.done.toggle() } label: { CalCheck(on: e.done, size: 22).padding(8).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.86)).padding(-8).accessibilityLabel(e.done ? "안 한 일로" : "한 일로")
            } else { OfIcon("repeat", 18, Color(ft: CalKind.todo.hex)).frame(width: 22, height: 22).accessibilityLabel("반복 할 일 — 날마다 목록에서 체크해요") }
        }
        row("clock") { ftHide(); CalPick.date(e.start) { e.start = $0 } } content: { Text(e.start.full).ft(17, .medium, .ftInk, ls: -0.3) }
        row("bell") { ftHide(); CalPick.time(e.startTime ?? "09:00", clear: "알림 없음") { e.startTime = $0 } } content: {
            Text(e.startTime.map { CalTime.label($0) } ?? "알림 없음").ft(17, .medium, e.startTime == nil ? .ftHint : .ftInk, ls: -0.3)
        }
        row("repeat", action: pickRepeat) { Text(e.rule.label).ft(17, .medium, .ftInk, ls: -0.3) }
        note("메모 추가")
    }

    // MARK: 일정

    @ViewBuilder private var event: some View {
        titleRow("일정 제목을 입력해 주세요.") { EmptyView() }
        row("clock") {
            HStack(spacing: 0) {
                value(e.start.full, "시작 날짜") { CalPick.date(e.start) { pickStart($0) } }
                Spacer(minLength: 8)
                if !allDay { value(CalTime.label(from), "시작 시각") { CalPick.time(from) { if let t = $0 { pickFrom(t) } } }.transition(.opacity) }
            }
        }
        row(nil) {
            HStack(spacing: 0) {
                value(e.end.full, "끝 날짜", bad: e.end < e.start) { CalPick.date(e.end) { e.end = $0 } }
                Spacer(minLength: 8)
                if !allDay { value(CalTime.label(to), "끝 시각", bad: timeBad) { CalPick.time(to) { if let t = $0 { to = t } } }.transition(.opacity) }
            }
        }
        row(nil) {
            HStack { Text("하루 종일").ft(17, .medium, .ftInk, ls: -0.3); Spacer(); FTToggle(isOn: $allDay.animation(.ftSnappy)).accessibilityLabel("하루 종일") }
        }
        row(nil, line: more) { withAnimation(.ftOut(0.3)) { more.toggle() } } content: { Text(more ? "옵션 접기" : "옵션 더보기").ft(17, .medium, .ftHint, ls: -0.3) }
        if more {
            VStack(spacing: 0) {
                row("repeat", action: pickRepeat) { Text(e.rule.label).ft(17, .medium, .ftInk, ls: -0.3) }
                row(nil, line: false) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("대략 일정").ft(17, .medium, .ftInk, ls: -0.3)
                            Text("‘다음 주 중’처럼 날짜가 정확하지 않을 때 빗금으로").ft(12, .regular, .ftHint).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        FTToggle(isOn: $e.approximate).accessibilityLabel("대략 일정")
                    }
                    .padding(.vertical, 8)
                }
            }
            .transition(.opacity.combined(with: .offset(y: -8)))
        }
        Color.ftFill.frame(height: 8).padding(.top, 14).padding(.bottom, 6)
        row("calendarLine") { pickKind() } content: { Text(e.kind.title).ft(17, .medium, .ftInk, ls: -0.3) }
        row("pin") { input("장소", $place, 200) }
        row("user") { ftHide(); CalStaff.show(e.attendees) { e.attendees = $0 } } content: {
            Text(e.attendees.isEmpty ? "참석자 초대" : e.attendees.map(\.name).joined(separator: ", ")).ft(17, .medium, .ftInk, ls: -0.3).lineLimit(1)
        }
        HStack(spacing: 0) {
            row("bell") { pickRemind() } content: { Text(e.remind.map(CalRemind.label) ?? "알림 추가").ft(17, .medium, .ftInk, ls: -0.3) }
            if e.remind != nil {
                Button { FTHaptic.tap(); withAnimation(.ftSnappy) { e.remind = nil } } label: { OfIcon("close", 16, .ftHint).frame(width: 44, height: 52).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.86)).padding(.trailing, 12).accessibilityLabel("알림 지우기")
            }
        }
        row("tag", line: false) { Text("카테고리").ft(17, .medium, .ftInk, ls: -0.3) }
        FTFlow(gap: 6, lineGap: 6) {
            ForEach(CalCategory.allCases) { c in FTChip(title: c.label, on: e.category == c, dark: true, height: 34) { e.category = e.category == c ? nil : c } }
        }
        .ftGlassGroup(4)
        .padding(.leading, 56).padding(.trailing, 24).padding(.bottom, 14).frame(maxWidth: .infinity, alignment: .leading)
        Color.ftFill.frame(height: 1).padding(.leading, 56).padding(.trailing, 24)
        note("설명 추가")
        if let m = origin.messageId { source(m) }
    }

    /// 시작 날을 옮기면 기간을 그대로 끌고 간다
    private func pickStart(_ d: CalDay) { let span = max(0, e.end - e.start); e.start = d; e.end = d + span }
    /// 시작 시각을 옮기면 같은 날일 때 길이를 그대로
    private func pickFrom(_ t: String) {
        let length = max(0, CalTime.min(to) - CalTime.min(from))
        from = t
        if e.start == e.end { to = CalTime.hm(min(CalTime.min(t) + length, 23 * 60 + 55)) }
    }
    private func pickRepeat() { ftHide(); CalPick.one("반복", CalRepeat.allCases.map { .init(value: $0, title: $0.label) }, e.rule) { e.rule = $0 } }
    private func pickRemind() { ftHide(); CalPick.one("알림", CalRemind.all.map { .init(value: $0, title: $0.map(CalRemind.label) ?? "알림 없음") }, e.remind) { e.remind = $0 } }
    private func pickKind() {
        ftHide()
        CalPick.one("캘린더", [.init(value: CalKind.manual, title: "내 캘린더", sub: "사내 캘린더 · 손으로 만든 일정", hex: CalKind.manual.hex),
                            .init(value: .meeting, title: "미팅", sub: "채팅에서 온 일정과 같은 칸", hex: CalKind.meeting.hex),
                            .init(value: .eta, title: "개발 일정", sub: "완료 예상·배포 같은 개발 일정", hex: CalKind.eta.hex)], e.kind) { e.kind = $0 }
    }
    private func pickColor() {
        ftHide()
        CalPick.one("색", [CalPick.Choice<UInt32?>(value: nil, title: "기본 (\(e.kind.title))", hex: e.kind.hex)] + CalColor.all.map { .init(value: $0.hex, title: $0.name, hex: $0.hex) }, e.color) { e.color = $0 }
    }

    // MARK: 줄

    private func titleRow<Mark: View>(_ hint: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 12) {
            mark()
            TextField("", text: Binding { e.title } set: { e.title = String($0.prefix(120)) }, prompt: Text(hint).font(.ft(17)).foregroundStyle(Color.ftHint))
                .font(.ft(17, .medium)).foregroundStyle(Color.ftInk).submitLabel(.done).accessibilityLabel(origin.isTodo ? "할 일" : "일정 제목")
            if !origin.isTodo {
                Button { FTHaptic.tap(); pickColor() } label: {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(ft: e.color ?? e.kind.hex)).frame(width: 24, height: 24).frame(width: 40, height: 44).contentShape(Rectangle())
                        .animation(.easeOut(duration: 0.2), value: e.color)
                }
                .buttonStyle(FTPress(scale: 0.88)).padding(.trailing, -8).accessibilityLabel("색 고르기")
            }
        }
        .frame(height: 52)
        .overlay(alignment: .bottom) { Color.ftDash.frame(height: 1.5) }
        .padding(.horizontal, 24).padding(.top, -8).padding(.bottom, 10)
    }

    /// 한 줄(52) — 아이콘 칸 20 + 글. action 이 있으면 줄 전체가 단추
    @ViewBuilder private func row<C: View>(_ icon: String?, line: Bool = true, action: (() -> Void)? = nil, @ViewBuilder content: () -> C) -> some View {
        let body = HStack(spacing: 12) {
            Group { if let icon { OfIcon(icon, 19, .ftInk2) } else { Color.clear.frame(height: 1) } }.frame(width: 20)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24).frame(minHeight: 52)
        .overlay(alignment: .bottom) { if line { Color.ftFill.frame(height: 1).padding(.leading, 56).padding(.trailing, 24) } }
        if let action { Button { FTHaptic.tap(); action() } label: { body }.buttonStyle(FTRowPress()) } else { body }
    }
    private func value(_ text: String, _ label: String, bad: Bool = false, action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); ftHide(); action() } label: { Text(text).ft(17, .medium, bad ? .ftRed : .ftInk, ls: -0.3).frame(height: 52).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.97)).accessibilityLabel("\(label) \(text)")
    }
    private func input(_ hint: String, _ text: Binding<String>, _ limit: Int) -> some View {
        TextField("", text: Binding { text.wrappedValue } set: { text.wrappedValue = String($0.prefix(limit)) }, prompt: Text(hint).font(.ft(17, .medium)).foregroundStyle(Color.ftHint))
            .font(.ft(17, .medium)).foregroundStyle(Color.ftInk).submitLabel(.done).frame(height: 52).accessibilityLabel(hint)
    }
    private func note(_ hint: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            OfIcon("listLines", 18, .ftInk2).frame(width: 20).padding(.top, 17)
            TextField("", text: Binding { e.note } set: { e.note = String($0.prefix(2000)) }, prompt: Text(hint).font(.ft(17, .medium)).foregroundStyle(Color.ftHint), axis: .vertical)
                .font(.ft(17, .medium)).foregroundStyle(Color.ftInk).lineLimit(1...8).padding(.vertical, 15).accessibilityLabel(origin.isTodo ? "메모" : "설명")
        }
        .padding(.horizontal, 24)
        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1).padding(.horizontal, 24) }
    }
    private func source(_ m: String) -> some View {
        Button { FTHaptic.tap(); done(.source(m)) } label: {
            HStack(spacing: 8) {
                OfIcon("twinkle", 16, .ftBlue)
                Text(origin.source == "manual" ? "채팅에서 온 일정이에요(손으로 고침)" : "채팅에서 푸리링이 추가한 일정이에요 · 고치면 손 일정이 돼요")
                    .ft(13, .regular, .ftInk2, lh: 1.4).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 2) { Text("원문").ft(13, .regular, .ftHint); OfIcon("arrowRight", 14, .ftHint) }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .ftButtonGlass(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98)).padding(.horizontal, 24).padding(.top, 14)
    }
}

extension CalKind {
    /// 일정이 담기는 캘린더 이름
    var title: String { switch self { case .manual: "내 캘린더"; case .meeting: "미팅"; case .eta: "개발 일정"; case .todo: "할 일"; case .holiday: "대한민국 공휴일" } }
}

enum CalRemind {
    static let all: [Int?] = [nil, 0, 5, 10, 15, 30, 60, 1440]
    static func label(_ m: Int) -> String {
        switch m {
        case 0: "정시"
        case let m where m >= 1440 && m % 1440 == 0: "\(m / 1440)일 전"
        case let m where m >= 60 && m % 60 == 0: "\(m / 60)시간 전"
        default: "\(m)분 전"
        }
    }
}

/// 참석자 초대 — 사내 계정을 여럿 고른다
private struct CalStaff: View {
    private struct Staff: Identifiable { let id: String; let login: String; let name: String }
    private static var cache: [Staff]?
    let done: ([CalPerson]) -> Void
    @State var picked: [CalPerson]
    @State private var staff = CalStaff.cache

    static func show(_ now: [CalPerson], _ pick: @escaping ([CalPerson]) -> Void) {
        FTDialog.present { close in CalStaff(done: { list in close { pick(list) } }, picked: now) }
    }

    var body: some View {
        FTSheet("참석자 초대", inset: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let staff {
                    if staff.isEmpty { note("초대할 사내 계정이 없어요") }
                    ForEach(staff) { row($0) }
                } else { note("불러오는 중…") }
            }
        } footer: { FTButton("확인" + (picked.isEmpty ? "" : " (\(picked.count))")) { done(picked) } }
        .task {
            let r = await OfficeAPI.call("event_staff")
            if let j = r.j {
                let list = j.staff.arr.map { Staff(id: $0.id.str, login: $0.login.str, name: $0.name.str) }
                Self.cache = list
                withAnimation(.ftOut(0.3)) { staff = list }
            } else if !r.cancelled, staff == nil { staff = [] }
        }
    }
    private func note(_ s: String) -> some View { Text(s).ft(14, .regular, .ftHint).padding(.horizontal, 24).padding(.vertical, 20) }
    private func row(_ s: Staff) -> some View {
        let on = picked.contains { $0.id == s.id }
        return Button {
            FTHaptic.select()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { if on { picked.removeAll { $0.id == s.id } } else { picked.append(CalPerson(id: s.id, name: s.name)) } }
        } label: {
            HStack(spacing: 12) {
                OfIcon("user", 18, .ftInk2).frame(width: 34, height: 34).background(Color.ftFill, in: Circle())
                VStack(alignment: .leading, spacing: 1) { Text(s.name).ft(15.5, .semibold, .ftInk); Text(s.login).ft(12.5, .regular, .ftHint) }
                Spacer(minLength: 8)
                ZStack {
                    Circle().strokeBorder(Color.ftMute, lineWidth: 2).opacity(on ? 0 : 1)
                    Circle().fill(Color.ftBlue).opacity(on ? 1 : 0)
                    OfIcon("check", 14, .white).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0)
                }
                .frame(width: 22, height: 22)
            }
            .padding(.horizontal, 24).frame(minHeight: 56)
        }
        .buttonStyle(FTRowPress()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
