import SwiftUI

/// 카테고리 목록 — 고른 줄의 회색 알약이 줄 사이를 미끄러지고, 대분류를 열면 소분류가 펼쳐진다(서랍 · 펼친 듀오 왼쪽 칸 공용)
struct CommunityCategoryList: View {
    let feed: CommunityFeed
    let onPick: (String) -> Void
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var still
    private var selected: String { feed.filter.group }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row("", "전체", radius: 14) {
                Image("icon-community-cat-all").resizable().scaledToFit().frame(width: 20, height: 20)
                Text("전체").ft(14.5, selected.isEmpty ? .bold : .medium, selected.isEmpty ? .ftInk : .ftInk2)
            }
            ForEach(CommunityStore.shared.groups) { major in
                let open = feed.major?.id == major.id
                row(major.id, major.name, radius: 14) {
                    Image(major.emoji).resizable().scaledToFit().frame(width: 22, height: 22)
                        .keyframeAnimator(initialValue: 1.0, trigger: open) { view, v in
                            view.scaleEffect(still ? 1 : v).rotationEffect(.degrees(still ? 0 : (v - 1) * 46))
                        } keyframes: { _ in
                            CubicKeyframe(open ? 0.62 : 1, duration: 0.01)
                            SpringKeyframe(1, duration: 0.5, spring: .init(response: 0.28, dampingRatio: 0.42))
                        }
                    Text(major.name).ft(14.5, selected == major.id ? .bold : .semibold, .ftInk)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ftMute).rotationEffect(.degrees(open ? 90 : 0))
                }
                .accessibilityValue(open ? "펼침" : "접힘")
                if open, !major.children.isEmpty {
                    VStack(spacing: 2) {
                        ForEach(Array(major.children.enumerated()), id: \.element.id) { i, sub in
                            row(sub.id, sub.name, radius: 12, small: true) {
                                Text(sub.name).ft(13.5, selected == sub.id ? .bold : .medium, selected == sub.id ? .ftInk : .ftSub)
                            }
                            .ftRise(0.05 + Double(i) * 0.03, distance: 6)
                        }
                    }
                    .padding(EdgeInsets(top: 2, leading: 34, bottom: 8, trailing: 0))
                    .overlay(alignment: .leading) { Color.ftFill.frame(width: 1).padding(EdgeInsets(top: 8, leading: 25, bottom: 14, trailing: 0)) }
                    .transition(.opacity)
                }
            }
        }
    }

    private func row(_ id: String, _ name: String, radius: CGFloat, small: Bool = false, @ViewBuilder _ label: () -> some View) -> some View {
        Button { withAnimation(still ? nil : .spring(response: 0.32, dampingFraction: 0.86)) { onPick(id) } } label: {
            HStack(spacing: 10) { label() }
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: small ? 38 : 46, alignment: .leading)
                .background { if selected == id { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.ftFill).matchedGeometryEffect(id: "pill", in: pill) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(FTPress())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected == id ? .isSelected : [])
    }
}

/// 왼쪽 카테고리 서랍 — 탭 막대까지 덮고, 왼쪽으로 밀거나 바깥을 누르면 닫힌다
struct CommunityDrawer: View {
    let feed: CommunityFeed
    let close: ((() -> Void)?) -> Void
    @State private var shown = false
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    static func open(_ feed: CommunityFeed) { FTOverlay.present { close in CommunityDrawer(feed: feed, close: close) } }

