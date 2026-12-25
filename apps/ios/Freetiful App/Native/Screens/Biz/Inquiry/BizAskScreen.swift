import SwiftUI

/// 비즈 상담 채팅(웹 biz/inquiry) — 유형 → (사회자) → 회사명 → 담당자 → 연락처 → 내용 → 첨부 → 접수
struct BizAskScreen: View {
    @State private var ask = BizAsk.open()
    @State private var position = ScrollPosition(edge: .bottom)
    /// 대화 칸 폭 — 첫 그림부터 제 폭으로(0 이면 말풍선이 좁게 접혀 길어졌다 줄며 아래가 비었다)
    @State private var width = min(680, FTLayout.shared.width - 24)
    @State private var foot: CGFloat = 0
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                intro
                talk
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { w in
                guard abs(w - width) > 0.5 else { return }
                width = w
                settle()
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 12).padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: Marks(count: ask.messages.count, typing: ask.typing, busy: ask.busy, phase: ask.phase, pros: ask.prosOpen)) { toBottom() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in toBottom() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BizAskFooter(ask: ask, attach: attach, leave: { BizHome.open(nav) })
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                    // 칩 줄 · 고치는 중 띠 · 오류 글이 붙었다 떨어져도 마지막 말이 가리지 않게(처음 · 되살린 대화는 바로)
                    let first = foot == 0
                    foot = h
                    if first { settle() } else { toBottom() }
                }
        }
        .background { BizSilk(active: screen?.isVisible != false).ignoresSafeArea() }
        .environment(\.locale, BizLanguage.shared.now.locale)
        .ftBar(BizAskCopy.head.now)
        .task {
            // 사회자 섭외를 고를 즈음엔 목록이 와 있게
            guard ask.phase != .done, ask.answers.type?.picksPros != false else { return }
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { await BizAskPool.shared.load() }
        }
    }

    private struct Marks: Equatable { let count: Int, typing: Bool, busy: Bool, phase: BizAsk.Phase, pros: Bool }

    /// 새 말 · 점 3개 · 칩이 생기면 맨 아래로
    private func toBottom() {
        Task {
            try? await Task.sleep(for: .milliseconds(40))   // 새로 붙은 칸 높이가 잡힌 뒤
            withAnimation(.ftOut(0.4)) { position.scrollTo(edge: .bottom) }
        }
    }
    /// 처음 열 때 · 접고 펴 말풍선 줄 수가 달라질 때 — 움직임 없이 맨 아래를 다시 맞춘다
    private func settle() {
        Task {
            for wait in [20, 150, 350] {
                try? await Task.sleep(for: .milliseconds(wait))
                position.scrollTo(edge: .bottom)
            }
        }
    }
    private func attach() {
        guard ask.canAttach() else { return }
        ftHideKeyboard()
        Task { if let file = await BizAskFile.choose() { ask.attach(file) } }
    }

    // MARK: 대화

    private var intro: some View {
        VStack(spacing: 0) {
            BizAskAvatar(size: 64)
            Text(BizAskCopy.title.now).ft(15, .bold, .ftInk).padding(.top, 12)
            Text(BizAskCopy.introSub.now).ft(13, .regular, .ftHint).padding(.top, 4)
            if let first = ask.messages.first { Text(BizAskClock.day(first.at)).ft(13, .regular, .ftHint).padding(.vertical, 16).padding(.top, 8).transition(.opacity) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .ftRise(0, distance: 12)
    }

    private var talk: some View {
        VStack(alignment: .leading, spacing: 0) {
            let list = ask.messages, hint = list.first { $0.mine && $0.step != .file }?.id
            ForEach(Array(list.enumerated()), id: \.element.id) { i, m in
                let prev = i > 0 ? list[i - 1] : nil, next = i + 1 < list.count ? list[i + 1] : nil
                // 같은 사람이 3분 안에 연달아 말하면 한 묶음
                let first = prev.map { $0.mine != m.mine || m.at.timeIntervalSince($0.at) > 180 } ?? true
                let last = next.map { $0.mine != m.mine || $0.at.timeIntervalSince(m.at) > 180 } ?? true
                let minute = next.map { $0.mine != m.mine || Int($0.at.timeIntervalSince1970 / 60) != Int(m.at.timeIntervalSince1970 / 60) } ?? true
                BizAskRow(ask: ask, message: m, first: first, last: last, showsTime: minute, width: width)
                    .padding(.top, first && i > 0 ? 14 : 4)
                if m.id == hint, ask.canEdit {
                    Text(BizAskCopy.editHint.now).ft(12.5, .regular, .ftMute).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 8).transition(.opacity)
                }
            }
            if ask.phase == .type, !ask.busy, ask.editing == nil { kinds.padding(.top, 8).padding(.leading, 48) }
            if ask.prosOpen {
                if ask.editing == .pros { Text(BizAskCopy.reprosHead.now).ft(13, .semibold, .ftHint).padding(.top, 20).padding(.leading, 48) }
                BizAskPros(ask: ask, kind: ask.prosKind, width: width + 24)
                    .padding(.horizontal, -12).padding(.top, 8)
                    .id("\(ask.prosKind.rawValue)|\(ask.editing == .pros)")
            }
            if ask.phase == .done { BizAskReceipt(ask: ask).padding(.top, 8).padding(.leading, 48) }
            if ask.typing { BizAskTyping().padding(.top, list.last?.mine == false ? 4 : 14).padding(.leading, 48).ftRise(0, distance: 4) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BizAskCopy.logAria.now)
    }

    /// 문의유형 목록 — 오른쪽에서 차례로 촤라락
    private var kinds: some View {
        VStack(spacing: 8) {
            ForEach(Array(BizAsk.Kind.allCases.enumerated()), id: \.element) { i, kind in
                Button { ask.choose(kind) } label: {
                    HStack(spacing: 8) {
                        Text(kind.label.now).ft(16, .semibold, .ftInk, lh: 1.35).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        FTIcon("ic-ChevronRight", 18, .ftMute)
                    }
                    .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10).frame(minHeight: 48)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1) }
                }
                .buttonStyle(FTPress(scale: 0.98))
                .mySlide(i, from: 0.07, step: 0.035)
            }
        }
        .frame(maxWidth: 320)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BizAskCopy.typeListAria.now)
    }
}

