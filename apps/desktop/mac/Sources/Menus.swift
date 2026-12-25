import AppKit

/// 메뉴 막대 — 전부 한국어
enum Menus {
    static func build(_ d: Desk) -> NSMenu {
        let bar = NSMenu()

        let app = NSMenu(title: App.name)
        add(app, "\(App.name)에 관하여", #selector(Desk.about(_:)), to: d)
        add(app, "새 버전 확인…", #selector(Desk.checkUpdate(_:)), to: d)
        app.addItem(.separator())
        add(app, "설정…", #selector(Desk.openSettings(_:)), ",", to: d)
        app.addItem(.separator())
        let services = NSMenu(title: "서비스")
        let si = NSMenuItem(title: "서비스", action: nil, keyEquivalent: "")
        si.submenu = services
        app.addItem(si)
        NSApp.servicesMenu = services
        app.addItem(.separator())
        add(app, "\(App.name) 가리기", #selector(NSApplication.hide(_:)), "h")
        add(app, "기타 가리기", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        add(app, "모두 보기", #selector(NSApplication.unhideAllApplications(_:)))
        app.addItem(.separator())
        add(app, "\(App.name) 종료", #selector(NSApplication.terminate(_:)), "q")
        put(bar, app)

        let file = NSMenu(title: "파일")
        add(file, "새 채팅", #selector(Desk.newChat(_:)), "n", to: d)
        add(file, "이 톡방을 새 창으로", #selector(Desk.openOut(_:)), "n", [.command, .shift], to: d)
        file.addItem(.separator())
        add(file, "닫기", #selector(NSWindow.performClose(_:)), "w")
        put(bar, file)

        let edit = NSMenu(title: "편집")
        add(edit, "실행 취소", Selector(("undo:")), "z")
        add(edit, "실행 복귀", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        add(edit, "오려두기", #selector(NSText.cut(_:)), "x")
        add(edit, "복사하기", #selector(NSText.copy(_:)), "c")
        add(edit, "붙여넣기", #selector(NSText.paste(_:)), "v")
        add(edit, "모두 선택", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        add(edit, "톡방 찾기", #selector(Desk.find(_:)), "k", to: d)
        add(edit, "대화 내용 검색", #selector(Desk.searchRoom(_:)), "f", to: d)
        put(bar, edit)

        let view = NSMenu(title: "보기")
        for (i, s) in Section.allCases.enumerated() {
            add(view, s.title, #selector(Desk.openSection(_:)), "\(i + 1)", to: d).representedObject = s.rawValue
        }
        view.addItem(.separator())
        add(view, "새로 고침", #selector(Desk.reload(_:)), "r", to: d)
        add(view, "글자 크게", #selector(Desk.zoomIn(_:)), "+", to: d)
        let plus = add(view, "글자 크게", #selector(Desk.zoomIn(_:)), "=", to: d) // ⌘= 도 같은 일(보이지는 않게)
        plus.isHidden = true
        plus.allowsKeyEquivalentWhenHidden = true
        add(view, "글자 작게", #selector(Desk.zoomOut(_:)), "-", to: d)
        add(view, "원래 크기", #selector(Desk.zoomReset(_:)), "0", to: d)
        view.addItem(.separator())
        add(view, "전체 화면 시작", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        put(bar, view)

        let win = NSMenu(title: "창")
        add(win, "최소화", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(win, "확대/축소", #selector(NSWindow.performZoom(_:)))
        win.addItem(.separator())
        add(win, "늘 위에 두기", #selector(Desk.pinWindow(_:)), "t", [.command, .option], to: d)
        add(win, "톡방 창 열기", #selector(Desk.openMain(_:)), "0", [.command, .option], to: d)
        win.addItem(.separator())
        add(win, "모두 앞으로 가져오기", #selector(NSApplication.arrangeInFront(_:)))
        put(bar, win)
        NSApp.windowsMenu = win

        let help = NSMenu(title: "도움말")
        add(help, "\(App.name) 도움말", #selector(Desk.openHelp(_:)), "?", to: d)
        put(bar, help)
        NSApp.helpMenu = help
        return bar
    }

    @discardableResult
    private static func add(_ m: NSMenu, _ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, to target: AnyObject? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { i.keyEquivalentModifierMask = mods }
        i.target = target
        m.addItem(i)
        return i
    }
    private static func put(_ bar: NSMenu, _ m: NSMenu) {
        let i = NSMenuItem(title: m.title, action: nil, keyEquivalent: "")
        i.submenu = m
        bar.addItem(i)
    }
}

/// 메뉴 막대(화면 맨 위 오른쪽) 아이콘 — 안 읽은 수. 창을 닫아도 남아 있다.
final class StatusItem: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private unowned let desk: Desk

    init(desk: Desk) {
        self.desk = desk
        super.init()
        item.autosaveName = "desk"
        item.button?.image = Self.mark
        item.button?.imagePosition = .imageLeading
        item.button?.setAccessibilityLabel(App.name)
        let m = NSMenu()
        m.delegate = self
        item.menu = m
    }

    func show(_ n: Int) {
        item.button?.title = n > 0 ? " \(n > 300 ? "300+" : "\(n)")" : ""
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        item.button?.toolTip = n > 0 ? "안 읽은 글 \(n)개" : App.name
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ s: Selector, _ v: String? = nil) {
            let i = NSMenuItem(title: t, action: s, keyEquivalent: "")
            i.target = desk
            i.representedObject = v
            m.addItem(i)
        }
        if desk.signedIn {
            for s in desk.main.rail.visible { add(s == .talk && desk.unread > 0 ? "\(s.title)  (안 읽은 글 \(desk.unread)개)" : s.title, #selector(Desk.openSection(_:)), s.rawValue) }
        } else { add("\(App.name) 열기", #selector(Desk.openMain(_:))) }
        m.addItem(.separator())
        add("새 글 알림", #selector(Desk.muteAll(_:)))
        add("설정…", #selector(Desk.openSettings(_:)))
        if let v = desk.main.rail.update { add("새 버전 \(v) 업데이트…", #selector(Desk.checkUpdate(_:))) }
        m.addItem(.separator())
        let q = NSMenuItem(title: "\(App.name) 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        m.addItem(q)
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
