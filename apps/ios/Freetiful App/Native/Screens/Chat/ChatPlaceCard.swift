import MapKit
import UIKit

/// 위치 말풍선 — 지도 그림 · 이름 · 주소 · '네이버 지도에서 보기'
final class ChatPlaceCard: UIView, ChatContent {
    private let map = UIImageView()
    private let title = UILabel(), sub = UILabel(), link = UILabel()
    private let pin = UIImageView()
    private var showing = ""
    private static let mapHeight: CGFloat = 120

    override init(frame: CGRect) {
        super.init(frame: frame)
        map.contentMode = .scaleAspectFill
        map.clipsToBounds = true
        map.layer.cornerRadius = 20
        map.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        map.backgroundColor = UIColor(ft: 0xE5E8EB)
        title.font = .ft(15, .bold); title.numberOfLines = 0
        sub.font = .ft(12); sub.numberOfLines = 0
        link.font = .ft(12, .semibold); link.text = "네이버 지도에서 보기"
        [map, title, sub, pin, link].forEach(addSubview)
        isUserInteractionEnabled = false
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    struct Texts { var title: String; var sub: String; var mapped: Bool }
    /// 좌표만 있는 옛 글은 주소를 화면에서만 붙인다
    private static var reverse: [String: String] = [:]
    static func texts(_ m: ChatMessage) -> Texts {
        let c = m.coordinate, name = m.meta.placeName.text ?? "", address = m.meta.address.text ?? ""
        let body = m.content == "내 위치를 공유했습니다" ? "" : m.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = c != nil ? (m.senderId == ChatStore.shared.me ? "내 위치" : "상대가 보낸 위치") : "공유한 장소"
        let title = [name, body, address].first { !$0.isEmpty } ?? fallback
        let shown = !address.isEmpty ? address : (reverse[m.key] ?? "")
        return Texts(title: title, sub: shown != title ? shown : "", mapped: c.map { inKorea($0.lat, $0.lng) } ?? false)
    }
    static func inKorea(_ lat: Double, _ lng: Double) -> Bool { lat > 32.5 && lat < 39.5 && lng > 124 && lng < 132.5 }

    private static func height(_ text: String, _ font: UIFont, _ width: CGFloat) -> CGFloat {
        text.isEmpty ? 0 : ceil((text as NSString).boundingRect(with: CGSize(width: width, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil).height)
    }
    static func size(_ m: ChatMessage, limit: CGFloat) -> CGSize {
        let w = min(240, limit), t = texts(m)
        let sub = height(t.sub, .ft(12), w - 32)
        return CGSize(width: w, height: (t.mapped ? mapHeight : 0) + 12 + height(t.title, .ft(15, .bold), w - 32) + (sub > 0 ? sub + 3 : 0) + 8 + 16 + 13)
    }

    func show(_ b: ChatBubble) {
        let m = b.message, t = Self.texts(m)
        title.text = t.title
        title.textColor = b.mine ? .white : .ftInk
        sub.text = t.sub
        sub.textColor = b.mine ? UIColor.white.withAlphaComponent(0.8) : .ftSub
        let tone = b.mine ? UIColor.white.withAlphaComponent(0.9) : UIColor(ft: 0x3180F7)
        link.textColor = tone
        pin.image = FTGlyph.image("lu-MapPin", 13, tint: tone)
        map.isHidden = !t.mapped
        setNeedsLayout()
        guard showing != m.key else { return }
        showing = m.key
        map.image = nil
        guard let c = m.coordinate, t.mapped else { return }
        let key = m.key
        if let hit = ChatMapShot.cached(c.lat, c.lng) { map.image = hit } else {
            Task { [weak self] in
                let shot = await ChatMapShot.load(c.lat, c.lng, CGSize(width: 260, height: Self.mapHeight))
                guard let self, self.showing == key, let shot else { return }
                UIView.transition(with: self.map, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.map.image = shot }
            }
        }
        if m.meta.placeName.text == nil, m.meta.address.text == nil, m.content == "내 위치를 공유했습니다" || m.content.isEmpty, Self.reverse[key] == nil {
            Self.reverse[key] = ""
            Task {
                guard let hit = await FTPlace.address(.init(latitude: c.lat, longitude: c.lng)) else { return }
                Self.reverse[key] = hit.address.isEmpty ? hit.short : hit.address
                NotificationCenter.default.post(name: .chatMediaSized, object: nil)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        map.frame = CGRect(x: 0, y: 0, width: w, height: Self.mapHeight)
        var y: CGFloat = (map.isHidden ? 0 : Self.mapHeight) + 12
        let th = Self.height(title.text ?? "", title.font, w - 32)
        title.frame = CGRect(x: 16, y: y, width: w - 32, height: th)
        y += th
        let sh = Self.height(sub.text ?? "", sub.font, w - 32)
        if sh > 0 { sub.frame = CGRect(x: 16, y: y + 3, width: w - 32, height: sh); y += sh + 3 } else { sub.frame = .zero }
        pin.frame = CGRect(x: 16, y: y + 9.5, width: 13, height: 13)
        link.frame = CGRect(x: 33, y: y + 8, width: w - 48, height: 16)
    }

    /// 누르면 네이버 지도(앱이 있으면 앱)
    static func open(_ m: ChatMessage) {
        let t = texts(m), c = m.coordinate
        FTNav.shared.openExternal(FTPlace(name: t.title, address: t.sub, lat: c?.lat, lng: c?.lng).naverURL)
    }
}

/// 지도 그림 한 장 — 목록에선 움직이는 지도를 쓰지 않는다(스크롤이 무거워진다)
@MainActor
enum ChatMapShot {
    private static let memory: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 40; return c }()
    private static func key(_ lat: Double, _ lng: Double) -> NSString { String(format: "%.5f,%.5f", lat, lng) as NSString }
    static func cached(_ lat: Double, _ lng: Double) -> UIImage? { memory.object(forKey: key(lat, lng)) }

    static func load(_ lat: Double, _ lng: Double, _ size: CGSize) async -> UIImage? {
        if let hit = cached(lat, lng) { return hit }
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: .init(latitude: lat, longitude: lng), latitudinalMeters: 420, longitudinalMeters: 420)
        options.size = size
        options.traitCollection = UITraitCollection(userInterfaceStyle: .light)
        options.pointOfInterestFilter = .includingAll
        guard let shot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            shot.image.draw(at: .zero)
            let p = shot.point(for: .init(latitude: lat, longitude: lng))
            pin.draw(at: CGPoint(x: p.x - pin.size.width / 2, y: p.y - pin.size.height))
        }
        memory.setObject(image, forKey: key(lat, lng))
        return image
    }

    /// 물방울 핀 — 뾰족한 끝이 그 자리(그림 아랫변 가운데)
    static let pin: UIImage = {
        let r: CGFloat = 14, size = CGSize(width: r * 2 + 4, height: 40), c = CGPoint(x: size.width / 2, y: r + 2), tip = CGPoint(x: c.x, y: size.height - 1)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let path = UIBezierPath(arcCenter: c, radius: r, startAngle: .pi * 0.8, endAngle: .pi * 0.2, clockwise: true)
            path.addQuadCurve(to: tip, controlPoint: CGPoint(x: c.x + r * 0.36, y: c.y + r * 1.2))
            path.addQuadCurve(to: CGPoint(x: c.x + r * cos(.pi * 0.8), y: c.y + r * sin(.pi * 0.8)), controlPoint: CGPoint(x: c.x - r * 0.36, y: c.y + r * 1.2))
            path.close()
            UIColor(ft: 0x3182F6).setFill()
            path.fill()
            UIColor.white.setStroke()
            path.lineWidth = 2
            path.stroke()
            UIColor.white.setFill()
            UIBezierPath(arcCenter: c, radius: 5, startAngle: 0, endAngle: .pi * 2, clockwise: true).fill()
        }
    }()
}
