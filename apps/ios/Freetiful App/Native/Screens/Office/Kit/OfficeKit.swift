import SwiftUI
import WebKit
import UIKit

/// 사내 서버 호출 — 길은 POST /office-chat 하나, 무엇을 할지는 action 으로 가른다(웹 officeCall 과 같은 약속)
enum OfficeAPI {
    /// 실패 — 서버가 준 code · error 를 그대로 쥔다
    struct Fail: Error {
        let code: String
        /// 서버가 준 안내(없으면 nil — 화면마다 다른 기본 글을 쓴다)
        let error: String?
        let status: Int
        let body: J
        var offline: Bool { status == 0 }
        func say(_ fallback: String) -> String { error ?? fallback }
    }

    static func call(_ action: String, _ body: [String: Any] = [:], timeout: TimeInterval = 20) async -> Result<J, Fail> {
        var sent = body
        sent["action"] = action
        do {
            let j = try await FTAPI.post("/office-chat", sent, timeout: timeout)
            if j.ok.b == false { return .failure(Fail(code: j.code.str, error: j.error.text, status: 200, body: j)) }
            return .success(j)
        } catch let f as FTAPI.Failure {
            return .failure(Fail(code: f.isOffline ? "OFFLINE" : f.body.code.str, error: f.isOffline ? f.message : f.body.error.text ?? f.body.message.text, status: f.status, body: f.body))
        } catch {
            return .failure(Fail(code: "CANCELLED", error: nil, status: -1, body: .null))
        }
    }
}

extension Result where Success == J, Failure == OfficeAPI.Fail {
    var j: J? { if case .success(let j) = self { j } else { nil } }
    var fail: OfficeAPI.Fail? { if case .failure(let f) = self { f } else { nil } }
    /// 화면을 떠나 끊긴 것 — 아무 말도 하지 않는다
    var cancelled: Bool { fail?.code == "CANCELLED" }
}

/// 사내 아이콘(웹 TossIcon) — of-<이름>
struct OfIcon: View {
    let name: String
    var size: CGFloat = 24
    var color: Color = .ftInk
    init(_ name: String, _ size: CGFloat = 24, _ color: Color = .ftInk) { self.name = name; self.size = size; self.color = color }
    var body: some View { FTIcon("of-" + name, size, color) }
}

/// 직함 · AI · 시트 같은 작은 꼬리표
struct OfTag: View {
    let text: String
    var icon: String?
    var fg: Color = .ftBlue
    var bg: Color = Color(ft: 0x3182F6, 0.14)
    var body: some View {
        HStack(spacing: 2) {
            if let icon { OfIcon(icon, 9, fg) }
            Text(text).ft(10.5, .bold, fg, ls: 0)
        }
        .padding(.horizontal, 5).frame(height: 17)
        .background(bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .fixedSize()
    }
}

/// 테두리만 있는 작은 알약(채팅 원문 · 일정 추가)
struct OfLinePill: View {
    let title: String
    var icon: String?
    /// 아이콘이 글 뒤에
    var trailing = false
    var height: CGFloat = 26
    var size: CGFloat = 12
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 3) {
                if let icon, !trailing { OfIcon(icon, size + 0.5, .ftInk2) }
                Text(title).ft(size, .semibold, .ftInk2, ls: -0.3)
                if let icon, trailing { OfIcon(icon, size, .ftInk2) }
            }
            .padding(.horizontal, height > 30 ? 14 : 9).frame(height: height)
            .background(Color.white.opacity(0.01), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.ftDash, lineWidth: 1))
        }
        .buttonStyle(FTPress(scale: 0.95))
    }
}

/// 네모 휴지통 — 아래 줄 맨 왼쪽
struct OfTrash: View {
    var label = "지우기"
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            OfIcon("bin", 21, .ftSub)
                .frame(width: FT.buttonHeight, height: FT.buttonHeight)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: FT.buttonRadius, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.94))
        .accessibilityLabel(label)
    }
}

