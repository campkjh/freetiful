import Observation
import SwiftUI
import UIKit
import WebKit

/// 토스가 그리는 칸(결제 수단 · 약관) — 우리 주소의 작은 문서(/api/pay-widget)를 주문서 속에 끼운다.
///  · 결제하기를 누르면 같은 웹뷰를 전체 화면으로 올려 결제창을 보여 준다(카드사 앱 · 팝업 · 알림창까지)
///  · 끝나서 토스가 /payment/success · /payment/fail 로 보내면 그 이동을 잡아 앱 화면에 넘긴다
@MainActor
@Observable
final class PayWidget: NSObject {
    enum Phase: Equatable { case loading, ready, broken(String) }
    enum Outcome {
        case success(query: String)
        case failed(code: String, message: String, window: Bool)
        case closed
    }

    private(set) var phase = Phase.loading
    private(set) var height: CGFloat = 0
    /// 결제창(전체 화면)이 떠 있나
    var isWindowOpen: Bool { window != nil }
    @ObservationIgnored var onOutcome: ((Outcome) -> Void)?
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored weak var box: PayWidgetBox?
    @ObservationIgnored private weak var window: PayWindowController?
    @ObservationIgnored private var amount = 0
    @ObservationIgnored private var limit: Task<Void, Never>?

    private static var page: String {
        #if DEBUG
        if let test = UserDefaults.standard.string(forKey: "payWidget") { return test }
        #endif
        return FTAPI.webBase + "/api/pay-widget"
    }

    override init() {
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true   // 카드사 인증 팝업
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.configuration.userContentController.add(Listener(self), name: "ftPay")
        web.navigationDelegate = self
        web.uiDelegate = self
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        web.isInspectable = true
        #endif
    }

    func start(amount next: Int) {
        amount = next
        phase = .loading
        var c = URLComponents(string: Self.page)
        c?.queryItems = [URLQueryItem(name: "amount", value: "\(next)"), URLQueryItem(name: "customer", value: FTSession.shared.user?.id)]
        guard let url = c?.url else { return }
        web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
        limit?.cancel()
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self, phase == .loading else { return }
            broke()
        }
    }

    /// 견적을 받아 금액이 달라졌을 때
    func change(amount next: Int) {
        guard next != amount else { return }
        amount = next
        if phase == .ready { tell("ftPay.amount(n)", ["n": next]) }
    }

    /// 결제창 띄우기
    func request(_ order: [String: Any]) {
        var sent = order
        sent["amount"] = amount
        tell("ftPay.request(o)", ["o": sent])
    }

    private func tell(_ script: String, _ values: [String: Any]) {
        web.callAsyncJavaScript(script, arguments: values, in: nil, in: .page) { _ in }
    }

    private func broke(_ message: String? = nil) {
        limit?.cancel()
        phase = .broken(message ?? "결제창을 불러오지 못했습니다")
    }

    fileprivate func heard(_ m: J) {
        switch m.op.str {
        case "size": if m.height.int > 0, window == nil { height = CGFloat(m.height.int) }
        case "ready":
            limit?.cancel()
            tell("ftPay.amount(n)", ["n": amount])
            phase = .ready
        case "broken": broke()
        case "error": onOutcome?(.failed(code: m.code.str, message: m.message.str, window: false))
        default: break
        }
    }

    // MARK: 결제창(전체 화면)

    private func lift() {
        guard window == nil, let top = FTNav.shared.top else { return }
        let c = PayWindowController(self)
        window = c
        let nav = UINavigationController(rootViewController: c)
        nav.modalPresentationStyle = .fullScreen
        nav.overrideUserInterfaceStyle = .light
        top.present(nav, animated: true)
    }

    /// 창을 내린다. 결제를 다시 할 수 있게 토스 칸은 처음부터 다시 그린다(success 면 이 화면을 떠나므로 그대로)
    private func drop(_ outcome: Outcome) {
        let end = { [weak self] in
            guard let self else { return }
            if case .success = outcome {} else {
                web.stopLoading()
                web.scrollView.isScrollEnabled = false
                box?.adopt(web)
                start(amount: amount)
            }
            onOutcome?(outcome)
        }
        guard let shown = window else { end(); return }
        window = nil
        shown.dismiss(animated: true, completion: end)
    }

    /// × — 결제를 그만둔다
    fileprivate func quit() { drop(.closed) }

    private func finish(_ url: URL) {
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String { q.first { $0.name == name }?.value ?? "" }
        if url.path == "/payment/success" { drop(.success(query: url.query(percentEncoded: true) ?? "")) }
        else { drop(.failed(code: value("code"), message: value("message").replacingOccurrences(of: "+", with: " "), window: true)) }
    }

    private final class Listener: NSObject, WKScriptMessageHandler {
        weak var owner: PayWidget?
        init(_ owner: PayWidget) { self.owner = owner }
        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame else { return }
            owner?.heard(J(message.body))
        }
    }
}

