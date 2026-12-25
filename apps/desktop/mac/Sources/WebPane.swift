import AppKit
import Network
import SwiftUI
import WebKit

protocol WebPaneOwner: AnyObject {
    func pane(_ p: WebPane, got m: DeskMessage)
    /// 새 창으로 열어 달라(freetiful.com 안 주소)
    func pane(_ p: WebPane, wants url: URL)
    /// 화면을 못 읽었다 / 읽었다 — 켜자마자 인터넷이 없을 때 창 전체 안내를 띄우려고
    func pane(_ p: WebPane, online: Bool)
}

/// 웹 화면 하나(목록 · 방 · 캘린더 · 어드민 …). 주소를 거르고, 파일을 올리고 받고, 인터넷이 끊기면 안내하고 스스로 다시 연다.
final class WebPane: NSViewController {
    enum Role: Equatable { case list, login, roomPane, room(String), section(Section), browser(URL) }

    let role: Role
    let webView: DeskWebView
    weak var owner: WebPaneOwner?
    /// 웹 화면이 다 떠서 말을 들을 수 있나
    private(set) var ready = false
    private(set) var signedIn = false

    private let relay = Relay()
    private var urlWatch: NSKeyValueObservation?
    private var offline: NSView?
    private var retry: Timer?
    private var lastURL: URL?
    private var bounced: [Date] = []
    private var crashed: [Date] = []

    init(_ role: Role) {
        self.role = role
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        c.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15 FreetifulDesk/\(App.version)"
        c.preferences.isElementFullscreenEnabled = true
        c.preferences.inactiveSchedulingPolicy = .none // 창을 닫아 두어도 새 글을 읽게
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        c.mediaTypesRequiringUserActionForPlayback = .audio
        Bridge.install(on: c.userContentController, handler: relay)
        #if DEBUG
        Debug.seed(c.userContentController)
        #endif
        webView = DeskWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 600), configuration: c)
        super.init(nibName: nil, bundle: nil)
        relay.pane = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsMagnification = false
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = isFree
        webView.underPageBackgroundColor = .white
        webView.pageZoom = Prefs.zoom
        #if DEBUG
        webView.isInspectable = true
        Debug.alwaysDraw(webView)
        #endif
        urlWatch = webView.observe(\.url, options: [.new]) { [weak self] w, _ in
            DispatchQueue.main.async { self?.urlChanged(w.url) }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { retry?.invalidate() }

    /// 어드민·안쪽 웹 창 = freetiful.com 안을 마음대로 다닌다
    private var isFree: Bool {
        switch role { case .browser, .section(.admin): return true; default: return false }
    }

    var home: URL {
        switch role {
        case .list: return Site.url("/desk?pane=list")
        case .login: return Site.url("/desk?pane=login")
        case .roomPane: return Site.url("/desk/room/none?pane=1")
        case .room(let id): return Site.url("/desk/room/\(id)")
        case .section(let s): return Site.url(s.path)
        case .browser(let u): return u
        }
    }

    override func loadView() {
        let host = PaneView()
        host.fill(webView)
        view = host
    }

    // MARK: 열기

    func start() { if webView.url == nil && !webView.isLoading { load(home) } }

    func load(_ url: URL) {
        lastURL = url
        ready = false
        webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 25))
    }

    /// 사내 화면을 주소 쿼리와 함께 다시 연다(다른 메뉴에서 넘어올 때)
    func open(path: String, query: String) {
        var c = URLComponents(url: Site.url(path), resolvingAgainstBaseURL: false)
        c?.percentEncodedQuery = nil
        let items = URLComponents(string: "?\(query)")?.queryItems ?? []
        if !items.isEmpty { c?.queryItems = items }
        load(c?.url ?? home)
    }

    func reload() {
        if offline != nil || webView.url == nil { load(lastURL ?? home) } else { webView.reload() }
    }

    // MARK: 웹에 말하기

    func send(_ type: String, _ extra: [String: Any] = [:]) {
        guard ready, Site.isOurs(webView.url) else { return }
        var d = extra
        d["type"] = type
        webView.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('ftdesk', { detail: d }))", arguments: ["d": d], in: nil, in: .page, completionHandler: nil)
    }
    func cmd(_ name: String) { send("cmd", ["name": name]) }

    func focus() { view.window?.makeFirstResponder(webView) }

    fileprivate func receive(_ m: DeskMessage) {
        if case .ready(_, let on) = m { ready = true; signedIn = on }
        owner?.pane(self, got: m)
    }

    // MARK: 주소 지키기

    /// 이 칸에서 열어도 되는 우리 주소인가 — 사내 화면이 폰용 홈(/main) 같은 곳으로 새지 않게
    private func allowed(_ path: String) -> Bool {
        func under(_ p: String) -> Bool { path == p || path.hasPrefix(p + "/") }
        switch role {
        case .browser, .section(.admin): return true
        case .list, .login: return under("/desk") || under("/auth") || under("/email")
        case .roomPane, .room, .section: return under("/desk")
        }
    }

    private func urlChanged(_ url: URL?) {
        guard let url, Site.isOurs(url), !allowed(url.path) else { return }
        let now = Date()
        bounced = bounced.filter { now.timeIntervalSince($0) < 10 } + [now]
        if bounced.count > 3 { fail("화면을 열지 못했어요", "잠시 뒤 다시 열어 볼게요."); return }
        load(home)
    }

    // MARK: 못 열었을 때

    private func fail(_ title: String, _ desc: String) {
        owner?.pane(self, online: false)
        guard offline == nil else { return }
        let v = NSHostingView(rootView: OfflineView(title: title, desc: desc) { [weak self] in
            guard let self else { return }
            self.load(self.lastURL ?? self.home)
        })
        v.sizingOptions = [] // 크기는 칸이 정한다
        (view as? PaneView)?.fill(v)
        offline = v
        retry?.invalidate()
        retry = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            guard let self, self.offline != nil, !self.webView.isLoading else { return }
            self.load(self.lastURL ?? self.home)
        }
    }

    private func recovered() {
        retry?.invalidate(); retry = nil
        owner?.pane(self, online: true)
        guard let v = offline else { return }
        offline = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.22; v.animator().alphaValue = 0 }, completionHandler: { v.removeFromSuperview() })
    }

    /// 인터넷이 다시 붙었다 — 기다리지 말고 바로
    func networkBack() { if offline != nil { load(lastURL ?? home) } }

    private func openOutside(_ url: URL) {
        guard ["http", "https", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") else { return }
        NSWorkspace.shared.open(url)
    }

    /// 새 창으로 열리는 주소 — 우리 사이트는 프로그램 안 새 창, 나머지는 기본 브라우저
    func openNew(_ url: URL) {
        if Site.isOurs(url) { owner?.pane(self, wants: url) } else { openOutside(url) }
    }
}

