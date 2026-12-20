import UIKit
import WebKit

// 프리티풀 이식(261208): 원라인 OnelineApp-iOS WebView/NativeInlineGlass.swift(빌드 67) 그대로 — 믿는 도메인만 FreetifulGlassTrust.
// 261219 원라인 빌드 160·161(보내기 글칸 compose · 칩 판 composeChips · 키보드 높이 알림) 이식 — 사장 "인풋이나 버튼 등등을 전부 네이티브 글래스로".
// 웹 = apps/web/src/office/freetiful/InlineGlass.tsx(앱 전체 화면에 붙는다 · 화면이 바뀌면 items:[] 로 거둔다).

final class NativeInlineGlass: NSObject, WKScriptMessageHandler {
    static let handlerName = "onelineInlineGlass"
    static let capabilities = ["search", "button", "shield", "panel", "searchFilters", "segments", "compose", "composeChips"]
    private weak var webView: WKWebView?
    private let overlay = GlassPassThroughView()
    private var cells: [String: InlineGlassControl] = [:]
    private var documentID: String?
    private var revision = 0
    private var backgrounded = false
    /// 웹 화면 폭(px) — 키보드 높이를 웹 단위로 바꿀 때
    private var webWidth: CGFloat = 0
    /// 마지막으로 웹에 알린 키보드 높이(웹 px · 앱 글칸에 커서가 있을 때만 0 아닌 값)
    private var keyboardSent: CGFloat = 0

    func install(in view: UIView, webView: WKWebView) {
        self.webView = webView
        overlay.backgroundColor = .clear
        overlay.translatesAutoresizingMaskIntoConstraints = false
        // Below the global native header/composer/tab bar, above the WKWebView.
        // The WKWebView lives inside the screen-secure container (ScreenSecureView) — insert above that container.
        view.insertSubview(overlay, aboveSubview: webView.ancestorDirectlyUnder(view))
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: webView.topAnchor), overlay.bottomAnchor.constraint(equalTo: webView.bottomAnchor),
            overlay.leadingAnchor.constraint(equalTo: webView.leadingAnchor), overlay.trailingAnchor.constraint(equalTo: webView.trailingAnchor)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    private func trusted(_ url: URL?) -> Bool { FreetifulGlassTrust.isTrusted(url) }

