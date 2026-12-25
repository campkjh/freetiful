import SwiftUI

/// 사회자 편집 — 접은 화면은 위 칸으로 고치기 · 미리보기 · 본문 · 기록을 오가고,
/// 펼친 듀오는 왼쪽에서 고치면 오른쪽 미리보기가 바로 바뀐다
struct MbProEditScreen: View {
    let id: String
    var body: some View { MbProEditPage(id: id).adMeasure().background(Color.adBack.ignoresSafeArea()) }
}

enum MbPane: String { case edit, app, list, body, rel }

private struct MbProEditPage: View {
    @State private var edit: MbProEdit
    @State private var pane = MbPane.edit
    /// 지금 고치는 곳 — 펼친 화면의 미리보기가 거기로 굴러간다
    @State private var part = ""
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav

    init(id: String) { _edit = State(initialValue: MbProEdit(id)) }

    /// 펼친 화면의 오른쪽 칸에는 '고치기'가 없다
    private var shown: MbPane { wide && pane == .edit ? .app : pane }

    var body: some View {
        Group {
            if edit.form == nil {
                if let error = edit.error { FTErrorView(message: error) { Task { await edit.load() } } } else { AdDetailSkeleton().padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Color.white) }
            } else if wide {
                HStack(spacing: 0) {
                    form.frame(width: 400).safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
                    side.safeAreaInset(edge: .bottom, spacing: 0) { if shown == .body { tools } }
                        .adTopBar { switcher([.app, .list, .body, .rel]).padding(.top, 10).padding(.bottom, 8) }
                        .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .padding(.trailing, 12).padding(.vertical, 10)
                }
            } else {
                ZStack { form.modifier(MbShown(on: shown == .edit)); side }
                    .adTopBar { switcher([.edit, .app, .list, .body, .rel]).padding(.top, 4).padding(.bottom, 8) }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 10) {
                            if shown == .body { tools.transition(.opacity) }
                            if !edit.editor.focused { saveBar }
                        }
                    }
                    .background(Color.white.ignoresSafeArea())
            }
        }
        .ftBar(edit.saved?.name ?? "사회자 고치기", items: edit.saved == nil ? [] : [.more(menu)], onBack: {
            guard edit.dirty else { return true }
            Task { if await MbText.leave() { nav.pop() } }
            return false
        })
        .task { await edit.load() }
        .onChange(of: pane) { _, _ in edit.editor.done(); ftHideKeyboard() }
    }

    private var menu: [FTMenuItem] {
        [FTMenuItem("앱 화면으로 보기", symbol: "arrow.up.right.square") { nav.push("/pros/\(edit.id)") }]
            + (edit.dirty ? [FTMenuItem("고친 것 모두 되돌리기", symbol: "arrow.uturn.backward") { edit.reset() }] : [])
    }
    private func switcher(_ list: [MbPane]) -> some View {
        let records = edit.relations.dict.values.reduce(0) { $0 + $1.arr.count }
        return Picker("볼 것", selection: Binding(get: { shown }, set: { next in FTHaptic.select(); part = ""; withAnimation(.easeOut(duration: 0.18)) { pane = next } })) {
            ForEach(list, id: \.self) { p in
                Text(p == .edit ? "고치기" : p == .app ? "상세 화면" : p == .list ? "목록 카드" : p == .body ? "본문" : "기록 \(records.comma)").tag(p)
            }
        }
        .pickerStyle(.segmented).frame(maxWidth: 520).padding(.horizontal, FT.gutter)
    }
    private var tools: some View { MbEditorTools(model: edit.editor).padding(.bottom, edit.editor.focused || wide || !edit.dirty ? 10 : 0) }
    /// 고친 것이 있을 때만 올라온다
    private var saveBar: some View {
        ZStack {
            if edit.dirty || edit.busy { saveButton.transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.ftSpring, value: edit.dirty || edit.busy)
    }
    private var saveButton: some View {
        FTButton("저장하기", loading: edit.busy, enabled: edit.sending == nil) { ftHideKeyboard(); Task { await edit.save() } }
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
            .padding(.horizontal, FT.gutter).padding(.top, 14).padding(.bottom, 10)
            .background { LinearGradient(stops: [.init(color: base.opacity(0), location: 0), .init(color: base, location: 0.2)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: [.bottom, .horizontal]) }
    }
    private var base: Color { wide ? .adBack : .white }

    @ViewBuilder private var form: some View {
        if let form = Binding(Bindable(edit).form) {
            MbProFormView(edit: edit, form: form, wide: wide) { to, at in look(to, at) }
        }
    }
    /// 지금 고치는 것이 보이는 미리보기로 — 목록 카드에만 보이는 값이면 목록으로(펼친 화면만)
    private func look(_ to: MbPane, _ at: String) {
        if to == .body { withAnimation(.easeOut(duration: 0.18)) { pane = .body }; return }
        guard wide else { return }
        if !(shown == .body && to == .app), shown != to { withAnimation(.easeOut(duration: 0.18)) { pane = to } }
        part = at
    }

    private var side: some View {
        ZStack {
            if shown == .app || shown == .list { MbProPreview(edit: edit, list: shown == .list, part: part).transition(.opacity) }
            if shown == .rel {
                ScrollView { MbRelations(relations: edit.relations, side: .pro) { await edit.reloadRelations() }.padding(.horizontal, 22).padding(.vertical, 12) }.transition(.opacity)
            }
            MbEditorView(model: edit.editor).modifier(MbShown(on: shown == .body))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 숨겨도 그대로 살려 두는 칸(스크롤 · 고치던 글 유지)
private struct MbShown: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on) }
}