// MARK: - 길 거르기

extension WebPane: WKNavigationDelegate {
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = a.request.url, let scheme = url.scheme?.lowercased() else { return decisionHandler(.cancel) }
        if a.shouldPerformDownload { return decisionHandler(["https", "blob", "data", Site.base.scheme].contains(scheme) ? .download : .cancel) }
        guard let frame = a.targetFrame else { return decisionHandler(.allow) } // 새 창 — createWebViewWith 가 받는다
        let main = frame.isMainFrame
        switch scheme {
        case "about": decisionHandler(.allow)
        case "blob", "data": decisionHandler(main ? .cancel : .allow)
        case "https", "http":
            if !main { return decisionHandler(scheme == "https" || Site.isOurs(url) ? .allow : .cancel) }
            if Site.isOurs(url) {
                if allowed(url.path) { return decisionHandler(.allow) }
                decisionHandler(.cancel)
                // 링크를 눌렀으면 프로그램 안 새 창 · 저절로 새는 길이면 제자리로
                if a.navigationType == .linkActivated { openNew(url) } else { urlChanged(url) }
                return
            }
            if role == .login, Site.isLogin(url) { return decisionHandler(.allow) }
            decisionHandler(.cancel)
            if a.navigationType == .linkActivated { openOutside(url) }
        case "mailto", "tel":
            decisionHandler(.cancel)
            if a.navigationType == .linkActivated { openOutside(url) }
        default: decisionHandler(.cancel)
        }
    }

    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let http = r.response as? HTTPURLResponse
        if (http?.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased().hasPrefix("attachment") || !r.canShowMIMEType {
            return decisionHandler(.download)
        }
        // 서버가 잠깐 아플 때 하얀 오류 글 대신 안내 + 다시 열기
        if r.isForMainFrame, !isFree, Site.isOurs(r.response.url), let s = http?.statusCode, s >= 400 {
            decisionHandler(.cancel)
            fail("화면을 불러오지 못했어요", "잠시 뒤 다시 열어 볼게요.")
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { Downloads.shared.take(download, over: view) }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { Downloads.shared.take(download, over: view) }

    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { ready = false }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { recovered() }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { broke(e) }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { broke(e) }

    private func broke(_ e: Error) {
        let x = e as NSError
        if x.domain == NSURLErrorDomain && x.code == NSURLErrorCancelled { return }
        if x.domain == "WebKitErrorDomain" && x.code == 102 { return } // 우리가 다른 길(받기·취소)로 돌린 것
        let off = x.domain == NSURLErrorDomain && [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed, NSURLErrorDataNotAllowed].contains(x.code)
        fail(off ? "인터넷 연결을 확인해 주세요" : "화면을 불러오지 못했어요", off ? "연결되면 바로 다시 열어요." : "잠시 뒤 다시 열어 볼게요.")
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        let now = Date()
        crashed = crashed.filter { now.timeIntervalSince($0) < 60 } + [now]
        ready = false
        if crashed.count > 3 { fail("화면이 멈췄어요", "잠시 뒤 다시 열어 볼게요."); return }
        load(webView.url ?? home)
    }
}

// MARK: - 새 창 · 파일 고르기 · 묻는 창

extension WebPane: WKUIDelegate {
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = a.request.url { openNew(url) }
        return nil
    }

    func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let o = NSOpenPanel()
        o.allowsMultipleSelection = p.allowsMultipleSelection
        o.canChooseDirectories = p.allowsDirectories
        o.canChooseFiles = true
        o.message = "보낼 파일을 골라 주세요"
        o.prompt = "고르기"
        guard let win = view.window else { return completionHandler(nil) }
        o.beginSheetModal(for: win) { completionHandler($0 == .OK ? o.urls : nil) }
    }

    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) {
        ask(m, buttons: ["확인"]) { _ in completionHandler() }
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        ask(m, buttons: ["확인", "취소"]) { completionHandler($0 == 0) }
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText: String?, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let field = NSTextField(string: defaultText ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        ask(m, buttons: ["확인", "취소"], accessory: field) { completionHandler($0 == 0 ? field.stringValue : nil) }
    }

    private func ask(_ m: String, buttons: [String], accessory: NSView? = nil, done: @escaping (Int) -> Void) {
        guard let win = view.window, win.isVisible else { return done(buttons.count - 1) }
        let a = NSAlert()
        a.messageText = String(m.prefix(600))
        a.accessoryView = accessory
        buttons.forEach { a.addButton(withTitle: $0) }
        a.beginSheetModal(for: win) { done($0.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue) }
    }

    /// 마이크·카메라는 이 프로그램에서 안 쓴다
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}

