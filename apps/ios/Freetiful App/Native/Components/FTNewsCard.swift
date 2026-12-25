import SwiftUI
import CoreImage.CIFilterBuiltins

// 뉴스룸 카드 — 4:3 · 그림 가득 · 아래는 그림을 흐린 막 위에 '태그 | 날짜' + 굵은 제목(웹 NewsroomCard).
// 공지사항 · 시크릿 미션 · 비즈 뉴스가 같이 쓴다.

struct FTNewsArt: Equatable {
    var src: String
    var bg: UInt32
    /// 칸 가득 채우는 그림(false = 동물 친구 — 배경이 단색이라 위로 올려 앉힌다)
    var cover = true
    var position = UnitPoint(x: 0.5, y: 0.35)
    /// 아래 막 짙기(가운데 · 맨 아래)
    var veilMid = 0.42
    var veilEnd = 0.62
}

struct FTNewsCard: View {
    let art: FTNewsArt
    let tag: String
    var date: String?
    let title: String
    /// 맨 앞 파란 글자(고정 · 참여하기 등)
    var pin: String?
    let action: () -> Void

    @State private var haze: UIImage?

    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            Color(ft: art.bg).aspectRatio(4 / 3, contentMode: .fit)
                .overlay { picture }
                .overlay { veil }
                .overlay(alignment: .bottomLeading) { words }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var picture: some View {
        if art.cover {
            FTImage(art.src, side: 420, anchor: art.position, placeholder: Color(ft: art.bg)) { image in
                Task { haze = await FTHaze.of(art.src, image) }
            }
        } else {
            GeometryReader { box in
                let h = box.size.height * 1.08
                FTImage(art.src, side: 420, placeholder: Color(ft: art.bg))
                    .frame(width: h, height: h)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                    .position(x: box.size.width / 2, y: -box.size.height * 0.06 + h / 2)
            }
        }
    }

    /// 아래 3분의 2 — 흐린 그림이 서서히 짙어지고 그 위에 카드 자기 색 막
    private var veil: some View {
        GeometryReader { box in
            let h = box.size.height * 0.66
            ZStack(alignment: .bottom) {
                if let haze, art.cover {
                    FTHazeLayer(image: haze, anchor: art.position)
                        .mask(alignment: .bottom) {
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.5), location: 0.3), .init(color: .black, location: 0.6)], startPoint: .top, endPoint: .bottom).frame(height: h)
                        }
                }
                LinearGradient(stops: [.init(color: Color(ft: art.bg, 0), location: 0), .init(color: Color(ft: art.bg, art.veilMid), location: 0.5), .init(color: Color(ft: art.bg, art.veilEnd), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h)
            }
        }
        .allowsHitTesting(false)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let pin { Text(pin).ft(13, .semibold, .ftBlue); bar }
                Text(tag).ft(13, .medium, .ftSub)
                if let date, !date.isEmpty { bar; Text(date).ft(13, .medium, .ftSub) }
            }
            Text(title).ft(19, .bold, .ftInk, lh: 1.38, ls: -0.5).lineLimit(2).multilineTextAlignment(.leading)
        }
        .padding(24)
    }
    private var bar: some View { Rectangle().fill(Color.ftHint.opacity(0.5)).frame(width: 1, height: 11) }
}

/// 미리 흐려 둔 작은 그림 — 스크롤할 때마다 흐리게 만들지 않는다
actor FTHaze {
    private static let shared = FTHaze()
    private var made: [String: UIImage] = [:]
    private let context = CIContext()

    static func of(_ key: String, _ image: UIImage) async -> UIImage? { await shared.make(key, image) }

    private func make(_ key: String, _ image: UIImage) -> UIImage? {
        if let hit = made[key] { return hit }
        guard let cg = image.cgImage else { return nil }
        let k = 96 / CGFloat(cg.width)
        let small = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: k, y: k))
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = small.clampedToExtent()
        blur.radius = 7
        guard let out = blur.outputImage, let done = context.createCGImage(out, from: small.extent.integral) else { return nil }
        let result = UIImage(cgImage: done)
        if made.count > 80 { made.removeAll() }
        made[key] = result
        return result
    }
}

