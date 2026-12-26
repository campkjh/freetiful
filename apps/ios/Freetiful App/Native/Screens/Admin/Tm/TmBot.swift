import SwiftUI

/// TM 챗봇(웹 /admin/tm/bot) — 자동답변 단계 · 상담시간. 고르면 바로 저장되고 6초 동안 되돌릴 수 있다
struct TmBotPage: View {
    @State private var feed = TmFeed("bot")
    @Environment(\.adTop) private var top
    init(_ open: AdOpen) {}

    var body: some View {
        TmPage("챗봇", feed) { if AdLook.desk { desk } else { phone } }
    }
    private var phone: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    TmFail(feed: feed, what: "챗봇 설정을").id("위")
                    if let d = feed.data { levels(d); time(d); steps(d) } else if feed.error == nil {
                        AdCardSkeleton(260); AdCardSkeleton(110); AdCardSkeleton(300)
                    }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 32)
                .ftReadable(720)
            }
            .ftRefresh { await feed.pull() }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
        .adBar("챗봇", items: [.more(TmAccount.menu())])
    }

    // MARK: 맥 — 웹과 같은 배치(최대 720)

    private var desk: some View {
        AdDeskSplit(title: "챗봇", refresh: { await feed.pull() }) { EmptyView() } content: {
            VStack(alignment: .leading, spacing: 0) {
                TmFail(feed: feed, what: "챗봇 설정을")
                if let d = feed.data { deskBlocks(d) } else if feed.error == nil { FTSkeleton(nil, 260, radius: 16).padding(.bottom, 30); FTSkeleton(nil, 300, radius: 16) }
            }
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
    @ViewBuilder private func deskBlocks(_ d: J) -> some View {
        DABlock("자동답변 단계", help: Self.levelHelp) {
            VStack(spacing: 8) {
                ForEach(Array(d.levels.arr.enumerated()), id: \.offset) { _, l in
                    TmLevelRow(title: l.label.str, text: l.desc.str, on: l.value.int == d.level.int) { level(l.value.int, was: d.level.int) }.disabled(feed.busy)
                }
            }
        }
        DABlock("상담시간", note: "테스트용", help: Self.timeHelp) {
            VStack(alignment: .leading, spacing: 12) {
                DASeg(items: d.times.arr.map { ($0.value.str, $0.label.str) }, value: Binding(get: { d.time.str }, set: { set(time: $0, was: d.time.str) })).disabled(feed.busy)
                if d.time.str != "auto" { AdNote(Self.timeWarn, .orange) }
            }
        }
        DABlock("자동 상담은 이렇게 움직여요", help: Self.stepHelp) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rules(d).enumerated()), id: \.offset) { i, s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.0).ft(14, .semibold, DA.ink, lh: 1.45)
                        Text(s.1).ft(14, .regular, DA.sub, lh: 1.65).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, i > 0 ? 14 : 0).padding(.bottom, 13).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { if i > 0 { DA.line.frame(height: 1) } }
                }
            }
        }
    }
    private func rules(_ d: J) -> [(String, String)] { d.steps.arr.map { ($0.title.str, $0["text"].str) } + [("봇이 하지 않는 것", d.never.str), ("말이 없을 때", d.quiet.str)] }
    private static let levelHelp = "고르면 바로 저장돼요. 지금부터 들어오는 신청에 이 단계로 답해요."
    private static let timeHelp = "실제는 현재 시각 기준으로 09~20시가 상담시간이에요. 밤 상황을 보려면 ‘심야로 가정’으로 바꿔 보세요. 보고 나면 꼭 ‘현재 시각’으로 되돌려 주세요."
    private static let timeWarn = "지금은 실제 시각이 아니라 고른 시간대로 답하고 있어요. 확인이 끝나면 ‘현재 시각’으로 되돌려 주세요."
    private static let stepHelp = "2단계(심야)와 3단계에서 봇이 하는 일이에요. AI 없이 정해 둔 규칙으로만 답해요."

    // MARK: 아이폰
    private func levels(_ d: J) -> some View {
        AdCard("자동답변 단계", help: Self.levelHelp, inset: 0) {
            VStack(spacing: 0) {
                ForEach(Array(d.levels.arr.enumerated()), id: \.offset) { _, l in
                    let on = l.value.int == d.level.int
                    Button { level(l.value.int, was: d.level.int) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(l.label.str).ft(16, .semibold, on ? .ftBlueDeep : .ftInk)
                                Text(l.desc.str).ft(14, .medium, .ftSub, lh: 1.45).multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ftBlue).opacity(on ? 1 : 0).padding(.top, 2)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 12).contentShape(Rectangle())
                    }
                    .buttonStyle(FTRowPress()).disabled(feed.busy)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .animation(.ftSnappy, value: d.level.int)
        }
    }
    private func time(_ d: J) -> some View {
        AdCard("상담시간", note: "테스트용", help: Self.timeHelp) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("상담시간", selection: Binding(get: { d.time.str }, set: { set(time: $0, was: d.time.str) })) {
                    ForEach(d.times.arr.map { TmRow($0, id: $0.value.str) }) { Text($0.j.label.str).tag($0.id) }
                }
                .pickerStyle(.segmented).disabled(feed.busy)
                if d.time.str != "auto" { AdNote(Self.timeWarn, .orange) }
            }
        }
    }
    private func steps(_ d: J) -> some View {
        AdCard("자동 상담은 이렇게 움직여요", help: Self.stepHelp) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(rules(d).enumerated()), id: \.offset) { _, s in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.0).ft(15, .semibold, .ftInk2)
                        Text(s.1).ft(14, .medium, .ftSub, lh: 1.55).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
    private func level(_ value: Int, was: Int) {
        guard !feed.busy, value != was else { return }
        FTHaptic.select()
        Task {
            if await feed.act(["action": "config", "key": "botLevel", "value": value]) != nil {
                TmUndo.shared.show("자동답변을 \(value)단계로 바꿨어요") { Task { await feed.act(["action": "config", "key": "botLevel", "value": was]) } }
            }
        }
    }
    private func set(time value: String, was: String) {
        guard !feed.busy, value != was else { return }
        FTHaptic.select()
        Task {
            if await feed.act(["action": "config", "key": "time", "value": value]) != nil {
                TmUndo.shared.show("상담시간 기준을 바꿨어요") { Task { await feed.act(["action": "config", "key": "time", "value": was]) } }
            }
        }
    }
}

/// 맥 — 단계 한 칸(테두리 카드). 고른 것은 검은 테두리와 체크
private struct TmLevelRow: View {
    let title: String
    let text: String
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: tap) {
            HStack(alignment: .top, spacing: 10) {
                Mo("check-large", 16, on ? DA.ink : DA.off).padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).ft(15, .semibold, DA.ink, lh: 1.45)
                    Text(text).ft(13.5, .regular, DA.sub, lh: 1.6).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 17).padding(.vertical, 15)
            .background(over && !on ? Color(ft: 0xFAFAFB) : .white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(DAPress(scale: 0.99)).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
