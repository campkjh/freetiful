import SwiftUI
import UIKit

/// 대화방의 몸통 — 글 목록 · 입력 막대 · 그 위에 뜨는 것(답장 추천 · 검색 이동 · 아래로). 키보드와 함께 움직인다
@MainActor
final class ChatRoomController: UIViewController {
    let model: ChatRoomModel
    /// 머리판 높이(머리줄 아래부터)
    var head: CGFloat = 0 { didSet { if abs(head - oldValue) > 0.1 { view.setNeedsLayout() } } }
    var onCompact: ((Bool) -> Void)?

    private(set) var feed: ChatFeed
    let bar = ChatInputBar(frame: .zero)
    let recorder = ChatRecordBar(frame: .zero)
    private let fade = CAGradientLayer(), fadeView = UIView()
    private lazy var tray = UIHostingController(rootView: ChatTray(model: model))
    private let down = ChatDownButton(frame: .zero)
    private let titleView = ChatTitleView(frame: .zero)
    private var barHeight: NSLayoutConstraint!, barFloor: NSLayoutConstraint!
    private var entered = false
    private var typingAt = Date.distantPast
    private var typingStop: DispatchWorkItem?
    private var lastSent: (text: String, at: Date) = ("", .distantPast)
    private var tokens: [NSObjectProtocol] = []
    lazy var hands = ChatHands(self)

