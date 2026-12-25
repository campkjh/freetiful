import SwiftUI
import UIKit

/// 사진에서 카드 바탕색 뽑기 — 웹 lib/image-tone.ts 와 같은 계산(카드가 사진 색으로 자연스럽게 이어진다).
struct FTTone: Equatable, Codable {
    /// 카드 바탕 · 테두리 · 한 줄 정보 글자 (색상 0~360, 채도 · 밝기 0~1)
    var bg: HSL
    var line: HSL
    var sub: HSL

    struct HSL: Equatable, Codable {
        var h: Double, s: Double, l: Double
        var color: Color { Color(uiColor: uiColor) }
        var uiColor: UIColor {
            let c = (1 - abs(2 * l - 1)) * s
            let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
            let m = l - c / 2
            let (r, g, b): (Double, Double, Double)
            switch h {
            case ..<60: (r, g, b) = (c, x, 0)
            case ..<120: (r, g, b) = (x, c, 0)
            case ..<180: (r, g, b) = (0, c, x)
            case ..<240: (r, g, b) = (0, x, c)
            case ..<300: (r, g, b) = (x, 0, c)
            default: (r, g, b) = (c, 0, x)
            }
            return UIColor(red: r + m, green: g + m, blue: b + m, alpha: 1)
        }
    }

    enum Mode: String { case portrait, scene }

    /// 아직 색을 모를 때(#F2F4F6 · #EAEDF0 · #6B7684)
    static let plain = FTTone(bg: HSL(h: 210, s: 0.182, l: 0.957), line: HSL(h: 210, s: 0.167, l: 0.929), sub: HSL(h: 213.6, s: 0.105, l: 0.469))
    var bgColor: Color { bg.color }
    var lineColor: Color { line.color }
    var subColor: Color { sub.color }

    /// 고른 표시(테두리 · 체크)용 — 카드와 같은 색상으로 연하게
    var accent: Color {
        let gray = line.s < 0.16
        let s = gray ? 0.12 : min(0.6, line.s * 1.05 + 0.1)
        var l = 0.62
        while l > 0.4, HSL(h: line.h, s: s, l: l).contrastWithWhite < 2 { l -= 0.02 }
        return HSL(h: line.h, s: s, l: l).color
    }

    static func fromHue(_ h: Double, _ s: Double) -> FTTone {
        let sat = min(0.55, max(0.2, s * 0.85)), light = 0.9
        return FTTone(bg: HSL(h: h, s: sat, l: light), line: HSL(h: h, s: min(0.6, sat + 0.05), l: light - 0.06), sub: HSL(h: h, s: min(sat, 0.22), l: 0.34))
    }
    static func fromRGB(_ r: Double, _ g: Double, _ b: Double) -> FTTone {
        let (h, s, l) = rgbToHSL(r, g, b)
        let gray = s < 0.07
        let hue = gray ? 214 : h
        let sat = gray ? 0.1 : min(0.5, max(0.18, s * 0.85))
        let light = gray ? 0.94 : 0.885 + max(0, min(0.05, (l - 0.45) * 0.1))
        return FTTone(bg: HSL(h: hue, s: sat, l: light), line: HSL(h: hue, s: min(0.6, sat + 0.05), l: light - 0.06), sub: HSL(h: hue, s: min(sat, 0.2), l: 0.34))
    }

    static func rgbToHSL(_ r0: Double, _ g0: Double, _ b0: Double) -> (Double, Double, Double) {
        let r = r0 / 255, g = g0 / 255, b = b0 / 255
        let mx = max(r, g, b), mn = min(r, g, b), l = (mx + mn) / 2
        if mx == mn { return (0, 0, l) }
        let d = mx - mn
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        let h = mx == r ? (g - b) / d + (g < b ? 6 : 0) : mx == g ? (b - r) / d + 2 : (r - g) / d + 4
        return (h * 60, s, l)
    }

    /// 카드에 보이는 만큼만 작게 그려 가장 뚜렷한 색을 고른다
    static func compute(_ image: UIImage, _ mode: Mode) -> FTTone? {
        guard let cg = image.cgImage else { return nil }
        let (W, H) = mode == .portrait ? (30, 38) : (32, 18)
        var pixels = [UInt8](repeating: 0, count: W * H * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &pixels, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let iw = Double(cg.width), ih = Double(cg.height), ar = Double(W) / Double(H)
        guard iw > 0, ih > 0 else { return nil }
        var sw = iw, sh = iw / ar
        if sh > ih { sh = ih; sw = ih * ar }
        let sx = (iw - sw) / 2, sy = (ih - sh) * (mode == .portrait ? 0.2 : 0.5)
        guard let crop = cg.cropping(to: CGRect(x: sx, y: sy, width: sw, height: sh)) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: W, height: H))

