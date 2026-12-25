import SwiftUI

// 퀵매칭 질문 화면들 — 제목은 아래에서 위로, 칸은 옆에서 차례로 들어온다(뒤로 가면 반대쪽에서)

/// 큰 질문 + 한 줄 설명
struct QuickTitle: View {
    let title: AttributedString
    let sub: String
    init(_ title: AttributedString, sub: String) { self.title = title; self.sub = sub }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).ft(24, .semibold, .ftInk, lh: 1.4, ls: -0.4)
                .fixedSize(horizontal: false, vertical: true)
                .matchEnter(0, x: 0, y: 16, on: true)
                .accessibilityAddTraits(.isHeader)
            Text(sub).ft(15, .regular, .ftHint, lh: 1.5, ls: 0)
                .fixedSize(horizontal: false, vertical: true)
                .matchEnter(0.18, x: 0, y: 16, on: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 질문 한 장의 뼈대
private struct QuickPage<Content: View>: View {
    let title: String
    let sub: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                QuickTitle(AttributedString(title), sub: sub)
                content()
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
    }
}

private extension View {
    /// i 번째 칸 — 위에서부터 차례로
    func quickItem(_ i: Int, _ forward: Bool) -> some View { matchEnter(0.3 + Double(i) * 0.07, x: forward ? 22 : -22, on: true) }
}

/// 단계 → 화면
struct QuickStage: View {
    let flow: QuickFlow
    let step: QuickStep
    @Binding var sheet: Bool

    var body: some View {
        switch step {
        case .date: QuickDateStep(flow: flow, sheet: $sheet)
        case .region: region
        case .venue: QuickVenueStep(flow: flow)
        case .mood: mood
        case .part: QuickPartStep(flow: flow)
        case .gender: gender
        case .searching: QuickSearching(flow: flow)
        case .results: QuickResults(flow: flow)
        case .contact: contact
        case .phone: QuickPhoneStep(flow: flow)
        case .done: QuickDoneStep(flow: flow)
        }
    }

    private var region: some View {
        QuickPage(title: "예식장은\n어느 권역인가요?", sub: "가까운 지역의 사회자를 우선 추천해드려요.") {
            options(QuickOption.regions) { flow.region == $0.id } pick: { flow.region = $0.id; flow.advance(.venue) }
        }
    }
    private var mood: some View {
        QuickPage(title: "어떤 분위기의\n예식을 원하세요?", sub: "원하는 분위기를 모두 선택하세요. 여러 개 선택할 수 있어요.") {
            options(QuickOption.moods, multi: true) { flow.moods.contains($0.id) } pick: { o in
                if let i = flow.moods.firstIndex(of: o.id) { flow.moods.remove(at: i) } else { flow.moods.append(o.id) }
            }
        }
    }
    private var gender: some View {
        QuickPage(title: "선호하는\n사회자 성별이 있나요?", sub: "원하시는 성별의 사회자를 우선 보여드려요.") {
            options(QuickOption.genders) { flow.gender == $0.id } pick: { flow.gender = $0.id; flow.advance(.searching) }
        }
    }
    private var contact: some View {
        QuickPage(title: "어떤 방식으로\n연락받으시겠어요?", sub: "선택한 \(flow.picked.count)명의 사회자가 이 방법으로 연락드려요.") {
            options(QuickOption.contacts) { flow.contact == $0.id } pick: { flow.contact = $0.id; flow.advance(.phone) }
        }
    }
    private func options(_ list: [QuickOption], multi: Bool = false, on: @escaping (QuickOption) -> Bool, pick: @escaping (QuickOption) -> Void) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, o in
                QuickOptionRow(option: o, on: on(o), multi: multi) { pick(o) }.quickItem(i, flow.forward)
            }
        }
        .padding(.top, 26)
    }
}

