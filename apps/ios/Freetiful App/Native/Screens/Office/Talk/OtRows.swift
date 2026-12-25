import UIKit

/// 잰 글과 놓을 자리
struct OtPlaced { let layout: OtTextLayout; let origin: CGPoint; var frame: CGRect { CGRect(origin: origin, size: layout.size) } }

/// 글 한 줄의 자리 — 미리 다 셈해 두고 셀은 이 값대로 놓기만 한다. 좌표는 줄 왼쪽 위에서
struct OtBox {
    struct Chip { let emoji: String, count: Int, mine: Bool, frame: CGRect }
    let message: OtMessage
    let mine: Bool, head: Bool, tail: Bool
    var callsMe = false
    var name: CGRect?
    var chip: CGRect?
    /// 말풍선. 사진 · 이모지만 있는 글은 바탕이 없다(bare)
    var bubble = CGRect.zero
    var bare = false
    var big = 0
    // 말풍선 안(좌표는 말풍선 왼쪽 위에서)
    var reply: CGRect?
    var media: CGRect?
    var file: CGRect?
    var text: OtPlaced?
    var rest: OtPlaced?
    var go: CGRect?
    // 말풍선 밖
    var unread = 0
    var time: String?
    var bookmarked = false
    var card: OtLinkBox?
    var reactions: [Chip] = []
    var addReaction: CGRect?
    var summary: (frame: CGRect, text: OtPlaced)?
    var watching: CGRect?
    var height: CGFloat = 0
    /// 꼬리는 묶음 첫 말풍선에만(바탕 없는 글에는 없다)
    var hasTail: Bool { head && !bare }
}

struct OtLine {
    enum Kind { case day(Int), message(OtBox), issue(OtIssue, mine: Bool) }
    let id: String
    let kind: Kind
    let height: CGFloat
    /// 달라지면 그 줄을 다시 그린다
    let stamp: Int
    var box: OtBox? { if case .message(let b) = kind { b } else { nil } }
    var message: OtMessage? { box?.message }
}

/// 사진 · 동영상 상자(웹 media.ts · video.ts) — 비율을 지키고 아주 가는 것만 자른다
@MainActor
enum OtMediaBox {
    /// 크기 없이 올라온 옛 사진 — 받아 본 크기를 기억해 다음에는 처음부터 제 자리로
    private static var learned: [String: CGSize] = [:]
    static func learn(_ a: OtAttachment, _ size: CGSize) -> Bool {
        guard a.w == nil || a.h == nil, learned[a.path] == nil, size.width > 0, size.height > 0 else { return false }
        learned[a.path] = size
        return true
    }
    static func natural(_ a: OtAttachment) -> CGSize? {
        if let w = a.w, let h = a.h, w > 0, h > 0 { return CGSize(width: w, height: h) }
        return learned[a.path]
    }
    static func size(_ a: OtAttachment, screen: CGFloat) -> CGSize {
        let most = min(230, screen * 0.6), least = min(120, most)
        guard let n = natural(a) else { return a.isVideo ? CGSize(width: most.rounded(), height: (most * 9 / 16).rounded()) : CGSize(width: min(200, most).rounded(), height: 150) }
        if a.isVideo {
            let w = max(least, min(most, n.width))
            return CGSize(width: w.rounded(), height: max(1, min(300, w * n.height / n.width).rounded()))
        }
        let k = min(1, most / n.width, 300 / n.height)
        var w = n.width * k, h = n.height * k
        if w < least { w = least; h = min(300, least * n.height / n.width) }
        return CGSize(width: w.rounded(), height: max(1, h.rounded()))
    }
}