extension PayWidget: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.allow); return }
        let scheme = (url.scheme ?? "").lowercased(), host = (url.host ?? "").lowercased()
        // 카드사 · 간편결제 앱 열기
        if !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) || host.hasSuffix("apps.apple.com") || host.hasSuffix("itunes.apple.com") {
            decisionHandler(.cancel)
            UIApplication.shared.open(url) { ok in if !ok { FTToast.show("결제에 필요한 앱이 설치되어 있지 않아요", error: true) } }
            return
        }
        if action.targetFrame?.isMainFrame == true, scheme.hasPrefix("http") {
            if FTLink.hosts.contains(host) || host == "127.0.0.1", url.path.hasPrefix("/payment/") {
                decisionHandler(.cancel)
                finish(url)
                return
            }
            if webView === web, url.path != URL(string: Self.page)?.path { lift() }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(webView, error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(webView, error) }
    private func failed(_ webView: WKWebView, _ error: Error) {
        let e = error as NSError
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled || e.domain == "WebKitErrorDomain" && e.code == 102 || webView !== web { return }
        if window == nil { broke() } else { drop(.failed(code: "", message: "인터넷 연결을 확인해 주세요", window: false)) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView !== web { return }
        if window == nil { start(amount: amount) } else { web.reload() }
    }

    /// 새 창 — 결제창 안에서는 그 위에 겹쳐 열고(카드사 인증), 주문서에서는 약관 보기 같은 링크라 인앱 사파리로
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let window { return window.popup(configuration) }
        if let url = action.request.url, url.scheme?.hasPrefix("http") == true { FTNav.shared.openExternal(url.absoluteString) }
        return nil
    }
    func webViewDidClose(_ webView: WKWebView) { window?.close(popup: webView) }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        ask(message, cancel: false) { _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        ask(message, cancel: true, completionHandler)
    }
    /// 카드사 페이지의 알림 — 답을 기다리는 동안 페이지가 멈춰 있으므로 어떤 경우에도 꼭 답한다
    private func ask(_ message: String, cancel: Bool, _ done: @escaping (Bool) -> Void) {
        guard let top = FTNav.shared.top else { done(false); return }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        if cancel { alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in done(false) }) }
        let ok = UIAlertAction(title: "확인", style: .default) { _ in done(true) }
        alert.addAction(ok)
        alert.preferredAction = ok
        alert.overrideUserInterfaceStyle = .light
        alert.view.tintColor = .ftBlue
        top.present(alert, animated: true)
    }
}

// MARK: - 주문서 속 자리

struct PayWidgetView: UIViewRepresentable {
    let widget: PayWidget
    func makeUIView(context: Context) -> PayWidgetBox {
        let box = PayWidgetBox()
        widget.box = box
        box.adopt(widget.web)
        return box
    }
    func updateUIView(_ box: PayWidgetBox, context: Context) {}
}

final class PayWidgetBox: UIView {
    func adopt(_ web: WKWebView) {
        web.removeFromSuperview()
        web.translatesAutoresizingMaskIntoConstraints = true
        web.frame = bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(web)
    }
}

// MARK: - 결제창

/// 토스 · 카드사 페이지가 도는 전체 화면. 왼쪽 위 × 로 그만둔다
final class PayWindowController: UIViewController {
    private let widget: PayWidget
    private var popups: [WKWebView] = []

    init(_ widget: PayWidget) {
        self.widget = widget
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        title = "결제"
        isModalInPresentation = true
        let close = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.tapClose() })
        close.accessibilityLabel = "닫기"
        navigationItem.leftBarButtonItem = close
        widget.web.scrollView.isScrollEnabled = true
        fill(widget.web)
    }

    private func fill(_ web: WKWebView) {
        web.removeFromSuperview()
        web.autoresizingMask = []
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        let area = view.safeAreaLayoutGuide
        let width = web.widthAnchor.constraint(equalTo: area.widthAnchor)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: area.topAnchor), web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.centerXAnchor.constraint(equalTo: area.centerXAnchor), width, web.widthAnchor.constraint(lessThanOrEqualToConstant: 640),   // 펼친 듀오에서 너무 늘어지지 않게
        ])
    }

    func popup(_ configuration: WKWebViewConfiguration) -> WKWebView {
        let web = WKWebView(frame: view.bounds, configuration: configuration)
        web.navigationDelegate = widget
        web.uiDelegate = widget
        popups.append(web)
        fill(web)
        return web
    }
    func close(popup web: WKWebView) {
        popups.removeAll { $0 === web }
        web.removeFromSuperview()
    }

    private func tapClose() {
        if let web = popups.last { close(popup: web); return }
        Task { if await FTDialog.ask("결제를 그만둘까요?", "아직 결제되지 않았어요", ok: "그만두기", cancel: "계속하기") { widget.quit() } }
    }
}
