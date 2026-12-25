import UIKit

/// 대화 줄의 자리 — 첫 줄의 y 를 멀찍이(원점) 잡아 두고, 옛 글은 그 위쪽으로 붙인다.
/// 이미 있던 줄의 y 가 바뀌지 않으므로 옛 글이 붙어도 스크롤 위치를 만질 일이 없다(밀던 손 · 관성이 끊기지 않는다)
final class ChatFeedLayout: UICollectionViewLayout {
    static let home: CGFloat = 100_000
    private(set) var origin = ChatFeedLayout.home
    /// 줄마다 윗변(마지막은 끝)
    private(set) var tops: [CGFloat] = [ChatFeedLayout.home]
    private var width: CGFloat = 0
    private var cache: [Int: UICollectionViewLayoutAttributes] = [:]

    var end: CGFloat { tops[tops.count - 1] }
    var total: CGFloat { end - origin }
    var count: Int { tops.count - 1 }

    func set(_ heights: [CGFloat], origin next: CGFloat) {
        origin = next
        var y = next
        tops = [y]
        tops.reserveCapacity(heights.count + 1)
        for h in heights { y += h; tops.append(y) }
        cache = [:]
    }

    func frame(_ i: Int) -> CGRect { CGRect(x: 0, y: tops[i], width: width, height: tops[i + 1] - tops[i]) }

    /// y 를 덮는 줄
    func index(at y: CGFloat) -> Int? {
        guard count > 0, y >= origin, y < end else { return nil }
        var low = 0, high = count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if tops[mid] <= y { low = mid } else { high = mid - 1 }
        }
        return low
    }

    override func prepare() {
        super.prepare()
        let w = collectionView?.bounds.width ?? 0
        if w != width { width = w; cache = [:] }
    }
    override var collectionViewContentSize: CGSize { CGSize(width: width, height: end) }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard count > 0, rect.maxY > origin, rect.minY < end else { return [] }
        let first = index(at: max(rect.minY, origin)) ?? 0
        let last = index(at: min(rect.maxY, end - 0.01)) ?? (count - 1)
        return (first...max(first, last)).map(attributes)
    }
    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        indexPath.item < count ? attributes(indexPath.item) : nil
    }
    private func attributes(_ i: Int) -> UICollectionViewLayoutAttributes {
        if let hit = cache[i] { return hit }
        let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
        a.frame = frame(i)
        cache[i] = a
        return a
    }

    override func shouldInvalidateLayout(forBoundsChange new: CGRect) -> Bool { new.width != width }
    // 넣고 빼는 움직임은 우리가 직접 한다(시스템의 흐려지기 · 미끄러지기 없음)
    override func initialLayoutAttributesForAppearingItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { layoutAttributesForItem(at: indexPath) }
    override func finalLayoutAttributesForDisappearingItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    override func targetContentOffset(forProposedContentOffset proposed: CGPoint) -> CGPoint { proposed }
}