/// 글 목록 → 줄 목록
@MainActor
final class OtRowBuilder {
    /// 방에서 온 값(대화상대 · 내 설정)
    struct Room: Hashable {
        var me = ""
        var myName = ""
        /// 태그로 칠할 이름(@전체 · 내 이름 포함)
        var names: [String] = []
        var members: [String] = []
        /// AI 가 읽지 않는 방(1:1 · 나와의 채팅)
        var quiet = false
        var bookmarks: Set<String> = []
        init() {}
        @MainActor init(_ room: OtRoom?) {
            let mine = OtStore.shared.me
            me = mine.id; myName = mine.name
            guard let room else { return }
            quiet = room.isDm
            bookmarks = Set(room.prefs.bookmarks)
            members = room.members.map(\.id)
            if !room.isDm { names = room.members.filter { $0.id != me }.map(\.name) + (room.members.count >= OtMention.allMinimum ? [OtMention.all] : []) + (myName.isEmpty ? [] : [myName]) }
        }
    }
    var width: CGFloat = 0
    var term = ""
    var room = Room()
    var issueHeight: (OtIssue, CGFloat) -> CGFloat = { _, _ in 0 }
    private var memo: [String: OtLine] = [:]

    var bubbleMax: CGFloat { min(286, width - 132) }

    func lines(_ talk: OtTalk) -> [OtLine] {
        let list = talk.messages
        func card(_ m: OtMessage) -> OtIssue? { talk.issues[m.id].flatMap { $0.status == "dismissed" ? nil : $0 } }
        var base = Hasher()
        base.combine(width); base.combine(term); base.combine(room.me); base.combine(room.names); base.combine(room.quiet)
        let common = base.finalize()
        var out: [OtLine] = [], kept: [String: OtLine] = [:]
        out.reserveCapacity(list.count + 24)
        kept.reserveCapacity(list.count + 24)
        for row in OtRow.group(list, breakAfter: { card($0) != nil }) {
            switch row {
            case .day(let d): out.append(OtLine(id: row.key, kind: .day(d), height: 58, stamp: d))
            case .message(let m, let head, let tail):
                let unread = unread(m, talk.reads), marked = room.bookmarks.contains(m.id), issue = card(m), link = preview(m)
                var h = Hasher()
                h.combine(common); h.combine(m); h.combine(head); h.combine(tail); h.combine(unread); h.combine(marked); h.combine(issue != nil); h.combine(link?.url)
                h.combine(m.attachment.flatMap(OtMediaBox.natural)?.width)
                let stamp = h.finalize()
                let line: OtLine
                if let hit = memo[m.key], hit.stamp == stamp { line = hit } else {
                    let b = box(m, head: head, tail: tail, unread: unread, marked: marked, hasIssue: issue != nil, link: link)
                    line = OtLine(id: m.key, kind: .message(b), height: b.height, stamp: stamp)
                }
                kept[m.key] = line
                out.append(line)
                guard let issue else { continue }
                let mine = m.senderId == room.me
                var s = Hasher()
                s.combine(issue); s.combine(mine); s.combine(width)
                out.append(OtLine(id: "i-" + issue.id, kind: .issue(issue, mine: mine), height: 8 + issueHeight(issue, issueWidth(mine)), stamp: s.finalize()))
            }
        }
        memo = kept
        return out
    }
    func issueWidth(_ mine: Bool) -> CGFloat { min(360, width - (mine ? 72 : 68)) }

    /// 옛 글이 붙기 전에 조금씩 재 둔다 — 스크롤 중에 한꺼번에 재지 않게
    func warm(_ list: [OtMessage]) async {
        var began = CACurrentMediaTime()
        for m in list.reversed() where memo[m.key] == nil {
            _ = box(m, head: true, tail: true, unread: 0, marked: false, hasIssue: false, link: nil)
            guard CACurrentMediaTime() - began > 0.003 else { continue }
            try? await Task.sleep(for: .milliseconds(6))
            began = CACurrentMediaTime()
        }
    }

