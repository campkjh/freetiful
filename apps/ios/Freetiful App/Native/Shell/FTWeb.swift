import AVFoundation
import SafariServices
import SwiftUI
import UIKit
import WebKit

/// 웹으로 여는 화면 — 결제(토스 결제창) · 3D 게임 · 행사 안내처럼 웹이어야 하는 것과, 아직 네이티브로 안 옮긴 주소.
///  · 로그인은 앱 것을 넣어 준다(문서 시작 때). 토큰 갱신도 앱을 거친다(갱신 토큰은 한 번 쓰면 버려지므로)
///  · 웹 안에서 네이티브로 옮긴 주소를 누르면 네이티브 화면으로 연다. 첫 화면에서 뒤로 가면 이 화면이 닫힌다
///  · 파일 받기 미리보기 · alert/confirm/prompt · 바깥 링크 인앱 사파리 · 전화/지도 앱 열기는 예전 앱 그대로
final class FTWebController: UIViewController {
    let path: String
    let isTabRoot: Bool
    private(set) var web: WKWebView!
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var errorView: UIView?
    private var lightStatusBar = false
    private var depth = 0
    private var files: [ObjectIdentifier: URL] = [:]
    private var preview: UIDocumentInteractionController?

    init(path: String, isTabRoot: Bool = false) {
        self.path = path
        self.isTabRoot = isTabRoot
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { lightStatusBar ? .lightContent : .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])

        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: FTWebStore.sessionScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.addUserScript(WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let proxy = Proxy(self)
        ["ftNative", "haptic", "showNativeLogin", "socialLogout"].forEach { controller.add(proxy, name: $0) }
        controller.addScriptMessageHandler(proxy, contentWorld: .page, name: "ftAuth")

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.translatesAutoresizingMaskIntoConstraints = false
        web.scrollView.alwaysBounceHorizontal = false
        #if DEBUG
        web.isInspectable = true
        #endif
        if #available(iOS 26.0, *) { web.scrollView.topEdgeEffect.isHidden = true }
        view.addSubview(web)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        web.alpha = 0
        spinner.startAnimating()
        FTWebStore.live.append(FTWebStore.Weak(web))
        load()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.reveal() }
    }

    private func load() {
        guard let url = URL(string: path.hasPrefix("http") ? path : FTAPI.webBase + path) else { return }
        web.load(URLRequest(url: url))
    }

    fileprivate func reveal() {
        spinner.stopAnimating()
        guard web.alpha == 0, errorView == nil else { return }
        UIView.animate(withDuration: 0.2) { self.web.alpha = 1 }
    }

    /// ← 를 눌렀을 때 — 웹 안에서 돌아갈 곳이 있으면 거기로(true), 없으면 화면을 닫는다
    func goBackInPage() -> Bool {
        if web.canGoBack { web.goBack(); return true }
        return false
    }

    fileprivate func showError() {
        guard errorView == nil, web.alpha == 0 else { return }
        spinner.stopAnimating()
        let host = UIHostingController(rootView: FTErrorView(message: "인터넷 연결을 확인해 주세요") { [weak self] in
            self?.errorView?.removeFromSuperview()
            self?.errorView = nil
            self?.spinner.startAnimating()
            self?.load()
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        errorView = host.view
    }

    /// 앱 표시 + 화면 이동 다리. 네이티브로 옮긴 주소 목록을 함께 넘겨 그 링크는 웹이 열기 전에 앱이 가로챈다
    private static var bridgeScript: String {
        let patterns = FTRoutes.routes.map(\.pattern) + ["/main", "/community", "/inquiries", "/chat", "/my", "/planner", "/pro-dashboard/inquiries"]
        let list = (try? JSONSerialization.data(withJSONObject: patterns)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return """
        (function(){
          var r=document.documentElement;
          function flag(){ if(!r) return; ['data-ios-app','data-ios-edge','data-ios-planner-tab','data-ios-native'].forEach(function(k){ if(r.getAttribute(k)!=='1') r.setAttribute(k,'1'); }); }
          flag();
          var css=document.createElement('style');
          css.textContent='[data-ios-mobile-bottom-nav],[data-ios-mobile-bottom-nav-blur]{display:none!important}html{-webkit-user-select:none;-webkit-touch-callout:none}input,textarea,[contenteditable]{-webkit-user-select:text}';
          (document.head||r).appendChild(css);
          new MutationObserver(flag).observe(r,{attributes:true,attributeFilter:['data-ios-app','data-ios-native']});
          var post=function(m){ try{ window.webkit.messageHandlers.ftNative.postMessage(m); }catch(e){} };
          var pats=\(list).map(function(p){ return new RegExp('^'+p.replace(/[.+?^${}()|[\\]\\\\]/g,'\\\\$&').replace(/:[A-Za-z]+/g,'[^/]+')+'$'); });
          var native=function(path){ var p=(path||'').split('#')[0].split('?')[0]; return pats.some(function(x){ return x.test(p); }); };
          var start=location.pathname;
          document.addEventListener('click',function(e){
            var a=e.target&&e.target.closest?e.target.closest('a[href]'):null; if(!a||e.defaultPrevented) return;
            var u; try{ u=new URL(a.href,location.href); }catch(x){ return; }
            if(u.origin!==location.origin||a.target==='_blank'||a.hasAttribute('download')) return;
            var full=u.pathname+u.search;
            if(u.pathname!==location.pathname&&native(full)){ e.preventDefault(); e.stopPropagation(); post({op:'open',path:full}); }
          },true);
          var depth=0, push=history.pushState, rep=history.replaceState, back=history.back.bind(history);
          var moved=function(url){ try{ var u=new URL(url,location.href); if(u.origin===location.origin&&u.pathname!==location.pathname&&native(u.pathname)){ post({op:'open',path:u.pathname+u.search,leave:true}); return true; } }catch(x){} return false; };
          history.pushState=function(s,t,u){ if(u&&moved(u)) return; depth++; return push.apply(this,arguments); };
          history.replaceState=function(s,t,u){ if(u&&moved(u)) return; return rep.apply(this,arguments); };
          addEventListener('popstate',function(){ depth=Math.max(0,depth-1); });
          history.back=function(){ if(depth<=0){ post({op:'close'}); } else back(); };
          window.__ftNative={
            refresh:function(used){ return window.webkit.messageHandlers.ftAuth.postMessage({op:'refresh',used:used||''}); },
            close:function(){ post({op:'close'}); }, open:function(p){ post({op:'open',path:p}); }, toast:function(t){ post({op:'toast',text:String(t)}); }
          };
          setInterval(function(){ var v=r.getAttribute('data-status-bar')==='light'; if(v!==window.__ftLight){ window.__ftLight=v; post({op:'status',light:v}); } },400);
        })();
        """
    }

    /// 화면이 닫히면 놓아 주려고 약하게 잡는 받는 이
    private final class Proxy: NSObject, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
        weak var owner: FTWebController?
        init(_ owner: FTWebController) { self.owner = owner }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let owner else { return }
            switch message.name {
            case "haptic":
                switch message.body as? String ?? "light" {
                case "success": FTHaptic.success()
                case "medium": FTHaptic.press()
                default: FTHaptic.tap()
                }
            case "showNativeLogin": FTNav.shared.presentLogin { [weak owner] in owner?.web.reload() }
            case "socialLogout": Task { await FTSession.shared.signOut() }
            default: owner.handle(J(message.body))
            }
        }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
            guard let host = message.frameInfo.request.url?.host?.lowercased(), FTLink.hosts.contains(host) else { replyHandler(nil, "not allowed"); return }
            let used = J(message.body).used.text
            Task {
                do {
                    let access = try await FTTokenBox.shared.refresh(after: used)
                    let refresh = await FTTokenBox.shared.current?.refresh ?? ""
                    replyHandler(["accessToken": access, "refreshToken": refresh], nil)
                } catch { replyHandler(nil, error.ftMessage ?? "failed") }
            }
        }
    }

    fileprivate func handle(_ m: J) {
        switch m.op.str {
        case "open":
            let target = m.path.str
            if m.leave.bool, !isTabRoot, let nav = navigationController, nav.viewControllers.count > 1, FTNav.shared.root?.tabs.tab(for: target) == nil {
                FTNav.shared.push(target, from: self, replace: true)
            } else {
                FTNav.shared.push(target, from: self)
            }
        case "close": if !isTabRoot { FTNav.shared.pop(from: self) }
        case "toast": FTToast.show(m["text"].str)
        case "status":
            guard lightStatusBar != m.light.bool else { return }
            lightStatusBar = m.light.bool
            setNeedsStatusBarAppearanceUpdate()
        default: break
        }
    }
}

