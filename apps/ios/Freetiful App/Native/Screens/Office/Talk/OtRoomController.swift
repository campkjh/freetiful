import SwiftUI
import UIKit

/// 방의 몸통 — 글 목록 · 입력 막대 · 판 · 떠 있는 알약. 자판 · 판이 오르내리면 모두 함께 움직인다
@MainActor
final class OtRoomController: UIViewController {
    let model: OtRoomModel
    let feed: OtFeed
    let bar = OtInputBar(frame: .zero)
    let titleView = OtTitleView()
    /// 머리 아래 공지 띠가 차지하는 만큼
    var head: CGFloat = 0 { didSet { if abs(head - oldValue) > 0.1 { relayout() } } }
    /// 방금 보냈다 — 다음에 줄이 붙으면 맨 아래로
    var sending = false

    private let dock = OtPassView()
    private let roof = OtFadeView([(0.98, 0), (0.95, 0.74), (0, 1)]), floor = OtFadeView([(0, 0), (0.6, 1)])
    private lazy var foot = UIHostingController(rootView: OtFoot(model: model))
    private lazy var names = UIHostingController(rootView: OtMentionList(model: model))
    private let mention = OtMentionPill(), fresh = OtFreshPill(), down = OtDownPill()
    private let board = OtPanelHost()
    private var dockHeight: NSLayoutConstraint!, dockFloor: NSLayoutConstraint!, dockKeys: NSLayoutConstraint!, boardTop: NSLayoutConstraint!, boardHeight: NSLayoutConstraint!
    private var entered = false
    private var keyboard: CGFloat = 0
    private var seenAt = 0.0
    private var tokens: [NSObjectProtocol] = []
    lazy var hands = OtHands(self)
    #if targetEnvironment(macCatalyst)
    lazy var macHands = MacRoomHands(self)
    override var keyCommands: [UIKeyCommand]? { macHands.keys }
    #endif

    init(_ model: OtRoomModel) {
        self.model = model
        feed = OtFeed(model.talk)
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    // MARK: 붙이기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        [feed, roof, floor, mention, fresh, down].forEach(view.addSubview)
        for c in [names, foot] as [UIViewController] {
            addChild(c)
            c.view.backgroundColor = .clear
            (c as? UIHostingController<OtFoot>)?.safeAreaRegions = []
            (c as? UIHostingController<OtMentionList>)?.safeAreaRegions = []
        }
        names.view.alpha = 0
        names.view.isHidden = true
        view.addSubview(names.view)
        foot.view.alpha = 0
        foot.view.isHidden = true
        dock.addSubview(bar)
        dock.addSubview(foot.view)
        for v in [dock, board] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(v) }
        names.didMove(toParent: self)
        foot.didMove(toParent: self)

