import SwiftUI

/// 퀵매칭 — 한 화면에 한 질문씩 답하면 맞는 사회자를 찾아 신청까지(웹 /quick-match). 로그인 없이도 된다.
/// 펼친 듀오에서는 왼쪽에 그림, 오른쪽에 질문이 선다
struct QuickScreen: View {
    @State private var flow: QuickFlow
    @State private var sheet = false
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still

    init(_ c: FTRoutes.Context) { _flow = State(initialValue: c.seed as? QuickFlow ?? QuickFlow()) }

    var body: some View {
        HStack(spacing: 0) {
            if FTLayout.shared.isWide { picture.transition(.opacity) }
            VStack(spacing: 0) {
                head
                // 옛 질문은 짧게 사라지고 새 질문은 스스로 들어온다
                ZStack(alignment: .top) {
                    QuickStage(flow: flow, step: flow.step, sheet: $sheet)
                        .id(flow.step)
                        .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.14))))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .ftBottomBar { foot }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .animation(still ? nil : .easeOut(duration: 0.3), value: flow.step)
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("", style: .hidden, onBack: back)
        .ftSheet(isPresented: $sheet) { QuickDateSheet(flow: flow) { next(.region, after: 240) } }
        .task(id: flow.step) { if flow.step == .searching { await flow.search() } }
        .onChange(of: FTSession.shared.user?.id, initial: true) { _, _ in QuickLead.visit() }
    }

    // MARK: 이동

    /// 앞 질문으로 — 첫 질문이면 화면을 닫고, 신청이 끝났으면 신청 단계로 되돌아가지 않고 매칭 탭(또는 홈)으로
    private func back() -> Bool {
        if flow.step == .done { leave(); return false }
        if flow.step == .date { return true }
        ftHideKeyboard()
        _ = flow.back()
        return false
    }
    private func next(_ step: QuickStep, after ms: Int = 0) {
        guard ms > 0 else { flow.go(step); return }
        Task { try? await Task.sleep(for: .milliseconds(ms)); flow.go(step) }
    }
    /// 신청이 보이는 매칭 탭은 일반 회원(비로그인이면 로그인부터), 그 밖은 홈
    private var toMatches: Bool { FTSession.shared.user?.role == "general" || flow.needsLogin }
    private func leave() {
        let phone = flow.mergePhone
        FTNav.shared.push(toMatches ? "/inquiries" : "/main")
        guard let phone else { return }
        Task { try? await Task.sleep(for: .milliseconds(900)); GuestMerge.askPhone(phone) }
    }

    // MARK: 머리 — 뒤로 + 몇 번째 질문인지

    private var head: some View {
        let mark = flow.step.progress, rail = FTLayout.shared.hasRail   // 듀오는 ← 가 늘 기둥에 있다
        return HStack(spacing: 0) {
            if !rail {
                Button { FTHaptic.tap(); if back() { nav.pop() } } label: {
                    Image(systemName: "chevron.backward").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ftInk)
                        .frame(width: 44, height: 44).ftGlass(Circle(), interactive: true).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                .padding(.trailing, 14)
            }
            if let mark {
                HStack(spacing: 12) {
                    QuickBar(fill: mark.fill / Double(QuickStep.total))
                    HStack(spacing: 0) {
                        Text("\(mark.at)").ft(13, .semibold, .ftBlue, ls: 0.2).contentTransition(.numericText(value: Double(mark.at)))
                        Text(" / \(QuickStep.total)").ft(13, .medium, .ftHint, ls: 0.2)
                    }
                    .monospacedDigit()
                }
                .padding(.leading, rail ? 8 : 0)
                .padding(.trailing, 4)
                .transition(.opacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("전체 \(QuickStep.total)단계 중 \(mark.at)단계")
            } else {
                Spacer(minLength: 0)
            }
            if flow.step == .results { reroll.transition(.opacity) }
        }
        .frame(height: 56)
        .padding(.horizontal, FT.gutter)
    }
    private var reroll: some View {
        Button { FTHaptic.tap(); flow.reroll() } label: {
            HStack(spacing: 5) {
                FTIcon("qm-refresh", 15, Color(ft: 0x4E5968))
                Text(flow.rerolled ? "다시 찾기 완료" : "다른 사회자 보기").ft(13.5, .semibold, Color(ft: 0x4E5968), ls: 0)
            }
            .padding(.leading, 11).padding(.trailing, 13).frame(height: 34)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Color(ft: 0xE5E8EB), lineWidth: 1))
            .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(FTPress(scale: 0.95))
        .disabled(!flow.canReroll || flow.running)
        .opacity(flow.canReroll && !flow.running ? 1 : 0.4)
    }

    // MARK: 아래 버튼

    @ViewBuilder private var foot: some View {
        switch flow.step {
        case .date: FTButton("다음", enabled: !flow.date.isEmpty && !flow.time.isEmpty) { flow.go(.region) }
        case .venue: FTButton("다음", enabled: !flow.venue.trimmingCharacters(in: .whitespaces).isEmpty) { flow.go(.mood) }
        case .mood: FTButton(flow.moods.isEmpty ? "다음" : "\(flow.moods.count)개 선택 · 다음", enabled: !flow.moods.isEmpty) { flow.go(.part) }
        case .part: FTButton("다음", enabled: !flow.part.isEmpty) { flow.go(.gender) }
        case .results:
            HStack(spacing: FT.buttonGap) {
                FTButton("이전으로", .secondary, enabled: !flow.running) { _ = flow.back() }
                FTButton(flow.running ? "선택 중…" : flow.picked.isEmpty ? "전체선택" : "\(flow.picked.count)명 선택 완료", enabled: !flow.running && !flow.failed && !flow.shown.isEmpty) {
                    if flow.picked.isEmpty { flow.pickAll() } else { flow.confirmPicked() }
                }
            }
        case .phone:
            VStack(spacing: 8) {
                FTButton("매칭 신청하기", loading: flow.submitting, enabled: flow.phone.count >= 10) { Task { await flow.submit() } }
                if !FTLayout.shared.quickPadBeside { QuickKeypad { flow.press($0) }.disabled(flow.submitting) }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        case .done: FTButton(flow.needsLogin ? "로그인하고 견적 보기" : toMatches ? "매칭 현황 보기" : "홈으로") { leave() }
        case .region, .gender, .searching, .contact: EmptyView()
        }
    }

    // MARK: 펼친 듀오의 왼쪽 그림(홈의 퀵매칭 그림과 같은 것)

    private var picture: some View {
        Color.ftFill
            .overlay { Image(decorative: "web-home-pc-quick-match-tall").resizable().interpolation(.high).scaledToFill() }
            .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0.08), location: 0.4), .init(color: .clear, location: 0.6)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("결혼식사회자").ft(16, .medium, .white.opacity(0.9), ls: -0.2)
                    Text("퀵매칭").ft(30, .bold, .white, lh: 1.35, ls: -0.4)
                }
                .padding(.horizontal, 30).padding(.top, 40)
            }
            .clipped()
            .frame(width: min(380, FTLayout.shared.width * 0.38))
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// 진행 막대 — 앞 질문의 길이에서 이번 길이로 늘어난다
private struct QuickBar: View {
    let fill: Double
    @State private var shown = 0.0
    var body: some View {
        Capsule().fill(Color.ftFill).frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { box in Capsule().fill(Color.ftBlue).frame(width: box.size.width * shown) }
            }
            .clipShape(Capsule())
            .onChange(of: fill, initial: true) { _, next in withAnimation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.5)) { shown = next } }
    }
}
