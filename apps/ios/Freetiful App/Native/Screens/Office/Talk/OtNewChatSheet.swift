import SwiftUI

/// 새 채팅 — 1:1 명단과 [단체 채팅방 만들기]. 1:1 이 꺼진 서버면 방 이름만. 방 목록과 방 서랍이 같이 쓴다(웹 NewChatSheet)
struct OtNewChatSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var group = false
    @State private var text = ""
    @State private var busy: String?
    /// 닫기 시작했다 — 늦게 온 답으로 방을 열지 않는다
    @State private var left = false
    /// 1:1 명단도 보이는가 — 연 순간 정해 열린 채 모양이 바뀌지 않게
    @State private var dm: Bool
    private var store: OtStore { .shared }

    init(dm: Bool? = nil) { _dm = State(initialValue: dm ?? (OtStore.shared.dm && OtStore.shared.v2)) }

    var body: some View {
        FTSheet(!dm ? "새 채팅방" : group ? "단체 채팅방 만들기" : "새 채팅", inset: 0) {
            if dm, !group { people.transition(.opacity) } else { OtCreateRoom(back: dm ? { withAnimation(.ftSnappy) { group = false } } : nil, open: open).transition(.opacity) }
        }
        .onDisappear { left = true }
    }

    private var others: [OtMember] {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), me = store.me.id
        return store.people.filter { $0.id != me && !$0.id.isEmpty && (q.isEmpty || $0.name.lowercased().contains(q) || $0.login.lowercased().contains(q)) }
            .sorted { $0.name != $1.name ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $0.id < $1.id }
    }
    private var people: some View {
        let list = others, talking = store.dmPeers, plain = text.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            FTSearchField("이름, 아이디 검색", text: $text).padding(.horizontal, FT.gutter).padding(.bottom, 8)
            if plain {
                Button { FTHaptic.tap(); withAnimation(.ftSnappy) { group = true } } label: {
                    HStack(spacing: 12) {
                        OfIcon("userTwo", 20, .ftBlue).frame(width: 40, height: 40).background(Color(uiColor: OtColor.field), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("단체 채팅방 만들기").ft(15, .bold, .ftInk)
                            Text("사내 채팅을 쓰는 \(store.people.count)명 모두와").ft(12.5, .regular, Color(uiColor: OtColor.ink3))
                        }
                        Spacer(minLength: 0)
                        OfIcon("arrowRight", 14, Color(uiColor: OtColor.ink4))
                    }
                    .padding(.horizontal, 20).frame(height: 62).contentShape(Rectangle())
                }
                .buttonStyle(FTRowPress()).disabled(busy != nil)
            }
            Text("1:1 채팅 \(list.count)").ft(12.5, .bold, Color(uiColor: OtColor.ink3)).padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
            if list.isEmpty {
                Text(plain ? "함께 대화할 사람이 아직 없어요" : "찾는 사람이 없어요").ft(14, .regular, Color(uiColor: OtColor.ink3)).frame(maxWidth: .infinity).padding(.vertical, 28)
            }
            ForEach(list) { m in
                Button { start(m) } label: {
                    HStack(spacing: 12) {
                        OtFace(m, 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.name.ofNil ?? m.login).ft(15, .semibold, .ftInk).lineLimit(1)
                            if !m.login.isEmpty { Text(m.login).ft(12.5, .regular, Color(uiColor: OtColor.ink3)).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                        if busy == m.id { ProgressView().controlSize(.small) }
                        else if talking.contains(m.id) { Text("대화 중").ft(11.5, .semibold, Color(uiColor: OtColor.ink2)).padding(.horizontal, 8).frame(height: 22).background(Color(uiColor: OtColor.bubble), in: RoundedRectangle(cornerRadius: 6)) }
                    }
                    .padding(.horizontal, 20).frame(height: 60).contentShape(Rectangle())
                }
                .buttonStyle(FTRowPress()).disabled(busy != nil).opacity(busy == nil || busy == m.id ? 1 : 0.5)
                .animation(.easeOut(duration: 0.15), value: busy)
            }
        }
        .padding(.bottom, 16)
    }
    private func start(_ m: OtMember) {
        FTHaptic.tap()
        busy = m.id
        Task {
            let id = await store.openDm(memberId: m.id)
            guard !left else { return }
            busy = nil
            if let id { open(id) }
        }
    }
    /// 시트가 내려간 뒤 방을 연다
    private func open(_ id: String) {
        guard !left else { return }
        ftHideKeyboard()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { store.open(id) }
    }
}

/// 새 단체방 이름 칸
private struct OtCreateRoom: View {
    let back: (() -> Void)?
    let open: (String) -> Void
    @State private var name = ""
    @State private var busy = false
    private var store: OtStore { .shared }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let back {
                Button { FTHaptic.tap(); back() } label: {
                    HStack(spacing: 2) { OfIcon("back", 16, Color(uiColor: OtColor.ink2)); Text("1:1 채팅 고르기").ft(13.5, .semibold, Color(uiColor: OtColor.ink2)) }.frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.96)).padding(.bottom, 8)
            }
            if store.v2 {
                FTField(nil, "채팅방 이름", text: $name, limit: OtLimit.roomName) { make() }
                HStack(spacing: 8) {
                    OfIcon("userTwo", 16, Color(uiColor: OtColor.ink3))
                    Text("사내 채팅을 쓰는 \(store.people.count)명 모두 대화상대예요").ft(13, .regular, Color(uiColor: OtColor.ink3))
                }
                .padding(.top, 12)
                FTButton(busy ? "만드는 중" : "만들기", loading: busy, enabled: !clean.isEmpty && !busy) { make() }.padding(.top, 18)
            } else {
                Text("새 채팅방은 준비 중이에요. 잠시 뒤 다시 열어 주세요.").ft(15, .regular, Color(uiColor: OtColor.ink3), lh: 1.6)
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 20)
    }
    private func make() {
        guard !clean.isEmpty, !busy else { return }
        busy = true
        Task {
            let id = await store.createRoom(name: clean)
            busy = false
            if let id { open(id) }
        }
    }
}
