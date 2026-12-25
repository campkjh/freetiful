import SwiftUI

// 매칭 · 새요청 화면이 같이 쓰는 조각 — 제목 메뉴 머리줄 · 상태 배지 · 조건 칩 · 한 줄 정보 · 들어올 때 움직임

/// 앱이 앞에 떠 있는가 — UIKit 위에 올린 화면엔 scenePhase 가 늘 background 로 들어와 따로 본다
@MainActor
@Observable
final class MatchActive {
    static let shared = MatchActive()
    private(set) var on = true
    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { MatchActive.shared.on = true } }
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { MatchActive.shared.on = false } }
    }
}

/// 화면이 보이는 동안: 들어올 때 · 앱으로 돌아올 때 한 번, 그 뒤 30초마다 조용히 새로 받는다
private struct MatchRefresh: ViewModifier {
    let load: (Bool) async -> Void
    @Environment(\.ftScreen) private var screen
    func body(content: Content) -> some View {
        content.task(id: "\(screen?.isVisible ?? true)|\(MatchActive.shared.on)") {
            guard screen?.isVisible ?? true, MatchActive.shared.on else { return }
            await load(false)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { await load(true) }
            }
        }
    }
}

/// 제목 '매칭 ⌄' — 누르면 시스템 메뉴로 종류를 고른다(웹 TitleFilterMenu)
struct MatchTitleMenu<ID: Hashable>: View {
    struct Item: Identifiable {
        let id: ID
        /// 메뉴 줄 이름
        let label: String
        /// 골랐을 때 제목
        let title: String
        let icon: String
        let count: Int
    }
    let items: [Item]
    @Binding var selection: ID
    var size: CGFloat = 20

    var body: some View {
        let current = items.first { $0.id == selection }
        Menu {
            Picker("", selection: $selection.animation(.ftSnappy)) {
                ForEach(items) { item in
                    Label { Text(item.count > 0 ? "\(item.label)  \(item.count)" : item.label) } icon: {
                        if let image = FTGlyph.image(item.icon, 24) { Image(uiImage: image) }
                    }
                    .tag(item.id)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(current?.title ?? "").ft(size, .bold, .ftInk, ls: size * -0.02).lineLimit(1).contentTransition(.opacity)
                Image(systemName: "chevron.down").font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(Color.ftHint).padding(.top, 2)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityLabel("\(current?.title ?? "") · 종류 고르기")
        .accessibilityAddTraits(.isHeader)
    }
}

/// 탭 뿌리 머리줄 — 흰 바탕 · 왼쪽 제목 · 오른쪽 단추. 조금이라도 밀면 아래로 흰 그늘이 깔린다
struct MatchHead<Title: View, Trailing: View>: View {
    let scrolled: Bool
    @ViewBuilder let title: () -> Title
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            title()
            Spacer(minLength: 8)
            trailing()
        }
        .frame(height: 56)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .padding(.horizontal, FT.gutter)
        .background(Color.white.ignoresSafeArea(edges: [.top, .horizontal]))
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.white, .white.opacity(0.7), .white.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 24).offset(y: 24)
                .opacity(scrolled ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: scrolled)
                .allowsHitTesting(false)
        }
    }
}

/// 머리줄 오른쪽 아이콘 단추(홈 돋보기와 같은 크기)
struct MatchHeadButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: { FTIcon(icon, 26).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.9))
            .padding(.trailing, -8)
            .accessibilityLabel(label)
    }
}

/// 상태 배지(높이 24 · 모서리 6 · 13.5/600)
struct MatchBadge: View {
    let text: String
    var fg: Color = .ftSub
    var bg: Color = .ftFill
    var body: some View {
        Text(text).ft(13.5, .semibold, fg, ls: -0.2).lineLimit(1).fixedSize()
            .padding(.horizontal, 7).frame(height: 24)
            .background(bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// 고른 조건 칩 줄(회색 · 모서리 6 · 13)
struct MatchTags: View {
    let tags: [String]
    var body: some View {
        FTFlow(gap: 8, lineGap: 6) {
            ForEach(tags, id: \.self) { tag in
                Text(tag).ft(13, .semibold, .ftSub, ls: 0).padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }
}

/// 아이콘 + 한 줄(일시 · 장소)
struct MatchLine: View {
    let icon: String
    let text: String
    var size: CGFloat = 16.5
    var body: some View {
        HStack(spacing: 6) {
            FTIcon(icon, 18, .ftMute)
            Text(text).ft(size, .regular, .ftInk, lh: 1.5, ls: -0.3).lineLimit(1)
        }
    }
}

/// 처음 들어올 때 한 번 — 제목은 아래에서 위로, 목록 칸은 오른쪽에서 왼쪽으로 차례차례(웹 qdSlideIn). 스크롤로 새로 보이는 칸엔 걸지 않는다
private struct MatchEnter: ViewModifier {
    let delay: Double
    let x: CGFloat
    let y: CGFloat
    let on: Bool
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    init(delay: Double, x: CGFloat, y: CGFloat, on: Bool) {
        self.delay = delay; self.x = x; self.y = y; self.on = on
        _shown = State(initialValue: !on)
    }
    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(x: shown || still ? 0 : x, y: shown || still ? 0 : y)
            .onAppear {
                guard !shown else { return }
                withAnimation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.46).delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// 조용한 새로고침(들어올 때 · 돌아올 때 · 30초마다)
    func matchRefresh(_ load: @escaping (Bool) async -> Void) -> some View { modifier(MatchRefresh(load: load)) }
    func matchEnter(_ delay: Double = 0, x: CGFloat = 22, y: CGFloat = 0, on: Bool) -> some View { modifier(MatchEnter(delay: delay, x: x, y: y, on: on)) }
}

/// 행사 일시 표기 — 서버가 준 날짜 · 시각 글자 그대로(기기 시간대로 옮기지 않는다)
enum MatchDate {
    /// '26년 12월 13일 (일)' — 못 읽으면 nil
    static func day(_ value: String?) -> String? {
        guard let value, let date = FTDate.parse(value) else { return nil }
        return FTDate.text(date, "yy년 M월 d일 (E)")
    }
    /// '1970-01-01T13:00:00Z' · '13:00' → '13:00'
    static func clock(_ value: String?) -> String? {
        guard let value, let hit = value.firstMatch(of: /(\d{2}:\d{2})/) else { return nil }
        return String(hit.1)
    }
}
