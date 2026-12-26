import SwiftUI
import UIKit

@MainActor
enum MacSession {
    static func signOut() {
        Task {
            guard await FTDialog.ask("로그아웃할까요?", "다시 로그인할 때까지 새 글 알림이 오지 않아요.", ok: "로그아웃", cancel: "취소") else { return }
            await FTSession.shared.signOut()
        }
    }
}

/// 설정 — 자동 시작 · 알림 · 새 버전 · 계정. 설명은 제목 옆 ⓘ 에
struct MacSettings: View {
    @State private var login = 0
    @State private var notify = MacPrefs.notify
    @State private var sound = MacPrefs.sound
    @State private var preview = MacPrefs.preview
    @State private var auto = MacPrefs.autoCheck
    @State private var denied = false
    private var update: MacUpdater { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                group("일반", "창을 닫아도 꺼지지 않고 메뉴 막대에 남아 알림을 받아요. 완전히 끄려면 ⌘Q 를 눌러 주세요.") {
                    row("컴퓨터를 켤 때 자동 시작", Binding { login > 0 } set: { on in
                        if let e = MacDesk.shared.kit?.setLoginItem(on) { FTToast.show(e, error: true) }
                        read()
                    })
                    if login == 2 { notice("맥 설정에서 허용해 주세요") { MacDesk.shared.kit?.openLoginSettings() } }
                }
                group("알림", "보고 있는 톡방의 글은 알리지 않아요. 방마다 끄려면 톡방 목록에서 오른쪽 클릭해 주세요.") {
                    row("새 글 알림", Binding { notify } set: { notify = $0; MacPrefs.notify = $0; if $0 { MacNotifier.shared.ask(again: true) } })
                    line
                    row("소리", Binding { sound } set: { sound = $0; MacPrefs.sound = $0 }).disabled(!notify).opacity(notify ? 1 : 0.45)
                    line
                    row("알림에 글 내용 보이기", Binding { preview } set: { preview = $0; MacPrefs.preview = $0 }).disabled(!notify).opacity(notify ? 1 : 0.45)
                    if notify, denied { line; notice("맥 설정에서 알림이 꺼져 있어요") { MacNotifier.shared.openSystemSettings() } }
                }
                group("새 버전", "켤 때와 6시간마다 새 버전이 있는지 확인해요. 받은 파일이 온전한지 확인한 뒤에만 바꿔요.") {
                    row("저절로 확인하기", Binding { auto } set: { auto = $0; MacPrefs.autoCheck = $0 })
                    line
                    version
                }
                group("계정", "로그아웃하면 이 컴퓨터에 남은 내 글과 사진도 지워요.") {
                    HStack {
                        Text(FTSession.shared.user?.name ?? "로그인하지 않았어요").ft(14, .medium, .ftInk).lineLimit(1)
                        Spacer()
                        if FTSession.shared.isLoggedIn { FTPill(title: "로그아웃", fg: .ftInk2, bg: .ftFill) { MacSession.signOut() } }
                    }
                    .frame(height: 50)
                }
            }
            .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 26)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(ft: 0xF2F4F6).ignoresSafeArea())
        .onAppear(perform: read)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in read() }
        .onChange(of: MacFocus.shared.front) { read() }
        .tint(.ftBlue)
    }
    private func read() { login = MacDesk.shared.kit?.loginItem() ?? 0; notify = MacPrefs.notify; denied = MacNotifier.shared.state == .off }

    private var version: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("버전 \(MacUpdater.version)").ft(14, .medium, .ftInk)
                if let s = state { Text(s).ft(12.5, .regular, .ftHint, lh: 1.4).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            switch update.phase {
            case .available: FTPill(title: "업데이트", fg: .white, bg: .ftBlue) { update.install() }
            case .checking, .installing: ProgressView().controlSize(.small)
            case .loading(let f): ProgressView(value: f).frame(width: 90)
            default: FTPill(title: "확인") { update.check(quiet: false) }
            }
        }
        .frame(minHeight: 54).padding(.vertical, 4)
    }
    private var state: String? {
        switch update.phase {
        case .idle: nil
        case .checking: "확인하는 중이에요"
        case .latest: "최신 버전이에요"
        case .available: "새 버전이 나왔어요 · \(update.release?.version ?? "")" + (update.release.map { $0.notes.isEmpty ? "" : " · \($0.notes)" } ?? "")
        case .loading(let f): "받는 중 \(Int(f * 100))%"
        case .installing: "바꾸는 중이에요. 곧 다시 켜져요"
        case .failed(let s): s
        }
    }

    private func group<C: View>(_ title: String, _ help: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) { Text(title).ft(13, .semibold, .ftInk3); MacTip(text: help) }.padding(.leading, 4)
            VStack(spacing: 0, content: rows).padding(.horizontal, 16).background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    private var line: some View { Rectangle().fill(Color.ftFill).frame(height: 1) }
    private func row(_ t: String, _ b: Binding<Bool>) -> some View {
        Toggle(isOn: b) { Text(t).ft(14, .medium, .ftInk).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.switch).frame(height: 50)
    }
    private func notice(_ t: String, _ go: @escaping () -> Void) -> some View {
        HStack { Text(t).ft(13, .regular, .ftHint); Spacer(); FTPill(title: "설정 열기", action: go) }.frame(height: 50)
    }
}

/// 제목 옆 ⓘ — 마우스를 올리거나 누르면 설명
private struct MacTip: View {
    let text: String
    @State private var on = false
    var body: some View {
        Button { on = true } label: { Image(systemName: "info.circle").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.ftHint).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(text).accessibilityLabel(text)
            .popover(isPresented: $on) { Text(text).ft(13, .regular, .ftInk2, lh: 1.5).frame(width: 250, alignment: .leading).padding(16).presentationCompactAdaptation(.popover) }
    }
}
