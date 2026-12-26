#if DEBUG
import AppKit

/// 개발 빌드의 시험 통로 — 이 프로그램 창만 찍고(화면 기록 허용이 필요 없다), 이 프로그램 창에만 누름 · 키를 보낸다.
/// 사장님 화면의 마우스 · 키보드 · 앞 창은 건드리지 않는다
enum DeskProbe {
    static func run(_ line: String, _ base: NSWindow?, _ dir: String, _ done: @escaping (String) -> Void) {
        // 시트가 붙어 있으면 그 창이 받는다(자리도 시트 왼쪽 위에서 잰다)
        var window = base
        if !line.hasPrefix("chrome"), !line.hasPrefix("back") { while let s = window?.attachedSheet { window = s } }
        let a = line.split(separator: " ").map(String.init)
        func num(_ i: Int) -> Double { i < a.count ? Double(a[i]) ?? 0 : 0 }
        switch a.first ?? "" {
        case "watchmenus": // 열리는 메뉴의 줄을 적고 곧 닫는다(사장님 화면에 남지 않게) — watchmenus [고를 이름]
            let want = a.dropFirst().joined(separator: " ")
            var token: NSObjectProtocol?
            var out = "안 열림"
            token = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { n in
                guard let m = n.object as? NSMenu else { return }
                RunLoop.main.add(Timer(timeInterval: 0.35, repeats: false) { _ in
                    m.update()
                    out = m.items.map { $0.isSeparatorItem ? "—" : $0.title + ($0.submenu.map { "{" + $0.items.map(\.title).joined(separator: ",") + "}" } ?? "") + ($0.isEnabled ? "" : "(꺼짐)") + ($0.isHidden ? "(숨김)" : "") }.joined(separator: " | ")
                    m.cancelTrackingWithoutAnimation()
                    if !want.isEmpty, let i = m.items.firstIndex(where: { $0.title == want }) { m.performActionForItem(at: i) }
                }, forMode: .common)
            }
            menuReport = { if let token { NotificationCenter.default.removeObserver(token) }; menuReport = nil; return out }
            done("")
        case "menureport": done(menuReport?() ?? "")
        case "popups": done(Popups.shared.tapFirst())
        case "click", "right": // click x y [번] — 창 왼쪽 위에서 잰 자리
            guard let w = window else { return done("창 없음") }
            let at = NSPoint(x: num(1), y: w.frame.height - num(2)), right = a[0] == "right"
            Task { @MainActor in
                for n in 1...max(1, Int(num(3))) {
                    for t in right ? [NSEvent.EventType.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp] { send(w, t, at, n); try? await Task.sleep(for: .milliseconds(50)) }
                }
                done("")
            }
        case "move": if let w = window { send(w, .mouseMoved, NSPoint(x: num(1), y: w.frame.height - num(2)), 0) }; done("")
        case "drag": // drag x y x2 y2
            guard let w = window else { return done("창 없음") }
            let p = NSPoint(x: num(1), y: w.frame.height - num(2)), q = NSPoint(x: num(3), y: w.frame.height - num(4))
            send(w, .leftMouseDown, p, 1)
            Task { @MainActor in
                for i in 1...16 { try? await Task.sleep(for: .milliseconds(16)); let k = CGFloat(i) / 16; send(w, .leftMouseDragged, NSPoint(x: p.x + (q.x - p.x) * k, y: p.y + (q.y - p.y) * k), 1) }
                send(w, .leftMouseUp, q, 1); done("")
            }
        case "wheel": // wheel x y 움직임
            guard let w = window, let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(num(3)), wheel2: 0, wheel3: 0) else { return done("창 없음") }
            let at = w.convertPoint(toScreen: NSPoint(x: num(1), y: w.frame.height - num(2)))
            e.location = CGPoint(x: at.x, y: (NSScreen.screens.first?.frame.height ?? 0) - at.y)
            e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(w.windowNumber))
            if let n = NSEvent(cgEvent: e) { w.sendEvent(n) }
            done("")
        case "key": // key 글자 [cmd,shift,…] — 글자 대신 return · esc · up · down · delete
            guard let w = window else { return done("창 없음") }
            var flags: NSEvent.ModifierFlags = []
            for m in (a.count > 2 ? a[2] : "").split(separator: ",") { switch m { case "cmd": flags.insert(.command); case "shift": flags.insert(.shift); case "alt": flags.insert(.option); case "ctrl": flags.insert(.control); default: break } }
            let codes: [String: UInt16] = ["return": 36, "esc": 53, "delete": 51, "up": 126, "down": 125, "tab": 48, "a": 0, "c": 8, "v": 9, "f": 3, "k": 40, "n": 45, "r": 15, "w": 13, "t": 17, "x": 7, "z": 6, "1": 18, "2": 19, "3": 20, "4": 21, "0": 29, "[": 33, "+": 24, "-": 27, ",": 43]
            fool(w)
            guard let code = codes[a.count > 1 ? a[1] : ""] else { return done("모르는 키") }
            for down in [true, false] {
                guard let c = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { continue }
                c.flags = CGEventFlags(rawValue: UInt64(flags.rawValue))
                guard let e = NSEvent(cgEvent: c) else { continue }
                if down, flags.contains(.command), NSApp.mainMenu?.performKeyEquivalent(with: e) == true { return done("메뉴가 받음") }
                if down, DeskKit.now?.rowKey(e) == true { return done("앞뒤 줄") }
                keyNow = e
                w.sendEvent(e)
                keyNow = nil
            }
            done("")
        case "menus":
            func walk(_ m: NSMenu, _ d: Int) -> [String] {
                m.update()
                return m.items.filter { !$0.isSeparatorItem && !$0.isHidden }.flatMap { i -> [String] in
                    var mods = ""
                    if i.keyEquivalentModifierMask.contains(.control) { mods += "⌃" }; if i.keyEquivalentModifierMask.contains(.option) { mods += "⌥" }
                    if i.keyEquivalentModifierMask.contains(.shift) { mods += "⇧" }; if i.keyEquivalentModifierMask.contains(.command) { mods += "⌘" }
                    let line = String(repeating: "  ", count: d) + i.title + (i.keyEquivalent.isEmpty ? "" : " [\(mods)\(i.keyEquivalent)]") + (i.isEnabled ? "" : " (꺼짐)")
                    return [line] + (i.submenu.map { walk($0, d + 1) } ?? [])
                }
            }
            done("\n" + (NSApp.mainMenu.map { walk($0, 0) } ?? []).joined(separator: "\n"))
        case "menu": // menu 이름 — 그 메뉴 줄을 누른다
            let name = line.dropFirst(5)
            func find(_ m: NSMenu) -> (NSMenu, Int)? { m.update(); for (i, x) in m.items.enumerated() { if x.title == name { return (m, i) }; if let s = x.submenu, let r = find(s) { return r } }; return nil }
            guard let (m, i) = NSApp.mainMenu.flatMap(find) else { return done("없음") }
            let ok = m.items[i].isEnabled
            if ok { m.performActionForItem(at: i) }
            done(ok ? "누름" : "꺼져 있음")
        case "wins":
            done(NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.map { "'\($0.title)'\($0.subtitle.isEmpty ? "" : "/" + $0.subtitle) \(Int($0.frame.width))x\(Int($0.frame.height)) 층\($0.level.rawValue)\($0.isKeyWindow ? " 앞" : "")" }.joined(separator: " | ") + " · 뱃지 \(NSApp.dockTile.badgeLabel ?? "없음")")
        case "occ": done(window.map { "보임 \($0.occlusionState.contains(.visible)) 자리 \(NSStringFromRect($0.frame)) 화면 \(NSScreen.screens.map { NSStringFromRect($0.frame) })" } ?? "창 없음")
        case "edge": // 화면 오른쪽 아래 귀퉁이에 몇 점만 걸쳐 둔다 — 사장님 화면을 가리지 않으면서 맥이 계속 그리게
            if let w = window, let s = NSScreen.screens.first?.frame { w.level = .floating; w.setFrameOrigin(NSPoint(x: s.maxX - 3, y: s.minY + 3 - w.frame.height + 3)); w.orderFrontRegardless() }
            done(window.map { NSStringFromRect($0.frame) } ?? "")
        case "chrome": // 앱이 스스로 그린 속(이름.png) 위에 맥이 그린 제목 · 도구 막대를 얹는다 — 창만 찍으면 Catalyst 의 속이 하얗게 나온다
            typealias Make = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
            let path = URL(fileURLWithPath: dir).appendingPathComponent("\(a[1]).png")
            guard let w = window, let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"), let inside = NSImage(contentsOf: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let frame = unsafeBitCast(f, to: Make.self)(.null, 1 << 3, UInt32(w.windowNumber), 1)?.takeRetainedValue(),
                  let c = CGContext(data: nil, width: inside.width, height: inside.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return done("못 얹음") }
            let all = CGRect(x: 0, y: 0, width: inside.width, height: inside.height)
            c.draw(inside, in: all)
            c.clip(to: CGRect(x: 0, y: all.height - 56 * w.backingScaleFactor, width: all.width, height: 56 * w.backingScaleFactor))
            c.setBlendMode(.multiply)
            c.draw(frame, in: all)
            if let im = c.makeImage(), let d = NSBitmapImageRep(cgImage: im).representation(using: .png, properties: [:]) { try? d.write(to: path) }
            done("")
        case "popshot": // 직접 그린 알림 판
            guard let p = NSApp.windows.first(where: { $0.title == "알림" && $0.isVisible }), let v = p.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return done("알림 없음") }
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(a[1]).png"))
            done("")
        case "close": window?.performClose(nil); done("")
        case "back": window?.orderBack(nil); done("")
        case "size": window?.setContentSize(NSSize(width: num(1), height: num(2))); done("")
        default: done("모르는 명령")
        }
    }
    /// 뒤에 있는 창은 첫 누름을 '앞으로 오기'로 삼킨다 — 사장님 앞 창을 빼앗지 않고 시험하려고, 이 프로그램에게만 '내가 앞'이라고 답하게 한다
    private static var menuReport: (() -> String)?
    /// 시험으로 보낸 키 — 앱 차례를 거치지 않아 currentEvent 에 안 잡힌다
    static var keyNow: NSEvent?
    private static weak var front: NSWindow?
    private static var fooled = false
    private static func fool(_ w: NSWindow) {
        front = w
        guard !fooled else { return }
        fooled = true
        func swap(_ c: AnyClass, _ s: Selector, _ f: @escaping (AnyObject) -> Bool) {
            if let m = class_getInstanceMethod(c, s) { method_setImplementation(m, imp_implementationWithBlock({ (o: AnyObject) in f(o) } as @convention(block) (AnyObject) -> Bool)) }
        }
        for s in ["isKeyWindow", "isMainWindow"] { swap(NSWindow.self, NSSelectorFromString(s)) { o in
            var w = front   // 시트가 붙었으면 그 시트가 앞 창이다
            while let x = w { if x === o { return true }; w = x.attachedSheet }
            return false
        } }
        swap(NSApplication.self, NSSelectorFromString("isActive")) { _ in true }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: w)
    }
    private static func send(_ w: NSWindow, _ t: NSEvent.EventType, _ at: NSPoint, _ n: Int) {
        fool(w)
        if let e = NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: n, pressure: t == .leftMouseDown ? 1 : 0) { NSApp.postEvent(e, atStart: false) }
    }
}
#endif
