import SwiftUI

/// 플래너 탭 — 견적서 작성 · 고객 관리 · 보낸 견적서(웹 /planner). 업체에 배정된 플래너 계정만
struct PlannerScreen: View {
    @State private var store = PlannerStore()
    @State private var pane = MatchPane()
    @Environment(\.ftNav) private var nav
    @Namespace private var pill

    var body: some View {
        ZStack {
            if let home = store.home {
                VStack(spacing: 0) {
                    head(home)
                    section(home).transition(.opacity)
                }
                .transition(.opacity)
            } else if store.notPlanner {
                FTEmpty("플래너 계정이 아니에요", "프리티풀에서 이 계정을 업체 플래너로 배정하면\n견적서를 쓰고 고객에게 보낼 수 있어요.", button: "홈으로") { nav.tab("home") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
            } else if store.error != nil {
                FTErrorView(message: "불러오지 못했어요") { Task { await store.load(force: true, loud: true) } }
            } else {
                skeleton.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: store.home == nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.plannerPage.ignoresSafeArea())
        .ftBar("플래너", style: .hidden)
        .matchRefresh { force in await store.load(force: force) }
        .matchAside(pane) { PlannerAside() }
        // 주소로 고른 칸(/planner?tab=quotes) — 탭이 처음 뜰 때 온 값은 맡아 둔 것을 가져온다
        .onAppear { open(FTNav.shared.root?.tabs.takeQuery("match")?["tab"]) }
        .onReceive(NotificationCenter.default.publisher(for: .ftTabQuery)) { note in
            if note.object as? String == "match" { open(note.userInfo?["tab"] as? String) }
        }
    }
    private func open(_ value: String?) {
        if let next = value.flatMap(PlannerTab.init(rawValue:)) { store.tab = next }
    }

    private func head(_ home: PlannerHome) -> some View {
        let tab = store.tab
        return VStack(alignment: .leading, spacing: 12) {
            Text("\(home.partner) · \(home.planner) 플래너").ft(14, .semibold, .ftBlue).lineLimit(1).accessibilityAddTraits(.isHeader)
            HStack(spacing: 2) {
                ForEach(PlannerTab.allCases) { t in
                    Button { ftHideKeyboard(); withAnimation(.ftSnappy) { store.tab = t; store.made = nil } } label: {
                        Text(t.label).ft(14.5, .semibold, tab == t ? .ftInk : Color(ft: 0x6B7684)).lineLimit(1).minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity).frame(height: 38)
                            .background { if tab == t { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white).shadow(color: .black.opacity(0.06), radius: 1.5, y: 1).matchedGeometryEffect(id: "pill", in: pill) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == t ? .isSelected : [])
                }
            }
            .padding(4)
            .background(Color(ft: 0xE9ECF1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .sensoryFeedback(.selection, trigger: tab)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Color.plannerPage.ignoresSafeArea(edges: [.top, .horizontal]))
    }

    @ViewBuilder private func section(_ home: PlannerHome) -> some View {
        switch store.tab {
        case .quote: PlannerQuote(store: store, home: home)
        case .customers: PlannerCustomers(store: store, home: home, pane: pane)
        case .quotes: PlannerQuotes(store: store, home: home)
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            bone(150, 14)
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(ft: 0xE9ECF1)).frame(height: 46).padding(.top, 14)
            bone(170, 24).padding(.top, 32)
            bone(250, 15).padding(.top, 12)
            HStack(spacing: 8) {
                ForEach(0..<2, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 9) { FTSkeleton(92, 16, radius: 6); FTSkeleton(108, 12, radius: 6); FTSkeleton(80, 18, radius: 6) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 18)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .padding(.top, 28)
            ForEach(0..<3, id: \.self) { _ in
                bone(64, 14).padding(.top, 26)
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white).frame(height: 52).padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20).padding(.top, 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중…")
    }
    /// 회색 바탕에 바로 놓이는 글 줄 — 흰 바탕에 맞춘 뼈대 색은 여기서 안 보여 한 단계 짙게
    private func bone(_ width: CGFloat, _ height: CGFloat) -> some View {
        FTSkeleton(width, height, radius: 6).colorMultiply(Color(ft: 0xEEF1F6))
    }
}

/// 펼친 듀오에서 아직 아무것도 안 고른 오른쪽 칸
private struct PlannerAside: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(decorative: "nav-requests").resizable().renderingMode(.template).scaledToFit().frame(width: 44, height: 44).foregroundStyle(Color.ftDash)
            Text("왼쪽에서 고객이나 견적서를 골라 주세요").ft(15, .medium, .ftHint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ftFillSoft.ignoresSafeArea())
    }
}

extension Color {
    /// 플래너 화면 바탕
    static let plannerPage = Color(ft: 0xF4F6FA)
}

// MARK: - 같이 쓰는 조각

/// 칸 하나의 스크롤 바탕(폭 560 까지 · 당겨서 새로고침)
struct PlannerPage<Content: View>: View {
    let store: PlannerStore
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0, content: content)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
                .ftRise(0.04, distance: 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await store.load(force: true, loud: true) }
    }
}

struct PlannerCard<Content: View>: View {
    /// 두 칸에서 오른쪽에 열려 있는 카드
    var on = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(on ? Color(ft: 0xEAF3FF) : .white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .animation(.easeOut(duration: 0.18), value: on)
    }
}

struct PlannerBadge: View {
    let text: String
    let tone: PlannerTone
    var body: some View {
        Text(text).ft(12.5, .semibold, tone.fg).fixedSize().padding(.horizontal, 8).frame(height: 24)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentTransition(.opacity)
    }
}

/// 카드 안 작은 단추(견적서 보내기 · 링크 복사 …)
struct PlannerChip: View {
    let title: String
    var tone = PlannerTone.gray
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            Text(title).ft(13.5, .semibold, tone == .gray ? Color(ft: 0x4E5968) : tone.fg).fixedSize()
                .padding(.horizontal, 12).frame(height: 34)
                .background(tone.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.95))
    }
}

