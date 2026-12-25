import SwiftUI
import UIKit

/// 공감 그림 — 웹 public/ym-emoji 와 같은 그림(앱에 넣어 두어 바로 뜬다). 그림이 없는 글자는 글자 그대로
@MainActor
enum OtEmoji {
    struct Row: Identifiable, Hashable { let char: String, file: String, name: String, words: String; var id: String { char } }
    struct Group: Identifiable { let id: String, title: String, items: [Row] }

    static let groups: [Group] = OtEmojiTable.rows.components(separatedBy: "\n\n").compactMap { block in
        let lines = block.split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        guard let head = lines.first, head.count == 2 else { return nil }
        return Group(id: head[0], title: head[1], items: lines.dropFirst().compactMap { $0.count == 4 ? Row(char: $0[0], file: $0[1], name: $0[2], words: $0[3]) : nil })
    }
    /// 변이 선택자(U+FE0F)가 있든 없든 같은 그림
    private static func bare(_ e: String) -> String { String(String.UnicodeScalarView(e.unicodeScalars.filter { $0.value != 0xFE0F })) }
    private static let byChar: [String: Row] = Dictionary(groups.flatMap(\.items).map { (bare($0.char), $0) }, uniquingKeysWith: { a, _ in a })
    static func row(_ e: String) -> Row? { byChar[bare(e)] }
    static func image(_ e: String) -> UIImage? { row(e).flatMap { UIImage(named: "em-" + $0.file) } }
    static func name(_ e: String) -> String { row(e)?.name ?? e }

    /// 이름 · 낱말에 들어 있는 것
    static func search(_ q: String) -> [Row] {
        let raw = q.trimmingCharacters(in: .whitespacesAndNewlines), t = raw.lowercased()
        guard !t.isEmpty else { return [] }
        var seen = Set<String>()
        return groups.flatMap(\.items).filter { r in
            (r.name.contains(t) || r.words.split(separator: " ").contains { $0.contains(t) } || r.char == raw) && seen.insert(r.char).inserted
        }
    }
    // 최근 쓴 공감(이 기기)
    static var recents: [String] { Array(FTStore.list("office.react.recent").prefix(18)) }
    static func remember(_ e: String) { FTStore.set("office.react.recent", Array(([e] + recents.filter { $0 != e }).prefix(18))) }
}

struct OtEmojiView: View {
    let char: String
    var size: CGFloat = 24
    var body: some View {
        if let image = OtEmoji.image(char) { Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size) }
        else { Text(char).font(.system(size: size * 0.86)).frame(width: size, height: size) }
    }
}

/// 사진 없는 사람의 얼굴 — 같은 사람은 늘 같은 색(열 가지)
@MainActor
enum OtFaceArt {
    private static let tones: [[UInt32]] = [
        [0x95E6DD, 0x7DD6D1, 0x37C0B4, 0x2EBAAE], [0x9EDFFE, 0x8BCEF3, 0x4DB6E3, 0x46B0DD], [0xB8D7FF, 0xA2C6FC, 0x75ACF0, 0x6FA6EA], [0xCFCFFE, 0xC1BBF9, 0xA19EEF, 0x9B99E8],
        [0xECC4F6, 0xE0B1E4, 0xC891D7, 0xC28BD1], [0xFEBFDC, 0xF1ADC8, 0xDF8AB4, 0xD984AE], [0xFFC3C2, 0xF7AEA9, 0xE88A8B, 0xE28486], [0xFFC7A2, 0xEEB78B, 0xE19460, 0xDB8E5A],
        [0xEDD197, 0xDAC182, 0xCBA24B, 0xC59D45], [0xB9E2B0, 0xA2D3A1, 0x82BA73, 0x7CB46E],
    ]
    private static let squircle = path("M144 72L143.8 81.4L143.1 88.7L141.9 95.3L140.4 101.4L138.3 107.1L135.9 112.4L133 117.3L129.7 121.8L125.9 125.9L121.8 129.7L117.3 133L112.4 135.9L107.1 138.3L101.4 140.4L95.3 141.9L88.7 143.1L81.4 143.8L72 144L62.6 143.8L55.3 143.1L48.7 141.9L42.6 140.4L36.9 138.3L31.6 135.9L26.7 133L22.2 129.7L18.1 125.9L14.3 121.8L11 117.3L8.1 112.4L5.7 107.1L3.6 101.4L2.1 95.3L0.9 88.7L0.2 81.4L0 72L0.2 62.6L0.9 55.3L2.1 48.7L3.6 42.6L5.7 36.9L8.1 31.6L11 26.7L14.3 22.2L18.1 18.1L22.2 14.3L26.7 11L31.6 8.1L36.9 5.7L42.6 3.6L48.7 2.1L55.3 0.9L62.6 0.2L72 0L81.4 0.2L88.7 0.9L95.3 2.1L101.4 3.6L107.1 5.7L112.4 8.1L117.3 11L121.8 14.3L125.9 18.1L129.7 22.2L133 26.7L135.9 31.6L138.3 36.9L140.4 42.6L141.9 48.7L143.1 55.3L143.8 62.6Z")
    private static let person: UIBezierPath = {
        let p = path("M42 95C42 86.12 56.1 78.25 72 78.25C87.9 78.25 102 86.12 102 95L102 96.5C102 100.5 96.18 103.75 89 103.75L55 103.75C47.82 103.75 42 100.5 42 96.5Z")
        p.append(UIBezierPath(arcCenter: CGPoint(x: 72, y: 56.75), radius: 17.3, startAngle: 0, endAngle: .pi * 2, clockwise: true))
        return p
    }()
    private static var made: [String: UIImage] = [:]

