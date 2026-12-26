import SwiftUI

/// 회사 판 · 할 일 — 이사 칩 → 그 이사 카드 → 요청 / 진행중 / 완료
struct ObTodoPage: View {
    let store: ObStore
    let board: ObBoard
    private let preview = 8

    var body: some View {
        let all = store.openCount.values.reduce(0, +)
        RmChipRow(items: [("all", "전체", all)] + store.roles.map { ($0, $0, store.openCount[$0] ?? 0) }, selection: store.role) { r in
            withAnimation(.ftOut(0.3)) { store.pick(r) }
        }
        .padding(.top, 10)
        if store.role != "all" { ObPersonCard(store: store, board: board).transition(.opacity) }
        ForEach([ObStatus.requested, .inProgress, .done], id: \.self) { s in
            let items = store.groups[s] ?? []
            let shown = s == .done && !store.openDone ? Array(items.prefix(preview)) : items
            let more = s == .done && items.count > preview
            HStack(spacing: 6) {
                Text(s.label).ft(14, .bold, s.tone, ls: -0.2)
                Text("\(items.count)").ft(13.5, .semibold, .ftHint, ls: 0).contentTransition(.numericText())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 6)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            if items.isEmpty {
                Text(s == .requested ? "요청받은 일이 없어요" : s == .inProgress ? "진행 중인 일이 없어요" : "완료한 일이 아직 없어요")
                    .ft(13.5, .regular, .ftHint).padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20).obCard(top: 0).transition(.opacity)
            }
            ForEach(shown) { t in
                ObTodoRow(t: t, showRole: store.role == "all", toggle: { store.set(t, t.status.next) }, open: { ObSheets.open(t, store) })
                    .obRow(first: t.id == shown.first?.id, last: t.id == shown.last?.id && !more)
                    .transition(.opacity)
            }
            if more {
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.35)) { store.openDone.toggle() } } label: {
                    Text(store.openDone ? "접기" : "완료 \(items.count - preview)개 더 보기").ft(14, .semibold, .ftInk3)
                        .frame(maxWidth: .infinity).frame(height: 46).contentShape(Rectangle())
                }
                .buttonStyle(FTRowPress())
                .obRow(first: false, last: true)
            }
        }
        if let n = store.groups[.dropped]?.count, n > 0 {
            Text("보류 \(n)개는 숨겨 두었어요").ft(12.5, .regular, .ftMute).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 14)
        }
    }
}

private struct ObPersonCard: View {
    let store: ObStore
    let board: ObBoard
    var body: some View {
        let role = store.role, person = store.person(of: role), name = store.name(of: role)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(role == ObBoard.other ? "담당자 없는 일" : name.ofNil ?? role).ft(18, .bold, .ftInk, ls: -0.4)
                if role != ObBoard.other, store.roles.prefix(7).contains(role) { ObTag(role) }
            }
            if let person {
                if !person.title.isEmpty { Text(person.title).ft(13, .regular, .ftHint).padding(.top, 4) }
                if !person.summary.isEmpty { Text(person.summary).ft(14, .regular, .ftInk, lh: 1.65).padding(.top, 10) }
                if !person.highlights.isEmpty {
                    ObHead("지금까지 해 온 일").padding(.top, 14)
                    VStack(alignment: .leading, spacing: 5) { ForEach(Array(person.highlights.enumerated()), id: \.offset) { ObBullet($0.element) } }.padding(.top, 6)
                }
                if !person.periods.isEmpty {
                    ObHead("시기별").padding(.top, 14)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(person.periods.enumerated()), id: \.offset) { _, p in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.range).ft(12.5, .bold, .ftInk3)
                                Text(p.text).ft(13.5, .regular, .ftInk, lh: 1.55)
                            }
                        }
                    }
                    .padding(.top, 6)
                }
            }
            HStack(spacing: 14) {
                ForEach([ObStatus.requested, .inProgress, .done], id: \.self) { s in
                    HStack(spacing: 4) {
                        Text(s.label).ft(13, .regular, .ftHint)
                        Text("\(store.groups[s]?.count ?? 0)").ft(13, .bold, s.tone, ls: 0).contentTransition(.numericText())
                    }
                }
            }
            .padding(.top, 14)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18).padding(.vertical, 16).obCard()
    }
}

