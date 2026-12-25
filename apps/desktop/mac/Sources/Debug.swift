#if DEBUG
import AppKit
import ScreenCaptureKit
import WebKit

/// 개발용 — 이 파일은 DEBUG 빌드에만 들어간다(배포 빌드에는 명령 통로도 --url 도 없다).
///   --url http://localhost:3350      가짜 서버로 열기(localhost 만)
///   --seed 파일.js                    문서가 열리기 전에 돌릴 스크립트(가짜 로그인)
///   --downloads 폴더                  내려받는 곳
///   --control 폴더                    폴더/cmd 에 적힌 명령을 차례로 하고 폴더/log.txt 에 적는다(화면 캡처 = 이 프로그램 창만)
enum Debug {
    /// 앞에 있다고 칠까(nil = 진짜 상태대로) · 그때 '키 창'으로 칠 창
    static var front: Bool?
    static weak var keyWindow: NSWindow?
    private static var dir: URL?
    private static var queue: [String] = []
    private static var busy = false
    private static weak var desk: Desk?

    static func value(_ k: String) -> String? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: k), i + 1 < a.count else { return nil }
        return a[i + 1]
    }

    static func seed(_ c: WKUserContentController) {
        guard let f = value("--seed"), let js = try? String(contentsOfFile: f, encoding: .utf8) else { return }
        c.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    /// 다른 창에 가려져 있어도 그림을 그리게(캡처용) — 배포 빌드는 웹킷 기본대로 쉰다
    static func alwaysDraw(_ w: WKWebView) {
        let sel = Selector(("_setWindowOcclusionDetectionEnabled:"))
        if value("--control") != nil, w.responds(to: sel) { w.perform(sel, with: nil) }
    }

    static func log(_ s: String) {
        guard let dir else { return }
        let u = dir.appendingPathComponent("log.txt")
        let line = Data((s + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(line); try? h.close() } else { try? line.write(to: u) }
    }

    /// 명령 통로가 있으면 창을 앞으로 끌어내지 않고(다른 일을 방해하지 않게) 뒤에 띄운다
    static func start(_ d: Desk) -> Bool {
        guard let p = value("--control") else { return false }
        dir = URL(fileURLWithPath: p, isDirectory: true)
        desk = d
        front = true
        keyWindow = d.main.window
        d.main.window.orderFront(nil)
        d.refreshActive()
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in pump() }
        log("켜짐 \(App.version) · 창 \(NSApp.windows.filter(\.isVisible).count)")
        return true
    }

    private static func pump() {
        if let dir, queue.isEmpty {
            let f = dir.appendingPathComponent("cmd")
            if let s = try? String(contentsOf: f, encoding: .utf8) {
                try? FileManager.default.removeItem(at: f)
                queue = s.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") }
            }
        }
        guard !busy, !queue.isEmpty else { return }
        busy = true
        let c = queue.removeFirst()
        run(c) { r in
            log("> \(c)\(r.isEmpty ? "" : " → \(r)")")
            busy = false
        }
    }

    private static func pane(_ s: String) -> WebPane? {
        guard let desk else { return nil }
        switch s {
        case "list": return desk.main.list
        case "room": return desk.main.room
        case "cur": return desk.main.current
        case "login": return desk.main.panes.first { $0.role == .login }
        default: return s.hasPrefix("win:") ? desk.rooms.first { $0.key.hasPrefix(s.dropFirst(4)) }?.value.pane : nil
        }
    }

    private static func run(_ line: String, _ done: @escaping (String) -> Void) {
        guard let desk else { return done("") }
        let p = line.split(separator: " ", maxSplits: 1).map(String.init)
        let arg = p.count > 1 ? p[1] : ""
        switch p[0] {
        case "wait": DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(arg) ?? 500)) { done("") }
        case "front": front = arg == "on" ? true : arg == "off" ? false : nil; desk.refreshActive(); done("")
        case "key": // key main | key win:1111 | key none
            keyWindow = arg == "main" ? desk.main.window : arg.hasPrefix("win:") ? pane(arg)?.view.window : nil
            desk.refreshActive()
            NSApp.windows.forEach { $0.contentView?.superview?.needsDisplay = true }
            done(keyWindow?.title ?? "없음")
        case "type": // type 글 — 큰 창에서 지금 커서가 있는 칸에 친다(찾기 칸 확인용)
            let r = desk.main.window.firstResponder
            if let t = r as? NSTextView { t.insertText(arg, replacementRange: NSRange(location: NSNotFound, length: 0)) }
            done("커서 \(r.map { String(describing: type(of: $0)) } ?? "없음") · 주인 \((r as? NSTextView)?.delegate.map { String(describing: type(of: $0)) } ?? "")")
        case "frames": // frames room — 칸 · 웹뷰의 틀과 위쪽 여백
            guard let v = pane(arg) else { return done("없음") }
            var t = "칸 \(NSStringFromRect(v.view.frame)) 여백 \(v.view.safeAreaInsets.top) · 웹 \(NSStringFromRect(v.webView.frame)) 여백 \(v.webView.safeAreaInsets.top)"
            if #available(macOS 26.0, *) { t += " · 가려진 여백 \(v.webView.obscuredContentInsets.top)" }
            t += " · 창 \(NSStringFromRect(v.view.window?.contentLayoutRect ?? .zero)) · 레이어 \(NSStringFromRect(v.webView.layer?.frame ?? .zero)) · 틀에 맞춤 \(v.view.hasAmbiguousLayout)"
            var up = v.view.superview
            while let u = up { t += "\n    \(type(of: u)) \(NSStringFromRect(u.frame)) 여백 \(u.safeAreaInsets.top)"; up = u.superview }
            done(t)
        case "layers": // layers room 6 — 그 칸의 레이어 크기(깊이까지)
            let a = arg.split(separator: " ").map(String.init)
            var out: [String] = []
            func walk(_ l: CALayer, _ n: Int) {
                let nm = String(describing: type(of: l)) + (l.name.map { "(\($0))" } ?? "")
                out.append(String(repeating: "  ", count: n) + "\(nm) \(NSStringFromRect(l.frame)) b=\(NSStringFromRect(l.bounds))" + (l.masksToBounds ? " 자름" : "") + (l.mask != nil ? " 가면 \(NSStringFromRect(l.mask!.frame))" : "") + (l.isHidden ? " 숨음" : ""))
                if n < (Int(a.last ?? "") ?? 6) { l.sublayers?.forEach { walk($0, n + 1) } }
            }
            if let v = pane(a[0])?.view, let l = v.layer { walk(l, 0) }
            done("\n" + out.joined(separator: "\n"))
        case "esc": // esc win:1111 — 그 창에 진짜 키 신호로 Esc
            let w = pane(arg)?.view.window
            for t in [NSEvent.EventType.keyDown, .keyUp] {
                if let w, let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) { w.sendEvent(e) }
            }
            done(w == nil ? "창 없음" : "준비 \(pane(arg)?.ready == true)")
        case "say": Notifier.shared.show(NewMessage(roomId: "11111111-1111-4111-8111-111111111111", room: "프리티풀 사내", sender: "한데모", body: arg, count: 1, mention: false)); done("")
        case "tap": done(Popups.shared.tapFirst())
        case "go": if let s = Section(rawValue: arg) { desk.main.go(s) }; done(desk.main.section.rawValue)
        case "open": desk.openWindow(arg, name: ""); done("")
        case "settings": desk.showSettings(); done("")
        case "install": Updater.shared.install(); done("")
        case "close": desk.main.window.performClose(nil); done("보임 \(desk.main.window.isVisible)")
        case "reopen": _ = desk.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false); done("보임 \(desk.main.window.isVisible)")
        case "size":
            let n = arg.split(separator: " ").compactMap { Double($0) }
            if n.count == 2 { desk.main.window.setContentSize(NSSize(width: n[0], height: n[1])) }
            done("")
        case "menu":
            func find(_ m: NSMenu) -> (NSMenu, Int)? {
                for (i, it) in m.items.enumerated() { if it.title == arg { return (m, i) }; if let s = it.submenu, let r = find(s) { return r } }
                return nil
            }
            guard let (m, i) = NSApp.mainMenu.flatMap(find) else { return done("없음") }
            m.update()
            let ok = m.items[i].isEnabled
            if ok { m.performActionForItem(at: i) }
            done(ok ? "누름" : "꺼져 있음")
        case "click": // click room 300 200 [2]
            let a = arg.split(separator: " ").map(String.init)
            guard a.count >= 3, let v = pane(a[0])?.webView, let w = v.window, let x = Double(a[1]), let y = Double(a[2]) else { return done("못 누름") }
            let at = v.convert(NSPoint(x: x, y: v.isFlipped ? y : v.bounds.height - y), to: nil)
            for n in 1...(a.count > 3 ? Int(a[3]) ?? 1 : 1) {
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: n, pressure: 1) { w.sendEvent(e) }
                }
            }
            done("")
        case "js":
            let a = arg.split(separator: " ", maxSplits: 1).map(String.init)
            guard a.count == 2, let w = pane(a[0])?.webView else { return done("칸 없음") }
            w.callAsyncJavaScript(a[1], arguments: [:], in: nil, in: .page) { r in
                switch r { case .success(let v): done("\(v)"); case .failure(let e): done("오류 \((e as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? e)") }
            }
        case "state":
            let wins = NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.map { "\($0.title)\($0.subtitle.isEmpty ? "" : "/" + $0.subtitle)[\(Int($0.frame.width))x\(Int($0.frame.height))\($0.level == .floating ? " 위" : "")\($0.isKeyWindow ? " 키" : "")]" }
            done("메뉴 \(desk.main.section.rawValue) · 보이는 메뉴 \(desk.main.rail.visible.map(\.rawValue)) · 뱃지 \(NSApp.dockTile.badgeLabel ?? "없음") · 창 \(wins) · 방 \(desk.main.roomId ?? "없음") · 로그인 \(desk.signedIn) · 이름 \(desk.userName) · 알림 \(Notifier.shared.state) · 글자 \(Prefs.zoom)")
        case "shot": shoot(arg, done)
        case "quit": done(""); DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
        default: done("모르는 명령")
        }
    }

    /// 이 프로그램 창만 찍는다(ScreenCaptureKit 의 '내 프로세스만' — 화면 기록 허용이 필요 없다)
    private static func shoot(_ name: String, _ done: @escaping (String) -> Void) {
        guard #available(macOS 14.4, *), let dir else { return done("못 찍음") }
        SCShareableContent.getCurrentProcessShareableContent { content, e in
            guard let content else { DispatchQueue.main.async { done("못 찍음 \(e?.localizedDescription ?? "")") }; return }
            let mine = DispatchQueue.main.sync { NSApp.windows.filter { $0.isVisible && $0.frame.height > 60 && ($0.level.rawValue < NSWindow.Level.statusBar.rawValue || $0.title == "알림") }.map { (CGWindowID($0.windowNumber), $0.title, $0.backingScaleFactor) } }
            let g = DispatchGroup()
            var out: [String] = []
            let lock = NSLock()
            for (i, m) in mine.enumerated() {
                guard let w = content.windows.first(where: { $0.windowID == m.0 }) else { continue }
                let c = SCStreamConfiguration()
                c.width = Int(w.frame.width * m.2)
                c.height = Int(w.frame.height * m.2)
                c.showsCursor = false
                g.enter()
                SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: c) { im, e in
                    defer { g.leave() }
                    guard let im, let d = NSBitmapImageRep(cgImage: im).representation(using: .png, properties: [:]) else { lock.lock(); out.append("실패 \(e?.localizedDescription ?? "")"); lock.unlock(); return }
                    let f = "\(name)\(mine.count > 1 ? "-\(i)" : "").png"
                    try? d.write(to: dir.appendingPathComponent(f))
                    lock.lock(); out.append("\(f)(\(m.1))"); lock.unlock()
                }
            }
            g.notify(queue: .main) { done(out.joined(separator: ", ")) }
        }
    }
}

/// 개발용 창 — 사용자의 화면을 빼앗지 않고도 '앞에 있는 창' 모양·동작을 본다
class DeskWindow: NSWindow {
    private var pretend: Bool { Debug.front == true && Debug.keyWindow === self }
    override var isKeyWindow: Bool { pretend || super.isKeyWindow }
    override var isMainWindow: Bool { pretend || super.isMainWindow }
    @objc func _hasActiveAppearance() -> Bool { pretend || super.isKeyWindow }
    @objc func _hasKeyAppearance() -> Bool { pretend || super.isKeyWindow }
}
#else
import AppKit
typealias DeskWindow = NSWindow
#endif