/// 비었을 때 — 동그란 아이콘 + 제목 + 한 줄
struct OfEmpty: View {
    let icon: String
    let title: String
    var message: String?
    var button: String?
    var action: () -> Void = {}
    init(_ icon: String, _ title: String, _ message: String? = nil, button: String? = nil, action: @escaping () -> Void = {}) {
        self.icon = icon; self.title = title; self.message = message; self.button = button; self.action = action
    }
    var body: some View {
        VStack(spacing: 0) {
            OfIcon(icon, 26, .ftHint).frame(width: 60, height: 60).background(Color.ftFill, in: Circle())
            Text(title).ft(17, .bold, .ftInk, ls: -0.3).multilineTextAlignment(.center).padding(.top, 14)
            if let message { Text(message).ft(14.5, .regular, .ftHint, lh: 1.55).multilineTextAlignment(.center).padding(.top, 6) }
            if let button { FTPill(title: button, height: 40, action: action).padding(.top, 18) }
        }
        .padding(.horizontal, 24).padding(.vertical, 56)
        .frame(maxWidth: .infinity)
        .ftRise()
    }
}

/// 보기 안이 비었을 때 — 옅은 아이콘과 한 줄
struct OfBlank: View {
    let icon: String
    let text: String
    let top: CGFloat
    init(_ icon: String, _ text: String, top: CGFloat = 56) { self.icon = icon; self.text = text; self.top = top }
    var body: some View {
        VStack(spacing: 12) { OfIcon(icon, 40, .ftMute); Text(text).ft(15, .regular, .ftHint) }
            .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, top).ftRise(0, distance: 8)
    }
}

/// 서버에 아직 표가 없을 때
struct OfNotReady: View {
    let what: String
    var body: some View {
        VStack(spacing: 0) {
            OfIcon("twinkle", 28, .ftBlue).frame(width: 64, height: 64).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Text("\(what) 준비 중이에요").ft(19, .bold, .ftInk, ls: -0.4).padding(.top, 16)
            Text("잠시 뒤 다시 열어 주세요.").ft(15, .regular, .ftHint).padding(.top, 6)
        }
        .padding(.horizontal, 24).padding(.vertical, 64)
        .frame(maxWidth: .infinity)
        .ftRise()
    }
}

/// 사내 칸 맨 위 칩 줄 — [채팅 | 사내 채팅 | 캘린더 | 워크스페이스]
struct OfficeChipBar: View {
    var body: some View {
        let office = ChatOffice.shared
        ScrollViewReader { reader in
            ChatSectionChips(items: office.items(chatUnread: ChatStore.shared.rooms.reduce(0) { $0 + $1.unread }),
                             selection: Binding { office.section } set: { office.pick($0) })
                // 폭이 좁으면 고른 칩이 화면 밖으로 잘린다 — 다 보이게 살짝 민다
                .onAppear { DispatchQueue.main.async { withAnimation(.ftSnappy) { reader.scrollTo(office.section.rawValue, anchor: UnitPoint(x: 0.92, y: 0.5)) } } }
        }
        .padding(.top, 8).padding(.bottom, 2)
    }
}

/// 사내 채팅은 아직 웹 칸 그대로(톡방은 다음 묶음). 웹 안에서 다른 칩이나 [바로가기]를 누르면 네이티브 칸으로 넘어온다
struct OfficeWebPane: UIViewControllerRepresentable {
    let section: ChatOffice.Section
    let query: [String: String]
    func makeCoordinator() -> Watcher { Watcher() }
    func makeUIViewController(context: Context) -> FTWebController {
        var values = query
        values["office"] = section == .office ? "chat" : section.rawValue
        let web = FTWebController(path: FTRoutes.path("/chat", values), isTabRoot: true)
        context.coordinator.watch(web)
        return web
    }
    func updateUIViewController(_ c: FTWebController, context: Context) {}

    /// 웹의 칸 이동은 같은 주소(/chat)에서 물음표만 바뀌어 공용 다리가 잡지 않는다 — 주소를 지켜보다 넘긴다
    @MainActor
    final class Watcher {
        private var token: NSKeyValueObservation?
        func watch(_ web: FTWebController) {
            DispatchQueue.main.async { [weak self, weak web] in
                guard let view = web?.view.subviews.compactMap({ $0 as? WKWebView }).first else { return }
                self?.token = view.observe(\.url, options: [.new]) { [weak self] view, _ in
                    MainActor.assumeIsolated {
                        guard let self, self.token != nil, let url = view.url, url.path == "/chat" else { return }
                        let query = OfficeLink.query(url)
                        guard query["office"] != "chat" else { return }
                        // 웹 화면이 이어서 주소를 정리(ws_… 지우기)해도 처음 것 하나만 넘긴다
                        self.token = nil
                        withAnimation(.ftSnappy) { if query["office"] == nil { ChatOffice.shared.pick(.chat) } else { ChatOffice.shared.open(query) } }
                    }
                }
            }
        }
    }
}
enum OfficeLink {
    /// 주소의 물음표 뒤 값들('+' 는 띄어쓰기)
    static func query(_ url: URL) -> [String: String] {
        let items = (url.query(percentEncoded: true) ?? "").split(separator: "&").map { $0.split(separator: "=", maxSplits: 1).map { $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0) } }
        return Dictionary(items.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }, uniquingKeysWith: { a, _ in a })
    }
}

