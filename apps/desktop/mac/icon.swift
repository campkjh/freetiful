import AppKit

// 아이콘 만들기 — 아이폰 앱과 같은 그림(흰 바탕 + F)을 맥 모양(둥근 네모 · 바깥 여백 · 옅은 그림자)과 윈도 모양(여백 없는 둥근 네모)으로
//   swift icon.swift <원본 1024 png> <나갈 폴더> <mac|win>      mac = iconset 그림들 · win = app.ico 하나
let a = CommandLine.arguments
guard a.count == 4, let src = NSImage(contentsOfFile: a[1]) else { print("쓰는 법: icon.swift 원본.png 폴더 mac|win"); exit(1) }
let mac = a[3] == "mac"
let out = URL(fileURLWithPath: a[2], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = g
    g.imageInterpolation = .high
    let k = CGFloat(px) / 1024
    let r = mac ? NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k) : NSRect(x: 16 * k, y: 16 * k, width: 992 * k, height: 992 * k)
    let shape = NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.width * 0.225)
    if mac {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowColor = NSColor.black.withAlphaComponent(0.28)
        s.shadowBlurRadius = 22 * k
        s.shadowOffset = NSSize(width: 0, height: -10 * k)
        s.set()
        NSColor.white.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(starting: .white, ending: NSColor(srgbRed: 0.945, green: 0.957, blue: 0.973, alpha: 1))!.draw(in: r, angle: -90)
    // 원본의 흰 바탕은 곱하기로 사라지고 그림만 남는다 · 작은 크기에서는 조금 키워 또렷하게
    let grow: CGFloat = px <= 32 ? 1.16 : px <= 64 ? 1.1 : 1.04
    let d = r.insetBy(dx: -r.width * (grow - 1) / 2, dy: -r.height * (grow - 1) / 2)
    src.draw(in: d, from: .zero, operation: .multiply, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.black.withAlphaComponent(mac ? 0.06 : 0.1).setStroke()
    shape.lineWidth = max(1, 2 * k)
    shape.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

if mac {
    let sizes = [16, 32, 128, 256, 512].flatMap { [("icon_\($0)x\($0).png", $0), ("icon_\($0)x\($0)@2x.png", $0 * 2)] }
    for (n, px) in sizes { try! draw(px).write(to: out.appendingPathComponent(n)) }
    print("아이콘 \(sizes.count)개")
} else {
    // ico = 머리 + 그림들. 작은 것은 32비트 비트맵(어느 윈도에서나 읽힌다) · 128 과 256 은 png
    func le(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8((v >> (8 * $0)) & 255) } }
    func bmp(_ png: Data, _ px: Int) -> Data {
        let r = NSBitmapImageRep(data: png)!
        var d = Data(le(40, 4) + le(px, 4) + le(px * 2, 4) + le(1, 2) + le(32, 2) + le(0, 4) + le(0, 4) + le(0, 16))
        for y in stride(from: px - 1, through: 0, by: -1) { for x in 0..<px {
            let c = r.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
            d.append(contentsOf: [c.blueComponent, c.greenComponent, c.redComponent, c.alphaComponent].map { UInt8(max(0, min(255, ($0 * 255).rounded()))) })
        } }
        d.append(Data(count: ((px + 31) / 32) * 4 * px)) // 옛 투명 판(비워 두면 32비트 투명도를 쓴다)
        return d
    }
    let sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    let images = sizes.map { px -> Data in let p = draw(px); return px >= 128 ? p : bmp(p, px) }
    var ico = Data(le(0, 2) + le(1, 2) + le(sizes.count, 2))
    var at = 6 + 16 * sizes.count
    for (px, d) in zip(sizes, images) { ico.append(contentsOf: le(px == 256 ? 0 : px, 1) + le(px == 256 ? 0 : px, 1) + [0, 0] + le(1, 2) + le(32, 2) + le(d.count, 4) + le(at, 4)); at += d.count }
    images.forEach { ico.append($0) }
    try! ico.write(to: out.appendingPathComponent("app.ico"))
    print("app.ico \(ico.count / 1024)KB · \(sizes.count)개")
}