/// FTImage(.fill) 와 같은 자리에 겹쳐 그린다
struct FTHazeLayer: View {
    let image: UIImage
    let anchor: UnitPoint
    var body: some View {
        GeometryReader { box in
            let k = max(box.size.width / max(1, image.size.width), box.size.height / max(1, image.size.height))
            let w = image.size.width * k, h = image.size.height * k
            Image(uiImage: image).resizable().interpolation(.high).frame(width: w, height: h)
                .offset(x: (box.size.width - w) * anchor.x, y: (box.size.height - h) * anchor.y)
        }
        .clipped()
    }
}

/// 공지 그림 고르기 — 공지 전용 그림이 있으면 그것, 없으면 동물 친구 20장을 id 로 나눠 준다(바로 옆 칸과 겹치지 않게)
enum FTNoticeArt {
    private static let bg: [UInt32] = [0xFCD8BA, 0xFCBAB4, 0x9C9CE4, 0xD8FCE4, 0xFCEAA8, 0xD8C0E4, 0xB4D8F0, 0xD8F6DE, 0xFCD2B4, 0xD8C6F6,
                                       0xC6E4C6, 0xF6E4C6, 0xD2F0CC, 0xFCD2C0, 0xFCF0AE, 0xB4DEF6, 0xFCCCCC, 0xBAE4E4, 0xD8C0F0, 0xC6DEC6]
    /// 그림 아래쪽 평균 색(/images/notices/v2/NN.webp)
    private static let tints: [String: UInt32] = [
        "01": 0xEAF3ED, "02": 0xE5EDF7, "03": 0xE0E6F3, "04": 0xEAEDFA, "05": 0xD0DBEE, "06": 0xD6E5F9, "07": 0xE9E7EB,
        "08": 0xDAE5F5, "09": 0xE0E7F5, "10": 0xDFEAF7, "11": 0xEEF1F8, "12": 0xDBE5F2, "13": 0xD8E0ED, "14": 0xDEE7F5,
        "15": 0xE7EDF8, "16": 0xD7DFEE, "17": 0xCDCFD8, "18": 0xDAEDF7, "19": 0xE6ECF3, "20": 0xD5DDED, "21": 0xE8F6F7,
        "22": 0xE0EBF8, "23": 0xEBEFF9, "24": 0xD4CFD5, "25": 0xE0ECFA, "26": 0xDCD4CF, "27": 0xE1E8F6, "28": 0xE8EFF8,
        "29": 0xDADEE9, "30": 0xE9E9F8, "31": 0xE0EBF9, "32": 0xDDEBFB, "33": 0xE3ECF9, "34": 0xE2EBF7, "35": 0xD5E0F6,
        "36": 0xE9EEF7, "37": 0xDDDBE2, "38": 0xE7E7ED, "39": 0xE0E8F5, "40": 0xE3EAF5, "41": 0xD0D9E6,
    ]
    static func tint(_ src: String) -> UInt32 {
        guard src.contains("/notices/v2/"), let name = src.split(separator: "/").last?.split(separator: ".").first else { return 0xE9EEF6 }
        return tints[String(name)] ?? 0xE9EEF6
    }

    static func deal(_ items: [(id: String, image: String?)]) -> [FTNewsArt] {
        var recent: [Int] = []
        return items.map { item in
            if let image = item.image { return FTNewsArt(src: image, bg: tint(image)) }
            var h: UInt32 = 0
            for unit in item.id.utf16 { h = h &* 31 &+ UInt32(unit) }
            var n = Int(h % 20)
            for _ in 0..<20 where recent.contains(n) { n = (n + 1) % 20 }
            recent.append(n)
            if recent.count > 5 { recent.removeFirst() }
            return FTNewsArt(src: String(format: "/images/notices/notice-%02d.webp", n + 1), bg: bg[n], cover: false)
        }
    }
}