        view.keyboardLayoutGuide.usesBottomSafeArea = false
        dockHeight = dock.heightAnchor.constraint(equalToConstant: 54)
        dockFloor = dock.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        dockKeys = dock.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor)
        boardTop = board.topAnchor.constraint(equalTo: view.bottomAnchor)
        boardHeight = board.heightAnchor.constraint(equalToConstant: 300)
        let rest = dock.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        rest.priority = .defaultHigh
        NSLayoutConstraint.activate([
            dock.leadingAnchor.constraint(equalTo: view.leadingAnchor), dock.trailingAnchor.constraint(equalTo: view.trailingAnchor), dockHeight, dockFloor, dockKeys, rest,
            dock.bottomAnchor.constraint(lessThanOrEqualTo: board.topAnchor, constant: -6),
            board.leadingAnchor.constraint(equalTo: view.leadingAnchor), board.trailingAnchor.constraint(equalTo: view.trailingAnchor), boardTop, boardHeight,
        ])
        wire()
        hands.attach(feed)
        #if targetEnvironment(macCatalyst)
        macHands.attach()
        #endif
        let center = NotificationCenter.default
        tokens = [
            center.addObserver(forName: OtLinkBook.arrived, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.rebuild() } },
            center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] n in
                let h = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
                MainActor.assumeIsolated { if h > 120 { self?.keyboard = h } }
            },
        ]
    }

    private func wire() {
        let model = model
        feed.onScroll = { [weak self] gap in model.scrolled(gap); self?.look() }
        feed.onSettled = { [weak self] in self?.look(force: true) }
        feed.issues.changed = { Task { await model.talk.poll() } }
        mention.onTap = { model.nextMention() }
        for v in [fresh, down] as [OtGlassPill] { v.onTap = { model.toBottom() } }

        titleView.field.addAction(UIAction { [weak self] _ in model.search(self?.titleView.field.text ?? "") }, for: .editingChanged)
        titleView.field.addAction(UIAction { _ in model.step(1) }, for: .primaryActionTriggered)

        bar.text = model.talk.draft
        bar.onHeight = { [weak self] in self?.relayout() }
        bar.onChange = { model.typed($0, query: $1) }
        bar.onFocus = { [weak self] on in
            guard let self else { return }
            if on, model.panel != nil { model.close(panel: true) }
            self.bar.show(tools: on)
        }
        bar.onSend = { model.submit($0) }
        bar.onPlus = { [weak self] in self?.openPlus() }
        bar.onEmoji = { if model.panel == .gif { model.close(panel: true) } else { model.open(panel: .gif) } }
        bar.onUnlock = { model.unlock() }
        bar.onCancelReply = { model.cancelReply() }
        bar.field.onPasteImages = { images in model.send(files: images.compactMap { FTPhotos.picked($0, maxSide: 4096, quality: 0.9) }.map(OtUpload.init)) }
        bar.tools.onTap = { [weak self] tool in
            guard let self else { return }
            switch tool {
            case .spell: model.open(panel: .spell(self.bar.text))
            case .translate: model.open(panel: .translate(self.bar.text))
            case .summary: self.view.endEditing(true); OtSheets.summary(roomId: model.id)
            case .more: self.openPlus()
            }
        }
        model.typed(bar.text, query: nil)
    }
    private func openPlus() {
        #if targetEnvironment(macCatalyst)
        macHands.plus()
        #else
        view.endEditing(true)
        model.close(panel: false)
        OtPlus.open(model)
        #endif
    }
    private func categoryMenu() -> UIMenu {
        let model = model
        let rows = OtCategory.allCases.map { c in UIAction(title: c.label, state: model.category == c ? .on : .off) { _ in model.choose(c) } }
        guard model.chosen != nil else { return UIMenu(title: "카테고리 골라 보내기", options: .displayInline, children: rows) }
        let auto = UIAction(title: "푸리링에게 맡기기", image: ChatGlyph.image("of-twinkle", 18, OtColor.blue)) { _ in model.choose(nil) }
        return UIMenu(options: .displayInline, children: [UIMenu(title: "카테고리 골라 보내기", options: .displayInline, children: rows), UIMenu(options: .displayInline, children: [auto])])
    }

    // MARK: 자리

    var nearBottom: Bool { !entered || feed.nearBottom }
    private var standing: Bool { model.searching || model.picked != nil }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, side = UIEdgeInsets(top: 0, left: safe.left, bottom: 0, right: safe.right), size = view.bounds.size
        feed.safe = side; bar.safe = side; board.safe = side
        feed.frame = view.bounds
        fit()
        view.keyboardLayoutGuide.keyboardDismissPadding = dock.bounds.height
        bar.frame = dock.bounds
        foot.view.frame = CGRect(x: safe.left, y: dock.bounds.height - OtFoot.height, width: size.width - safe.left - safe.right, height: OtFoot.height)

        #if targetEnvironment(macCatalyst)
        macHands.lay(CGRect(x: safe.left, y: safe.top, width: size.width - safe.left - safe.right, height: 48))
        #endif
        let line = dock.frame.minY + OtInputBar.top   // 입력 알약의 윗변
        roof.frame = CGRect(x: 0, y: 0, width: size.width, height: safe.top + 28)
        floor.frame = CGRect(x: 0, y: line - 16, width: size.width, height: size.height - line + 16)
        let room = size.width - safe.left - safe.right - 32, middle = safe.left + 16 + room / 2
        var y = line - 10
        let new = fresh.fit(room), call = mention.fit
        place(fresh, CGPoint(x: middle, y: y - 22), new)
        place(down, CGPoint(x: size.width - safe.right - 16 - 24, y: y - 20), CGSize(width: 40, height: 40))
        if fresh.shown { y -= 52 }
        place(mention, CGPoint(x: middle, y: y - 20), call)
        if !names.view.isHidden || !model.mentions.isEmpty {
            let h = names.sizeThatFits(in: CGSize(width: room + 32, height: 500)).height
            names.view.frame = CGRect(x: safe.left, y: line - 8 - h, width: room + 32, height: h)
        }
        feed.setInsets(top: safe.top + head + 4, bottom: size.height - line + 12 + (mention.shown ? 48 : 0))

        if !entered, model.knowsMe, size.width > 100, model.talk.loaded || !model.talk.messages.isEmpty, model.room != nil || model.talk.loaded {
            entered = true
            dress()
            feed.start()
            if ChatRoomEntrance.take("office." + model.id) { feed.enter() }
            #if targetEnvironment(macCatalyst)
            macHands.entered()
            #endif
            look(force: true)
        }
    }
    private func place(_ v: UIView, _ center: CGPoint, _ size: CGSize) {
        if v.bounds.size != size { v.bounds = CGRect(origin: .zero, size: size) }
        if v.center != center { v.center = center }
    }
    /// 막대 · 판의 높이와 바닥에서 뜨는 만큼
    private func fit() {
        let safe = view.safeAreaInsets
        func set(_ c: NSLayoutConstraint, _ v: CGFloat) { if abs(c.constant - v) > 0.5 { c.constant = v } }
        set(dockHeight, standing ? OtFoot.height : bar.fit)
        set(dockFloor, -max(safe.bottom - 6, 10))
        set(dockKeys, standing ? -8 : -6)
        // 판 — 맞춤법 · 번역은 자판만큼, GIPHY 는 화면의 58%까지(머리와 대화 몇 줄은 남긴다)
        let base = max(280, min(380, keyboard > 0 ? keyboard : 300))
        let tall = model.panel == .gif || (model.panel == nil && board.isGif) ? max(base, min(620, (view.bounds.height * 0.58).rounded(), view.bounds.height - safe.top - 234)) : base
        set(boardHeight, tall)
        set(boardTop, model.panel == nil ? 0 : -tall)
    }
    /// 유리가 붙고 갈라지는 것과 막대 · 글 목록이 오르내리는 것을 한 움직임으로
    private func relayout() {
        guard isViewLoaded else { bar.arrange(); return }
        fit()
        view.setNeedsLayout()
        guard view.window != nil, entered else { bar.arrange(); return }
        UIView.animate(springDuration: 0.34, bounce: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.bar.arrange(); self.view.layoutIfNeeded() }
    }

    // MARK: 값이 바뀌면

    /// SwiftUI 쪽 값이 바뀔 때마다(이름 · 잠금 · 답장 · 분류 · 알약)
    func sync(_ item: UINavigationItem?) {
        guard isViewLoaded else { return }
        let room = model.room
        titleView.show(room?.title ?? "채팅", count: room.flatMap { r in !r.isDm && r.shownCount > 1 ? r.shownCount : nil })
        titleView.busy(model.searchBusy && model.hits.isEmpty)
        #if targetEnvironment(macCatalyst)
        macHands.name(room?.title ?? "채팅", room.flatMap { r in !r.isDm && r.shownCount > 1 ? r.shownCount : nil })
        #else
        if let item, item.titleView !== titleView { item.titleView = titleView }
        #endif
        let paper = OtWallpaper(room?.prefs.wallpaper).ui
        if view.backgroundColor != paper {
            let animated = view.window != nil && entered
            UIView.animate(withDuration: animated ? 0.3 : 0) { self.view.backgroundColor = paper; self.roof.set(paper); self.floor.set(paper) }
        }
        bar.show(locked: model.locked)
        bar.show(reply: model.reply?.replyRef)
        bar.show(category: model.category, ai: model.byAI) { [weak self] in self?.categoryMenu() ?? UIMenu() }
        bar.show(panel: model.panel == .gif)
        floats()
        let next = OtRowBuilder.Room(room)
        if next != feed.builder.room { rebuild() }
    }
    private func floats() {
        let calls = model.talk.mentionHits.count, chip = calls > 0 && !standing, pill = model.fresh != nil && !standing
        let wasChip = mention.shown, wasPill = fresh.shown
        mention.set(calls)
        if let m = model.fresh { fresh.set(m) }
        // 새로 뜨는 알약은 제자리에서 튀어나온다
        if chip && !wasChip || pill && !wasPill { UIView.performWithoutAnimation { mention.setNeedsLayout(); fresh.setNeedsLayout() } }
        mention.show(chip); fresh.show(pill); down.show(model.away && !pill && !standing)
        let list = !model.mentions.isEmpty && !standing
        if list != !names.view.isHidden || list {
            if list { names.view.isHidden = false }
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { self.names.view.alpha = list ? 1 : 0 } completion: { _ in if self.names.view.alpha == 0 { self.names.view.isHidden = true } }
            names.view.isUserInteractionEnabled = list
        }
        if chip != wasChip || pill != wasPill || list { relayout() }
    }
    private func dress() { feed.builder.room = OtRowBuilder.Room(model.room) }
    func rebuild() {
        guard isViewLoaded else { return }
        dress()
        if entered { feed.rebuild(arrived: false) } else { view.setNeedsLayout() }
    }
    /// 글이 바뀌었다
    func changed() {
        guard isViewLoaded else { return }
        dress()
        guard entered else { view.setNeedsLayout(); return }
        let mine = sending
        sending = false
        feed.rebuild(arrived: true, mine: mine)
        look(force: true)
    }

    // MARK: 시키는 일

    func reveal(_ id: String) -> Bool {
        guard entered, feed.has(id) else { return false }
        if !model.searching { view.endEditing(true) }
        return feed.reveal(id)
    }
    func toBottom() { feed.toBottom(animated: true) }
    func focus() { if model.panel != nil { model.close(panel: true) } else { bar.field.becomeFirstResponder() } }
    func insert(mention name: String, replacing: Bool) {
        guard !model.locked else { return }
        bar.insert(mention: name, replacing: replacing)
        if !replacing { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.focus() } }
    }
    func apply(_ text: String) { bar.text = text; model.close(panel: true) }
    func mark(_ term: String) {
        guard feed.builder.term != term else { return }
        feed.builder.term = term
        rebuild()
    }
    func searchChanged() {
        titleView.mode(search: model.searching, capture: false)
        if model.searching { titleView.field.text = ""; titleView.field.becomeFirstResponder() } else { titleView.field.resignFirstResponder(); titleView.field.text = ""; mark("") }
        stand()
    }
    func captureChanged() {
        titleView.mode(search: false, capture: model.picked != nil)
        view.endEditing(true)
        feed.picked = model.picked
        stand()
    }
    /// 입력창 ↔ 검색 · 캡처 줄
    private func stand() {
        let on = standing
        #if targetEnvironment(macCatalyst)
        macHands.head(on)
        #endif
        if on { foot.view.isHidden = false } else { bar.isHidden = false }
        floats()
        UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) { [self] in
            foot.view.alpha = on ? 1 : 0
            bar.away = on
            bar.arrange()
            fit()
            view.setNeedsLayout()
            view.layoutIfNeeded()
        } completion: { [self] _ in
            foot.view.isHidden = !standing
            bar.isHidden = standing
        }
    }
    /// 판을 열고 닫는다 — 자판이 내려가는 자리에 판이 올라온다
    func panelChanged(focus: Bool) {
        if let p = model.panel { board.show(p, model, in: self) }
        fit()
        if focus { bar.field.becomeFirstResponder() } else { bar.field.resignFirstResponder() }
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        } completion: { _ in if self.model.panel == nil { self.board.clear() } }
    }

    /// 화면에 들어온 '나를 언급한 글'은 본 것으로 친다 — 머리 · 입력창 · 알약에 가린 것은 아니다
    private func look(force: Bool = false) {
        guard entered, !model.talk.mentionHits.isEmpty, model.talk.loaded, !model.talk.fromCache else { return }
        let now = CACurrentMediaTime()
        guard force || now - seenAt > 0.15 else { return }
        seenAt = now
        let seen = Set(feed.seen(under: 48))
        for h in model.talk.mentionHits where seen.contains(h.id) { model.talk.seenMention(h.id) }
    }

    /// 고른 말풍선을 그림 한 장으로(2배 크기) — 받아야 할 사진이 있으면 먼저 받는다
    func picture(of list: [OtMessage]) async -> UIImage? {
        for m in list {
            guard let a = m.attachment else { continue }
            switch a.kind {
            case .image: _ = await OtPictures.shared.load(a.path, px: 900) { await OtSigned.url(a, m.attachmentURL, need: 5) }
            case .gif: for src in OtGifBook.sources(a.url ?? "") where await OtGifBook.load(src, px: 460) != nil { break }
            case .file: if a.isVideo { _ = await OtPoster.load(m, a) }
            }
        }
        return OtShot.draw(feed.lines.filter { l in list.contains { $0.key == l.id } }, width: feed.list.bounds.width, paper: view.backgroundColor ?? .white, host: view)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        view.endEditing(true)
    }
}

