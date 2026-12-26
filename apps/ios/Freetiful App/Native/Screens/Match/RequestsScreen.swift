import SwiftUI

/// 사회자 새요청(탭 뿌리) — 웹 (main)/pro-dashboard/inquiries
struct RequestsScreen: View {
    enum Filter: Hashable { case all, multi, single, archived }
    @Environment(\.ftNav) private var nav
    @State private var store = ProRequestStore()
    @State private var filter = Filter.all
    @State private var rejecting: ProRequest?
    @State private var scrolled = false
    @State private var entering = true

    private func list(_ filter: Filter) -> [ProRequest] {
        store.items.filter {
            switch filter {
            case .all: !$0.archived
            case .multi: !$0.archived && !$0.single
            case .single: !$0.archived && $0.single
            case .archived: $0.archived
            }
        }
    }

    var body: some View {
        let shown = list(filter)
        List {
            if !store.loaded {
                if let error = store.error {
                    FTErrorView(message: error) { Task { await store.load(force: true, loud: true) } }.frame(minHeight: 420).matchPlainRow()
                } else { RequestsSkeleton().matchPlainRow() }
            } else if shown.isEmpty {
                empty.matchPlainRow()
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    RequestCard(item: item, ago: item.ago, busy: store.opening == item.id, last: i == shown.count - 1,
                                onReject: { rejecting = item }, onChat: { chat(item) })
                        .matchEnter(0.12 + Double(min(i, 5)) * 0.06, on: entering)
                        .contextMenu { menu(item) }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if !item.archived { Button { archive(item) } label: { Label("보관", systemImage: "archivebox.fill") }.tint(.ftBlue) }
                        }
                        .matchPlainRow()
                }
                if store.hasMore {
                    ProgressView().tint(.ftMute).frame(maxWidth: .infinity).frame(height: 48).opacity(store.loadingMore ? 1 : 0)
                        .onAppear { Task { await store.more() } }
                        .id("more-\(store.items.count)").matchPlainRow()
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 28, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 1)
        .refreshable { await store.load(force: true, loud: true) }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, next in scrolled = next }
        .safeAreaInset(edge: .top, spacing: 0) {
            MatchHead(scrolled: scrolled) {
                MatchTitleMenu(items: [
                    .init(id: .all, label: "전체", title: "새 요청", icon: "icon-toss-list", count: list(.all).count),
                    .init(id: .multi, label: "모두에게", title: "모두에게 온 요청", icon: "icon-toss-loudspeaker", count: list(.multi).count),
                    .init(id: .single, label: "개인요청", title: "나에게 온 요청", icon: "icon-toss-account", count: list(.single).count),
                    .init(id: .archived, label: "보관", title: "보관한 요청", icon: "icon-toss-document", count: list(.archived).count),
                ], selection: $filter).matchEnter(x: 0, y: 14, on: entering)
            } trailing: { EmptyView() }
        }
        .background(Color.white.ignoresSafeArea())
        .ftSheet(item: $rejecting) { item in
            RejectSheet(item: item) { reason in Task { await store.respond(item, archive: false, message: reason) } }
        }
        .ftBar(style: .hidden)
        .matchRefresh { force in await store.load(force: force) }
        .task(id: store.loaded) {
            guard store.loaded else { return }
            try? await Task.sleep(for: .seconds(1.2))
            entering = false
        }
    }

    private var empty: some View {
        VStack(spacing: 0) {
            Image(decorative: "co-EmptyDocument").resizable().scaledToFit().frame(width: 72, height: 72).padding(.bottom, 16)
            Text(filter == .archived ? "보관한 요청이 없어요" : "새 요청이 없어요").ft(17, .bold)
            Text("고객이 견적을 요청하면 여기에 바로 떠요.").ft(14, .regular, .ftHint, lh: 1.7).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 420)
        .matchEnter(0.3, on: entering)
    }

    @ViewBuilder
    private func menu(_ item: ProRequest) -> some View {
        Button { chat(item) } label: { Label("채팅으로 답하기", systemImage: "bubble") }
        if let phone = item.phone { Button { nav.open("tel:\(FTPhone.digits(phone))") } label: { Label("전화 걸기", systemImage: "phone") } }
        if !item.archived { Button { archive(item) } label: { Label("보관", systemImage: "archivebox") } }
        Button(role: .destructive) { rejecting = item } label: { Label("거절", systemImage: "xmark") }
    }

    private func archive(_ item: ProRequest) {
        FTHaptic.tap()
        Task { await store.respond(item, archive: true) }
    }
    private func chat(_ item: ProRequest) {
        FTHaptic.tap()
        Task {
            guard let room = await store.chat(item) else { return }
            nav.push("/chat/\(room)")
            try? await Task.sleep(for: .seconds(0.6))
            store.answered(item)
        }
    }
}

extension View {
    /// 목록 줄의 기본 여백 · 줄 · 바탕을 걷어 낸다
    func matchPlainRow() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.white)
    }
}

// MARK: - 요청 카드

