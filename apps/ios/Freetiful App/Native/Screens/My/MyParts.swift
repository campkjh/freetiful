import SwiftUI

// 마이 · 계정 하위 화면이 같이 쓰는 모양 — 웹 my/_components/detail-ui.tsx(퀵매칭 어법).
// 큰 제목은 아래에서 위로, 본문 칸은 오른쪽에서 차례로 들어온다. 밀어 올리면 제목이 머리줄로 올라간다.

extension Animation {
    /// 웹 cubic-bezier(.22, .61, .36, 1)
    static func mySoft(_ duration: Double) -> Animation { .timingCurve(0.22, 0.61, 0.36, 1, duration: duration) }
}

private struct MyEnter: ViewModifier {
    let x: CGFloat
    let y: CGFloat
    let delay: Double
    let duration: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let on = shown || still
        content
            .opacity(on ? 1 : 0)
            .offset(x: on ? 0 : x, y: on ? 0 : y)
            .onAppear {
                guard !shown else { return }
                withAnimation(.mySoft(duration).delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// 큰 제목 — 아래에서 위로
    func myTitleIn() -> some View { modifier(MyEnter(x: 0, y: 16, delay: 0, duration: 0.5)) }
    /// 제목 아래 회색 한 줄 — 조금 늦게
    func mySubIn() -> some View { modifier(MyEnter(x: 0, y: 16, delay: 0.18, duration: 0.5)) }
    /// i 번째 칸 — 오른쪽에서 차례로(10칸부터는 같이)
    func mySlide(_ i: Int = 0, from: Double = 0.3, step: Double = 0.07) -> some View {
        modifier(MyEnter(x: 22, y: 0, delay: from + Double(min(i, 9)) * step, duration: 0.46))
    }
    /// 1.5 테두리 · 모서리 16 카드(웹 .qd-card)
    func myCard(_ radius: CGFloat = 16, fill: Color = .white, line: Color = .ftLine) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(line, lineWidth: 1.5))
    }
    /// 당겨서 새로고침 — 할 일이 있을 때만
    @ViewBuilder func myRefresh(_ action: (() async -> Void)?) -> some View {
        if let action { refreshable { await action() } } else { self }
    }
}

/// 하위 화면 한 장 — 큰 제목 + 회색 한 줄 + 본문
struct MyPage<Head: View, Content: View>: View {
    let title: String
    var items: [FTBarItem] = []
    /// 본문 좌우 여백
    var inset: CGFloat = 24
    var background: Color = .white
    var width: CGFloat = 640
    var refresh: (() async -> Void)?
    var onBack: (() -> Bool)?
    @ViewBuilder var head: () -> Head
    @ViewBuilder var content: () -> Content

    @Environment(\.ftScreen) private var screen

    var body: some View {
        let rail = FTLayout.shared.hasRail
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head()
                        .padding(.horizontal, 24)
                        .padding(.top, rail ? 20 : 4)
                        .padding(.bottom, 22)
                        .id("my-top")
                    content().padding(.horizontal, inset)
                }
                .frame(maxWidth: width, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .myRefresh(refresh)
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("my-top", anchor: .top) } }
        }
        .background(background.ignoresSafeArea())
        .ftBar(title, style: rail ? .hidden : .clear, items: items, onBack: onBack)
    }
}

/// 큰 제목(24) + 회색 한 줄(15)
struct MyHead: View {
    let title: String
    var sub: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).ft(24, .bold, .ftInk, lh: 1.4, ls: -0.4).myTitleIn().accessibilityAddTraits(.isHeader)
            if let sub { Text(sub).ft(15, .regular, .ftHint, lh: 1.5).mySubIn() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension MyPage where Head == MyHead {
    init(_ title: String, _ sub: String? = nil, items: [FTBarItem] = [], inset: CGFloat = 24, background: Color = .white, width: CGFloat = 640,
         refresh: (() async -> Void)? = nil, onBack: (() -> Bool)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, items: items, inset: inset, background: background, width: width, refresh: refresh, onBack: onBack,
                  head: { MyHead(title: title, sub: sub) }, content: content)
    }
}

/// 카드 묶음 위 제목
struct MySectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).ft(15, .semibold, .ftInk2).padding(.horizontal, 4).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
    }
}

/// 카드 한 줄 — 아이콘 칸 44 · 제목 17 · 회색 힌트 13 · 오른쪽 꺾쇠(웹 QdRow)
struct MyLink<Icon: View>: View {
    let title: String
    var hint: String?
    let action: () -> Void
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 14) {
                if Icon.self != EmptyView.self {
                    icon().frame(width: 44, height: 44).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).ft(17, .semibold, .ftInk2).lineLimit(1)
                    if let hint { Text(hint).ft(13, .regular, .ftHint).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(minHeight: 60)
            .myCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
    }
}
extension MyLink where Icon == EmptyView {
    init(_ title: String, hint: String? = nil, action: @escaping () -> Void) { self.init(title: title, hint: hint, action: action) { EmptyView() } }
}

/// 제목 ⌄ — 누르면 거르기 메뉴(시스템 메뉴). 구매 · 결제 내역
struct MyTitleMenu<ID: Hashable>: View {
    struct Option: Identifiable {
        let id: ID
        let label: String
        let title: String
        let icon: String
        var count = 0
    }
    let options: [Option]
    @Binding var selection: ID

    var body: some View {
        let now = options.first { $0.id == selection }
        Menu {
            Picker("", selection: $selection.animation(.ftOut(0.3))) {
                ForEach(options) { o in
                    Label { Text(o.count > 0 ? "\(o.label) \(o.count)" : o.label) } icon: { Image(o.icon) }.tag(o.id)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text(now?.title ?? "").ft(24, .bold, .ftInk, lh: 1.4, ls: -0.4).contentTransition(.opacity)
                Image(systemName: "chevron.down").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ftHint).padding(.top, 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
        .myTitleIn()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("\(now?.title ?? ""), 골라 보기")
    }
}

/// 비었을 때(색 있는 아이콘 64)
struct MyEmpty: View {
    let title: String
    let message: String
    var icon = "co-EmptyDocument"
    var button: String?
    var action: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            FTIcon(icon, 64).padding(.bottom, 12)
            Text(title).ft(17, .bold, .ftInk2)
            Text(message).ft(14, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 6)
            if let button { FTPill(title: button, height: 40, action: action).padding(.top, 18) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 72)
        .mySlide(0, from: 0.12)
    }
}