/// 빈 곳은 뒤로 눌리는 칸
final class OtPassView: UIView {
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool { subviews.contains { !$0.isHidden && $0.alpha > 0.01 && $0.isUserInteractionEnabled && $0.point(inside: convert(p, to: $0), with: event) } }
}

/// 말풍선 캡처 — 목록과 같은 셀을 화면 뒤에 한 장씩 그려 이어 붙인다
@MainActor
enum OtShot {
    static func draw(_ lines: [OtLine], width: CGFloat, paper: UIColor, host: UIView) -> UIImage? {
        let boxes = lines.compactMap { l in l.box.map { (l, $0) } }
        guard !boxes.isEmpty else { return nil }
        let height = boxes.reduce(32) { $0 + $1.0.height }
        let format = UIGraphicsImageRendererFormat()
        format.scale = height * 2 > 16000 ? 16000 / height : 2
        format.opaque = true
        let cell = OtBubbleCell(frame: CGRect(x: 0, y: 0, width: width, height: 100))
        host.insertSubview(cell, at: 0)
        defer { cell.removeFromSuperview() }
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            paper.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            var y: CGFloat = 14
            for (line, box) in boxes {
                cell.prepareForReuse()
                cell.frame = CGRect(x: 0, y: 0, width: width, height: line.height)
                cell.backgroundColor = paper
                cell.show(line, box, width: width, upload: nil, picking: nil)
                cell.layoutIfNeeded()
                cell.drawHierarchy(in: CGRect(x: 0, y: y, width: width, height: line.height), afterScreenUpdates: true)
                y += line.height
            }
        }
    }
}