    init(_ model: ChatRoomModel) {
        self.model = model
        feed = ChatFeed(model.thread)
        super.init(nibName: nil, bundle: nil)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    private var thread: ChatThread { model.thread }

    // MARK: 붙이기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        view.addSubview(feed)
        fadeView.isUserInteractionEnabled = false
        fade.colors = [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.withAlphaComponent(0.92).cgColor, UIColor.white.cgColor]
        fadeView.layer.addSublayer(fade)
        view.addSubview(fadeView)
        view.addSubview(down)
        addChild(tray)
        tray.view.backgroundColor = .clear
        tray.safeAreaRegions = []
        view.addSubview(tray.view)
        tray.didMove(toParent: self)

        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        recorder.isHidden = true
        view.addSubview(recorder)
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        barHeight = bar.heightAnchor.constraint(equalToConstant: 58)
        barFloor = bar.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        let rest = bar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        rest.priority = .defaultHigh
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor), bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            barHeight, barFloor, rest, bar.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
        ])
        wire()
        hands.attach(feed)
        let center = NotificationCenter.default
        tokens = [
            center.addObserver(forName: .chatMediaSized, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.feed.rebuild(.updated) } },
        ]
    }

    private func wire() {
        dress(feed)
        down.onTap = { [weak self] in FTHaptic.tap(); self?.feed.toBottom(animated: true) }
        titleView.onTap = { [weak self] in self?.model.openPartner() }
        titleView.field.addAction(UIAction { [weak self] _ in guard let self else { return }; self.model.search(self.titleView.field.text ?? "") }, for: .editingChanged)
        titleView.field.addAction(UIAction { [weak self] _ in self?.titleView.field.resignFirstResponder() }, for: .editingDidEndOnExit)

        bar.text = thread.draft
        model.inputEmpty = bar.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        bar.onHeight = { [weak self] in self?.fitBar(animated: true) }
        bar.onMode = { [weak self] in self?.model.composing = $0 != .normal }
        bar.onChange = { [weak self] in self?.typed($0) }
        bar.onFocus = { [weak self] on in self?.focused(on) }
        bar.onSend = { [weak self] text, mode in self?.send(text, mode) }
        bar.onPlus = { [weak self] in self?.openAttach() }
        bar.onEmoji = { [weak self] in self?.openStickers() }
        bar.field.onPasteImages = { [weak self] images in self?.thread.send(media: images.compactMap { FTPhotos.picked($0, quality: 0.9) }) }
        recorder.onDone = { [weak self] file, seconds in self?.endRecording(); if let file { self?.thread.send(voice: file, seconds: seconds) } }
    }

    private func dress(_ feed: ChatFeed) {
        let cards = ChatCardBox(model)
        feed.card = { [weak feed] row in cards.view(row.body, width: feed?.builder.width ?? 340) }
        feed.builder.cardHeight = { [weak feed] body, id in cards.height(body, id, width: feed?.builder.width ?? 340) }
        feed.onScroll = { [weak self] gap in self?.down.show(gap > 480 || (self?.feed.missed ?? 0) > 0) }
        feed.onMissed = { [weak self] n in self?.down.count = n; self?.down.show(n > 0 || (self?.feed.distance ?? 0) > 480) }
    }

    /// 임시 방이 진짜 방으로 바뀌었다 — 목록을 새 방 것으로 바꿔 끼운다
    func swap() {
        let next = ChatFeed(model.thread)
        next.frame = feed.frame
        next.safe = feed.safe
        view.insertSubview(next, aboveSubview: feed)
        feed.removeFromSuperview()
        feed = next
        dress(next)
        hands.attach(next)
        view.setNeedsLayout()
    }

    // MARK: 자리

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaInsets, side = UIEdgeInsets(top: 0, left: safe.left, bottom: 0, right: safe.right)
        bar.safe = side
        feed.safe = side
        feed.frame = view.bounds
        // 홈 표시줄이 있는 기기도 막대가 너무 뜨지 않게 조금만 비킨다
        let floor = -max(0, safe.bottom - 12)
        if barFloor.constant != floor { barFloor.constant = floor }
        fitBar(animated: false)
        view.keyboardLayoutGuide.keyboardDismissPadding = bar.bounds.height

        let barTop = bar.frame.minY
        recorder.safe = side
        recorder.frame = bar.frame
        let traySize = trayFit(), trayHeight = traySize.height
        tray.view.frame = CGRect(x: (safe.left + (view.bounds.width - safe.right) - traySize.width) / 2, y: barTop - trayHeight, width: traySize.width, height: trayHeight)
        // 추천 칩 뒤로 지나가는 글까지 옅어지게(검색 알약은 혼자 떠 있다)
        let fadeTop = barTop - 10 - (model.searching ? 0 : trayHeight), fadeHeight = view.bounds.height - fadeTop
        fadeView.frame = CGRect(x: 0, y: fadeTop, width: view.bounds.width, height: fadeHeight)
        CATransaction.begin()
        CATransaction.setDisableActions(UIView.inheritedAnimationDuration == 0)
        fade.frame = fadeView.bounds
        fade.locations = [0, NSNumber(value: Double(min(0.6, 44 / max(1, fadeHeight)))), 1]
        CATransaction.commit()
        let column = min(view.bounds.width - safe.left - safe.right, 704)
        down.center = CGPoint(x: view.bounds.width - safe.right - (view.bounds.width - safe.left - safe.right - column) / 2 - 16 - 22, y: barTop - trayHeight - 10 - 22)
        feed.setInsets(top: safe.top + head + 4, bottom: view.bounds.height - barTop + trayHeight + 12)

        if !entered, head > 0, view.bounds.width > 100, !thread.messages.isEmpty || !thread.loading {
            entered = true
            feed.start()
            if ChatRoomEntrance.take(thread.roomId) { feed.enter() }
        }
        checkCompact()
    }
    /// 검색 알약은 제 폭만큼만 — 옆의 대화가 눌리게. 추천 · 이름 부르기는 대화 칸 폭
    private func trayFit() -> CGSize {
        let room = min(view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right, 704)
        let fit = tray.sizeThatFits(in: CGSize(width: room, height: 400))
        guard fit.height > 1 else { return .zero }
        return CGSize(width: model.searching && !model.mention ? min(room, ceil(fit.width)) : room, height: ceil(fit.height))
    }

    private func fitBar(animated: Bool) {
        let h = bar.fit
        guard abs(barHeight.constant - h) > 0.5 else { return }
        barHeight.constant = h
        guard animated, view.window != nil else { bar.setNeedsLayout(); return }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.bar.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
    }

    /// 낮은 화면에서 키보드가 뜨면 머리판을 줄여 대화가 보이게
    private func checkCompact() {
        let up = view.bounds.height - view.keyboardLayoutGuide.layoutFrame.minY > 120
        let tight = up && view.bounds.height < 760
        if tight != wasTight { wasTight = tight; DispatchQueue.main.async { self.onCompact?(self.wasTight) } }
    }
    private var wasTight = false

    /// SwiftUI 쪽 값이 바뀔 때마다(이름 · 역할 · 추천 · 검색)
    func sync() {
        let deal = ChatDeal(match: thread.match, quote: thread.quote)
        titleView.show(thread.partner.name, role: thread.iAmPro.map { $0 ? "고객" : "사회자" }, place: deal.place)
        if let item = model.nav?.host?.navigationItem, item.titleView !== titleView { item.titleView = titleView }
        _ = (model.showsSuggestions, model.searching, model.hits, model.searchBusy, model.mention, model.recording, thread.suggesting)
        let was = tray.view.frame.size, next = trayFit()
        guard abs(was.height - next.height) > 0.5 || abs(was.width - next.width) > 0.5, view.window != nil else { return }
        UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
    }

    func changed(_ change: ChatThread.Change) {
        guard isViewLoaded else { return }
        if entered { feed.rebuild(change) } else { view.setNeedsLayout() }
    }

    func jump(to id: String, flash: Bool = true) {
        view.endEditing(true)
        feed.center(id, flash: flash)
    }

    // MARK: 검색

    func beginSearch(_ text: String, focus: Bool) {
        titleView.field.text = text
        titleView.search(true)
        bar.field.resignFirstResponder()
        if focus { titleView.field.becomeFirstResponder() }
    }
    func endSearch() {
        titleView.field.resignFirstResponder()
        titleView.field.text = ""
        titleView.search(false)
    }
    func mark(term: String, current: String?) {
        guard feed.builder.term != term || feed.builder.currentHit != current else { return }
        feed.builder.term = term
        feed.builder.currentHit = current
        if entered { feed.rebuild(.updated) }
    }

    // MARK: 쓰기 · 보내기

    private func typed(_ text: String) {
        if case .edit = bar.mode {} else { thread.draft = text }
        let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if model.inputEmpty != empty { model.inputEmpty = empty }
        let mention = bar.mentionQuery.map { q in !thread.partner.name.isEmpty && (q.isEmpty || thread.partner.name.localizedCaseInsensitiveContains(q)) } ?? false
        if model.mention != mention { model.mention = mention }
        if empty { stopTyping(); return }
        // 상대 화면의 '입력 중' — 2.5초에 한 번만 알리고, 3초 쉬면 끈다
        if Date().timeIntervalSince(typingAt) > 2.5 { typingAt = Date(); signalTyping(true) }
        typingStop?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.stopTyping() }
        typingStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }
    private func signalTyping(_ on: Bool) { if !thread.isPending { ChatStore.shared.socket?.emit("typing", ["roomId": thread.roomId, "isTyping": on]) } }
    func stopTyping() {
        typingStop?.cancel()
        guard typingAt != .distantPast else { return }
        typingAt = .distantPast
        signalTyping(false)
    }
    func pickMention() {
        bar.insertMention(thread.partner.name)
        FTHaptic.select()
    }

    func send(_ text: String, _ mode: ChatInputBar.Mode = .normal) {
        guard !thread.isPending else { bar.text = text; FTToast.show("채팅방을 준비 중입니다. 잠시 후 다시 시도해주세요", error: true); return }
        stopTyping()
        if case .edit(let id, _) = mode {
            Task {
                do { try await thread.edit(id, to: text) } catch {
                    if bar.mode == .normal, bar.text.isEmpty { bar.setMode(.edit(id: id, text: text), focus: false) }
                    if ChatGuard.show(error) { return }
                    if let text = error.ftMessage { FTToast.show(text, error: true) }
                }
            }
            return
        }
        // 같은 글이 1.2초 안에 두 번 — 두 번 누른 것
        guard text != lastSent.text || Date().timeIntervalSince(lastSent.at) > 1.2 else { return }
        lastSent = (text, Date())
        var reply: ChatMessage.Reply?
        if case .reply(let r, _) = mode { reply = r }
        thread.send(text: text, reply: reply) { [weak self] back in
            // 막힌 글은 고쳐 보낼 수 있게 되돌린다(그새 새로 쓴 것이 있으면 그대로 둔다)
            guard let self, self.bar.text.isEmpty else { return }
            self.bar.text = back
        }
    }

    private func focused(_ on: Bool) { if !on { stopTyping() } }

    // MARK: 녹음

    func startRecording() {
        view.endEditing(true)
        guard !thread.isPending else { FTToast.show("대화방이 아직 준비되지 않았어요. 잠시 후 다시 녹음해 주세요.", error: true); return }
        Task {
            guard await recorder.start() else { return }
            // 마이크가 열리는 사이 방을 나갔다
            guard view.window != nil else { recorder.finish(keep: false); return }
            ChatVoicePlayer.shared.stop()
            model.recording = true
            recorder.isHidden = false
            recorder.alpha = 0
            recorder.transform = CGAffineTransform(translationX: 0, y: 8)
            UIView.animate(withDuration: 0.24) { self.recorder.alpha = 1; self.recorder.transform = .identity; self.bar.alpha = 0 }
        }
    }
    private func endRecording() {
        model.recording = false
        UIView.animate(withDuration: 0.2) { self.recorder.alpha = 0; self.bar.alpha = 1 } completion: { _ in self.recorder.isHidden = true }
    }

    // MARK: 나갈 때 — 접고 펼 때는 다른 칸으로 옮겨 붙느라 잠깐 사라졌다 곧 돌아온다

    /// 사라지는 순간 치고 있던 칸
    private weak var typingIn: UIView?
    private var leftAt = Date.distantPast

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        typingIn = animated ? nil : [bar.field, titleView.field].first { $0.isFirstResponder }
        leftAt = Date()
        stopTyping()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if Date().timeIntervalSince(leftAt) < 1 { typingIn?.becomeFirstResponder() }
        typingIn = nil
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard model.recording else { return }
        // 녹음은 정말 나갔을 때만 버린다(밀어서 나가려다 만 때 · 접고 펼 때는 이어진다)
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            if view.window == nil { recorder.finish(keep: false) }
        }
    }
}

