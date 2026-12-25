import SwiftUI

final class RailModel: ObservableObject {
    @Published var section: Section = .talk
    @Published var visible: [Section] = [.talk, .calendar]
    @Published var unread = 0
    @Published var signedIn = false
    /// 새 버전이 나와 있으면 그 번호
    @Published var update: String?
}

/// 왼쪽 얇은 세로 메뉴 — 톡방 · 캘린더 · 워크스페이스 · 어드민 · (새 버전) · 맨 아래 설정
struct RailView: View {
    @ObservedObject var m: RailModel
    let pick: (Section) -> Void
    let update: () -> Void
    let settings: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(m.visible.enumerated()), id: \.element) { i, s in
                RailButton(title: s.title, symbol: s.symbol, on: m.section == s, badge: s == .talk ? m.unread : 0) { pick(s) }
                    .help("\(s.title)  ⌘\(i + 1)")
            }
            Spacer(minLength: 0)
            if let v = m.update {
                RailButton(title: "업데이트", symbol: "arrow.down.circle.fill", on: false, tint: Tone.blue, action: update)
                    .help("새 버전이 나왔어요 · \(v)")
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            RailButton(title: "설정", symbol: "gearshape.fill", on: false, action: settings).help("설정  ⌘,")
        }
        .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 10)
        .animation(.easeOut(duration: 0.2), value: m.update)
        .animation(.easeOut(duration: 0.2), value: m.visible)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(m.signedIn ? 1 : 0)
    }
}

private struct RailButton: View {
    let title: String
    let symbol: String
    let on: Bool
    var badge = 0
    var tint: Color?
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(height: 21)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(badge > 300 ? "300+" : "\(badge)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                                .padding(.horizontal, 4.5).frame(minWidth: 16, minHeight: 16)
                                .background(Capsule().fill(Tone.red)).fixedSize().offset(x: 11, y: -6)
                        }
                    }
                Text(title).font(.system(size: 10.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(tint ?? (on ? Tone.t1 : Color(hex: 0x6B7684)))
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0x001D3A).opacity(on ? 0.09 : over ? 0.045 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.14), value: over)
        .animation(.easeOut(duration: 0.14), value: on)
        .accessibilityLabel(badge > 0 ? "\(title), 안 읽은 글 \(badge)개" : title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 켜자마자 잠깐 — 화면이 뜰 때까지
struct SplashView: View {
    @State private var late = false
    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
            ProgressView().controlSize(.small).opacity(late ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
        .task { try? await Task.sleep(nanoseconds: 700_000_000); withAnimation { late = true } }
    }
}
