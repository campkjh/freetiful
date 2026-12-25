import UIKit

/// 링크 미리보기 한 장
struct OtLinkPreview: Hashable {
    var url: String, title: String, desc: String?, image: String?, host: String
    init?(_ j: J) {
        guard let url = j.url.text, let title = j.title.text else { return nil }
        self.url = url; self.title = title; desc = j.description.text; image = j.image.text
        host = j.host.text ?? URL(string: url)?.host ?? url
    }
    var dict: [String: Any] { ["url": url, "title": title, "description": desc as Any? ?? NSNull(), "image": image as Any? ?? NSNull(), "host": host] }
}

/// 받은 카드를 기기에 기억한다(있으면 사흘, 없으면 하루) — 방을 다시 열면 첫 그림부터 카드가 있어 목록이 밀리지 않는다
@MainActor
final class OtLinkBook {
    static let shared = OtLinkBook()
    static let arrived = Notification.Name("ot.linkCard")
    private struct Entry { var at: Date, card: OtLinkPreview? }
    private var list: [String: Entry]?
    private var waiting: [String] = []
    private var running: Set<String> = []
    /// 못 받은 주소(로그인 · 너무 잦음) — 기기에 남기지 않고 잠시 뒤 다시
    private var failed: [String: Date] = [:]
    private static let key = "office.links"

    private init() {
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { _ in MainActor.assumeIsolated { OtLinkBook.shared.list = nil } }
    }
    private func open() -> [String: Entry] {
        if let list { return list }
        var out: [String: Entry] = [:]
        for j in FTCache.shared.read(Self.key, user: true, maxAge: 86400 * 3)?.j.arr ?? [] {
            if let url = j.key.text, let at = j.at.date { out[url] = Entry(at: at, card: OtLinkPreview(j.card)) }
        }
        list = out
        return out
    }
    /// 아는 카드. 모르면 받아 두고, 오면 알린다
    func card(_ url: String) -> OtLinkPreview? {
        if let hit = open()[url], Date().timeIntervalSince(hit.at) < (hit.card == nil ? 86400 : 86400 * 3) { return hit.card }
        if !running.contains(url), failed[url].map({ Date().timeIntervalSince($0) > 60 }) ?? true {
            // 늦게 부른 것(아래쪽 글)부터 받는다
            waiting.removeAll { $0 == url }
            waiting.append(url)
            DispatchQueue.main.async { self.pump() }
        }
        return nil
    }
    private func pump() {
        while running.count < 3, let url = waiting.popLast() {
            running.insert(url)
            Task {
                let r = await OfficeAPI.call("link_preview", ["url": url], timeout: 15)
                running.remove(url)
                if let j = r.j {
                    // 카드의 주소는 글에 적힌 그대로여야 같은 글에 다시 붙는다
                    var card = OtLinkPreview(j.preview)
                    card?.url = url
                    list?[url] = Entry(at: Date(), card: card)
                    save()
                    if card != nil { NotificationCenter.default.post(name: Self.arrived, object: nil) }
                } else { failed[url] = Date() }
                pump()
            }
        }
    }
    private func save() {
        let rows = (list ?? [:]).sorted { $0.value.at > $1.value.at }.prefix(200).map { url, e -> [String: Any] in
            ["key": url, "at": FTDate.isoString(e.at), "card": e.card?.dict as Any? ?? NSNull()]
        }
        FTCache.shared.write(Self.key, J(Array(rows)), user: true)
    }
}

/// 카드의 자리 — 그림 2:1 · 제목 두 줄 · 설명 두 줄 · 주소 한 줄, 옆에 공유 동그라미
@MainActor
struct OtLinkBox {
    let link: OtLinkPreview
    let frame: CGRect
    var image: CGRect?
    let title: CGRect
    var desc: CGRect?
    let host: CGRect
    let share: CGRect

    init(_ link: OtLinkPreview, mine: Bool, x: CGFloat, y: CGFloat, width: CGFloat) {
        self.link = link
        var top: CGFloat = 0
        if link.image != nil { image = CGRect(x: 0, y: 0, width: width, height: (width / 2).rounded()); top = image!.height }
        top += 10
        let room = width - 24, h = Self.lines(link.title, .ft(16, .bold), room) * 22
        title = CGRect(x: 12, y: top, width: room, height: h)
        top += h
        if let d = link.desc {
            let dh = Self.lines(d, .ft(14.5), room) * 21
            desc = CGRect(x: 12, y: top + 2, width: room, height: dh)
            top += 2 + dh
        }
        host = CGRect(x: 12, y: top + 3, width: room, height: 21)
        top += 24 + 11
        frame = CGRect(x: mine ? x - width : x, y: y, width: width, height: top)
        share = CGRect(x: mine ? frame.minX - 38 : frame.maxX + 8, y: frame.midY - 15, width: 30, height: 30)
    }
    private static func lines(_ s: String, _ font: UIFont, _ width: CGFloat) -> CGFloat { OtMeasure.width(s.replacingOccurrences(of: "\n", with: " "), font) <= width ? 1 : 2 }
}

final class OtLinkCardView: UIView {
    private let picture = UIImageView(), bone = UIView(), title = UILabel(), desc = UILabel(), host = UILabel()
    private var showing = ""
    private var task: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = OtColor.bubble
        layer.cornerRadius = 14; layer.cornerCurve = .continuous
        clipsToBounds = true
        isUserInteractionEnabled = false
        bone.backgroundColor = OtColor.skeleton
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        title.numberOfLines = 2; desc.numberOfLines = 2
        [bone, picture, title, desc, host].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ b: OtLinkBox) {
        bone.isHidden = b.image == nil; picture.isHidden = b.image == nil; desc.isHidden = b.desc == nil
        if let f = b.image { bone.frame = f; picture.frame = f }
        title.frame = b.title; host.frame = b.host
        if let f = b.desc { desc.frame = f }
        guard b.link.url != showing else { return }
        showing = b.link.url
        title.attributedText = Self.text(b.link.title, .ft(16, .bold), OtColor.ink, 22)
        desc.attributedText = b.link.desc.map { Self.text($0, .ft(14.5), OtColor.ink3, 21) }
        let link = NSMutableAttributedString(attributedString: Self.text(b.link.host, .ft(14.5), OtColor.blue, 21))
        link.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: OtColor.blue], range: NSRange(location: 0, length: link.length))
        host.attributedText = link
        task?.cancel()
        picture.image = nil
        guard let src = b.link.image, let url = URL(string: src) else { return }
        if let hit = FTImageLoader.shared.cached(url, px: 900) { picture.image = hit; return }
        let id = showing
        task = Task { [weak self] in
            guard let got = await FTImageLoader.shared.load(url, px: 900), let self, self.showing == id else { return }
            self.picture.image = got
            self.picture.alpha = 0
            UIView.animate(withDuration: 0.32, delay: 0, options: .allowUserInteraction) { self.picture.alpha = 1 }
        }
    }
    private static func text(_ s: String, _ font: UIFont, _ color: UIColor, _ line: CGFloat) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = line; p.maximumLineHeight = line
        p.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: s.replacingOccurrences(of: "\n", with: " "), attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p, .kern: -0.2, .baselineOffset: (line - font.lineHeight) / 4])
    }
}
