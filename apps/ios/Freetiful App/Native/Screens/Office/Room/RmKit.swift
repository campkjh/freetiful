import SwiftUI

// 사내 톡방 서랍 · 정리 판 · 시트가 같이 쓰는 조각

/// 로그인 이름 알약
struct RmLogin: View {
    let text: String
    var bg: Color = .ftFill
    var body: some View {
        Text(text).ft(11.5, .semibold, .ftInk3, ls: 0).lineLimit(1).padding(.horizontal, 9).frame(height: 24)
            .background(bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// 서랍 줄 — 아이콘 · 이름 · 뒤
struct RmLine<Tail: View>: View {
    var icon: String?
    var tint: Color = .ftInk3
    let title: String
    var note: String?
    var danger = false
    let action: () -> Void
    @ViewBuilder var tail: () -> Tail
    init(_ icon: String? = nil, _ tint: Color = .ftInk3, _ title: String, note: String? = nil, danger: Bool = false, action: @escaping () -> Void, @ViewBuilder tail: @escaping () -> Tail) {
        self.icon = icon; self.tint = tint; self.title = title; self.note = note; self.danger = danger; self.action = action; self.tail = tail
    }
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 8) {
                if let icon { OfIcon(icon, 20, tint) }
                HStack(spacing: 4) {
                    Text(title).ft(15, .medium, danger ? Color(ft: 0xE8461E) : .ftInk, ls: -0.2).lineLimit(1)
                    if let note { Text(note).ft(11, .semibold, .ftHint, ls: 0) }
                }
                Spacer(minLength: 0)
                tail()
            }
            .padding(.horizontal, 14).frame(height: 46)
        }
        .buttonStyle(FTRowPress())
    }
}
extension RmLine where Tail == EmptyView {
    init(_ icon: String? = nil, _ tint: Color = .ftInk3, _ title: String, note: String? = nil, danger: Bool = false, action: @escaping () -> Void) {
        self.init(icon, tint, title, note: note, danger: danger, action: action) { EmptyView() }
    }
}

/// 가로로 미는 줄이 접은 듀오의 기둥(시계) 밑으로 나가지 않게 — 위아래 그림자는 그대로 보인다
private struct RmSideClip: Shape { func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -30)) } }

/// 회색 화면의 머리줄 — 글이 밑으로 지나갈 때 흰 띠가 아니라 화면과 같은 회색으로 흐려진다
private struct RmGrayBar: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ c: Probe, context: Context) {}
    final class Probe: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            var screen: UIViewController = self
            while let up = screen.parent, !(up is UINavigationController) { screen = up }
            guard screen.parent is UINavigationController else { return }
            let look = UINavigationBarAppearance()
            look.configureWithDefaultBackground()
            look.shadowColor = .clear
            look.backgroundColor = .ftFill.withAlphaComponent(0.9)
            look.titleTextAttributes = [.font: UIFont.ft(19, .bold), .foregroundColor: UIColor.ftInk]
            screen.navigationItem.standardAppearance = look
            screen.navigationItem.compactAppearance = look
        }
    }
}
extension View {
    func rmSideClip() -> some View { scrollClipDisabled().clipShape(RmSideClip()) }
    /// 회색 바탕 화면
    func rmGray() -> some View { background { ZStack { Color.ftFill; RmGrayBar() }.ignoresSafeArea() } }
}

struct RmRule: View {
    var inset: CGFloat = 14
    var body: some View { Color.ftLine.frame(height: 0.5).padding(.horizontal, inset) }
}

/// 카톡식 파일 표지(색 칸 + 짧은 글자 PDF · XLS …)
struct RmBadge: View {
    let name: String
    var mime = ""
    var size: CGFloat = 42
    var radius: CGFloat?
    var body: some View {
        let b = OtFileKind.badge(name, mime), r = radius ?? (size * 0.28).rounded()
        Text(b.text).font(.ft(max(8, (size * (b.text.count > 3 ? 0.22 : 0.26)).rounded()), .bold)).foregroundStyle(.white)
            .padding(.bottom, (size * 0.16).rounded())
            .frame(width: size, height: size, alignment: .bottom)
            .background(b.color)
            // 접힌 모서리
            .overlay(alignment: .topTrailing) { UnevenRoundedRectangle(bottomLeadingRadius: size * 0.1, style: .continuous).fill(.white.opacity(0.32)).frame(width: size * 0.3, height: size * 0.3) }
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 동영상 칸 그림 — 첫 장면 · 재생 표시 · 길이
struct RmVideoThumb: View {
    let m: OtMessage
    var small = false
    @State private var frame: UIImage?
    var body: some View {
        Color(ft: 0x191F28)
            .overlay { if let shown = frame ?? m.attachment.flatMap({ OtPoster.cached($0.path) }) { Image(uiImage: shown).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) } }
            .clipped()
            .overlay {
                Image(systemName: "play.fill").font(.system(size: small ? 11 : 15, weight: .semibold)).foregroundStyle(.white).offset(x: small ? 0.5 : 1)
                    .frame(width: small ? 24 : 34, height: small ? 24 : 34).background(.black.opacity(0.42), in: Circle())
            }
            .overlay(alignment: .bottomTrailing) {
                if let dur = m.attachment.flatMap(OtPoster.duration), !small { Text(OtFormat.duration(dur)).ft(11, .semibold, .white, ls: 0).padding(.horizontal, 5).frame(height: 17).background(.black.opacity(0.5), in: Capsule()).padding(5) }
            }
            .task(id: m.id) {
                guard let a = m.attachment, OtPoster.cached(a.path) == nil, let got = await OtPoster.load(m, a) else { return }
                withAnimation(.easeOut(duration: 0.2)) { frame = got }
            }
    }
}
