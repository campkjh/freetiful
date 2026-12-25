import SwiftUI

/// 오른쪽에서 나오는 서랍 — 보기 고르기 · 달력에 보일 것 거르기 · 검색 · 설정. 오른쪽으로 밀면 닫힌다
struct CalDrawer: View {
    let search: () -> Void
    let settings: () -> Void
    let add: () -> Void
    let close: ((() -> Void)?) -> Void

    @State private var on = false
    @State private var drag: CGFloat = 0
    @State private var closed: Set<String> = []
    private var store: CalStore { .shared }

    static func show(search: @escaping () -> Void, settings: @escaping () -> Void, add: @escaping () -> Void) {
        FTOverlay.present { close in CalDrawer(search: search, settings: settings, add: add, close: close) }
    }

    var body: some View {
        GeometryReader { geo in
            let safe = geo.safeAreaInsets, inner = min(420, geo.size.width - 60), width = inner + safe.trailing
            ZStack(alignment: .trailing) {
                Color.black.opacity(on ? 0.42 * max(0, 1 - drag / 300) : 0).contentShape(Rectangle()).onTapGesture { finish(nil) }
                    .accessibilityLabel("닫기").accessibilityAddTraits(.isButton)
                VStack(spacing: 0) {
                    top.padding(.top, safe.top)
                    views
                    ScrollView {
                        VStack(spacing: 0) {
                            section("사내 캘린더", "plus", "일정 추가") { finish(add) } rows: {
                                check(\.mine, "내 캘린더", .manual); check(\.todo, "할 일", .todo)
                            }
                            section("채팅에서 온 일정", "listLines", "목록으로 보기") { go(.list) } rows: {
                                check(\.meeting, "미팅", .meeting); check(\.eta, "개발 일정", .eta)
                            }
                            section("구독 캘린더", "plus", "구독 캘린더 추가") { ofToast("지금은 대한민국 공휴일만 구독할 수 있어요") } rows: {
                                check(\.holiday, "대한민국 공휴일", .holiday)
                            }
                            Button { FTHaptic.tap(); ofToast("휴대폰 일정 불러오기는 아직 준비 중이에요") } label: {
                                HStack(spacing: 12) {
                                    OfIcon("phone", 21, .ftInk2).frame(width: 22)
                                    Text("내 휴대폰 일정 보기").ft(15, .medium, .ftInk2, ls: -0.3)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 16).frame(height: 56)
                            }
                            .buttonStyle(FTRowPress())
                        }
                    }
                    HStack {
                        foot("모두 보기") { withAnimation(.ftSnappy) { store.filters = CalFilters() } }
                        Spacer()
                        foot("캘린더 관리") { finish(settings) }
                    }
                    .padding(.horizontal, 20).frame(height: 56).padding(.bottom, safe.bottom)
                    .background(Color(ft: 0xF7F8FA))
                }
                .padding(.trailing, safe.trailing)
                .frame(width: width)
                .background(Color.white)
                .offset(x: on ? drag : width + 20)
                .gesture(DragGesture(minimumDistance: 14)
                    .onChanged { g in if drag > 0 || abs(g.translation.width) > abs(g.translation.height) * 1.2 { drag = max(0, g.translation.width) } }
                    .onEnded { g in
                        if drag > 110 || (drag > 0 && g.velocity.width > 500) { finish(nil) } else { withAnimation(.ftSnappy) { drag = 0 } }
                    })
                .accessibilityElement(children: .contain).accessibilityLabel("캘린더 메뉴")
            }
            .ignoresSafeArea()
        }
        .onAppear { withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.36)) { on = true } }
    }

    /// 닫고 나서 할 일
    private func finish(_ then: (() -> Void)?) {
        guard on else { return }
        withAnimation(.timingCurve(0.3, 0, 0.4, 1, duration: 0.24)) { on = false }
        Task { try? await Task.sleep(for: .milliseconds(230)); close(then) }
    }
    private func go(_ mode: CalStore.Mode) { FTHaptic.select(); withAnimation(.easeOut(duration: 0.2)) { store.set(mode) }; finish(nil) }

    private var top: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) { OfIcon("chat", 22); Text("사내 캘린더").ft(18, .bold, .ftInk, ls: -0.5) }
            Spacer(minLength: 8)
            icon("search", "일정 검색", 23, .ftInk) { finish(search) }
            icon("setting", "캘린더 설정", 23, .ftInk) { finish(settings) }
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(height: 66)
    }
    private func icon(_ name: String, _ label: String, _ size: CGFloat, _ color: Color, action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: { OfIcon(name, size, color).frame(width: 40, height: 40).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel(label)
    }

    private var views: some View {
        HStack(spacing: 0) {
            ForEach([CalStore.Mode.month, .day, .week, .list]) { view($0) }
            Color(ft: 0xEEF0F2).frame(width: 1, height: 38)
            view(.todo)
        }
        .padding(.horizontal, 4).padding(.vertical, 21)
        .overlay(alignment: .top) { Color(ft: 0xEEF0F2).frame(height: 1) }
        .overlay(alignment: .bottom) { Color(ft: 0xEEF0F2).frame(height: 1) }
    }
    private func view(_ mode: CalStore.Mode) -> some View {
        let sel = store.mode == mode
        return Button { go(mode) } label: {
            VStack(spacing: 8) {
                OfIcon(mode.icon, 21, sel ? .ftInk : .ftInk2)
                Text(mode.label).ft(11, sel ? .bold : .medium, sel ? .ftInk : .ftHint, ls: -0.3)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.92)).accessibilityAddTraits(sel ? .isSelected : [])
    }

    private func section<Rows: View>(_ title: String, _ icon: String, _ label: String, action: @escaping () -> Void, @ViewBuilder rows: () -> Rows) -> some View {
        let shut = closed.contains(title)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { withAnimation(.ftOut(0.3)) { if shut { closed.remove(title) } else { closed.insert(title) } } } label: {
                    HStack(spacing: 3) {
                        Text(title).ft(12.5, .medium, .ftHint, ls: -0.3)
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.ftHint).rotationEffect(.degrees(shut ? 180 : 0))
                    }
                    .frame(height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(shut ? "펼치기" : "접기")
                Spacer(minLength: 8)
                self.icon(icon, label, 20, .ftHint, action: action)
            }
            .padding(.leading, 16).padding(.trailing, 12).frame(height: 28)
            if !shut { VStack(spacing: 0) { rows() }.padding(.top, 4).transition(.opacity.combined(with: .offset(y: -8))) }
        }
        .padding(.top, 15).padding(.bottom, 11)
        .clipped()
        .overlay(alignment: .bottom) { Color(ft: 0xEEF0F2).frame(height: 1) }
    }
    private func check(_ key: WritableKeyPath<CalFilters, Bool>, _ title: String, _ kind: CalKind) -> some View {
        let v = store.filters[keyPath: key], color = Color(ft: kind.hex)
        return Button { FTHaptic.select(); withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { store.filters[keyPath: key].toggle() } } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color).opacity(v ? 1 : 0)
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(color, lineWidth: 2)
                    OfIcon("check", 15, .white).scaleEffect(v ? 1 : 0.4).opacity(v ? 1 : 0)
                }
                .frame(width: 22, height: 22)
                Text(title).ft(15, .medium, .ftInk2, ls: -0.3)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).frame(height: 40)
        }
        .buttonStyle(FTRowPress()).accessibilityAddTraits(v ? .isSelected : [])
    }
    private func foot(_ title: String, action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: { Text(title).ft(14, .medium, .ftInk2, ls: -0.3).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.95))
    }
}