private struct ObTodoRow: View {
    let t: ObTodo
    let showRole: Bool
    let toggle: () -> Void
    let open: () -> Void
    var body: some View {
        let done = t.status == .done
        Button { FTHaptic.tap(); open() } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.title).ft(15, .semibold, done ? .ftInk3 : .ftInk, lh: 1.4, ls: -0.3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if showRole, let role = t.role { ObTag(role) }
                    Text(meta).ft(12.5, .regular, .ftHint, ls: -0.2).lineLimit(1)
                }
                if !t.detail.isEmpty { Text(t.detail).ft(13, .regular, .ftHint, lh: 1.45).lineLimit(2).multilineTextAlignment(.leading) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 44).padding(.trailing, 16).padding(.vertical, 13)
        }
        .buttonStyle(FTRowPress())
        .overlay(alignment: .topLeading) {
            Button { done ? FTHaptic.tap() : FTHaptic.success(); toggle() } label: {
                ZStack {
                    if done {
                        Circle().fill(ObStatus.done.tone)
                        OfIcon("check", 12, .white).transition(.scale.combined(with: .opacity))
                    } else {
                        Circle().strokeBorder(t.status.tone, lineWidth: 1.6)
                        if t.status == .inProgress { Circle().fill(ObStatus.inProgress.tone).frame(width: 8, height: 8).transition(.scale) }
                    }
                }
                .frame(width: 18, height: 18)
                .padding(.leading, 16).padding(.trailing, 10).padding(.top, 14).padding(.bottom, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.85))
            .accessibilityLabel(done ? "완료 취소" : "다음 단계로")
        }
    }
    private var meta: String {
        [t.assignee, t.asker == t.assignee ? "" : t.asker.map { "\($0) 요청" } ?? "", ObDay.short(t.status == .done ? t.doneAt ?? t.last : t.last)].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - 시트

@MainActor
enum ObSheets {
    static func open(_ t: ObTodo, _ store: ObStore) {
        FTDialog.present { close in
            ObTodoSheet(store: store, start: t) { close { edit(store.todo(t.id) ?? t, store) } } remove: { close { store.remove(store.todo(t.id) ?? t) } }
        }
    }
    static func edit(_ t: ObTodo?, _ store: ObStore) {
        FTDialog.present { close in
            ObEditSheet(store: store, todo: t) { close { ofToast(t == nil ? "넣었어요" : "고쳤어요") } }
        }
    }
}

private struct ObTodoSheet: View {
    let store: ObStore
    let start: ObTodo
    let edit: () -> Void
    let remove: () -> Void
    @State private var sure = false
    var body: some View {
        let t = store.todo(start.id) ?? start
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                if t.role != nil || !t.assignee.isEmpty || t.area != nil {
                    HStack(spacing: 6) {
                        if let role = t.role { ObTag(role) }
                        if !t.assignee.isEmpty { Text(t.assignee).ft(13, .semibold, .ftInk3) }
                        if let area = t.area { Text("· \(area)").ft(12.5, .regular, .ftHint) }
                    }
                    .padding(.bottom, 8)
                }
                Text(t.title).ft(19, .bold, .ftInk, lh: 1.4, ls: -0.4)
                if !t.detail.isEmpty { Text(t.detail).ft(14.5, .regular, .ftInk3, lh: 1.65).padding(.top, 8) }
                HStack(spacing: 8) {
                    if let asker = t.asker { Text("\(asker) 요청") }
                    if !days(t).isEmpty { Text(days(t)) }
                    Text(t.byHand ? "직접 넣음" : "푸리링 정리")
                }
                .ft(12.5, .regular, .ftHint).padding(.top, 10)
                if !t.proofs.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ObHead("대화 근거")
                        ForEach(Array(t.proofs.prefix(6).enumerated()), id: \.offset) { _, p in
                            (Text(p.day.isEmpty ? "" : p.day + "  ").font(.ft(12)).foregroundStyle(Color.ftHint) + Text("“\(p.quote)”").font(.ft(13.5)).foregroundStyle(Color.ftInk))
                                .lineSpacing(4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 14)
                }
                ObHead("상태").padding(.top, 18)
                ObStatusPick(options: ObStatus.allCases, selected: t.status) { store.set(t, $0) }.padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("고치기", .secondary, action: edit)
                FTButton(sure ? "한 번 더 누르면 지워요" : "지우기", sure ? .primary : .secondary) {
                    if sure { remove() } else { FTHaptic.warn(); withAnimation(.ftSnappy) { sure = true } }
                }
            }
        }
    }
    private func days(_ t: ObTodo) -> String {
        let a = ObDay.long(t.first), b = ObDay.long(t.last)
        return a.isEmpty || b.isEmpty || a == b ? a : "\(a) ~ \(b)"
    }
}

private struct ObEditSheet: View {
    let store: ObStore
    let todo: ObTodo?
    let done: () -> Void
    @State private var title: String
    @State private var detail: String
    @State private var role: String?
    @State private var status: ObStatus
    @State private var busy = false
    @State private var error: String?

    init(store: ObStore, todo: ObTodo?, done: @escaping () -> Void) {
        self.store = store; self.todo = todo; self.done = done
        _title = State(initialValue: todo?.title ?? "")
        _detail = State(initialValue: todo?.detail ?? "")
        _role = State(initialValue: todo.map(\.role) ?? (store.role == "all" || store.role == ObBoard.other ? nil : store.role))
        _status = State(initialValue: todo?.status ?? .requested)
    }
    private var clean: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FTSheet(todo == nil ? "할 일 넣기" : "할 일 고치기") {
            VStack(alignment: .leading, spacing: 0) {
                FTTextArea(nil, "무엇을 해야 하나요?", text: $title, minLines: 2).rmAutofocus()
                    .onChange(of: title) { _, next in
                        let one = String(next.replacingOccurrences(of: "\n", with: " ").prefix(200))
                        if one != next { title = one }
                    }
                FTTextArea(nil, "자세한 내용(선택)", text: $detail, minLines: 3)
                    .onChange(of: detail) { _, next in if next.count > 2000 { detail = String(next.prefix(2000)) } }
                ObHead("담당 이사").padding(.top, 8)
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(store.roles.filter { $0 != ObBoard.other }, id: \.self) { r in RmChip(title: r, on: role == r, off: .ftFill) { role = role == r ? nil : r } }
                }
                .padding(.top, 8)
                ObHead("상태").padding(.top, 16)
                ObStatusPick(options: [.requested, .inProgress, .done], selected: status) { status = $0 }.padding(.top, 8)
                if let error { Text(error).ft(13, .regular, .ftRed, lh: 1.45).padding(.top, 12).transition(.opacity) }
            }
        } footer: {
            FTButton(todo == nil ? "넣기" : "저장", loading: busy, enabled: !clean.isEmpty) { save() }
        }
    }
    private func save() {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            let bad = await store.save(id: todo?.id, title: clean, detail: detail.trimmingCharacters(in: .whitespacesAndNewlines), role: role, status: status)
            busy = false
            if let bad { FTHaptic.error(); withAnimation(.ftOut(0.25)) { error = bad } } else { FTHaptic.success(); ftHideKeyboard(); done() }
        }
    }
}