/// 펼친 듀오에서 사내 칸은 칸 전체 폭을 쓴다 — 채팅 탭은 원래 [목록 | 상세] 로 나뉘므로, 이 칸이 보이는 동안만 한 칸으로 합친다
@MainActor
enum OfficeWide {
    static func take() {
        guard let root = FTNav.shared.root, let page = root.tabs.page, page.info.id == "chat", page.isSplit else { return }
        let open = page.setSplit(false)
        // 오른쪽에 열려 있던 화면(링크로 온 대화방)은 위로 올려 그대로 이어 본다
        if !open.isEmpty { root.main.setViewControllers(root.main.viewControllers + open, animated: false) }
        root.screenChanged()
    }
    static func give() {
        guard FTLayout.shared.isWide, let root = FTNav.shared.root, let page = root.tabs.page, page.info.id == "chat", !page.isSplit else { return }
        page.setSplit(true)
        root.screenChanged()
    }
}

private struct OfficeWideKeeper: ViewModifier {
    @Environment(\.ftScreen) private var screen
    func body(content: Content) -> some View {
        content
            .onAppear { later() }
            .onChange(of: screen?.isVisible) { later() }
            .onChange(of: FTLayout.shared.isWide) { later() }
            .onDisappear { if ChatOffice.shared.section == .chat || ChatOffice.shared.section == .office { DispatchQueue.main.async { OfficeWide.give() } } }
    }
    /// 탭이 바뀌거나 펼칠 때 공용이 다시 두 칸으로 나눈 바로 다음에
    private func later() { DispatchQueue.main.async { OfficeWide.take() } }
}
extension View {
    /// 큰 시트(large)에 넣은 FTSheet 본문 — 내용이 짧으면 FTSheet 가 '시계 아래에서 시작하는 낮은 창'으로 보고 듀오 기둥 폭까지 써서
    /// 오른쪽 글이 시계 밑으로 들어간다. 키를 채워 기둥 폭을 비워 두게 한다
    @MainActor func officeTall() -> some View {
        let clear = FTLayout.shared.railClear, height = FTNav.shared.root?.view.bounds.height ?? 0
        return frame(minHeight: clear > 0 ? max(0, height - clear) : nil, alignment: .top)
    }

    /// 펼침에서 칸 전체 폭 쓰기
    func officeFullWidth() -> some View { modifier(OfficeWideKeeper()) }

    /// 화면이 보이는 동안 처음 한 번 + `seconds` 초마다(id 가 바뀌면 처음부터)
    func officeEvery(_ seconds: Double, id: some Equatable, _ work: @escaping () async -> Void) -> some View { modifier(OfficePoll(seconds: seconds, id: id, work: work)) }
}
private struct OfficePoll<ID: Equatable>: ViewModifier {
    let seconds: Double
    let id: ID
    let work: () async -> Void
    @Environment(\.ftScreen) private var screen
    /// 앱이 뒤로 가 있다 — UIKit 위에 올린 화면에서는 scenePhase 가 움직이지 않아 알림으로 안다
    @State private var away = false
    private struct Key: Equatable { let id: ID; let on: Bool }
    func body(content: Content) -> some View {
        let on = screen?.isVisible != false && !away
        content
            .task(id: Key(id: id, on: on)) {
                guard on else { return }
                while !Task.isCancelled {
                    await work()
                    try? await Task.sleep(for: .seconds(seconds))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in away = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in away = false }
    }
}

extension String {
    /// 빈 글이면 nil
    var ofNil: String? { isEmpty ? nil : self }
}

/// 사내에서 쓰는 말 — 웹 토스트와 같은 글
@MainActor
func ofToast(_ text: String, error: Bool = false) { FTToast.show(text, error: error) }

/// 구글 문서 · 드라이브 열기 — 구글 앱이 있으면 앱으로, 없으면 앱 안 사파리로
@MainActor
func ofOpenGoogle(_ raw: String) {
    guard let url = URL(string: raw) else { return }
    UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { ok in
        if !ok { FTNav.shared.openExternal(raw) }
    }
}