/// 아래 — 지금 고를 수 있는 칩 + 입력 줄. 접수 뒤엔 두 단추
private struct BizAskFooter: View {
    @Bindable var ask: BizAsk
    let attach: () -> Void
    let leave: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            let chips = chips
            if !chips.isEmpty { row(chips).id(key) }
            VStack(spacing: 0) {
                if ask.phase == .done {
                    HStack(spacing: FT.buttonGap) {
                        FTButton(BizAskCopy.again.now, .secondary) { ask.restart() }
                        FTButton(BizAskCopy.home.now, action: leave)
                    }
                    .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 8)
                    .transition(.opacity)
                } else {
                    if let step = ask.editing { editing(step) }
                    if let error = ask.error {
                        Text(error.now).ft(13, .medium, .ftRed).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.top, 8)
                            .keyframeAnimator(initialValue: 0.0, trigger: ask.errorTick) { view, x in view.offset(x: x) } keyframes: { _ in
                                CubicKeyframe(-5, duration: 0.084); CubicKeyframe(4, duration: 0.084); CubicKeyframe(-3, duration: 0.084); CubicKeyframe(2, duration: 0.084); CubicKeyframe(0, duration: 0.084)
                            }
                            .transition(.opacity)
                    }
                    input
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 20)
                    Color.white
                }
                .padding(.top, -20)
                .ignoresSafeArea(edges: [.bottom, .horizontal])
            }
        }
        .animation(.easeOut(duration: 0.2), value: ask.editing)
        .animation(.easeOut(duration: 0.2), value: ask.error)
    }

    private func editing(_ step: BizAsk.Step) -> some View {
        HStack {
            Text("\(ask.field(step).now) \(BizAskCopy.editing.now)").ft(13, .semibold, .ftBlue).lineLimit(1)
            Spacer(minLength: 8)
            if !ask.companyForced {
                Button { FTHaptic.tap(); ask.cancelEdit() } label: { Text(BizAskCopy.cancel.now).ft(13, .semibold, .ftHint).padding(.horizontal, 8).padding(.vertical, 6).contentShape(.rect) }
                    .buttonStyle(FTPress(scale: 0.95))
            }
        }
        .padding(.leading, 12).padding(.trailing, 4).padding(.top, 6)
        .transition(.opacity)
    }

    private var input: some View {
        HStack(alignment: .bottom, spacing: 4) {
            if ask.phase == .file, !ask.busy, ask.editing == nil {
                Button(action: attach) { FTIcon("chat-Plus", 26, .ftInk3).frame(width: 40, height: 44).contentShape(.rect) }
                    .buttonStyle(FTPress(scale: 0.9))
                    .accessibilityLabel(BizAskCopy.attach.now)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            BizAskInput(text: $ask.draft, step: ask.textStep, focus: ask.focusTick, label: ask.step.map { ask.field($0).now } ?? ask.placeholder.now) { ask.submitText() }
                .overlay(alignment: .leading) {
                    if ask.draft.isEmpty || ask.textStep == nil { Text(ask.placeholder.now).ft(16, .regular, .ftHint).lineLimit(1).minimumScaleFactor(0.85).allowsHitTesting(false).accessibilityHidden(true) }
                }
                .padding(.vertical, 7).padding(.leading, 16).padding(.trailing, 6)
                .background(Color(ft: 0xF2F3F5), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .opacity(ask.textStep == nil ? 0.7 : 1)
            Button { ask.submitText() } label: {
                FTIcon("icon-chat-kr-send", 26, ask.canSend ? .ftBlue : Color(ft: 0xC4C9D0)).frame(width: 40, height: 44).contentShape(.rect)
            }
            .buttonStyle(FTPress(scale: 0.9))
            .disabled(!ask.canSend)
            .animation(.easeOut(duration: 0.15), value: ask.canSend)
            .accessibilityLabel(BizAskCopy.send.now)
        }
        .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 6)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: ask.phase)
    }

    // MARK: 칩

    private struct Chip: Identifiable {
        let id: String, title: String
        var clip = false, on = false, strong = false
        let action: () -> Void
    }
    /// 이 값이 바뀔 때만 칩이 새로 촤라락 나온다
    private var key: String { "\(ask.editing?.rawValue ?? ask.phase.rawValue)|\(ask.phase.step?.isText == true ? 0 : ask.messages.count)" }

    private var chips: [Chip] {
        let kind = ask.answers.type, skip = Chip(id: "skip", title: BizAskCopy.skipCompany.now) { ask.skipCompany() }
        if ask.prosOpen {
            var out = [Chip(id: "unsure", title: BizAskCopy.prosUnsure.now) { ask.skipPros() }]
            if !ask.pick.isEmpty { out.append(Chip(id: "done", title: BizAskCopy.prosDone.now.replacingOccurrences(of: "{n}", with: "\(ask.pick.count)"), strong: true) { ask.confirmPros() }) }
            return out
        }
        if ask.editing == .type { return BizAsk.Kind.allCases.map { k in Chip(id: k.rawValue, title: k.label.now, on: k == kind) { ask.choose(k) } } }
        if ask.editing == .company { return kind?.needsCompany == true ? [] : [skip] }
        guard ask.editing == nil, !ask.busy else { return [] }
        switch ask.phase {
        case .company: return kind?.needsCompany == true ? [] : [skip]
        case .file: return [Chip(id: "pick", title: BizAskCopy.pickFile.now, clip: true, action: attach), Chip(id: "none", title: BizAskCopy.noFile.now) { ask.noFile() }]
        case .failed: return [Chip(id: "retry", title: BizAskCopy.retry.now) { ask.retry() }]
        case .unsure: return [Chip(id: "resend", title: BizAskCopy.retry.now) { ask.resendUnsure() }, Chip(id: "home", title: BizAskCopy.home.now, action: leave)]
        default: return []
        }
    }

    private func row(_ chips: [Chip]) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(chips.enumerated()), id: \.element.id) { i, c in
                        Button { FTHaptic.tap(); c.action() } label: {
                            HStack(spacing: 6) {
                                if c.clip { FTIcon("lu-Paperclip", 17, .ftBlue).padding(.leading, -4) }
                                Text(c.title).ft(16, .semibold, c.strong ? .white : c.on ? .ftBlue : .ftInk).monospacedDigit()
                            }
                            .fixedSize()
                            .padding(.horizontal, 20).frame(height: 44)
                            .background(c.strong ? Color.ftBlue : .white, in: Capsule())
                            .overlay { Capsule().strokeBorder(c.on || c.strong ? Color.ftBlue : Color(ft: 0xEEF0F3), lineWidth: 1) }
                        }
                        .buttonStyle(FTPress())
                        .accessibilityAddTraits(c.on ? .isSelected : [])
                        .mySlide(i, from: 0.07, step: 0.035)
                        .id(c.id)
                    }
                }
                .padding(.top, 10).padding(.bottom, 8)
            }
            .contentMargins(.horizontal, max(24, (FTLayout.shared.width - 680) / 2 + 8), for: .scrollContent)
            // 유형 고치기 — 지금 고른 유형이 화면 밖에 있으면 데려온다
            .onAppear { if let on = chips.first(where: \.on) { reader.scrollTo(on.id, anchor: .center) } }
        }
    }
}

/// '비즈 홈으로' — 아래에 비즈 탭 화면이 있으면 그리로 돌아가 홈 칸을 고르고, 없으면 그 자리에 연다
@MainActor
enum BizHome {
    static func open(_ nav: FTNavProxy) {
        if let main = FTNav.shared.root?.main, let tabs = main.viewControllers.last(where: { ($0 as? FTScreenController)?.model.dock != nil }) as? FTScreenController {
            tabs.model.dockAction?("home")
            main.popToViewController(tabs, animated: true)
        } else {
            nav.replace("/biz")
        }
    }
}
