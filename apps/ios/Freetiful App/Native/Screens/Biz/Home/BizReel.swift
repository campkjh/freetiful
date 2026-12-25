import SwiftUI
import UIKit

/// 이어 찍은 사진 넘기기(웹의 canvas 프레임 스크럽) — 지금 장 앞뒤 몇 장만 풀어 두고, 아직이면 가장 가까운 장을 보인다. 멀어지면 비운다
@MainActor
final class BizReel {
    private let names: [String]
    private var sharp: [Int: CGImage] = [:]
    /// 빨리 지나갈 때 쓰는 듬성듬성한 작은 장
    private var rough: [Int: CGImage] = [:]
    private var busy: Set<Int> = []
    private var broken: Set<Int> = []
    private var at = 0
    private var awake = false
    private let panes = NSHashTable<BizReelPane>.weakObjects()
    private nonisolated static let queue = DispatchQueue(label: "ft.biz.reel", qos: .userInitiated, attributes: .concurrent)
    private static let span = 8, gap = 7

    init(_ prefix: String, _ count: Int) { names = (0..<count).map { String(format: "%@-%02d", prefix, $0) } }

    /// 장면이 가까워지면 켜고, 멀어지면 끈다
    func open(_ on: Bool) {
        guard on != awake else { return }
        awake = on
        if on { pump() } else { sharp = [:]; rough = [:]; panes.allObjects.forEach { $0.layer.contents = nil } }
    }

    fileprivate func show(_ pane: BizReelPane, _ i: Int, melt: Double, every: Bool) {
        panes.add(pane)
        let jump = pane.index >= 0 && abs(pane.index - i) > (every ? 0 : 1)
        pane.index = i
        if i != at {
            at = i
            sharp = sharp.filter { abs($0.key - i) <= Self.span + 2 }
        }
        pump()
        pane.put(nearest(i), melt: jump ? melt : 0)
    }

    private func nearest(_ i: Int) -> CGImage? {
        if let hit = sharp[i] { return hit }
        let a = sharp.min { abs($0.key - i) < abs($1.key - i) }, b = rough.min { abs($0.key - i) < abs($1.key - i) }
        guard let a else { return b?.value }
        guard let b else { return a.value }
        return abs(b.key - i) < abs(a.key - i) ? b.value : a.value
    }

    /// 한 번에 세 장씩 — 지금 장 → 듬성듬성 작은 장 → 앞뒤로 번지며. 작은 장은 음수로 적는다
    private func pump() {
        while awake, busy.count < 3, let next = pick() {
            busy.insert(next)
            let small = next < 0, name = names[small ? -next - 1 : next]
            Self.queue.async { [weak self] in
                let image = autoreleasepool { NSDataAsset(name: name).flatMap { FTImageLoader.downsample($0.data, px: small ? 480 : 1280)?.cgImage } }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.done(next, image) } }
            }
        }
    }
    private func pick() -> Int? {
        func free(_ i: Int) -> Bool { names.indices.contains(i) && sharp[i] == nil && !busy.contains(i) && !broken.contains(i) }
        if free(at) { return at }
        if let i = stride(from: 0, to: names.count, by: Self.gap).first(where: { rough[$0] == nil && !busy.contains(-$0 - 1) && !broken.contains(-$0 - 1) }) { return -i - 1 }
        for d in 1...Self.span { if free(at + d) { return at + d }; if free(at - d) { return at - d } }
        return nil
    }
    private func done(_ key: Int, _ image: CGImage?) {
        busy.remove(key)
        guard awake else { return }
        guard let image else { broken.insert(key); pump(); return }
        if key < 0 { rough[-key - 1] = image } else if abs(key - at) <= Self.span + 2 { sharp[key] = image }
        for p in panes.allObjects { p.put(nearest(p.index), melt: 0) }
        pump()
    }
}

final class BizReelPane: UIView {
    fileprivate var index = -1
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.contentsGravity = .resizeAspectFill
        layer.masksToBounds = true
    }
    required init?(coder: NSCoder) { nil }
    fileprivate func put(_ image: CGImage?, melt: Double) {
        guard let image, layer.contents as AnyObject? !== image else { return }
        if melt > 0 {
            let t = CATransition()
            t.type = .fade; t.duration = melt; t.timingFunction = CAMediaTimingFunction(name: .linear)
            layer.add(t, forKey: "melt")
        }
        layer.contents = image
    }
}

private struct BizReelView: UIViewRepresentable {
    let reel: BizReel, index: Int, melt: Double, every: Bool
    func makeUIView(context: Context) -> BizReelPane { BizReelPane(frame: .zero) }
    func updateUIView(_ v: BizReelPane, context: Context) { reel.show(v, index, melt: melt, every: every) }
}

/// 스크롤 자리 → 몇 번째 장. 장이 바뀔 때만 그림 층을 갈아 끼운다. melt = 훌쩍 건너뛸 때 녹아드는 시간(every = 서로 다른 사진이라 장마다)
struct BizReelScrub: View {
    let reel: BizReel, track: BizTrack
    var melt: Double = 0
    var every = false
    let frame: (CGFloat) -> Int
    var body: some View { BizReelView(reel: reel, index: frame(track.rel), melt: melt, every: every).accessibilityHidden(true) }
}