// MARK: 웹 이동 · 창 · 파일

extension FTWebController: WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, UIDocumentInteractionControllerDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { reveal() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    private func failed(_ error: Error) {
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" && e.code == 102 { return }
        showError()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.allow); return }
        let scheme = (url.scheme ?? "").lowercased(), host = (url.host ?? "").lowercased()
        if action.shouldPerformDownload { decisionHandler(.download); return }
        if !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) || host.hasSuffix("apps.apple.com") || host.hasSuffix("itunes.apple.com") {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        let ours = FTLink.hosts.contains((webView.url?.host ?? "").lowercased())
        if action.targetFrame?.isMainFrame ?? true, action.navigationType == .linkActivated, ours, !FTLink.hosts.contains(host), scheme.hasPrefix("http") {
            FTNav.shared.openExternal(url.absoluteString)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        decisionHandler(response.isForMainFrame && (!response.canShowMIMEType || disposition.hasPrefix("attachment")) ? .download : .allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard action.targetFrame == nil, let url = action.request.url else { return nil }
        if FTLink.hosts.contains((url.host ?? "").lowercased()) { webView.load(URLRequest(url: url)) } else { FTNav.shared.openExternal(url.absoluteString) }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        Task { _ = await FTDialog.ask(message, cancel: nil); completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        Task { completionHandler(await FTDialog.ask(message)) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in completionHandler(nil) })
        let ok = UIAlertAction(title: "확인", style: .default) { [weak alert] _ in completionHandler(alert?.textFields?.first?.text) }
        alert.addAction(ok)
        alert.preferredAction = ok
        alert.overrideUserInterfaceStyle = .light
        alert.view.tintColor = .ftBlue
        present(alert, animated: true)
    }
    /// 음성 입력 등 — 우리 주소면 시스템 허락만으로
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(FTLink.hosts.contains(origin.host.lowercased()) ? .grant : .prompt)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(suggestedFilename.isEmpty ? "파일" : suggestedFilename)
        files[ObjectIdentifier(download)] = file
        completionHandler(file)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let file = files.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let c = UIDocumentInteractionController(url: file)
        c.delegate = self
        preview = c
        if !c.presentPreview(animated: true) { FTNav.shared.share([file]) }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        files[ObjectIdentifier(download)] = nil
        FTToast.show("파일을 받지 못했어요", error: true)
    }
    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController { FTNav.shared.top ?? self }
}