/// 웹뷰가 통로를 붙들어 생기는 순환을 끊고, 보낸 곳을 다시 확인한다
private final class Relay: NSObject, WKScriptMessageHandler {
    weak var pane: WebPane?
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, Site.isOurs(m.frameInfo.securityOrigin), let msg = DeskMessage.parse(m.body) else { return }
        pane?.receive(msg)
    }
}

/// 웹뷰를 창 머리(툴바) 바로 아래부터 맨 밑까지 채운다. 자동 배치의 '안전 영역' 기준선은 창 크기가 바뀔 때 늦게 따라와서
/// 웹뷰가 머리 밑까지 올라간 채 굳고, 그만큼 아래가 잘려 보였다(macOS 27) → 놓일 때마다 직접 계산한다.
private final class PaneView: NSView {
    private static let filling = NSUserInterfaceItemIdentifier("fill")
    private var watch: NSKeyValueObservation?

    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layer?.backgroundColor = NSColor.white.cgColor }
    required init?(coder: NSCoder) { fatalError() }

    func fill(_ v: NSView) {
        v.identifier = Self.filling
        v.translatesAutoresizingMaskIntoConstraints = true
        v.autoresizingMask = []
        addSubview(v)
        needsLayout = true
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // 전체 화면에 들어가고 나올 때는 창 크기와 따로 머리 높이만 바뀌기도 한다
        watch = window?.observe(\.contentLayoutRect) { [weak self] _, _ in DispatchQueue.main.async { self?.needsLayout = true } }
        needsLayout = true
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); needsLayout = true }
    override func layout() {
        super.layout()
        let f = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - safeAreaInsets.top))
        for v in subviews where v.identifier == Self.filling && v.frame != f { v.frame = f }
    }
}

final class DeskWebView: WKWebView {
    /// 시스템 오른쪽 클릭 메뉴에서 브라우저 냄새 나는 것(새로 고침 · 뒤로 · 새 창 …)은 뺀다 — 복사·붙여넣기·맞춤법은 그대로
    private static let hidden: Set<String> = ["Reload", "GoBack", "GoForward", "OpenLinkInNewWindow", "OpenImageInNewWindow", "OpenFrameInNewWindow", "OpenMediaInNewWindow",
                                              "DownloadLinkedFile", "DownloadImage", "DownloadMedia", "ShareMenu"]
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.items.removeAll { item in
            guard let id = item.identifier?.rawValue, id.hasPrefix("WKMenuItemIdentifier") else { return false }
            return Self.hidden.contains(String(id.dropFirst("WKMenuItemIdentifier".count)))
        }
        while menu.items.first?.isSeparatorItem == true { menu.removeItem(at: 0) }
        while let l = menu.items.last, l.isSeparatorItem { menu.removeItem(l) }
        super.willOpenMenu(menu, with: event)
    }
    /// 다른 창을 보다가 바로 눌러도 첫 누름이 먹게
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct OfflineView: View {
    let title: String
    let desc: String
    let again: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 30, weight: .medium)).foregroundStyle(Tone.t3)
                .frame(width: 68, height: 68).background(Circle().fill(Tone.fill))
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Tone.t1).padding(.top, 16)
            Text(desc).font(.system(size: 13.5)).foregroundStyle(Tone.t3).padding(.top, 5)
            Button("다시 열기", action: again).buttonStyle(MainButton()).frame(width: 220).padding(.top, 22)
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
    }
}
