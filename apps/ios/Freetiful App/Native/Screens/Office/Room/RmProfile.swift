import SwiftUI
import UIKit

/// 대화상대 프로필 — 아래에서 올라오는 전체 화면, 끌어 내려 닫기 · [1:1 채팅] · [멘션](웹 KakaoProfile · ProfileSheet)
@MainActor
enum OtProfile {
    /// roomId = 열어 본 방 — 멘션은 그 방에, 1:1 은 그 방 자리에
    static func show(_ member: OtMember, roomId: String?) {
        guard let top = FTNav.shared.top, !(top is Host) else { return }
        ftHide()
        weak var shown: UIViewController?
        let host = Host(rootView: AnyView(RmProfileView(member: member, roomId: roomId) { then in
            guard let shown, !shown.isBeingDismissed else { return }
            shown.dismiss(animated: false, completion: then)
        }
        .tint(.ftBlue).environment(\.colorScheme, .light)))
        host.modalPresentationStyle = .overFullScreen
        host.modalPresentationCapturesStatusBarAppearance = true
        host.view.backgroundColor = .clear
        shown = host
        top.present(host, animated: false)
    }
    private static func ftHide() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    private final class Host: UIHostingController<AnyView> {
        override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    }
}

private struct RmProfileView: View {
    let member: OtMember
    let roomId: String?
    let dismiss: (@escaping () -> Void) -> Void
    @State private var up = false
    @State private var pull: CGFloat = 0
    @State private var opening = false
    /// 내려가기 시작했다 — 늦게 온 1:1 방은 열지 않는다
    @State private var closing = false
    private var store: OtStore { .shared }
    private var name: String { member.name.ofNil ?? member.login.ofNil ?? "알 수 없음" }
    private var other: Bool { member.id != store.me.id }
    private var canMention: Bool { other && roomId.flatMap(store.room).map { !$0.isDm && !$0.isMemo } == true }

    var body: some View {
        GeometryReader { box in
            let tall = box.size.height + box.safeAreaInsets.top + box.safeAreaInsets.bottom
            ZStack(alignment: .topLeading) {
                Color(ft: 0x788490)
                VStack(alignment: .leading, spacing: 0) {
                    OtFace(member, 64)
                    Text(name).ft(26, .bold, .white, lh: 1.2, ls: -0.5).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 12)
                    if !member.login.isEmpty { Text(member.login).ft(15, .regular, .white.opacity(0.78), ls: -0.2).lineLimit(1).padding(.top, 4) }
                    actions.padding(.top, 19)
                }
                .padding(.horizontal, 16).frame(maxWidth: 640, alignment: .leading)
                .padding(.top, tall * 0.46).padding(.leading, box.safeAreaInsets.leading).padding(.trailing, box.safeAreaInsets.trailing)
                Button { FTHaptic.tap(); close() } label: {
                    OfIcon("close", 20, .white).frame(width: 44, height: 44).contentShape(Circle()).ftGlass(Circle(), interactive: true)
                }
                .buttonStyle(.plain).accessibilityLabel("닫기").environment(\.colorScheme, .dark)
                .padding(.leading, box.safeAreaInsets.leading + 12).padding(.top, max(box.safeAreaInsets.top, 12) + 4)
            }
            .frame(width: box.size.width + box.safeAreaInsets.leading + box.safeAreaInsets.trailing, height: tall)
            .clipShape(RoundedRectangle(cornerRadius: pull > 0 ? 32 : 0, style: .continuous))
            .contentShape(Rectangle())
            .offset(y: up ? pull : tall)
            .gesture(DragGesture(minimumDistance: 10).onChanged { v in if !closing { pull = max(0, v.translation.height) } }.onEnded { v in
                guard !closing else { return }
                if pull > 120 || v.predictedEndTranslation.height > 420 { close() } else { withAnimation(.ftSnappy) { pull = 0 } }
            })
            .ignoresSafeArea()
        }
        .onAppear { withAnimation(.timingCurve(0.22, 0.8, 0.26, 1, duration: 0.28)) { up = true } }
        .accessibilityAction(.escape) { close() }
    }

    @ViewBuilder private var actions: some View {
        let dm = other && store.dm
        if dm || canMention {
            HStack(spacing: 0) {
                if dm { action("1:1 채팅", "chat", busy: opening, openDm) }
                if dm, canMention { Color.white.opacity(0.4).frame(width: 1, height: 26) }
                if canMention, let roomId { action("멘션", "userPlus") { close { OtStore.shared.open(roomId, .mention(member)) } } }
            }
            .frame(height: 46)
            .background(.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.4), lineWidth: 1))
        }
    }
    private func action(_ title: String, _ icon: String, busy: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: {
            HStack(spacing: 7) {
                if busy { ProgressView().controlSize(.small).tint(.white).frame(width: 19, height: 19) } else { OfIcon(icon, 19, .white) }
                Text(title).ft(15, .medium, .white, ls: -0.2)
            }
            .frame(maxWidth: .infinity).frame(height: 46).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.96)).disabled(busy)
    }
    private func openDm() {
        opening = true
        Task {
            let id = await store.openDm(memberId: member.id)
            opening = false
            if let id, !closing { close { OtStore.shared.open(id) } }
        }
    }
    private func close(_ then: @escaping () -> Void = {}) {
        guard !closing else { return }
        closing = true
        withAnimation(.easeIn(duration: 0.2)) { up = false } completion: { dismiss(then) }
    }
}