    var body: some View {
        GeometryReader { box in
            let width = min(box.size.width * 0.84, 320)
            ZStack(alignment: .leading) {
                Color.black.opacity(shown ? 0.36 * (1 + drag / width) : 0)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { hide() }
                    .accessibilityLabel("카테고리 닫기")
                    .accessibilityAddTraits(.isButton)
                VStack(spacing: 0) {
                    HStack {
                        Text("웨딩숲").ft(21, .bold, .ftInk, ls: -0.4)
                        Spacer()
                        Button { FTHaptic.tap(); hide() } label: {
                            Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ftSub).frame(width: 40, height: 40).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.9))
                        .accessibilityLabel("카테고리 닫기")
                    }
                    .padding(EdgeInsets(top: 14, leading: 24, bottom: 8, trailing: 12))
                    ScrollView {
                        CommunityCategoryList(feed: feed) { id in
                            feed.pick(id)
                            // 대분류는 연 채로 소분류를 고르게, 전체 · 소분류는 알약이 옮겨 간 뒤 닫는다
                            if id.isEmpty || CommunityStore.shared.groups.allSatisfy({ $0.id != id }) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { hide() } }
                        }
                        .padding(EdgeInsets(top: 4, leading: 12, bottom: 24, trailing: 12))
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(width: width)
                .background {
                    UnevenRoundedRectangle(bottomTrailingRadius: 28, topTrailingRadius: 28, style: .continuous).fill(.white)
                        .shadow(color: Color(ft: 0x111827, shown ? 0.14 : 0), radius: 24, x: 16)
                        .padding(.leading, -60)
                        .ignoresSafeArea()
                }
                .offset(x: shown ? min(0, drag) : -width - 60)
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { if abs($0.translation.width) > abs($0.translation.height) || drag != 0 { drag = min(0, $0.translation.width) } }
                    .onEnded { v in
                        if drag != 0, v.translation.width < -70 || v.predictedEndTranslation.width < -160 { hide() }
                        else { withAnimation(.ftSpring) { drag = 0 } }
                    })
                .accessibilityAddTraits(.isModal)
            }
        }
        .onAppear { withAnimation(still ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.9)) { shown = true } }
    }

    private func hide() {
        guard shown else { return }
        withAnimation(still ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.95)) { shown = false } completion: { close(nil) }
    }
}

/// 고른 대분류의 소분류 칩 + 태그 칩
struct CommunityFilterBar: View {
    let major: CommunityGroup
    let feed: CommunityFeed
    /// 펼친 듀오는 왼쪽 칸이 소분류를 보여 주니 태그만
    let showsSubs: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsSubs, !major.children.isEmpty {
                line {
                    chip("전체", on: feed.filter.group == major.id) { feed.pick(major.id) }.id(major.id)
                    ForEach(major.children) { sub in chip(sub.name, on: feed.filter.group == sub.id) { feed.pick(sub.id) }.id(sub.id) }
                }
            }
            if !major.tags.isEmpty {
                line {
                    ForEach(major.tags) { tag in
                        let on = feed.filter.tag == tag.id
                        Button { feed.pick(tag: tag.id) } label: {
                            Text("#\(tag.name)").ft(12.5, .semibold, on ? .ftBlue : .ftSub).padding(.horizontal, 11).frame(height: 30).background(on ? Color.ftBlueSoft : .ftFill, in: Capsule())
                        }
                        .buttonStyle(FTPress(scale: 0.95))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1) }
        .animation(.easeOut(duration: 0.16), value: feed.filter)
    }

    private func line(@ViewBuilder _ content: @escaping () -> some View) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) { HStack(spacing: 6) { content() } }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, FT.gutter, for: .scrollContent)
                .padding(.horizontal, -FT.gutter)
                .mask {
                    // 듀오: 칩이 기둥의 시계 밑으로 지나가지 않게
                    if FTLayout.shared.hasRail { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28) } }
                    else { Rectangle().ignoresSafeArea() }
                }
                .onChange(of: feed.filter.group, initial: true) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
        }
    }
    private func chip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).ft(13.5, .semibold, on ? .white : .ftInk2).padding(.horizontal, 13).frame(height: 33)
                .background(on ? Color.ftInk : .white, in: Capsule())
                .overlay { Capsule().strokeBorder(on ? Color.ftInk : .ftLine, lineWidth: 1) }
        }
        .buttonStyle(FTPress(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