    private func unread(_ m: OtMessage, _ reads: [String: Date]) -> Int {
        guard !m.pending, !m.failed else { return 0 }
        return room.members.reduce(0) { n, id in id == m.senderId || id == room.me ? n : n + (reads[id].map { $0 < m.at } ?? true ? 1 : 0) }
    }
    private func preview(_ m: OtMessage) -> OtLinkPreview? {
        guard !m.pending, !m.failed, !m.deleted, m.body.contains("://"), let url = OtText.previewLink(OtText.workspace(m.body)?.text ?? m.body) else { return nil }
        return OtLinkBook.shared.card(url)
    }

    // MARK: 한 줄

    private func box(_ m: OtMessage, head: Bool, tail: Bool, unread: Int, marked: Bool, hasIssue: Bool, link: OtLinkPreview?) -> OtBox {
        let mine = m.senderId == room.me
        var b = OtBox(message: m, mine: mine, head: head, tail: tail)
        b.callsMe = OtMention.calls(m, me: room.me)
        b.unread = unread; b.bookmarked = marked
        b.time = tail ? OtFormat.clock(m.at) : nil
        var y: CGFloat = head ? 15 : 8
        let left: CGFloat = 52, right = width - 12
        if !mine, head { b.name = CGRect(x: left, y: y + 1, width: width - left - 16, height: 14); y += 21 }
        if head, m.category != .free, m.categorySource == "user" || m.categorySource == "ai" {
            let w = 14 + OtMeasure.width(m.category.label, .ft(11, .bold)) + (m.categorySource == "ai" ? 12 : 0)
            b.chip = CGRect(x: mine ? right - w : left, y: y, width: w, height: 20)
            y += 25
        }

        let size = inside(&b)
        b.bubble = CGRect(x: mine ? right - size.width : left, y: y, width: size.width, height: size.height)
        y += size.height

        if let link {
            let card = OtLinkBox(link, mine: mine, x: mine ? right : left, y: y + 4, width: min(300, width - 132))
            b.card = card
            y = card.frame.maxY
        }
        if !m.reactions.isEmpty { y = react(&b, m, y + 4, left: left, right: right) }
        if let words = m.imageSummary {
            let w = min(300, width - 110), layout = OtTextLayout.plain(words, size: 13.5, line: 20, color: OtColor.ink2, width: w - 24)
            let wide = max(layout.size.width, 80) + 24, box = CGRect(x: mine ? right - wide : left, y: y + 6, width: wide, height: 10 + 15 + 4 + layout.size.height + 10)
            b.summary = (box, OtPlaced(layout: layout, origin: CGPoint(x: 12, y: 29)))
            y = box.maxY
        }
        if !room.quiet, !hasIssue, m.category == .bug || m.category == .feature, m.aiStatus == "pending", !m.pending, !m.failed, m.scheduledAt == nil {
            b.watching = CGRect(x: mine ? 60 : left, y: y + 6, width: width - (mine ? 72 : left + 16), height: 16)
            y += 22
        }
        b.height = y
        return b
    }