private struct RequestCard: View {
    let item: ProRequest
    let ago: String
    let busy: Bool
    let last: Bool
    let onReject: () -> Void
    let onChat: () -> Void
    @Environment(\.ftNav) private var nav

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            FTAvatar(item.image, seed: item.customerId, size: 42)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(item.name).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1)
                    MatchBadge(text: item.single ? "개인요청" : "모두에게", fg: item.single ? .ftBlue : .ftSub, bg: item.single ? .ftBlueSoft : .ftFill)
                    if item.needsReply { MatchBadge(text: "답장 필요", fg: .ftRed, bg: Color(ft: 0xFFEEEE)) }
                }
                Text(ago).ft(14, .regular, .ftHint).padding(.top, 4)
                VStack(alignment: .leading, spacing: 4) {
                    MatchLine(icon: "ic-Calendar", text: item.when)
                    if let place = item.place { MatchLine(icon: "ic-PinLocation", text: place) }
                    if let phone = item.phone { phoneLine(phone) }
                }
                .padding(.top, 9)
                if !item.note.isEmpty {
                    Text(item.note).ft(16.5, .regular, .ftInk, lh: 1.65, ls: -0.3).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
                }
                if !item.parts.isEmpty { MatchTags(tags: item.parts).padding(.top, 12) }
                MatchRatioRow(ratio: [1, 1.6]) {
                    Button { FTHaptic.tap(); onReject() } label: { label("거절", .ftBlueDeep, .ftBlueSoft) }
                        .buttonStyle(FTPress())
                    Button(action: onChat) {
                        HStack(spacing: 6) {
                            if busy { ProgressView().controlSize(.small).tint(.white) } else { FTIcon("ic-ChatBubble", 17, .white) }
                            Text(busy ? "연결 중" : "채팅으로 답하기").ft(16, .semibold, .white).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .ftButtonGlass(Color.ftBlue, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(FTPress())
                }
                .disabled(busy)
                .opacity(busy ? 0.7 : 1)
                .padding(.top, 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, FT.gutter)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .background(Color.white)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(Color.ftFill).frame(height: 1) } }
    }

    private func label(_ text: String, _ fg: Color, _ bg: Color) -> some View {
        Text(text).ft(16, .semibold, fg).lineLimit(1).frame(maxWidth: .infinity).frame(height: 44)
            .ftButtonGlass(bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// 퀵매칭으로 나를 고른 고객의 번호 — 누르면 바로 전화
    private func phoneLine(_ phone: String) -> some View {
        Button { FTHaptic.tap(); nav.open("tel:\(FTPhone.digits(phone))") } label: {
            HStack(spacing: 6) {
                FTIcon("ic-Phone", 18, .ftBlue)
                Text(FTPhone.pretty(phone)).ft(16.5, .semibold, .ftBlue, lh: 1.5, ls: -0.3).lineLimit(1)
                if !item.contact.isEmpty { Text("· \(item.contact)").ft(14, .medium, .ftHint).lineLimit(1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityLabel("\(FTPhone.pretty(phone))로 전화 걸기")
    }
}

/// 가로를 정한 비율로 나눠 갖는 줄
struct MatchRatioRow: Layout {
    let ratio: [CGFloat]
    var spacing: CGFloat = 8
    private func widths(_ total: CGFloat) -> [CGFloat] {
        let usable = total - spacing * CGFloat(ratio.count - 1), sum = ratio.reduce(0, +)
        return ratio.map { usable * $0 / sum }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 44)).width
        let height = zip(subviews, widths(width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, width) in zip(subviews, widths(bounds.width)) {
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

// MARK: - 거절 시트

/// 거절 사유 — 규칙 문장을 바로 보여 주고, AI 추천이 오면 바꿔 끼운다. 누르면 아래 칸에 채워지고 고칠 수 있다
private struct RejectSheet: View {
    let item: ProRequest
    let onReject: (String) -> Void
    @State private var reasons: [ProRequest.Reason]
    @State private var byAI = false
    @State private var text = ""
    @Environment(\.ftDismissSheet) private var dismiss

    init(item: ProRequest, onReject: @escaping (String) -> Void) {
        self.item = item; self.onReject = onReject
        _reasons = State(initialValue: item.reasons)
    }

    var body: some View {
        FTSheet("요청을 거절할까요?", desc: "적은 사유는 고객에게 전달돼요. (선택)") {
            VStack(alignment: .leading, spacing: 0) {
                if byAI {
                    HStack(spacing: 6) {
                        Image(decorative: "ic-Ai").resizable().scaledToFit().frame(width: 18, height: 18)
                        Text("푸리링 추천").ft(13, .semibold, .ftBlue)
                    }
                    .padding(.bottom, 8)
                    .transition(.opacity)
                }
                FTFlow(gap: 8, lineGap: 8) {
                    ForEach(reasons, id: \.label) { reason in
                        FTChip(title: reason.label, on: text == reason.text) { text = reason.text }.transition(.opacity)
                    }
                }
                FTTextArea(nil, "예) 요청하신 날짜에 선약이 있어 진행이 어려워요.", text: $text, minLines: 3, limit: 200).padding(.top, 16)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { dismiss() }
                FTButton("거절하기") {
                    dismiss()
                    onReject(text.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        }
        .task {
            guard let j = try? await FTAPI.get("/match/delivery/\(item.id)/decline-suggestions", fresh: true) else { return }
            let next = j.items.arr.compactMap { row in row.label.text.flatMap { label in row["text"].text.map { ProRequest.Reason(label: label, text: $0) } } }
            guard !next.isEmpty else { return }
            withAnimation(.ftSnappy) { reasons = next; byAI = j.source.s == "ai" }
        }
    }
}

private struct RequestsSkeleton: View {
    var body: some View {
        VStack(spacing: 28) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(alignment: .top, spacing: 10) {
                    FTSkeleton(42, 42, radius: 21)
                    VStack(alignment: .leading, spacing: 10) {
                        FTSkeleton(108, 16, radius: 4)
                        FTSkeleton(64, 14, radius: 4)
                        FTSkeleton(nil, 16, radius: 4).padding(.trailing, 80)
                        FTSkeleton(nil, 44, radius: 12)
                    }
                    .padding(.top, 4)
                }
            }
        }
        .padding(.horizontal, FT.gutter)
        .padding(.top, 20)
    }
}