        let bins = 24
        var weight = [Double](repeating: 0, count: bins), satSum = weight, hueX = weight, hueY = weight
        var ar0 = 0.0, ag0 = 0.0, ab0 = 0.0, an = 0.0, n = 0.0
        let upper = Int((Double(H) * 0.45).rounded()), edgeTop = Int((Double(H) * 0.12).rounded()), side = max(2, Int((Double(W) * 0.13).rounded()))
        for y in 0..<H {
            for x in 0..<W {
                let edge = x < side || x >= W - side || y < edgeTop
                if mode == .portrait && y < upper && !edge { continue }   // 얼굴 쪽은 뺀다
                let i = (y * W + x) * 4
                if pixels[i + 3] < 200 { continue }
                let r = Double(pixels[i]), g = Double(pixels[i + 1]), b = Double(pixels[i + 2])
                let k = mode == .scene && y >= H / 2 ? 1.5 : 1
                if mode == .scene || (edge && y < Int((Double(H) * 0.7).rounded())) { ar0 += r * k; ag0 += g * k; ab0 += b * k; an += k }
                let (h, s, l) = rgbToHSL(r, g, b)
                n += k
                let w = s * max(0, 1 - abs(l - 0.55) * 1.6) * k
                if w <= 0 { continue }
                let bin = Int(h / (360 / Double(bins))) % bins
                weight[bin] += w; satSum[bin] += s * w
                hueX[bin] += cos(h * .pi / 180) * w; hueY[bin] += sin(h * .pi / 180) * w
            }
        }
        guard n >= 40 else { return nil }
        var best = -1, bestScore = 0.0
        for b in 0..<bins {
            let score = weight[b] + 0.5 * (weight[(b + bins - 1) % bins] + weight[(b + 1) % bins])
            if score > bestScore { bestScore = score; best = b }
        }
        if best >= 0, bestScore / n > 0.045 {
            var wx = 0.0, wy = 0.0, ws = 0.0, total = 0.0
            for b in [(best + bins - 1) % bins, best, (best + 1) % bins] { wx += hueX[b]; wy += hueY[b]; ws += satSum[b]; total += weight[b] }
            let hue = (atan2(wy, wx) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            return fromHue(hue, total > 0 ? ws / total : 0.3)
        }
        guard an > 0 else { return nil }
        return fromRGB(ar0 / an, ag0 / an, ab0 / an)
    }
}

private extension FTTone.HSL {
    /// 흰색과의 명암비(WCAG)
    var contrastWithWhite: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: nil)
        func lin(_ c: CGFloat) -> Double { let v = Double(c); return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 1.05 / (0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b) + 0.05)
    }
}

/// 한 번 뽑은 색은 기억한다 — 다시 열면 첫 그림부터 색이 입혀져 있다
@MainActor
final class FTToneStore {
    static let shared = FTToneStore()
    private var tones: [String: FTTone]
    private var saving = false

    private init() {
        tones = (UserDefaults.standard.data(forKey: "ft.tones.v1")).flatMap { try? JSONDecoder().decode([String: FTTone].self, from: $0) } ?? [:]
    }
    subscript(src: String?, mode: FTTone.Mode) -> FTTone? { src.flatMap { tones["\(mode.rawValue)|\($0)"] } }

    func learn(_ src: String?, _ mode: FTTone.Mode, _ image: UIImage) async -> FTTone? {
        guard let src else { return nil }
        let key = "\(mode.rawValue)|\(src)"
        if let hit = tones[key] { return hit }
        let tone = await Task.detached(priority: .utility) { FTTone.compute(image, mode) }.value
        if let tone { tones[key] = tone; save() }
        return tone
    }

    private func save() {
        guard !saving else { return }
        saving = true
        Task {
            try? await Task.sleep(for: .seconds(1))
            saving = false
            if tones.count > 600 { tones = Dictionary(uniqueKeysWithValues: tones.shuffled().prefix(400).map { ($0.key, $0.value) }) }
            if let data = try? JSONEncoder().encode(tones) { UserDefaults.standard.set(data, forKey: "ft.tones.v1") }
        }
    }
}

/// 사진 색을 입히는 칸 — 색을 아직 모르면 옅은 회색으로 시작해 사진이 뜨면 그 색으로 스며든다
///   FTToned(photo, .portrait) { tone, learn in … FTImage(photo, onLoad: learn) … .background(tone.bgColor) }
struct FTToned<Content: View>: View {
    let src: String
    let mode: FTTone.Mode
    @ViewBuilder let content: (FTTone, @escaping (UIImage) -> Void) -> Content
    @State private var tone: FTTone?

    init(_ src: String?, _ mode: FTTone.Mode, @ViewBuilder content: @escaping (FTTone, @escaping (UIImage) -> Void) -> Content) {
        self.src = src ?? ""; self.mode = mode; self.content = content
        _tone = State(initialValue: FTToneStore.shared[src, mode])
    }
    var body: some View {
        content(tone ?? FTToneStore.shared[src, mode] ?? .plain) { image in
            Task { @MainActor in
                let next = await FTToneStore.shared.learn(src, mode, image)
                if next != tone { withAnimation(.easeOut(duration: 0.5)) { tone = next } }
            }
        }
        .onChange(of: src) { _, next in tone = FTToneStore.shared[next, mode] }
    }
}