/// 고르는 칸 — 고르면 파란 테두리 + 연한 파랑 바탕 + 체크
struct QuickOptionRow: View {
    let option: QuickOption
    let on: Bool
    var multi = false
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous), rich = !option.icon.isEmpty
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 14) {
                if rich {
                    FTIcon(option.icon, 22, on ? .ftBlue : Color(ft: 0x6B7684)).frame(width: 44, height: 44)
                        .background(on ? Color(ft: 0xDCEBFF) : .ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.label).ft(17, .semibold, on ? .ftBlue : Color(ft: 0x333D4B), ls: 0)
                    if rich { Text(option.hint).ft(13, .regular, .ftHint, ls: 0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                check
            }
            .padding(.horizontal, 18)
            .padding(.vertical, rich ? 14 : 0)
            .frame(minHeight: 60)
            .background(on ? Color(ft: 0xEDF4FF) : .white, in: shape)
            .overlay(shape.strokeBorder(on ? Color.ftBlue : Color(ft: 0xE5E8EB), lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(FTPress(scale: 0.98))
        .animation(.easeOut(duration: 0.18), value: on)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    @ViewBuilder private var check: some View {
        if multi {
            Circle().fill(on ? Color.ftBlue : .clear).overlay(Circle().strokeBorder(on ? Color.ftBlue : Color(ft: 0xD1D6DB), lineWidth: 2))
                .overlay { FTIcon("qm-check", 16, .white).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0) }
                .frame(width: 26, height: 26)
        } else {
            FTIcon("qm-check", 20, .ftBlue).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0).frame(width: 24, height: 24)
        }
    }
}

// MARK: - 예식 일시

private struct QuickDateStep: View {
    let flow: QuickFlow
    @Binding var sheet: Bool
    @Environment(\.ftScreen) private var screen
    var body: some View {
        QuickPage(title: "예식 일시가\n언제인가요?", sub: "날짜와 시간에 맞춰 가능한 사회자만 찾아드려요.") {
            VStack(spacing: 16) {
                field("qm-calendar", flow.date.isEmpty ? nil : QuickDate.day(flow.date), "예식일을 선택해주세요").quickItem(0, flow.forward)
                field("qm-clock", flow.time.isEmpty ? nil : QuickDate.clock(flow.time), "예식 시간을 선택해주세요").quickItem(1, flow.forward)
            }
            .padding(.top, 28)
        }
        // 아직 안 골랐으면 제목이 먼저 보이게 한 박자 뒤 저절로 고르는 시트를 올린다
        // (화면은 밀려 들어오기 전에 한 번 그려진다 — 다 들어온 뒤부터 세야 시트가 헛돌지 않는다)
        .task(id: screen?.isVisible) {
            guard screen?.isVisible == true, flow.date.isEmpty || flow.time.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { sheet = true }
        }
    }
    private func field(_ icon: String, _ value: String?, _ hint: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { FTHaptic.tap(); sheet = true } label: {
            HStack(spacing: 12) {
                FTIcon(icon, 22, value == nil ? .ftHint : .ftBlue)
                Text(value ?? hint).ft(16, value == nil ? .regular : .semibold, value == nil ? .ftHint : .ftInk, ls: 0).contentTransition(.numericText())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .frame(height: 60)
            .background(.white, in: shape)
            .overlay(shape.strokeBorder(Color(ft: 0xE5E8EB), lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(FTPress(scale: 0.98))
        .animation(.easeOut(duration: 0.25), value: value)
    }
}

// MARK: - 예식장

private struct QuickVenueStep: View {
    let flow: QuickFlow
    @State private var sheet = false
    var body: some View {
        QuickPage(title: "예식장 이름을\n알려주세요", sub: "예식장을 알면 더 잘 맞는 사회자를 찾아드려요.") {
            Button { FTHaptic.tap(); sheet = true } label: {
                VStack(alignment: .leading, spacing: 12) {
                    Text(flow.venue.isEmpty ? "예: 빌라드지디 청담" : flow.venue).ft(22, .semibold, flow.venue.isEmpty ? Color(ft: 0xB0B8C1) : .ftInk, ls: 0)
                        .lineLimit(2).multilineTextAlignment(.leading).padding(.horizontal, 2)
                    Rectangle().fill(sheet || !flow.venue.isEmpty ? Color.ftBlue : Color(ft: 0xE5E8EB)).frame(height: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.2), value: flow.venue)
            .padding(.top, 36)
            .quickItem(0, flow.forward)
        }
        .ftSheet(isPresented: $sheet, large: true) {
            FTPlaceSheet("예식장 이름을 알려주세요", query: flow.venue, placeholder: "예: 빌라드지디 청담") { flow.venue = $0.name }
        }
    }
}

// MARK: - 몇 부

private struct QuickPartStep: View {
    let flow: QuickFlow
    var body: some View {
        QuickPage(title: "몇 부 진행이\n필요하세요?", sub: "1부(본식)·2부(피로연) 중 필요한 진행을 알려주세요.") {
            VStack(spacing: 10) {
                ForEach(Array(QuickOption.parts.enumerated()), id: \.element.id) { i, o in
                    let on = flow.part == o.id
                    VStack(spacing: 8) {
                        QuickOptionRow(option: o, on: on) { withAnimation(.ftOut(0.34)) { flow.part = o.id } }
                        if on, let note = o.note { card(note).transition(.opacity.combined(with: .offset(y: -6))) }
                    }
                    .quickItem(i, flow.forward)
                }
            }
            .padding(.top, 26)
        }
    }
    private func card(_ note: (title: String, body: String)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(note.title).ft(15, .semibold, .ftInk, ls: 0)
            Text(note.body).ft(14, .regular, Color(ft: 0x4E5968), lh: 1.55, ls: 0).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 2)
    }
}

// MARK: - 번호

private struct QuickPhoneStep: View {
    let flow: QuickFlow
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            page
            if FTLayout.shared.quickPadBeside {
                QuickKeypad { flow.press($0) }.disabled(flow.submitting).frame(width: 250).padding(.trailing, FT.gutter).quickItem(1, flow.forward)
            }
        }
    }
    private var page: some View {
        QuickPage(title: "연락받을 번호를\n입력해주세요", sub: "\(flow.contact)(으)로 연락드려요. 매칭된 사회자 연결에만 사용돼요.") {
            if QuickLead.isTest(FTSession.shared.user) {
                Text("테스트 계정이라 신청해도 사회자에게는 가지 않아요").ft(13, .semibold, Color(ft: 0xB25E09), ls: 0)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color(ft: 0xFFF4E5), in: Capsule()).overlay(Capsule().strokeBorder(Color(ft: 0xFFE0B2), lineWidth: 1))
                    .padding(.top, 12)
                    .matchEnter(0.18, x: 0, y: 16, on: true)
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 2) {
                    Text(flow.phone.isEmpty ? "010-0000-0000" : flow.phoneText).ft(28, .semibold, flow.phone.isEmpty ? Color(ft: 0xB0B8C1) : .ftInk, ls: 0.5)
                        .monospacedDigit().contentTransition(.identity)
                    QuickCaret()
                }
                .frame(height: 28)
                Rectangle().fill(flow.phone.isEmpty ? Color(ft: 0xE5E8EB) : .ftBlue).frame(height: 2).animation(.easeOut(duration: 0.15), value: flow.phone.isEmpty)
            }
            .padding(.top, 44)
            .quickItem(0, flow.forward)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("연락받을 번호")
            .accessibilityValue(flow.phoneText)
        }
    }
}
private struct QuickCaret: View {
    @State private var on = true
    var body: some View {
        Rectangle().fill(Color.ftBlue).frame(width: 2, height: 28).opacity(on ? 1 : 0)
            .task { while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(500)); on.toggle() } }
    }
}