    /// 말풍선 안쪽 — 답장 머리 · 첨부 · 글 · 바로가기 단추. 돌려주는 값 = 말풍선 크기
    private func inside(_ b: inout OtBox) -> CGSize {
        let m = b.message, a = m.attachment, most = bubbleMax
        let picture = a?.kind == .image || (a?.kind == .gif && a?.url != nil) || m.isVideo
        if a == nil, m.reply == nil {
            b.big = OtText.emojiOnly(m.body)
            if b.big > 0 {
                let layout = OtTextLayout.emoji(m.body.trimmingCharacters(in: .whitespacesAndNewlines), count: b.big)
                b.bare = true
                b.text = OtPlaced(layout: layout, origin: CGPoint(x: 0, y: 2))
                return CGSize(width: layout.size.width, height: layout.size.height + 4)
            }
        }
        b.bare = picture && m.body.isEmpty && m.reply == nil
        var w: CGFloat = 0, y: CGFloat = 0
        if let r = m.reply {
            // 그림만 달린 답장은 그림 폭에 맞춘다(머리가 말풍선을 넓히지 않게)
            if !(picture && m.body.isEmpty) {
                w = min(most, 22 + max(OtMeasure.width(OtReplyHead.title(r), .ft(12, .bold)), min(240, OtMeasure.width(OtReplyHead.words(r), .ft(12)) + (r.video && !r.deleted ? 15 : 0))))
            }
            b.reply = CGRect(x: 0, y: 0, width: 0, height: 48)
            y = 48
        }
        if let a {
            if picture {
                let s = OtMediaBox.size(a, screen: width)
                b.media = CGRect(origin: CGPoint(x: 0, y: y), size: s)
                w = max(w, s.width); y += s.height
            } else if a.kind == .file {
                b.file = CGRect(x: 0, y: y, width: min(250, width * 0.64, most), height: 62)
                w = max(w, b.file!.width); y += 62
            }
        }
        if !m.body.isEmpty {
            let ws = OtText.workspace(m.body), room = most - 22
            let layout = OtTextLayout.body(ws?.head ?? m.body, mine: b.mine, width: room, names: self.room.names, me: self.room.myName, term: term)
            b.text = OtPlaced(layout: layout, origin: CGPoint(x: 11, y: y + 7))
            w = max(w, layout.size.width + 22)
            y += 7 + layout.size.height
            if let ws {
                if !ws.rest.isEmpty {
                    let rest = OtTextLayout.plain(ws.rest, size: 13, line: 19, color: (b.mine ? UIColor.white : OtColor.ink).withAlphaComponent(0.55), width: room)
                    b.rest = OtPlaced(layout: rest, origin: CGPoint(x: 11, y: y + 3))
                    w = max(w, rest.size.width + 22)
                    y += 3 + rest.size.height
                }
                w = max(w, min(most, 222))
                b.go = CGRect(x: 11, y: y + 10, width: w - 22, height: 44)
                y += 56
            }
            y += 7
        }
        w = min(most, max(w, 24))
        b.reply?.size.width = w
        b.file?.size.width = w
        return CGSize(width: w, height: max(y, 1))
    }

    /// 공감 줄 — 폭이 넘치면 다음 줄로
    private func react(_ b: inout OtBox, _ m: OtMessage, _ top: CGFloat, left: CGFloat, right: CGFloat) -> CGFloat {
        let from = b.mine ? 60 : left, room = (b.mine ? right : width - 16) - from
        var rows: [[(OtReaction?, CGFloat)]] = [[]], used: CGFloat = 0
        for item in m.reactions.map(Optional.some) + [nil] {
            let w = item.map { 6 + 16 + 3 + OtMeasure.width("\($0.ids.count)", .ft(12, .semibold)) + 8 } ?? 28
            if used > 0, used + 4 + w > room { rows.append([]); used = 0 }
            rows[rows.count - 1].append((item, w))
            used += (used > 0 ? 4 : 0) + w
        }
        var y = top
        for row in rows {
            let total = row.reduce(-4) { $0 + $1.1 + 4 }
            var x = b.mine ? right - total : left
            for (item, w) in row {
                let f = CGRect(x: x, y: y, width: w, height: 24)
                if let item { b.reactions.append(.init(emoji: item.emoji, count: item.ids.count, mine: item.ids.contains(self.room.me), frame: f)) } else { b.addReaction = f }
                x += w + 4
            }
            y += 28
        }
        return y - 4
    }
}

/// 한 줄 글자 폭 — 같은 글을 되풀이해 재지 않는다
@MainActor
enum OtMeasure {
    private static let cache: NSCache<NSString, NSNumber> = { let c = NSCache<NSString, NSNumber>(); c.countLimit = 1500; return c }()
    static func width(_ s: String, _ font: UIFont) -> CGFloat {
        let key = "\(font.fontName)\(font.pointSize)|\(s)" as NSString
        if let hit = cache.object(forKey: key) { return CGFloat(hit.doubleValue) }
        let w = ceil((s as NSString).size(withAttributes: [.font: font]).width)
        cache.setObject(NSNumber(value: Double(w)), forKey: key)
        return w
    }
}
