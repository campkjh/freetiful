import AppKit
import ServiceManagement
import SwiftUI

final class SettingsWindow: NSObject {
    private let window: NSWindow

    init(desk: Desk) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 600), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        let host = NSHostingController(rootView: SettingsView(desk: desk))
        host.sizingOptions = [.preferredContentSize]
        window.contentViewController = host
        window.title = "설정"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.backgroundColor = NSColor(srgbRed: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF6 / 255, alpha: 1)
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
    }
    func show() { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil) }
}

/// 설정 — 자동 시작 · 알림 · 새 버전 · 계정. 설명은 제목 옆 ⓘ 에(화면에 긴 글을 늘어놓지 않는다)
struct SettingsView: View {
    unowned let desk: Desk
    @ObservedObject private var up = Updater.shared
    @State private var login = LoginItem.isOn
    @State private var loginWaiting = LoginItem.waiting
    @State private var notify = Prefs.notify
    @State private var sound = Prefs.notifySound
    @State private var bodyOn = Prefs.notifyBody
    @State private var auto = Prefs.autoCheck
    @State private var system = Notifier.shared.state
    @State private var name = ""
    @State private var problem: String?
    @State private var leaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("일반", "창을 닫아도 꺼지지 않고 메뉴 막대에 남아 알림을 받아요. 완전히 끄려면 ⌘Q 를 눌러 주세요.") {
                toggle("컴퓨터를 켤 때 자동 시작", $login)
                if loginWaiting { notice("맥 설정에서 허용해 주세요") { SMAppService.openSystemSettingsLoginItems() } }
            }
            group("알림", "보고 있는 톡방의 글은 알림을 띄우지 않아요. 방마다 끄려면 톡방 목록에서 오른쪽 클릭 › 채팅방 알림 끄기를 눌러 주세요.") {
                toggle("새 글 알림", $notify)
                line
                toggle("소리", $sound).disabled(!notify)
                line
                toggle("알림에 글 내용 보이기", $bodyOn).disabled(!notify)
                if notify, system == .off { line; notice("맥 설정에서 알림이 꺼져 있어요") { Notifier.shared.openSystemSettings() } }
            }
            group("새 버전", "켤 때와 6시간마다 새 버전이 있는지 확인해요. 받은 파일이 온전한지 확인한 뒤에만 바꿔요.") {
                toggle("저절로 확인하기", $auto)
                line
                version
            }
            group("계정", "로그아웃하면 이 컴퓨터에 쓰다 만 글도 지워요.") {
                HStack {
                    Text(name.isEmpty ? "로그인하지 않았어요" : name).font(.system(size: 14, weight: .medium)).foregroundStyle(Tone.t1).lineLimit(1)
                    Spacer()
                    if !name.isEmpty { Button("로그아웃") { leaving = true }.buttonStyle(SmallButton()) }
                }.frame(height: 48)
            }
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 24)
        .frame(width: 460)
        .background(Tone.fill)
        .onAppear(perform: read)
        .onReceive(NotificationCenter.default.publisher(for: .deskChanged)) { _ in read() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in read() }
        .onChange(of: login) { _, on in
            guard on != LoginItem.isOn else { return }
            problem = LoginItem.set(on)
            login = LoginItem.isOn || LoginItem.waiting
            loginWaiting = LoginItem.waiting
        }
        .onChange(of: notify) { _, on in Prefs.notify = on; if on { Notifier.shared.ask() } }
        .onChange(of: sound) { _, on in Prefs.notifySound = on }
        .onChange(of: bodyOn) { _, on in Prefs.notifyBody = on }
        .onChange(of: auto) { _, on in Prefs.autoCheck = on }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("확인") {} }
        .alert("로그아웃할까요?", isPresented: $leaving) {
            Button("로그아웃", role: .destructive) { desk.signOut() }
            Button("취소", role: .cancel) {}
        } message: { Text("다시 로그인할 때까지 새 글 알림이 오지 않아요.") }
    }

    private func read() {
        login = LoginItem.isOn || LoginItem.waiting
        loginWaiting = LoginItem.waiting
        notify = Prefs.notify
        system = Notifier.shared.state
        name = desk.userName
    }

    @ViewBuilder private var version: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("버전 \(App.version)").font(.system(size: 14, weight: .medium)).foregroundStyle(Tone.t1)
                if let s = state { Text(s).font(.system(size: 12.5)).foregroundStyle(Tone.t3).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            switch up.phase {
            case .available: Button("업데이트") { up.install() }.buttonStyle(SmallButton(main: true))
            case .checking, .installing: ProgressView().controlSize(.small)
            case .loading(let f): ProgressView(value: f).frame(width: 90)
            default: Button("확인") { up.check(quiet: false) }.buttonStyle(SmallButton())
            }
        }.frame(minHeight: 52).padding(.vertical, 4)
    }
    private var state: String? {
        switch up.phase {
        case .idle: return nil
        case .checking: return "확인하는 중이에요"
        case .latest: return "최신 버전이에요"
        case .available: return "새 버전이 나왔어요 · \(up.release?.version ?? "")" + ((up.release?.notes).map { $0.isEmpty ? "" : " · \($0)" } ?? "")
        case .loading(let f): return "받는 중 \(Int(f * 100))%"
        case .installing: return "바꾸는 중이에요 — 곧 다시 켜져요"
        case .failed(let s): return s
        }
    }

    private func group<C: View>(_ title: String, _ help: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tone.t2)
                InfoTip(text: help)
            }.padding(.leading, 4)
            VStack(spacing: 0, content: rows).padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        }
    }
    private var line: some View { Rectangle().fill(Tone.fill).frame(height: 1) }
    private func toggle(_ t: String, _ b: Binding<Bool>) -> some View {
        Toggle(isOn: b) { Text(t).font(.system(size: 14, weight: .medium)).foregroundStyle(Tone.t1).frame(maxWidth: .infinity, alignment: .leading) }
            .toggleStyle(.switch).tint(Tone.blue).frame(height: 48)
    }
    private func notice(_ t: String, _ go: @escaping () -> Void) -> some View {
        HStack { Text(t).font(.system(size: 13)).foregroundStyle(Tone.t3); Spacer(); Button("설정 열기", action: go).buttonStyle(SmallButton()) }.frame(height: 48)
    }
}

/// 제목 옆 ⓘ — 마우스를 올리면 설명
private struct InfoTip: View {
    let text: String
    @State private var on = false
    var body: some View {
        Image(systemName: "info.circle").font(.system(size: 12, weight: .medium)).foregroundStyle(Tone.t3)
            .frame(width: 18, height: 18).contentShape(Rectangle())
            .onHover { on = $0 }
            .popover(isPresented: $on, arrowEdge: .bottom) {
                Text(text).font(.system(size: 13)).lineSpacing(3).foregroundStyle(Tone.t1).fixedSize(horizontal: false, vertical: true).frame(width: 250, alignment: .leading).padding(14)
            }
            .accessibilityLabel(text)
    }
}
