import SwiftUI

// MARK: - 누름

/// 카드 · 단추 공통 누름 — 살짝 작아졌다 돌아온다
struct FTPress: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 목록 줄 누름 — 바탕이 옅게 깔린다(웹 active:bg-[#F9FAFB])
struct FTRowPress: ButtonStyle {
    var color: Color = .ftFillSoft
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(configuration.isPressed ? color : .clear)
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.25), value: configuration.isPressed)
    }
}

// 261226 사장: "버튼이나 그런거 전부 다 네이티브 리퀴드 글래스" — 크기 · 색 · 글씨는 그대로, 재질만 시스템 유리(.ftButtonGlass)
// MARK: - 하단 버튼(높이 48 · 모서리 14 · 17/600 · 주 #3182F6 · 보조 #E8F3FF + #2272EB — 사장 지정)

struct FTButton: View {
    enum Kind { case primary, secondary }
    let title: String
    var kind: Kind
    var loading: Bool
    var enabled: Bool
    let action: () -> Void

    init(_ title: String, _ kind: Kind = .primary, loading: Bool = false, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.kind = kind; self.loading = loading; self.enabled = enabled; self.action = action
    }

    var body: some View {
        Button {
            FTHaptic.tap()
            action()
        } label: {
            ZStack {
                Text(title)
                    .ft(17, .semibold, kind == .primary ? .white : .ftBlueDeep, ls: -0.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .opacity(loading ? 0 : 1)
                if loading { ProgressView().tint(kind == .primary ? .white : .ftBlueDeep) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: FT.buttonHeight)
            .padding(.horizontal, 12)
        }
        .buttonStyle(Style(kind: kind, enabled: enabled))
        .disabled(!enabled || loading)
        .animation(.easeOut(duration: 0.18), value: loading)
        .animation(.easeOut(duration: 0.18), value: enabled)
    }

    private struct Style: ButtonStyle {
        let kind: Kind
        let enabled: Bool
        func makeBody(configuration: Configuration) -> some View {
            let down = configuration.isPressed, shape = RoundedRectangle(cornerRadius: FT.buttonRadius, style: .continuous)
            configuration.label
                .opacity(enabled ? 1 : kind == .primary ? 0.9 : 0.5)
                .ftButtonGlass(kind == .primary ? (enabled ? .ftBlue : Color(ft: 0x98C0FB)) : .ftBlueSoft, in: shape)
                // 아직 못 누르는 버튼은 비쳐 보이면 뒤 글과 겹쳐 읽힌다 — 유리 밑에 흰 판
                .background(enabled ? .clear : .white, in: shape)
                .scaleEffect(down ? 0.975 : 1)
                .animation(.spring(response: 0.24, dampingFraction: 0.75), value: down)
        }
    }
}

/// 작은 알약 단추(카드 안 '문의' · '더보기' 등)
struct FTPill: View {
    let title: String
    var icon: String?
    var fg: Color = .ftBlueDeep
    var bg: Color = .ftBlueSoft
    var height: CGFloat = 32
    let action: () -> Void
    @Environment(\.daIn) private var admin

    var body: some View {
        // 맥 어드민 안에서는 웹 어드민의 작은 단추(32 · r9)
        if AdLook.desk, admin { DAButton(title, bg == .ftBlue ? .blue : .gray, action: action) } else { pill }
    }
    private var pill: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { FTIcon(icon, height * 0.5, fg) }
                Text(title).ft(height >= 36 ? 15 : 13.5, .semibold, fg)
            }
            .padding(.horizontal, height * 0.42)
            .frame(height: height)
            .ftButtonGlass(bg, in: Capsule())
        }
        .buttonStyle(FTPress(scale: 0.95))
    }
}

