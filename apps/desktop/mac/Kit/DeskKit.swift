import AppKit
import CryptoKit
import Security
import ServiceManagement

@objc(DeskKit) final class DeskKit: NSObject, DeskKitAPI {
    private weak var host: DeskHost?
    private var status: StatusItem?
    private var awake: NSObjectProtocol?

    #if DEBUG
    static weak var now: DeskKit?
    #endif
    private var rowWatch: Any?
    /// ↑ ↓ — 그냥 두면 왼쪽 메뉴의 스크롤이 먼저 먹는다
    func rowKey(_ e: NSEvent) -> Bool {
        if e.keyCode == 53, e.window?.isSheet != true, e.window?.attachedSheet == nil { return host?.deskEscape() ?? false }
        guard e.keyCode == 125 || e.keyCode == 126, e.modifierFlags.isDisjoint(with: [.command, .shift, .option, .control]), e.window?.isSheet != true, e.window?.attachedSheet == nil else { return false }
        return host?.deskRow(e.keyCode == 125 ? 1 : -1) ?? false
    }
    func start(_ host: DeskHost) {
        self.host = host
        #if DEBUG
        Self.now = self
        #endif
        rowWatch = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.rowKey(e) == true ? nil : e }
        NSApp.appearance = NSAppearance(named: .aqua)   // 화면은 늘 밝다
        NSWindow.allowsAutomaticWindowTabbing = false
        status = StatusItem(host)
        Popups.shared.onOpen = { [weak self] in self?.front(); self?.host?.deskRoom($0) }
        // 창을 닫아 둬도 새 글을 읽게 — 맥이 이 프로그램을 재우지 않게 한다
        awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "새 메시지 받기")
        let center = NotificationCenter.default
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in DispatchQueue.main.async { self?.host?.deskFocus() } }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.host?.deskWoke() }
    }

    func badge(_ n: Int) {
        NSApp.dockTile.badgeLabel = n > 0 ? (n > 300 ? "300+" : "\(n)") : nil
        status?.show(n)
    }
    func popup(room: String, title: String, sub: String, body: String, sound: Bool) { Popups.shared.show(room: room, title: title, sub: sub, body: body, sound: sound) }
    func clearPopups(_ room: String?) { if let room { Popups.shared.clear(room) } else { Popups.shared.clearAll() } }

    // MARK: 창

    /// UIWindow 를 담고 있는 맥 창
    private func window(_ ui: NSObject) -> NSWindow? {
        let sel = NSSelectorFromString("hostWindowForUIWindow:")
        guard let d = NSApp.delegate as? NSObject, d.responds(to: sel), let box = d.perform(sel, with: ui)?.takeUnretainedValue() as? NSObject else { return nil }
        if let w = box as? NSWindow { return w }
        let inner = NSSelectorFromString("attachedWindow")
        return box.responds(to: inner) ? box.perform(inner)?.takeUnretainedValue() as? NSWindow : nil
    }
    var isActive: Bool { NSApp.isActive }
    func isKey(_ ui: NSObject) -> Bool {
        var w = window(ui)
        while let x = w { if x.isKeyWindow { return true }; w = x.attachedSheet }   // 시트가 앞이면 그 시트가 붙은 창이 앞이다
        return false
    }
    private var spotAt: (NSWindow, CGRect, () -> Void)?, spotWatch: Any?, spotDown = false
    func spot(_ ui: NSObject, _ rect: CGRect, _ tap: (() -> Void)?) {
        spotAt = tap.flatMap { t in window(ui).map { ($0, rect, t) } }
        guard spotWatch == nil, spotAt != nil else { return }
        spotWatch = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] e in
            guard let self, let (w, r, go) = self.spotAt, e.window === w, w.attachedSheet == nil else { return e }
            let on = r.contains(CGPoint(x: e.locationInWindow.x, y: w.frame.height - e.locationInWindow.y))
            if e.type == .leftMouseDown { self.spotDown = on; return on ? nil : e }
            guard self.spotDown else { return e }
            self.spotDown = false
            if on { go() }
            return nil
        }
    }
    func float(_ ui: NSObject, _ on: Bool) { window(ui)?.level = on ? .floating : .normal }
    func rescue(_ ui: NSObject) {
        guard let w = window(ui), !NSScreen.screens.contains(where: { $0.visibleFrame.intersection(w.frame).width > 120 && $0.visibleFrame.intersection(w.frame).height > 60 }) else { return }
        w.center()
    }
    /// 지금 처리 중인 키에 눌려 있던 Shift — 빨리 쳐서 손을 이미 뗐어도 그 키 기준으로 본다
    var shift: Bool {
        #if DEBUG
        if let e = DeskProbe.keyNow { return e.modifierFlags.contains(.shift) }
        #endif
        if let e = NSApp.currentEvent, e.type == .keyDown { return e.modifierFlags.contains(.shift) }
        return NSEvent.modifierFlags.contains(.shift)
    }
    func keep(_ file: URL, name: String, folder: URL) -> URL? {
        let fm = FileManager.default, ns = name.replacingOccurrences(of: "/", with: "-") as NSString
        var to = folder.appendingPathComponent(ns as String), n = 1
        while fm.fileExists(atPath: to.path), n < 1000 {
            let base = ns.deletingPathExtension, ext = ns.pathExtension
            to = folder.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        guard (try? fm.copyItem(at: file, to: to)) != nil else { return nil }
        // 실행 파일이면 맥이 열기 전에 확인하게
        var v = URLResourceValues()
        v.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String, kLSQuarantineAgentNameKey as String: "프리티풀 어드민"]
        try? to.setResourceValues(v)
        DistributedNotificationCenter.default().post(name: Notification.Name("com.apple.DownloadFileFinished"), object: to.resolvingSymlinksInPath().path)
        return to
    }
    func reveal(_ file: URL) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    func front() { NSApp.activate(ignoringOtherApps: true) }
    func quit() { NSApp.terminate(nil) }
    func hide() { NSApp.hide(nil) }
    var startedByLogin: Bool { NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem }

    // MARK: 자동 시작

    func loginItem() -> Int { switch SMAppService.mainApp.status { case .enabled: 1; case .requiresApproval: 2; default: 0 } }
    func setLoginItem(_ on: Bool) -> String? {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; return nil }
        catch { return on ? "자동 시작을 켜지 못했어요. 프로그램을 '응용 프로그램' 폴더로 옮긴 뒤 다시 켜 주세요." : "자동 시작을 끄지 못했어요. 맥 설정의 로그인 항목에서 꺼 주세요." }
    }
    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }

    // MARK: 새 판으로 바꾸기

    var canReplace: Bool {
        let p = Bundle.main.bundleURL, files = FileManager.default
        // 받은 그대로 다운로드 폴더에서 열면 맥이 숨은 자리에서 돌린다
        return !p.path.contains("/AppTranslocation/") && files.isWritableFile(atPath: p.deletingLastPathComponent().path) && files.isWritableFile(atPath: p.path)
    }
    /// 확인 → 풀기 → 다시 확인 → 바꿔 끼우기 → 다시 켜기. 안 되면 까닭(한국어)
    func swap(zip: URL, work: URL, size: Int, sha256: String, version: String) -> String? {
        let bad = "받은 파일이 온전하지 않아 바꾸지 않았어요. 잠시 뒤 다시 해 주세요."
        guard let data = try? Data(contentsOf: zip, options: .mappedIfSafe), data.count == size,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else { return bad }
        let out = work.appendingPathComponent("out", isDirectory: true)
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path]) == 0,
              let app = (try? FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" }),
              let b = Bundle(url: app), b.bundleIdentifier == Bundle.main.bundleIdentifier,
              b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version, Self.sealed(app) else { return bad }
        let here = Bundle.main.bundleURL
        do { _ = try FileManager.default.replaceItemAt(here, withItemAt: app, backupItemName: "프리티풀 어드민 이전.app", options: []) }
        catch { return "프로그램을 바꾸지 못했어요. 내려받기 화면에서 새로 받아 주세요." }
        try? FileManager.default.removeItem(at: work)
        // 내가 다 꺼진 다음 새 판을 연다
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"", "sh", String(ProcessInfo.processInfo.processIdentifier), here.path]
        do { try p.run() } catch { return "새 버전으로 바꿨어요. 프로그램을 껐다 켜 주세요." }
        DispatchQueue.main.async { NSApp.terminate(nil) }
        return nil
    }
    /// 서명(봉인)이 온전한가 — 파일이 하나라도 바뀌었으면 거짓
    private static func sealed(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), nil) == errSecSuccess
    }
    private func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    func debug(_ command: String, _ window: NSObject?, _ dir: String, _ done: @escaping (String) -> Void) {
        #if DEBUG
        DeskProbe.run(command, window.flatMap { self.window($0) }, dir, done)
        #else
        done("")
        #endif
    }
}

