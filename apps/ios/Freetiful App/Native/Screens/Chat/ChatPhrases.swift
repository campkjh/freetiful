import SwiftUI

/// 자주 쓰는 문구 — 누르면 입력칸에 들어간다. 더하기 · 고치기 · 지우기
struct ChatPhraseSheet: View {
    private struct Phrase: Identifiable, Equatable { let id: String; var text: String }
    let pick: (String) -> Void
    @State private var list: [Phrase] = []
    @State private var phase = Phase.loading
    @State private var editing: Phrase?
    @State private var draft = ""
    @State private var saving = false
    @FocusState private var writing: Bool
    private enum Phase { case loading, ready, failed }

    var body: some View {
        ZStack {
            if let editing { editor(editing).transition(.move(edge: .trailing)) } else { main.transition(.move(edge: .leading)) }
        }
        .background(Color.white.ignoresSafeArea())
        .task { await load() }
    }

    private var main: some View {
        VStack(spacing: 0) {
            Text("자주 쓰는 문구").ft(21, .bold, lh: 1.42).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 8)
            switch phase {
            case .loading: VStack(spacing: 18) { ForEach(0..<5, id: \.self) { _ in FTSkeleton(nil, 22, radius: 6) } }.padding(.horizontal, 24).padding(.top, 12).frame(maxHeight: .infinity, alignment: .top)
            case .failed: FTErrorView(message: "문구를 불러오지 못했어요") { phase = .loading; Task { await load() } }
            case .ready where list.isEmpty: FTEmpty("자주 쓰는 문구가 없어요", icon: "lu-FileText").frame(maxHeight: .infinity)
            case .ready:
                List {
                    ForEach(list) { p in
                        Button { FTHaptic.tap(); pick(p.text) } label: {
                            Text(p.text).ft(16, .regular, lh: 1.45).lineLimit(3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
                        .listRowSeparatorTint(.ftFill)
                        .swipeActions(allowsFullSwipe: false) {
                            Button { remove(p) } label: { Text("삭제") }.tint(.ftRed)
                            Button { start(p) } label: { Text("수정") }.tint(.ftMute)
                        }
                        .contextMenu {
                            Button { start(p) } label: { ChatLabel("수정", "icon-toss-pencil") }
                            Button(role: .destructive) { remove(p) } label: { ChatLabel("삭제", "icon-toss-bin") }
                        }
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
            }
            FTButton("문구 추가") { start(Phrase(id: "", text: "")) }.padding(.horizontal, 24).padding(.vertical, 12)
        }
    }

    private func editor(_ p: Phrase) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(p.id.isEmpty ? "문구 추가" : "문구 수정").ft(21, .bold, lh: 1.42).padding(.top, 30).padding(.bottom, 14)
            FTTextArea(nil, "자주 보내는 말을 적어 주세요", text: $draft, minLines: 5, limit: 1000).focused($writing)
            Spacer(minLength: 0)
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { leave() }
                FTButton("저장", loading: saving, enabled: !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { save(p) }
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 24)
        // 밀려 들어온 뒤에 자판을 올린다(함께 움직이면 버벅인다)
        .task { try? await Task.sleep(for: .milliseconds(380)); writing = true }
    }

    private func start(_ p: Phrase) { draft = p.text; withAnimation(.ftSlide()) { editing = p } }
    private func leave() { writing = false; withAnimation(.ftSlide()) { editing = nil } }

    private func load() async {
        do {
            let j = try await FTAPI.get("/chat/frequent-messages", fresh: true)
            list = j.rows.compactMap { r in r.id.text.map { Phrase(id: $0, text: r.content.str) } }
            phase = .ready
        } catch { if error.ftMessage != nil, list.isEmpty { phase = .failed } }
    }
    private func save(_ p: Phrase) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        saving = true
        Task {
            defer { saving = false }
            do {
                if p.id.isEmpty {
                    let j = try await FTAPI.post("/chat/frequent-messages", ["content": text, "displayOrder": list.count])
                    list.append(Phrase(id: j.id.text ?? UUID().uuidString, text: text))
                } else {
                    try await FTAPI.put("/chat/frequent-messages/\(p.id)", ["content": text])
                    if let i = list.firstIndex(where: { $0.id == p.id }) { list[i].text = text }
                }
                FTHaptic.success()
                leave()
            } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
        }
    }
    private func remove(_ p: Phrase) {
        guard let i = list.firstIndex(of: p) else { return }
        withAnimation(.ftSnappy) { _ = list.remove(at: i) }
        Task {
            do { try await FTAPI.delete("/chat/frequent-messages/\(p.id)") } catch {
                withAnimation(.ftSnappy) { list.insert(p, at: min(i, list.count)) }
                if let text = error.ftMessage { FTToast.show(text, error: true) }
            }
        }
    }
}