/// 방마다 첫 등장은 한 번 — 30초 안에 다시 들어오면 그대로 보인다
@MainActor
enum ChatRoomEntrance {
    private static var seen: [String: Date] = [:]
    static func take(_ id: String) -> Bool {
        defer { seen[id] = Date() }
        return seen[id].map { Date().timeIntervalSince($0) > 30 } ?? true
    }
}

/// '맨 아래로' — 보고 있지 않은 사이 온 글 수를 함께
final class ChatDownButton: UIView {
    private let glass = ChatGlass(radius: 22, interactive: true)
    private let badge = UILabel()
    private var button: ChatIconButton!
    private var shown = false
    var onTap: (() -> Void)?
    var count = 0 {
        didSet {
            guard count != oldValue else { return }
            badge.text = count > 99 ? "99+" : "\(count)"
            badge.isHidden = count == 0
            button.accessibilityLabel = count > 0 ? "맨 아래로, 새 메시지 \(count)개" : "맨 아래로"
            setNeedsLayout()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        button = ChatIconButton(ChatGlyph.image("icon-chat-kr-arrow-down", 22, .ftInk), label: "맨 아래로") { [weak self] in self?.onTap?() }
        glass.contentView.addSubview(button)
        addSubview(glass)
        badge.font = .ft(12, .bold)
        badge.textColor = .white
        badge.backgroundColor = .ftBlue
        badge.textAlignment = .center
        badge.clipsToBounds = true
        badge.isHidden = true
        addSubview(badge)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 4)
        alpha = 0
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds
        button.frame = bounds
        let w = max(20, ceil(badge.intrinsicContentSize.width) + 10)
        badge.frame = CGRect(x: bounds.midX - w / 2, y: -10, width: w, height: 20)
        badge.layer.cornerRadius = 10
    }
    func show(_ on: Bool) {
        guard on != shown else { return }
        shown = on
        isUserInteractionEnabled = on
        UIView.animate(withDuration: 0.26, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.alpha = on ? 1 : 0
            self.transform = on ? .identity : CGAffineTransform(translationX: 0, y: 8).scaledBy(x: 0.86, y: 0.86)
        }
    }
}