    /// 웹과 같은 셈 — 글자 코드(UTF-16)로
    private static func tone(_ seed: String) -> Int {
        var h: UInt32 = 0
        for c in (seed.isEmpty ? "?" : seed).unicodeScalars { h = h &* 31 &+ UInt32(String(c).utf16.first ?? 0) }
        return Int(h % UInt32(tones.count))
    }
    static func image(_ seed: String, _ size: CGFloat) -> UIImage {
        let t = tone(seed), key = "\(t)|\(size)"
        if let hit = made[key] { return hit }
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { draw(tones[t], in: CGRect(x: 0, y: 0, width: size, height: size), $0.cgContext) }
        made[key] = image
        return image
    }
    private static func draw(_ c: [UInt32], in rect: CGRect, _ g: CGContext) {
        g.saveGState()
        g.translateBy(x: rect.minX, y: rect.minY)
        g.scaleBy(x: rect.width / 144, y: rect.height / 144)
        fill(squircle, c[0], c[1], g)
        fill(person, c[2], c[3], g)
        g.restoreGState()
    }
    private static func fill(_ p: UIBezierPath, _ a: UInt32, _ b: UInt32, _ g: CGContext) {
        g.saveGState()
        g.addPath(p.cgPath); g.clip()
        let box = p.bounds
        if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(ft: a).cgColor, UIColor(ft: b).cgColor] as CFArray, locations: [0, 1]) {
            g.drawLinearGradient(shade, start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [])
        }
        g.restoreGState()
    }
    /// 방 사진(카톡 단체방 모음) — 넷이면 2×2 · 셋이면 위 하나 아래 둘 · 둘이면 대각 · 하나면 그대로
    static func room(_ people: [OtMember], _ size: CGFloat) -> UIImage {
        let list = people.prefix(4)
        guard list.count > 1 else { return image(list.first?.seed ?? "room", size) }
        let key = "r\(size)|" + list.map { String(tone($0.seed)) }.joined(separator: ",")
        if let hit = made[key] { return hit }
        let gap = max(2, (size / 40).rounded()), t = ((size - gap) / 2).rounded(.down), far = t + gap
        let at: [CGPoint] = switch list.count {
        case 2: [.zero, CGPoint(x: far, y: far)]
        case 3: [CGPoint(x: (size - t) / 2, y: 0), CGPoint(x: 0, y: far), CGPoint(x: far, y: far)]
        default: [.zero, CGPoint(x: far, y: 0), CGPoint(x: 0, y: far), CGPoint(x: far, y: far)]
        }
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { r in
            for (p, o) in zip(list, at) { draw(tones[tone(p.seed)], in: CGRect(origin: o, size: CGSize(width: t, height: t)), r.cgContext) }
        }
        made[key] = image
        return image
    }

    /// SVG 길(M · L · C · H · V · Z 큰 글자만) — 얼굴과 말풍선 꼬리
    static func path(_ d: String) -> UIBezierPath {
        let p = UIBezierPath(), s = Scanner(string: d)
        s.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        var op: Character = "M"
        func n() -> CGFloat { CGFloat(s.scanDouble() ?? 0) }
        func pt() -> CGPoint { let x = n(); return CGPoint(x: x, y: n()) }
        while !s.isAtEnd {
            if let c = s.scanCharacters(from: CharacterSet(charactersIn: "MLCHVZ")) { op = c.last! }
            switch op {
            case "M": p.move(to: pt()); op = "L"
            case "L": p.addLine(to: pt())
            case "H": p.addLine(to: CGPoint(x: n(), y: p.currentPoint.y))
            case "V": p.addLine(to: CGPoint(x: p.currentPoint.x, y: n()))
            case "C": let a = pt(), b = pt(); p.addCurve(to: pt(), controlPoint1: a, controlPoint2: b)
            default: p.close(); if s.scanCharacter() == nil { return p }; s.currentIndex = d.index(before: s.currentIndex)
            }
        }
        return p
    }
}

struct OtFace: View {
    let seed: String
    var size: CGFloat = 36
    init(_ m: OtMember, _ size: CGFloat = 36) { seed = m.seed; self.size = size }
    init(seed: String, _ size: CGFloat = 36) { self.seed = seed; self.size = size }
    var body: some View { Image(uiImage: OtFaceArt.image(seed, size)).accessibilityHidden(true) }
}
struct OtRoomFace: View {
    let room: OtRoom
    var size: CGFloat = 50
    init(_ room: OtRoom, _ size: CGFloat = 50) { self.room = room; self.size = size }
    var body: some View { Image(uiImage: OtFaceArt.room(room.faces, size)).accessibilityHidden(true) }
}

/// 사내 톡방 색(웹 chatKit 라이트)
enum OtColor {
    static let mine = UIColor(ft: 0x3182F6), bubble = UIColor(ft: 0xF1F2F4), ink = UIColor(ft: 0x191919), ink2 = UIColor(ft: 0x555A62), ink3 = UIColor(ft: 0x8B9098), ink4 = UIColor(ft: 0xA8ADB4)
    static let blue = UIColor(ft: 0x2F7BEA), red = UIColor(ft: 0xFF3D27), hit = UIColor(ft: 0x3182F6, 0.18), line = UIColor(ft: 0xECEDEF), field = UIColor(ft: 0xF4F4F5), ph = UIColor(ft: 0x9AA0A8), skeleton = UIColor(ft: 0xEEEFF1)
}
