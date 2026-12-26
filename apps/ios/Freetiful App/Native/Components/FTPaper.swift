import ImageIO
import SwiftUI
import UIKit

extension EnvironmentValues {
    /// 빈 화면에 종이 그림을 세우는 자리인가 — 어드민 화면만(261226 사장 "이거 빈화면에 넣어줘 어드민들에")
    @Entry var ftPaper = false
}

/// 빈 화면 그림 — 종이가 날아와 한 장으로 펴지고 잠깐 쉰다. 웹 어드민의 PaperArt 와 같은 그림(에셋 empty-paper)
struct FTPaper: UIViewRepresentable {
    var size: CGFloat = 96
    @Environment(\.accessibilityReduceMotion) private var still

    func makeUIView(context: Context) -> Art { Art() }
    func updateUIView(_ v: Art, context: Context) { v.still = still }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Art, context: Context) -> CGSize? { CGSize(width: size, height: size) }

    final class Art: UIView {
        var still = false { didSet { if still != oldValue { play() } } }
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            layer.contentsGravity = .resizeAspect
            layer.contents = Film.shared?.shots.first
            // 앱이 뒤로 갔다 오면 움직임이 걷힌다
            NotificationCenter.default.addObserver(self, selector: #selector(play), name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() { super.didMoveToWindow(); play() }

        @objc private func play() {
            layer.removeAnimation(forKey: "film")
            guard window != nil, !still, let film = Film.shared else { return }
            let move = CAKeyframeAnimation(keyPath: "contents")
            move.values = film.shots
            move.keyTimes = film.times
            move.calculationMode = .discrete
            move.duration = film.length
            move.repeatCount = .infinity
            layer.add(move, forKey: "film")
        }
    }

    /// 한 번 푼 그림들 — 화면마다 다시 풀지 않는다
    private struct Film {
        let shots: [CGImage]
        /// 끊어 넘기기(discrete)라 칸마다 시작 자리 + 맨 끝 1
        let times: [NSNumber]
        let length: Double

        static let shared: Film? = {
            guard let data = NSDataAsset(name: "empty-paper")?.data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            var shots: [CGImage] = [], waits: [Double] = []
            for i in 0..<CGImageSourceGetCount(source) {
                guard let image = CGImageSourceCreateImageAtIndex(source, i, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
                let all = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
                let webp = all?[kCGImagePropertyWebPDictionary] as? [CFString: Any]
                shots.append(image)
                waits.append(webp?[kCGImagePropertyWebPUnclampedDelayTime] as? Double ?? webp?[kCGImagePropertyWebPDelayTime] as? Double ?? 0.03)
            }
            let length = waits.reduce(0, +)
            guard !shots.isEmpty, length > 0 else { return nil }
            var at = 0.0, times: [NSNumber] = []
            for w in waits { times.append(NSNumber(value: at / length)); at += w }
            return Film(shots: shots, times: times + [1], length: length)
        }()
    }
}