extension View {
    /// 화면 아래 고정 버튼 줄 — 목록이 그 뒤로 옅게 사라진다
    ///   .ftBottomBar { FTButton("저장") { … } }
    @ViewBuilder func ftBottomBar<Bar: View>(@ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        if #available(iOS 26.0, *) {
            // 버튼만 유리로 떠 있고, 밑으로 지나가는 글은 시스템이 부드럽게 흐려 준다
            safeAreaBar(edge: .bottom, spacing: 0) {
                bar().frame(maxWidth: 640).frame(maxWidth: .infinity).padding(.horizontal, FT.gutter).padding(.top, 10).padding(.bottom, 10)
                    #if targetEnvironment(macCatalyst)
                    // 맥은 밑으로 지나가는 글을 흐려 주지 않는다
                    .background { LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.94), location: 0.3), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom).padding(.top, -14).allowsHitTesting(false) }
                    #endif
            }
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) {
                bar()
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, FT.gutter)
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                    .background(alignment: .top) {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 14)
                            Color.white
                        }
                        .ignoresSafeArea(edges: [.bottom, .horizontal])   // 듀오 기둥 밑까지
                    }
            }
        }
    }

    /// 버튼 바탕 — 시스템 리퀴드 글래스(누르면 빛이 번진다). color = 물들일 색. iOS 26 전에는 같은 색 판
    @ViewBuilder func ftButtonGlass<S: Shape>(_ color: Color, in shape: S) -> some View {
        if #available(iOS 26.0, *) { contentShape(shape).glassEffect(.regular.tint(color).interactive(), in: shape) }
        else { background(color, in: shape) }
    }
    /// 사진 · 영상 · 어두운 바탕 위의 버튼 — 어두운 유리(흰 글씨가 또렷하게)
    func ftPhotoGlass<S: Shape>(_ color: Color = .black.opacity(0.35), in shape: S) -> some View {
        ftButtonGlass(color, in: shape).environment(\.colorScheme, .dark)
    }
    /// 가까이 붙은 유리 여럿 — 한 묶음으로 그려야 서로 비치지 않고 가볍다
    @ViewBuilder func ftGlassGroup(_ spacing: CGFloat = 8) -> some View {
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: spacing) { self } } else { self }
    }

    /// 유리 칩이 든 가로 줄 — 위아래 그림자는 살리고 옆으로만 자른다
    func ftChipScroll() -> some View { scrollClipDisabled().clipShape(FTSideClip()) }

    /// 유리(iOS 26 리퀴드 글래스 · 그 전은 흐림)
    @ViewBuilder
    func ftGlass<S: InsettableShape>(_ shape: S, tint: Color = .white.opacity(0.5), interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(interactive ? .regular.tint(tint).interactive() : .regular.tint(tint), in: shape)
        } else {
            background(shape.fill(.ultraThinMaterial).overlay(shape.fill(tint)).overlay(shape.strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5)))
        }
    }

    /// 넓은 화면(듀오 펼침)에서 글이 너무 길게 늘어지지 않게 가운데로 모은다
    func ftReadable(_ width: CGFloat = 640) -> some View { frame(maxWidth: width).frame(maxWidth: .infinity) }

    /// 키보드 내리기
    func ftHideKeyboard() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
}

private struct FTSideClip: Shape { func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -24)) } }

// MARK: - 칩 · 탭

/// 고르는 알약 칩 — 고름 연파랑(웹 .ft-chip) · dark 면 검정(웹 .ft-seg-chip)
struct FTChip: View {
    let title: String
    var on = false
    var dark = false
    var icon: String?
    var badge: Int = 0
    var height: CGFloat = 36
    let action: () -> Void

    private var fg: Color { on ? (dark ? .white : .ftBlue) : .ftInk3 }
    private var bg: Color { on ? (dark ? .ftInk : .ftBlueSoft) : .ftFill }

    var body: some View {
        Button {
            FTHaptic.select()
            action()
        } label: {
            HStack(spacing: 5) {
                if let icon { FTIcon(icon, 16, fg) }
                Text(title).ft(15, on && dark ? .bold : .semibold, fg).lineLimit(1)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)").ft(12.5, .bold, .white, ls: 0)
                        .padding(.horizontal, 5.5).frame(minWidth: 21, minHeight: 21)
                        .background(Color(ft: 0xF0573B), in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .ftButtonGlass(bg, in: Capsule())
            .animation(.easeOut(duration: 0.18), value: on)
        }
        .buttonStyle(FTPress(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 가로로 미는 칩 줄 — 고른 칩이 가운데로 온다
struct FTChipRow<ID: Hashable>: View {
    let items: [(id: ID, title: String)]
    @Binding var selection: ID
    var dark = false
    var inset: CGFloat = FT.gutter

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.id) { item in
                        FTChip(title: item.title, on: item.id == selection, dark: dark) {
                            withAnimation(.ftSnappy) { selection = item.id }
                        }
                        .id(item.id)
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, inset)
            }
            .ftChipScroll()   // 위아래 그림자는 살리고, 옆 메뉴 칸으로는 넘치지 않게
            .onChange(of: selection) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
        }
    }
}

/// 밑줄 탭 — 고른 칸 밑 검은 줄이 미끄러진다
struct FTTabBar<ID: Hashable>: View {
    let items: [(id: ID, title: String)]
    @Binding var selection: ID
    var counts: [ID: Int] = [:]
    /// 칸을 똑같이 나눌지(적을 때) · 글자만큼만(많을 때 가로로 민다)
    var fill = true
    @Namespace private var line