extension FTLayout {
    /// 숫자판을 신청 버튼 아래에 두면 적은 번호가 가려지는 높이(접은 듀오 · 아이폰의 가로) — 그때는 질문 오른쪽에 둔다
    var quickPadBeside: Bool { height < 560 }
}

/// 번호 키패드(3칸) — 신청 버튼 바로 아래
struct QuickKeypad: View {
    let press: (String) -> Void
    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "back"]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 4) {
            ForEach(Self.keys, id: \.self) { key in
                if key.isEmpty { Color.clear.frame(height: 58) } else {
                    Button { FTHaptic.tap(); press(key) } label: {
                        Group { if key == "back" { FTIcon("qm-backspace", 26) } else { Text(key).ft(26, .medium, .ftInk, ls: 0) } }
                            .frame(maxWidth: .infinity).frame(height: 58)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Key())
                    .accessibilityLabel(key == "back" ? "지우기" : key)
                }
            }
        }
    }
    private struct Key: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? Color.ftFill : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeOut(duration: configuration.isPressed ? 0.03 : 0.2), value: configuration.isPressed)
        }
    }
}

// MARK: - 완료

private struct QuickDoneStep: View {
    let flow: QuickFlow
    @State private var shown = false
    var body: some View {
        GeometryReader { box in
            ScrollView {
                VStack(spacing: 0) {
                    ZStack {
                        Circle().fill(Color.ftBlue)
                        QuickTick().trim(from: 0, to: shown ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)).frame(width: 40, height: 40)
                    }
                    .frame(width: 84, height: 84)
                    .scaleEffect(shown ? 1 : 0.7)
                    Text("매칭 신청이\n완료되었어요").ft(21, .semibold, .ftInk, lh: 1.42, ls: -0.4).multilineTextAlignment(.center).padding(.top, 26).accessibilityAddTraits(.isHeader)
                    Text(message).ft(15, .regular, Color(ft: 0x6B7684), lh: 1.6, ls: 0).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                    if flow.needsLogin { login.padding(.top, 22) }
                    summary.padding(.top, 30)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, minHeight: box.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.ftOut(0.6)) { shown = true } }
    }
    private var message: AttributedString {
        let n = flow.picked.count
        var strong = AttributedString(flow.suppressed ? "사회자에게는 전달하지 않았어요." : "\(n)명")
        strong.foregroundColor = .ftBlue
        strong.font = .ft(15, .semibold)
        if flow.suppressed { return AttributedString("테스트 신청이라 ") + strong + AttributedString("\n실제 고객이라면 선택한 \(n)명을 포함해 사회자 모두에게 전달돼요.") }
        return AttributedString("선택하신 ") + strong + AttributedString("을 포함해 프리티풀 사회자 모두에게 신청이 전달됐어요.\n\(flow.contact)(으)로 곧 연락드릴게요.")
    }
    private var login: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("이 번호로 가입한 계정이 있어요").ft(15, .bold, Color(ft: 0x333D4B), lh: 1.4, ls: 0)
            Text("도착한 견적은 그 계정으로 로그인하면 볼 수 있어요.").ft(14, .regular, Color(ft: 0x4E5968), lh: 1.5, ls: 0).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 330, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: 330)
        .background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private var summary: some View {
        let rows = [("예식 일시", [QuickDate.day(flow.date), QuickDate.clock(flow.time)].filter { !$0.isEmpty }.joined(separator: " ")),
                    ("지역", flow.place), ("분위기", flow.moods.joined(separator: ", ")), ("연락방식", flow.contact)]
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(alignment: .center, spacing: 16) {
                    Text(row.0).ft(14, .regular, .ftHint, lh: 1.5, ls: 0).fixedSize()
                    Spacer(minLength: 0)
                    Text(row.1.isEmpty ? "-" : row.1).ft(14, .semibold, Color(ft: 0x333D4B), lh: 1.5, ls: 0).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 12)
                if i < rows.count - 1 { Rectangle().fill(Color.ftFill).frame(height: 1) }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .frame(maxWidth: 330)
        .background(Color(ft: 0xF9FAFB), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