/// 메뉴 막대 오른쪽 아이콘 + 안 읽은 수
final class StatusItem: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private weak var host: DeskHost?

    init(_ host: DeskHost) {
        self.host = host
        super.init()
        item.autosaveName = "desk"
        item.button?.image = Self.mark
        item.button?.imagePosition = .imageLeading
        item.button?.setAccessibilityLabel("프리티풀 어드민")
        let m = NSMenu()
        m.delegate = self
        item.menu = m
    }
    func show(_ n: Int) {
        item.button?.title = n > 0 ? " \(n > 300 ? "300+" : "\(n)")" : ""
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        item.button?.toolTip = n > 0 ? "안 읽은 글 \(n)개" : "프리티풀 어드민"
    }
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        for line in host?.deskMenu() ?? [] {
            guard line.count == 3, !line[0].isEmpty else { m.addItem(.separator()); continue }
            let i = NSMenuItem(title: line[0], action: #selector(pick(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = line[1]
            i.state = line[2] == "1" ? .on : .off
            m.addItem(i)
        }
        m.addItem(.separator())
        m.addItem(NSMenuItem(title: "프리티풀 어드민 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
    }
    @objc private func pick(_ i: NSMenuItem) {
        guard let what = i.representedObject as? String else { return }
        if what != "mute" { NSApp.activate(ignoringOtherApps: true) }
        host?.deskDo(what)
    }

    /// 프리티풀 F — 메뉴 막대용 한 색 그림
    static let mark: NSImage = {
        let im = NSImage(size: NSSize(width: 15, height: 18), flipped: true) { _ in
            let k: CGFloat = 16.0 / 773
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: 1 + (x - 319) * k * 1.06 + 2, y: 1 + (y - 126) * k) }
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let c = p(409, 216), r = 90 * k * 1.1
            NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
            let f = NSBezierPath()
            f.lineWidth = 132 * k
            f.lineCapStyle = .round
            f.lineJoinStyle = .round
            f.move(to: p(421, 833))
            f.line(to: p(421, 520))
            f.curve(to: p(636, 379), controlPoint1: p(421, 425), controlPoint2: p(505, 379))
            f.move(to: p(421, 560))
            f.curve(to: p(602, 634), controlPoint1: p(435, 612), controlPoint2: p(510, 634))
            f.stroke()
            return true
        }
        im.isTemplate = true
        return im
    }()
}