    var body: some View {
        Group {
            if fill { row } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) { row.padding(.horizontal, FT.gutter) }
                        .onChange(of: selection) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
                }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.ftFill).frame(height: 1) }
        .background(Color.white)
    }

    private var row: some View {
        HStack(spacing: fill ? 0 : 20) {
            ForEach(items, id: \.id) { item in
                let on = item.id == selection
                Button {
                    guard !on else { return }
                    FTHaptic.select()
                    withAnimation(.ftSnappy) { selection = item.id }
                } label: {
                    HStack(spacing: 4) {
                        Text(item.title).ft(16, on ? .bold : .medium, on ? .ftInk : .ftHint)
                        if let n = counts[item.id], n > 0 { Text("\(n)").ft(14, .semibold, on ? .ftBlue : .ftMute, ls: 0) }
                    }
                    .frame(maxWidth: fill ? .infinity : nil)
                    .frame(height: 46)
                    .overlay(alignment: .bottom) {
                        if on { Capsule().fill(Color.ftInk).frame(height: 2).matchedGeometryEffect(id: "line", in: line) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .id(item.id)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 칸 전환 — 시스템 세그먼트(iOS 26: 고른 칸이 유리로 떠서 손가락을 따라 미끄러진다). 글꼴만 프리텐다드
struct FTSegment<ID: Hashable>: UIViewRepresentable {
    let items: [(id: ID, title: String)]
    @Binding var selection: ID
    var height: CGFloat = 40
    var size: CGFloat = 14

    func makeCoordinator() -> Hand { Hand() }
    func makeUIView(context: Context) -> UISegmentedControl {
        let v = UISegmentedControl(items: items.map(\.title))
        v.setTitleTextAttributes([.font: UIFont.ft(size, .semibold), .foregroundColor: UIColor(Color.ftSub)], for: .normal)
        v.setTitleTextAttributes([.font: UIFont.ft(size, .bold), .foregroundColor: UIColor(Color.ftInk)], for: .selected)
        v.selectedSegmentIndex = items.firstIndex { $0.id == selection } ?? UISegmentedControl.noSegment
        v.addTarget(context.coordinator, action: #selector(Hand.pick), for: .valueChanged)
        context.coordinator.last = AnyHashable(selection)
        return v
    }
    func updateUIView(_ v: UISegmentedControl, context: Context) {
        let hand = context.coordinator
        hand.run = { i in
            guard items.indices.contains(i), items[i].id != selection else { return }
            FTHaptic.select()
            withAnimation(.ftSnappy) { selection = items[i].id }
        }
        for (i, item) in items.enumerated() {
            if i >= v.numberOfSegments { v.insertSegment(withTitle: item.title, at: i, animated: false) }
            else if v.titleForSegment(at: i) != item.title { v.setTitle(item.title, forSegmentAt: i) }
        }
        while v.numberOfSegments > items.count { v.removeSegment(at: v.numberOfSegments - 1, animated: false) }
        // 밖에서 바뀐 것만 따라간다 — 막 누른 칸을 옛 값으로 되돌리지 않게
        guard hand.last != AnyHashable(selection) else { return }
        hand.last = AnyHashable(selection)
        let at = items.firstIndex { $0.id == selection } ?? UISegmentedControl.noSegment
        guard v.selectedSegmentIndex != at else { return }
        if v.window != nil { UIView.animate(withDuration: 0.25) { v.selectedSegmentIndex = at; v.layoutIfNeeded() } } else { v.selectedSegmentIndex = at }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView v: UISegmentedControl, context: Context) -> CGSize? {
        CGSize(width: proposal.width.map { $0.isFinite ? $0 : v.intrinsicContentSize.width } ?? v.intrinsicContentSize.width, height: height)
    }

    final class Hand: NSObject {
        var run: ((Int) -> Void)?
        var last: AnyHashable?
        @objc func pick(_ v: UISegmentedControl) { run?(v.selectedSegmentIndex) }
    }
}

/// 켜고 끄는 단추 줄
struct FTToggle: View {
    @Binding var isOn: Bool
    var body: some View { Toggle("", isOn: $isOn).labelsHidden().tint(.ftBlue) }
}

/// 섹션 제목(웹 .section-title 18/600 + .section-subtitle 14) + 오른쪽 '전체보기'
struct FTSectionHeader: View {
    let title: String
    var subtitle: String?
    var more: (() -> Void)?

    init(_ title: String, _ subtitle: String? = nil, more: (() -> Void)? = nil) { self.title = title; self.subtitle = subtitle; self.more = more }

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).ft(18, .semibold, .ftInk, ls: -0.45)
                if let subtitle { Text(subtitle).ft(14, .regular, .ftHint) }
            }
            Spacer(minLength: 8)
            if let more {
                Button(action: more) {
                    HStack(spacing: 1) {
                        Text("전체보기").ft(14, .medium, .ftSub)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ftHint)
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
        }
    }
}

extension View {
    /// 맥 — 시스템이 단추 · 메뉴 · 스위치에 씌우는 회색 상자와 ⌄ 를 벗긴다(모양은 화면이 정한 그대로). 화면을 새로 얹는 자리마다 한 번
    @ViewBuilder func ftPlain() -> some View {
        #if targetEnvironment(macCatalyst)
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).toggleStyle(.switch)
        #else
        self
        #endif
    }
}

extension View {
    /// 당겨서 새로 고침 — 맥에는 당기는 손짓이 없어 ⌘R 이 부른다
    @ViewBuilder func ftRefresh(_ action: @escaping @Sendable () async -> Void) -> some View {
        #if targetEnvironment(macCatalyst)
        modifier(MacRefresh(action: action))
        #else
        refreshable(action: action)
        #endif
    }
}