    /// 앱 글칸(검색·보내기 글칸)에 커서가 있으면 키보드가 웹뷰를 덮는 높이를 웹에 알린다 — 앱 키보드라 웹 화면(visualViewport)이 안 줄어
    /// 아래 시트가 키보드 뒤에 깔리기 때문(원라인 빌드 160). 웹은 그 글칸을 품은 시트만 그만큼 올린다. 키보드가 내려가면 0.
    /// 프리티풀은 검색 글칸도 알린다(시트 속 대화상대·공감 검색).
    @objc private func keyboard(_ note: Notification) {
        if note.name == UIResponder.keyboardWillHideNotification {
            keyboardEnd = nil
        } else if let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            keyboardEnd = end
        }
        reportKeyboard()
    }
    private var keyboardEnd: CGRect?
    /// 키보드 소식이 커서보다 먼저 올 수 있어 글칸 focus/blur 때도 다시 잰다
    private func reportKeyboard() {
        let owner = cells.values.compactMap { $0 as? InlineGlassSearch }.first { $0.isFieldEditing }
        var dy: CGFloat = 0
        if owner != nil, overlay.window != nil, let end = keyboardEnd {
            let kb = overlay.convert(end, from: nil)
            dy = max(0, overlay.bounds.maxY - kb.minY)
        }
        let scale = webWidth > 0 ? overlay.bounds.width / webWidth : 1
        let web = (dy / (scale > 0 ? scale : 1)).rounded()
        guard web != keyboardSent else { return }
        keyboardSent = web
        send(["type": "keyboard", "id": owner?.cellID ?? "", "dy": web])
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        #if DEBUG
        if NativeGlassTestHarness.isEnabled, message.frameInfo.isMainFrame,
           let body = message.body as? [String: Any], body["debug"] as? String == "tap",
           let id = body["id"] as? String {
            (cells[id] as? InlineGlassCell)?.debugTap(); return
        }
        #endif
        guard message.frameInfo.isMainFrame, trusted(webView?.url),
              trusted(URL(string: "\(message.frameInfo.securityOrigin.protocol)://\(message.frameInfo.securityOrigin.host)")),
              let next = InlineGlassMessage.parse(message.body) else { return }
        render(next)
    }

    @discardableResult
    func render(_ next: InlineGlassMessage) -> [String]? {
        if next.documentID != documentID { suspend(); documentID = next.documentID }
        guard next.revision > revision else { return nil }
        revision = next.revision
        webWidth = next.width
        overlay.overrideUserInterfaceStyle = next.dark ? .dark : .light
        let surfaceTint = GlassColor.parse(next.surfaceTint)
        var live = Set<String>()
        var focusRequests: [(InlineGlassSearch, InlineGlassItem)] = []
        // Occlusion is web-owned: a full-screen contact picker may contain its own search,
        // but an actual dimmed overlay sends []/blocked immediately, before rasterization.
        let blocked = next.blocked == true || backgrounded || UIApplication.shared.applicationState == .background
        for item in blocked ? [] : next.items {
            guard !live.contains(item.id), let frame = item.frame(in: overlay.bounds, webWidth: next.width) else { continue }
            let existing = cells[item.id]
            let cell: InlineGlassControl
            if item.isPanel {
                // 머리 통유리 판(빌드 65+) — 판 하나에 그림·글·밑줄 탭
                let panel = existing as? InlineGlassPanel ?? InlineGlassPanel()
                panel.configure(item, scale: overlay.bounds.width / next.width)
                panel.surfaceTint = surfaceTint
                cell = panel
            } else if item.isSegments {
                // 알약 세그먼트(빌드 70+) — 유리 알약 한 장 + 칸
                let seg = existing as? InlineGlassSegments ?? InlineGlassSegments()
                seg.configure(item, scale: overlay.bounds.width / next.width)
                seg.surfaceTint = surfaceTint
                cell = seg
            } else if item.isSearch {
                let search = existing as? InlineGlassSearch ?? InlineGlassSearch()
                cell = search
                search.configure(item, scale: overlay.bounds.width / next.width)
                search.surfaceTint = surfaceTint
                focusRequests.append((search, item))
            } else {
                guard let spec = item.button else { continue }
                let button = existing as? InlineGlassCell ?? InlineGlassCell()
                let scale = overlay.bounds.width / next.width
                button.configure(spec, radius: item.radius.flatMap { $0.isFinite && $0 > 0 ? min($0 * scale, frame.height / 2) : nil },
                                 iconSize: item.iconSize.flatMap { $0.isFinite && $0 >= 12 && $0 <= 40 ? min($0 * scale, frame.height) : nil })
                button.scrollScale = scale
                cell = button
            }
            live.insert(item.id)
            let isNew = existing !== cell
            if isNew {
                existing?.retire()
                cells[item.id] = cell
                // 판은 맨 아래(다른 유리 단추가 그 위에 얹힌다)
                if cell is InlineGlassPanel { overlay.insertSubview(cell, at: 0) } else { overlay.addSubview(cell) }
                cell.onEvent = { [weak self] event in
                    self?.send(event)
                    if let type = event["type"] as? String, type == "focus" || type == "blur" {
                        DispatchQueue.main.async { self?.reportKeyboard() }
                    }
                }
            }
            // Never spring DOM geometry: scrolling/keyboard layout must remain hit-test exact.
            UIView.performWithoutAnimation {
                if cell.frame != frame { cell.frame = frame }
                cell.layoutIfNeeded()
            }
            if isNew { cell.appear() }
        }
        for id in Array(cells.keys) where !live.contains(id) { cells.removeValue(forKey: id)?.retire() }
        let ids = live.sorted()
        send(["type": "ack", "revision": revision, "ids": ids, "protocol": 2, "capabilities": Self.capabilities])
        for (search, item) in focusRequests { search.applyFocus(item) }
        return ids
    }

    private func send(_ event: [String: Any]) {
        guard let documentID, let webView, trusted(webView.url),
              let data = try? JSONSerialization.data(withJSONObject: [documentID, event]),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__onelineInlineGlass?.dispatch(...\(json))", completionHandler: nil)
    }

    func suspend() {
        cells.values.forEach { $0.retire() }; cells.removeAll()
        documentID = nil; revision = 0
    }
    @objc private func background() {
        backgrounded = true
        cells.values.forEach { $0.retire() }; cells.removeAll()
    }
    @objc private func foreground() {
        backgrounded = false
        send(["type": "reset"])
    }
}
