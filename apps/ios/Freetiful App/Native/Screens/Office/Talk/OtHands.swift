import SwiftUI
import UIKit

/// 말풍선 손짓 — 누르기 · 길게 눌러 메뉴 · 왼쪽으로 밀어 답장
@MainActor
final class OtHands: NSObject, UIGestureRecognizerDelegate {
    private unowned let room: OtRoomController
    private weak var feed: OtFeed?
    private let tap = UITapGestureRecognizer(), hold = UILongPressGestureRecognizer(), pan = UIPanGestureRecognizer(), touch = OtTouch()
    private weak var pressed: OtBubbleCell?
    private weak var swiping: OtBubbleCell?
    private var armed = false
    private let ring = UIView(frame: CGRect(x: 0, y: 0, width: 34, height: 34)), arrow = UIImageView()
    private var menu: ChatMenuButton?
    /// 이만큼 밀면 답장
    private static let `catch`: CGFloat = 54
    private var model: OtRoomModel { room.model }

    init(_ room: OtRoomController) {
        self.room = room
        super.init()
        tap.addTarget(self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        hold.addTarget(self, action: #selector(held))
        hold.minimumPressDuration = 0.36
        pan.addTarget(self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        [tap, hold, pan, touch].forEach { $0.delegate = self }
        touch.onChange = { [weak self] p in self?.press(p) }
        ring.layer.cornerRadius = 17
        arrow.contentMode = .center
        arrow.frame = ring.bounds
        ring.addSubview(arrow)
    }
    func attach(_ feed: OtFeed) {
        self.feed = feed
        [tap, hold, pan, touch].forEach(feed.list.addGestureRecognizer)
        #if targetEnvironment(macCatalyst)
        hold.isEnabled = false; pan.isEnabled = false   // 맥은 오른쪽 클릭 메뉴(MacRoomHands)
        #endif
        feed.list.panGestureRecognizer.require(toFail: pan)
        feed.onAct = { [weak self] part, cell in self?.run(part, cell) }
    }

    private func cell(_ g: UIGestureRecognizer) -> OtBubbleCell? { feed.flatMap { $0.cell(at: g.location(in: $0)) as? OtBubbleCell } }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === pan else { return true }
        let v = pan.velocity(in: feed)
        guard v.x < 0, abs(v.x) > abs(v.y) * 1.4, model.picked == nil, model.talk.v2, !model.locked, let m = cell(g)?.box?.message, !m.pending, !m.failed else { return false }
        return true
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool {
        // 이슈 카드의 단추는 카드가 맡는다
        guard let feed else { return true }
        return !(feed.cell(at: t.location(in: feed)) is OtIssueCell)
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { g === touch || other === touch }

    /// 누르는 동안 살짝 흐리게(스크롤하려고 댄 손에는 반응하지 않게 조금 늦게)
    private func press(_ p: CGPoint?) {
        pressed?.dim(.none)
        pressed = nil
        guard let p, model.picked == nil, let feed, let cell = feed.cell(at: feed.convert(p, from: nil)) as? OtBubbleCell else { return }
        cell.dim(cell.part(at: cell.contentView.convert(p, from: nil)))
        pressed = cell
    }

    // MARK: 누르기

    @objc private func tapped() {
        guard let feed else { return }
        let hit = feed.cell(at: tap.location(in: feed))
        if let day = hit as? OtDayCell {
            guard day.pill.frame.insetBy(dx: -8, dy: -8).contains(tap.location(in: day.contentView)), model.picked == nil else { return rest() }
            FTHaptic.tap()
            room.view.endEditing(true)
            OtRoomSheets.days(model)
            return
        }
        guard let cell = hit as? OtBubbleCell, let m = cell.box?.message else { return rest() }
        if model.picked != nil { model.toggle(m) } else { run(cell.part(at: tap.location(in: cell.contentView)), cell) }
    }
    private func run(_ part: OtBubbleCell.Part, _ cell: OtBubbleCell) {
        guard let m = cell.box?.message else { return }
        switch part {
        case .none, .body: rest()
        case .face: model.openProfile(m)
        case .retry: FTHaptic.tap(); model.talk.retry(m)
        case .discard: FTHaptic.tap(); model.talk.discard(m)
        case .reply: if let r = m.reply, !r.deleted { model.jump(r.id) }
        case .link(let url): open(url)
        case .go:
            guard let ws = OtText.workspace(m.body) else { return }
            FTHaptic.tap()
            FTNav.shared.push(ws.path)
        case .media, .file: model.open(m)
        case .card: if let raw = cell.box?.card?.link.url, let url = URL(string: raw) { open(url) }
        case .share: if let raw = cell.box?.card?.link.url { FTHaptic.tap(); FTNav.shared.share([URL(string: raw) as Any? ?? raw]) }
        case .react(let e): model.talk.react(m, e)
        case .reactAdd: FTHaptic.tap(); room.view.endEditing(true); OtRoomSheets.moreReact(m, model)
        }
    }
    private func rest() {
        #if !targetEnvironment(macCatalyst)
        room.view.endEditing(true)
        #endif
    }
    private func open(_ url: URL) {
        if let path = FTLink.internalPath(url.absoluteString) { FTNav.shared.push(path) } else { FTNav.shared.openExternal(url.absoluteString) }
    }

    // MARK: 길게 누르기

    @objc private func held() {
        guard hold.state == .began, model.picked == nil, let feed, let cell = cell(hold), let b = cell.box, !b.message.pending, !b.message.failed else { return }
        let part = cell.part(at: hold.location(in: cell.contentView))
        switch part {
        case .none, .face, .retry, .discard, .reactAdd, .share, .card: return
        case .react: FTHaptic.press(); room.view.endEditing(true); OtSheets.reactors(b.message); return
        default: break
        }
        let box = cell.body.convert(cell.body.bounds, to: feed).intersection(feed.view.insetBy(dx: 0, dy: 4))
        guard !box.isNull, box.height > 4 else { return }
        FTHaptic.press()
        press(nil)
        menu?.removeFromSuperview()
        let button = ChatMenuButton(frame: box)
        button.menu = OtMenus.bubble(b.message, model)
        button.onClose = { [weak self, weak button] in
            button?.removeFromSuperview()
            guard let self, self.menu === button else { return }
            self.menu = nil
            self.feed?.held = false
        }
        feed.addSubview(button)
        menu = button
        feed.held = true
        button.performPrimaryAction()
    }

    // MARK: 밀어서 답장

    @objc private func panned() {
        let x = pan.translation(in: feed).x
        switch pan.state {
        case .began:
            swiping = cell(pan)
            armed = false
            guard let cell = swiping else { return }
            press(nil)
            ring.center = CGPoint(x: cell.contentView.bounds.width - 12 - 17, y: cell.body.center.y)
            ring.alpha = 0
            cell.contentView.addSubview(ring)
            paint()
        case .changed:
            guard let cell = swiping else { return }
            // 손을 그대로 따라오다가 걸리는 자리부터는 고무줄
            let d = max(0, -x), move = d < Self.catch ? d : Self.catch + (d - Self.catch) * 0.22
            cell.slide.transform = CGAffineTransform(translationX: -move, y: 0)
            let share = min(1, move / Self.catch)
            ring.alpha = share
            ring.transform = CGAffineTransform(scaleX: 0.6 + 0.4 * share, y: 0.6 + 0.4 * share)
            if (move >= Self.catch) != armed { armed.toggle(); paint(); if armed { FTHaptic.press() } }
        case .ended, .cancelled, .failed:
            guard let cell = swiping else { return }
            swiping = nil
            let go = armed && pan.state == .ended, m = cell.box?.message
            UIView.animate(springDuration: 0.36, bounce: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                cell.slide.transform = .identity
                self.ring.alpha = 0
                self.ring.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            } completion: { _ in if self.swiping == nil { self.ring.removeFromSuperview() } }
            if go, let m { model.startReply(m) }
        default: break
        }
    }
    private func paint() {
        ring.backgroundColor = armed ? OtColor.mine : OtColor.bubble
        arrow.image = ChatGlyph.image("of-enterRight", 17, armed ? .white : OtColor.ink3)
    }
}

/// 손이 닿아 있는 동안을 알려 준다(다른 손짓을 막지 않는다)
final class OtTouch: UIGestureRecognizer {
    /// 창 좌표. nil = 뗐거나 움직였다
    var onChange: ((CGPoint?) -> Void)?
    private var start = CGPoint.zero
    private var wait: DispatchWorkItem?
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard wait == nil, let t = touches.first else { return }
        start = t.location(in: nil)
        let work = DispatchWorkItem { [weak self] in guard let self else { return }; self.onChange?(self.start) }
        wait = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let p = touches.first?.location(in: nil), hypot(p.x - start.x, p.y - start.y) > 9 else { return }
        finish()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(after: 0.08); state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(); state = .failed }
    private func finish(after: Double = 0) {
        guard let work = wait else { return }
        // 짧게 톡 누른 것도 눌린 티가 나게
        if after == 0 { work.cancel(); onChange?(nil) } else { DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in work.cancel(); self?.onChange?(nil) } }
    }
    override func reset() { super.reset(); wait = nil }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

/// 말풍선을 길게 눌렀을 때의 메뉴 — 공감 줄과 웹과 같은 차례의 할 일
@MainActor
enum OtMenus {
    static func bubble(_ m: OtMessage, _ model: OtRoomModel) -> UIMenu {
        let talk = model.talk, room = model.room, me = OtStore.shared.me.id, mine = m.senderId == me, v2 = talk.v2, a = m.attachment
        var groups: [UIMenuElement] = []
        if v2 {
            let given = m.reactions.first { $0.ids.contains(me) }?.emoji
            let faces: [UIMenuElement] = OtLimit.reactions.map { e in
                UIAction(title: "공감 \(OtEmoji.name(e))", image: face(e), state: given == e ? .on : .off) { _ in talk.react(m, e) }
            }
            let row = UIMenu(options: [.displayInline, .displayAsPalette], children: faces)
            row.preferredElementSize = .small
            groups.append(row)
            // 메뉴 폭에는 여섯까지만 다 들어간다 — 일곱째는 잘리므로 바로 아래 줄로
            groups.append(UIMenu(options: .displayInline, children: [UIAction(title: "다른 공감", image: ChatGlyph.image("of-emoji", 22, OtColor.ink2)) { _ in OtRoomSheets.moreReact(m, model) }]))
        }
        var rows: [UIMenuElement] = []
        func add(_ title: String, _ icon: String, danger: Bool = false, _ run: @escaping () -> Void) {
            rows.append(UIAction(title: title, image: ChatGlyph.image("of-" + icon, 22, danger ? OtColor.red : OtColor.ink2), attributes: danger ? .destructive : []) { _ in run() })
        }
        if !m.body.isEmpty {
            add("복사", "copy") { UIPasteboard.general.string = m.body; ofToast("복사했어요") }
            add("선택 복사", "text") { OtRoomSheets.selectCopy(m) }
        }
        if v2, !model.locked { add("답장", "enterRight") { model.startReply(m) } }
        add("공유", "share") { FTNav.shared.share([a?.kind == .gif ? a?.url ?? "GIF" : m.quote]) }
        if v2, !model.isMemo { add("나에게", "user") { Task { await talk.memo(m) } } }
        // GIF 만 있는 글은 AI 가 볼 것이 없다
        if !m.body.isEmpty || a?.kind != .gif { add("푸리링에게 묻기", "twinkle") { OtSheets.ask(m) } }
        if v2 {
            let up = room?.notice?.id == m.id, marked = room?.prefs.bookmarks.contains(m.id) == true
            add(up ? "공지 내리기" : "공지", "loudspeaker") { Task { await talk.notice(up ? nil : m) } }
            add(marked ? "책갈피 해제" : "책갈피 설정", "bookmark") { Task { await talk.bookmark(m) } }
        }
        add("캡처", "crop") { model.startCapture([m.key]) }
        if !model.quiet, m.category == .bug || m.category == .feature || a?.kind == .image { add("푸리링 다시 분석", "refresh") { Task { await talk.reanalyze(m) } } }
        if mine || (OtStore.shared.isBoss && !model.quiet) { add("삭제", "bin", danger: true) { remove(m, model) } }
        groups.append(UIMenu(options: .displayInline, children: rows))
        return UIMenu(children: groups)
    }

    private static func remove(_ m: OtMessage, _ model: OtRoomModel) {
        FTDialog.present { close in
            FTSheet("메시지를 지울까요?", desc: model.isDm ? "상대방 화면에서도 사라져요." : "모든 대화상대에게서 사라져요.") {
                Text("\(m.senderName) · \(OtFormat.clock(m.at)) · \(m.quote)").ft(13, .regular, Color(uiColor: OtColor.ink2)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Color(uiColor: OtColor.field), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } footer: {
                HStack(spacing: FT.buttonGap) {
                    FTButton("취소", .secondary) { close(nil) }
                    FTButton("삭제") { close(nil); Task { await model.talk.remove(m) } }
                }
            }
        }
    }

    private static var faces: [String: UIImage] = [:]
    /// 메뉴의 공감 그림 — 말풍선에 붙는 것과 같은 그림
    private static func face(_ e: String) -> UIImage? {
        if let hit = faces[e] { return hit }
        guard let source = OtEmoji.image(e) else { return nil }
        let image = UIGraphicsImageRenderer(size: size).image { _ in source.draw(in: CGRect(origin: .zero, size: size)) }.withRenderingMode(.alwaysOriginal)
        faces[e] = image
        return image
    }
    /// 공감 여섯이 메뉴 한 줄에 다 보이는 크기
    private static let size = CGSize(width: 22, height: 22)
}
