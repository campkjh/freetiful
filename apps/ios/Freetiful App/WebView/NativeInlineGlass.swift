import UIKit
import WebKit

// 프리티풀 이식(261208): 원라인 OnelineApp-iOS WebView/NativeInlineGlass.swift(빌드 67) 그대로 — 믿는 도메인만 FreetifulGlassTrust.
// 웹 = apps/web/src/office/freetiful/InlineGlass.tsx(사내 화면에서만 붙는다 · 떠나면 items:[] 로 거둔다).

final class NativeInlineGlass: NSObject, WKScriptMessageHandler {
    static let handlerName = "onelineInlineGlass"
    static let capabilities = ["search", "button", "shield", "panel", "searchFilters", "segments"]
    private weak var webView: WKWebView?
    private let overlay = GlassPassThroughView()
    private var cells: [String: InlineGlassControl] = [:]
    private var documentID: String?
    private var revision = 0
    private var backgrounded = false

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
    }

    private func trusted(_ url: URL?) -> Bool { FreetifulGlassTrust.isTrusted(url) }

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
                cell.onEvent = { [weak self] event in self?.send(event) }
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
