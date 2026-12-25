import SwiftUI
import UIKit

/// 말풍선 손짓 — 누르기 · 길게 눌러 메뉴 · 왼쪽으로 밀어 답장
@MainActor
final class ChatHands: NSObject, UIGestureRecognizerDelegate {
    private unowned let room: ChatRoomController
    private weak var feed: ChatFeed?
    private let tap = UITapGestureRecognizer(), hold = UILongPressGestureRecognizer(), pan = UIPanGestureRecognizer()
    private weak var swiping: ChatBubbleCell?
    private var armed = false
    private let arrow = UIImageView(image: UIImage(systemName: "arrowshape.turn.up.left.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
    private let ring = UIView(frame: CGRect(x: 0, y: 0, width: 34, height: 34))
    private var menu: ChatMenuButton?
    /// 이만큼 밀면 답장
    private static let `catch`: CGFloat = 54

    init(_ room: ChatRoomController) {
        self.room = room
        super.init()
        tap.addTarget(self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        hold.addTarget(self, action: #selector(held))
        hold.minimumPressDuration = 0.32
        pan.addTarget(self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        [tap, hold, pan].forEach { $0.delegate = self }
        ring.layer.cornerRadius = 17
        ring.addSubview(arrow)
        arrow.contentMode = .center
        arrow.frame = ring.bounds
    }

    func attach(_ feed: ChatFeed) {
        self.feed = feed
        [tap, hold, pan].forEach(feed.list.addGestureRecognizer)
        feed.list.panGestureRecognizer.require(toFail: pan)
    }

    private func cell(_ g: UIGestureRecognizer) -> ChatBubbleCell? { feed.flatMap { $0.bubbleCell(at: g.location(in: $0)) } }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === pan else { return true }
        let v = pan.velocity(in: feed)
        guard v.x < 0, abs(v.x) > abs(v.y) * 1.4, let m = cell(g)?.bubble?.message, !m.isPending, m.kind != .system else { return false }
        return true
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // 카드 안의 단추는 카드가 맡는다
        guard g !== pan, let feed else { return true }
        return feed.list.indexPathForItem(at: touch.location(in: feed.list)).map { !(feed.list.cellForItem(at: $0) is ChatCardCell) } ?? true
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { false }

    // MARK: 누르기

    @objc private func tapped() {
        guard let feed, let cell = cell(tap), let m = cell.bubble?.message else { room.view.endEditing(true); return }
        let model = room.model, thread = model.thread
        switch cell.part(at: tap.location(in: cell.contentView)) {
        case .none: room.view.endEditing(true)
        case .face: model.openPartner()
        case .retry: FTHaptic.tap(); thread.retry(m.key)
        case .reply: if let id = m.reply?.id { Task { await model.find(id) } }
        case .link(let url): if let path = FTLink.internalPath(url.absoluteString) { model.nav?.push(path) } else { FTNav.shared.openExternal(url.absoluteString) }
        case .body:
            if m.phase == .failed { FTHaptic.tap(); thread.retry(m.key); return }
            guard !m.isPending else { return }
            switch m.kind {
            case .image, .video: openViewer(m, feed)
            case .file: FTHaptic.tap(); ChatFileOpener.open(m, from: room)
            case .voice: FTHaptic.tap(); ChatVoicePlayer.shared.toggle(m)
            case .location: ChatPlaceCard.open(m)
            default: room.view.endEditing(true)
            }
        }
    }

    /// 방 안의 사진 · 영상을 넘겨 가며 본다 — 누른 말풍선에서 커지며 열리고 그 자리로 다시 들어간다
    private func openViewer(_ m: ChatMessage, _ feed: ChatFeed) {
        room.view.endEditing(true)
        let all = room.model.thread.messages.filter { ($0.kind == .image || $0.kind == .video) && !$0.isPending && !$0.content.isEmpty }
        guard let at = all.firstIndex(where: { $0.key == m.key }), let top = FTNav.shared.top else { return }
        let media = all.map { m in m.kind == .video ? FTMedia(src: ChatPoster.stream(m.content)?.absoluteString ?? m.content, isVideo: true) : FTMedia(src: m.content) }
        let keys = all.map(\.key)
        guard !UIAccessibility.isReduceMotionEnabled else { FTPhotoViewer.show(media: media, at: at); return }
        let c = FTMediaViewerController(media: media, index: at)
        c.modalPresentationStyle = .fullScreen
        c.zooms = true
        c.preferredTransition = .zoom { [weak c, weak feed] _ in c.flatMap { feed?.bubbleCell(keys[$0.index])?.media } }
        top.present(c, animated: true)
    }

    // MARK: 길게 누르기

    @objc private func held() {
        guard hold.state == .began, let feed, let cell = cell(hold), let b = cell.bubble, b.message.kind != .system else { return }
        if case .none = cell.part(at: hold.location(in: cell.contentView)) { return }
        switch b.message.phase { case .sent, .failed: break; default: return }
        let box = cell.body.convert(cell.body.bounds, to: feed).intersection(feed.window0.insetBy(dx: 0, dy: 4))
        guard !box.isNull, box.height > 4 else { return }
        FTHaptic.press()
        menu?.removeFromSuperview()
        let button = ChatMenuButton(frame: box)
        button.menu = ChatMenus.bubble(b.message, room.model)
        button.onClose = { [weak self, weak cell, weak button] in
            cell?.marked = false
            button?.removeFromSuperview()
            if self?.menu === button { self?.menu = nil }
        }
        feed.addSubview(button)
        menu = button
        cell.marked = true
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
            let go = armed && pan.state == .ended, m = cell.bubble?.message
            UIView.animate(springDuration: 0.36, bounce: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                cell.slide.transform = .identity
                self.ring.alpha = 0
                self.ring.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            } completion: { _ in if self.swiping == nil { self.ring.removeFromSuperview() } }
            if go, let m { room.reply(to: m) }
        default: break
        }
    }
    private func paint() {
        ring.backgroundColor = armed ? .ftBlue : .ftFill
        arrow.tintColor = armed ? .white : .ftSub
    }
}

/// 말풍선 자리에 잠깐 놓는 보이지 않는 단추 — 시스템 메뉴를 그 자리에서 연다(배경을 흐리거나 말풍선을 줄이지 않는다)
final class ChatMenuButton: UIButton {
    var onClose: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        showsMenuAsPrimaryAction = true
        preferredMenuElementOrder = .fixed
        isAccessibilityElement = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        let done = onClose
        onClose = nil
        if let animator { animator.addCompletion { done?() } } else { done?() }
    }
}