/// 흰 검색칸
struct PlannerSearch: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftHint).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(placeholder).font(.ft(16)).foregroundStyle(Color.ftHint))
                .font(.ft(16)).foregroundStyle(Color.ftInk).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.ftMute) }
                    .buttonStyle(.plain).accessibilityLabel("지우기").transition(.opacity)
            }
        }
        .padding(.horizontal, 14).frame(height: 46)
        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .animation(.easeOut(duration: 0.15), value: text.isEmpty)
    }
}

/// 이름표 + 옅은 곁말('선택')
struct PlannerLabel: View {
    let text: String
    var note: String?
    var body: some View {
        HStack(spacing: 4) {
            Text(text).ft(14, .semibold, Color(ft: 0x4E5968))
            if let note { Text(note).ft(14, .medium, Color(ft: 0xB0B8C1)) }
        }
    }
}

/// 이름표 · 값 한 줄
struct PlannerLine: View {
    let label: String
    let value: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label).ft(15, .regular, .ftHint, lh: 1.5).fixedSize()
            Spacer(minLength: 0)
            Text(value).ft(15, .medium, Color(ft: 0x333D4B), lh: 1.5).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 7)
    }
}

/// 옅은 안내 상자
struct PlannerNote: View {
    let text: AttributedString
    init(_ text: String) { self.text = AttributedString(text) }
    init(_ text: AttributedString) { self.text = text }
    var body: some View {
        Text(text).ft(13.5, .regular, Color(ft: 0x6B7684), lh: 1.6).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(Color(ft: 0xF9FAFB), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 비었을 때 흰 카드
struct PlannerEmpty: View {
    let text: String
    var body: some View {
        Text(text).ft(15, .regular, .ftHint, lh: 1.6).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 36)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// 예식 날짜 | 시간 — 반 칸씩. 비워 둘 수 있는 칸은 시트에서 지운다
struct PlannerWhen: View {
    @Binding var day: Date?
    @Binding var time: Date?
    var dayNote: String?
    let timeLabel: String
    @State private var sheet: FTDateSheet.Kind?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            field("예식 날짜", dayNote, day.map { FTDate.text($0, "yyyy. M. d.") }, "날짜 선택", .date)
            field(timeLabel, "선택", time.map { FTDate.text($0, "a h:mm") }, "시간 선택", .time)
        }
        .ftSheet(isPresented: Binding(get: { sheet == .date }, set: { if !$0 { sheet = nil } })) {
            FTDateSheet("예식 날짜", date: day, skip: day != nil && dayNote != nil ? ("지우기", { day = nil }) : nil) { day = FTDate.calendar.startOfDay(for: $0) }
        }
        .ftSheet(isPresented: Binding(get: { sheet == .time }, set: { if !$0 { sheet = nil } })) {
            FTDateSheet(timeLabel, date: time, kind: .time, skip: time != nil ? ("지우기", { time = nil }) : nil) { time = $0 }
        }
    }
    private func field(_ label: String, _ note: String?, _ value: String?, _ hint: String, _ kind: FTDateSheet.Kind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PlannerLabel(text: label, note: note)
            FTPickerField(placeholder: hint, value: value) { sheet = kind }.minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 견적서 보내기(공유) · 링크 복사 · 고객 화면 미리보기
@MainActor
enum PlannerShare {
    static func send(_ o: PlannerOrder) { FTNav.shared.share(text: o.message, path: o.path) }
    static func copy(_ o: PlannerOrder) {
        UIPasteboard.general.string = FTAPI.webBase + o.path
        FTToast.show("견적서 링크를 복사했어요")
    }
}
