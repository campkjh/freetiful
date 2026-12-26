#if DEBUG
import UIKit

/// 개발 빌드의 시험 통로(배포 빌드에는 없다) — `--control 폴더` : 폴더/cmd 의 명령을 차례로 하고 폴더/log.txt 에 적는다
@MainActor
enum MacDebug {
    private static var dir = ""
    private static var queue: [String] = []
    private static var busy = false
    /// 시험할 때 '앞에 있는 창'으로 칠 것 — 진짜 앞 창은 사장님이 쓰던 그대로 둔다
    static weak var front: UIWindow?
    static var on: Bool { !dir.isEmpty }

    static func start() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--control"), i + 1 < a.count else { return }
        dir = a[i + 1]
        RunLoop.main.add(Timer(timeInterval: 0.15, repeats: true) { _ in MainActor.assumeIsolated { pump() } }, forMode: .common)
        log("켜짐 \(MacUpdater.version)")
    }
    static func quiet(_ w: UIWindow) {
        guard on else { return }
        if front == nil { front = w }
        DispatchQueue.main.async { MacDesk.shared.kit?.debug("back", w, dir) { _ in } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { MacFocus.shared.update() }
    }
    static func log(_ s: String) {
        guard on else { return }
        let u = URL(fileURLWithPath: dir).appendingPathComponent("log.txt"), line = Data((s + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(line); try? h.close() } else { try? line.write(to: u) }
    }
    private static func pump() {
        if queue.isEmpty, let s = try? String(contentsOfFile: dir + "/cmd", encoding: .utf8) {
            try? FileManager.default.removeItem(atPath: dir + "/cmd")
            queue = s.split(separator: "\n").map(String.init)
        }
        guard !busy, !queue.isEmpty else { return }
        busy = true
        let c = queue.removeFirst()
        run(c) { r in log("> \(c)\(r.isEmpty ? "" : " → \(r)")"); busy = false }
    }
    /// 창 고르기 — win main | win page | win settings (다음 명령들이 그 창에)
    private static var target: UIWindow? { front }

    private static func run(_ line: String, _ done: @escaping (String) -> Void) {
        let p = line.split(separator: " ", maxSplits: 1).map(String.init), arg = p.count > 1 ? p[1] : ""
        switch p[0] {
        case "wait": DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(arg) ?? 500)) { done("") }
        case "win":
            front = MacWindows.all.first { s in switch arg { case "main": s is MacMainScene; case "settings": s is MacSettingsScene; default: (s as? MacPageScene).map { arg == "page" || $0.path.hasSuffix(arg) } ?? false } }?.window
            MacFocus.shared.update(); done(front == nil ? "없음" : "")
        case "none": front = nil; MacFocus.shared.update(); done("")
        case "pick": FTNav.shared.root?.pick(arg); done("")
        case "open": FTNav.shared.open(link: arg); done("")
        case "room": MacWindows.room(arg); done("")
        case "settings": MacWindows.settings(); done("")
        case "page": MacWindows.open(path: arg, title: AdMenu.groups.flatMap(\.items).first { $0.path == arg }?.title ?? ""); done("")
        case "mainwin": MacWindows.main(); done("")
        case "type":
            guard let r = (sheet ?? target).flatMap({ responder($0) }) else { return done("입력칸 없음") }
            for ch in arg { r.insertText(String(ch)) }
            done("")
        case "drop", "files", "image": // 끌어 놓기 · 파일 붙여넣기 · 그림 붙여넣기(사장님 클립보드는 건드리지 않는다) — 여러 개는 | 로
            guard let field = target.flatMap({ chatField($0) }) else { return done("글칸 없음") }
            let urls = arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }
            var r: UIResponder? = field
            while r != nil, !(r is OtRoomController) { r = r?.next }
            switch p[0] {
            case "drop": (r as? OtRoomController)?.macHands.take(urls.map { NSItemProvider(object: $0 as NSURL) })
            case "files": field.onPasteFiles?(urls)
            default: field.onPasteImages?(urls.compactMap { UIImage(contentsOfFile: $0.path) })
            }
            done("")
        case "tap": // tap 이름 — 읽어 주기 이름으로 찾아 누를 자리를 알려 주고 누른다
            guard let w = target, let f = find(w, arg) else { return done("없음") }
            let top = w.convert(CGPoint(x: f.midX, y: f.midY), from: nil)
            MacDesk.shared.kit?.debug("click \(Int(top.x)) \(Int(top.y)) 1", w, dir) { r in done("\(Int(top.x)),\(Int(top.y)) \(r)") }
        case "views": // views 깊이
            var out: [String] = []
            func walk(_ v: UIView, _ d: Int) {
                out.append(String(repeating: " ", count: d) + "\(String(describing: type(of: v)).prefix(60)) \(NSCoder.string(for: v.frame))\(v.safeAreaInsets == .zero ? "" : " 안전 \(Int(v.safeAreaInsets.top)),\(Int(v.safeAreaInsets.left))")\(v.isHidden ? " 숨김" : "")\(v.alpha < 1 ? " 투명\(v.alpha)" : "")")
                if d < (Int(arg) ?? 8) { v.subviews.forEach { walk($0, d + 1) } }
            }
            if let w = target { walk(w, 0) }
            done("\n" + out.joined(separator: "\n"))
        case "shot":
            guard let w = target, let scene = w.windowScene else { return done("창 없음") }
            if let v = sheet { // 붙은 시트는 따로 그린다(맥에서는 다른 창이다)
                let im = UIGraphicsImageRenderer(bounds: v.bounds).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
                try? im.pngData()?.write(to: URL(fileURLWithPath: dir + "/\(arg).png"))
                return done("시트 \(NSCoder.string(for: v.frame)) 같은 창 \(v.window === w)")
            }
            let im = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in for x in scene.windows where !x.isHidden { x.drawHierarchy(in: x.frame, afterScreenUpdates: true) } }
            try? im.pngData()?.write(to: URL(fileURLWithPath: dir + "/\(arg).png"))
            MacDesk.shared.kit?.debug("chrome \(arg)", w, dir, done)
        case "bar": done(target?.windowScene?.titlebar?.toolbar.map { t in t.items.map { "\($0.itemIdentifier.rawValue)(\($0.label)\($0.isVisible ? "" : " 안보임"))" }.joined(separator: " · ") } ?? "없음")
        case "views": // views 깊이
            var out: [String] = []
            func walk(_ v: UIView, _ d: Int) {
                out.append(String(repeating: " ", count: d) + "\(String(describing: type(of: v)).prefix(60)) \(NSCoder.string(for: v.frame))\(v.isHidden ? " 숨김" : "")\(v.alpha < 1 ? " 투명\(v.alpha)" : "")")
                if d < (Int(arg) ?? 8) { v.subviews.forEach { walk($0, d + 1) } }
            }
            if let w = target { walk(w, 0) }
            done("\n" + out.joined(separator: "\n"))
        case "scroll": // scroll 만큼 — 가장 큰 스크롤 칸을 그만큼 내린다(뒤에 있는 창에는 휠이 안 간다)
            var best: UIScrollView?
            func look(_ v: UIView) {
                guard !v.isHidden, v.alpha > 0.02 else { return }
                if let s = v as? UIScrollView, s.contentSize.height > s.bounds.height + 1, s.bounds.width * s.bounds.height > (best.map { $0.bounds.width * $0.bounds.height } ?? 0) { best = s }
                v.subviews.forEach(look)
            }
            if let w = target { look(w) }
            guard let s = best else { return done("내릴 것 없음") }
            let most = s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height
            s.setContentOffset(CGPoint(x: s.contentOffset.x, y: min(max(-s.adjustedContentInset.top, s.contentOffset.y + (Double(arg) ?? 0)), most)), animated: false)
            done("\(Int(s.contentOffset.y)) / \(Int(most))")
        case "find": // 도구 막대 찾기 칸 — 창 그림에는 안 찍혀서 따로 본다
            let f = MacFindField.shared
            let im = UIGraphicsImageRenderer(bounds: f.bounds).image { _ in f.drawHierarchy(in: f.bounds, afterScreenUpdates: true) }
            try? im.pngData()?.write(to: URL(fileURLWithPath: dir + "/\(arg).png"))
            done("창 \(f.window != nil) 숨김 \(f.isHidden) 투명 \(f.alpha) 자리 \(NSCoder.string(for: f.frame)) 창에서 \(NSCoder.string(for: f.convert(f.bounds, to: nil))) 글 \(f.subviews.compactMap { ($0 as? UITextField)?.attributedPlaceholder?.string }.joined())")
        case "self": // 앱이 스스로 그린 그림(창 캡처가 안 될 때 견줘 보기)
            guard let w = target else { return done("창 없음") }
            let im = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
            try? im.pngData()?.write(to: URL(fileURLWithPath: dir + "/\(arg).png")); done("")
        case "tree": done("\n" + ((sheet ?? target).map { labels($0) } ?? []).joined(separator: "\n"))
        case "where":
            let r = FTNav.shared.root, l = FTLayout.shared
            done("칸 \(r?.tabs.selected ?? "-") · 위에 \((r?.main.viewControllers.count ?? 1) - 1) · 상세 \(r?.tabs.page?.detailScreens.count ?? 0) · 방 \(MacWindows.mainRoom ?? "-") · 읽는 방 \(OtStore.shared.openId ?? "-") · 폭 \(Int(l.width)) 두 칸 \(l.isWide) · 창 \(MacWindows.all.count) · 안전 \(r?.main.view.safeAreaInsets ?? .zero) · 상태 \(target?.windowScene?.activationState.rawValue ?? -9) 앱 \(UIApplication.shared.applicationState.rawValue) · 배율 \(target?.screen.scale ?? 0) · 꼴 \(UIDevice.current.userInterfaceIdiom.rawValue)")
        default: MacDesk.shared.kit?.debug(line, target, dir, done) ?? done("묶음 없음")
        }
    }
    private static var sheet: UIView? {
        var top = target?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top?.presentingViewController == nil ? nil : top?.view
    }
    private static func chatField(_ v: UIView) -> ChatField? {
        if let f = v as? ChatField { return f }
        for s in v.subviews { if let hit = chatField(s) { return hit } }
        return nil
    }
    private static func responder(_ v: UIView) -> (UIResponder & UIKeyInput)? {
        if v.isFirstResponder, let k = v as? UIResponder & UIKeyInput { return k }
        for s in v.subviews { if let hit = responder(s) { return hit } }
        return nil
    }
    private static func nodes(_ root: UIView) -> [(String, CGRect)] {
        var out: [(String, CGRect)] = [], seen = Set<ObjectIdentifier>()
        func walk(_ o: NSObject, _ d: Int) {
            guard d < 90, out.count < 900, seen.insert(ObjectIdentifier(o)).inserted, !o.accessibilityElementsHidden else { return }
            if let v = o as? UIView, v.isHidden || v.alpha < 0.02 { return }
            if o.isAccessibilityElement, let l = o.accessibilityLabel ?? o.accessibilityValue, !l.isEmpty, !o.accessibilityFrame.isEmpty { out.append((l, o.accessibilityFrame)) }
            if let list = o.accessibilityElements { for case let c as NSObject in list { walk(c, d + 1) } }
            else { let n = o.accessibilityElementCount(); if n != NSNotFound, n > 0, n < 2000 { for i in 0..<n { if let c = o.accessibilityElement(at: i) as? NSObject { walk(c, d + 1) } } } }
            if let v = o as? UIView { v.subviews.forEach { walk($0, d + 1) } }
        }
        walk(root, 0)
        return out
    }
    private static func find(_ w: UIView, _ name: String) -> CGRect? { let all = nodes(w); return (all.first { $0.0 == name } ?? all.first { $0.0.contains(name) })?.1 }
    private static func labels(_ w: UIView) -> [String] { nodes(w).prefix(160).map { "\(Int($0.1.midX)),\(Int($0.1.midY)) \($0.0.prefix(70))" } }
}
#endif