/// 떠 있는 웹 화면들에 로그인 상태 맞추기
@MainActor
enum FTWebStore {
    final class Weak { weak var web: WKWebView?; init(_ w: WKWebView) { web = w } }
    static var live: [Weak] = []

    private static func quote(_ s: String) -> String {
        (try? JSONSerialization.data(withJSONObject: s, options: .fragmentsAllowed)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }

    /// 문서가 시작될 때 앱의 로그인을 웹 저장소에 넣는다(우리 주소에서만)
    static func sessionScript() -> String {
        // 옛 앱(웹뷰)의 로그인을 아직 옮기지 못했다 — 웹 저장소를 건드리면 그 로그인이 사라진다
        if FTSession.shared.user == nil, !FTSession.migrated, !FTAPI.isMock { return "" }
        let tokens = FTKeychain.read(FTTokens.self, "tokens")
        guard let user = FTSession.shared.user, let tokens, let data = user.raw.jsonData, let json = String(data: data, encoding: .utf8) else {
            return "(function(){if(!/(^|\\.)freetiful\\.com$/.test(location.hostname))return;try{localStorage.removeItem('prettyful-auth');localStorage.removeItem('userRole');}catch(e){}})();"
        }
        return """
        (function(){ if(!/(^|\\.)freetiful\\.com$/.test(location.hostname)) return;
          try{ localStorage.setItem('prettyful-auth', JSON.stringify({state:{user:\(json),accessToken:\(quote(tokens.access)),refreshToken:\(quote(tokens.refresh))},version:0}));
               localStorage.setItem('userRole', \(quote(user.role))); }catch(e){} })();
        """
    }

    static func broadcast(user: FTUser?, tokens: FTTokens) {
        live.removeAll { $0.web == nil }
        let js = "window.dispatchEvent(new CustomEvent('freetiful:native-tokens',{detail:{accessToken:\(quote(tokens.access)),refreshToken:\(quote(tokens.refresh))}}));"
        for item in live { item.web?.evaluateJavaScript(js, completionHandler: nil) }
    }

    static func clearAuth() {
        live.removeAll { $0.web == nil }
        for item in live { item.web?.evaluateJavaScript("try{localStorage.removeItem('prettyful-auth');localStorage.removeItem('userRole');}catch(e){}", completionHandler: nil) }
    }
}
