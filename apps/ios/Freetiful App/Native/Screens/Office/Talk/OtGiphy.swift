import Observation
import SwiftUI
import UIKit

/// GIPHY 판의 자료 — 받은 쪽은 5분 기억해 칩 · 탭을 오가도 다시 받지 않는다
@MainActor
@Observable
final class OtGiphyBook {
    static let shared = OtGiphyBook()
    enum More { case idle, busy, failed }
    struct Page { var items: [OtGif] = [], next: Int?, problem: String?, more = More.idle, at = Date() }
    private(set) var pages: [String: Page] = [:]
    @ObservationIgnored private var asking: Set<String> = []

    static func key(_ stickers: Bool, _ q: String) -> String { (stickers ? "stickers" : "gifs") + "\n" + q }
    func page(_ key: String) -> Page? { pages[key] }

    /// 처음 쪽 — 아직 없거나 5분이 지났으면 받는다
    func open(_ stickers: Bool, _ q: String, again: Bool = false) {
        let key = Self.key(stickers, q)
        if let p = pages[key], p.problem == nil, !again, Date().timeIntervalSince(p.at) < 300 { return }
        if again || pages[key].map({ $0.problem != nil || Date().timeIntervalSince($0.at) >= 300 }) == true { pages[key] = nil }
        ask(stickers, q, 0)
    }
    func more(_ stickers: Bool, _ q: String) {
        let key = Self.key(stickers, q)
        guard let p = pages[key], p.problem == nil, let next = p.next, p.more != .busy else { return }
        pages[key]?.more = .busy
        ask(stickers, q, next)
    }
    private func ask(_ stickers: Bool, _ q: String, _ offset: Int) {
        let key = Self.key(stickers, q), tag = "\(key)\n\(offset)"
        guard asking.insert(tag).inserted else { return }
        Task {
            let r = await OfficeAPI.call("gifs", ["kind": stickers ? "stickers" : "gifs", "q": q, "offset": offset], timeout: 12)
            asking.remove(tag)
            guard let j = r.j else {
                if offset > 0 { pages[key]?.more = .failed } else { pages[key] = Page(problem: r.fail?.offline == true ? "인터넷 연결을 확인해 주세요" : r.fail?.say("GIF 를 불러오지 못했어요") ?? "GIF 를 불러오지 못했어요") }
                return
            }
            let got = j.items.arr.map(OtGif.init).filter { !$0.id.isEmpty }, next = j.next.i
            if offset > 0, var p = pages[key] {
                let known = Set(p.items.map(\.id))
                p.items += got.filter { !known.contains($0.id) }
                p.next = next; p.more = .idle
                pages[key] = p
            } else { pages[key] = Page(items: got, next: next) }
            if pages.count > 40, let old = pages.min(by: { $0.value.at < $1.value.at })?.key, old != key { pages[old] = nil }
        }
    }
}

/// 이모티콘 판 = GIPHY — 누르면 바로 보내고 판은 열린 채로 둔다
struct OtGiphyPanel: View {
    let model: OtRoomModel
    let bottom: CGFloat
    @State private var stickers = false
    @State private var chip = 0
    @State private var toTop = 0
    @Namespace private var line

    /// 칩 글자 · GIPHY 검색어(빈 것 = 요즘 뜨는 것)
    private static let chips: [(String, String)] = [("인기", ""), ("ㅋㅋ", "ㅋㅋㅋ")] + ["축하", "감사", "좋아요", "화이팅", "안녕", "사랑", "슬퍼", "화나", "놀람", "졸려", "배고파", "미안"].map { ($0, $0) }
    private var word: String { Self.chips[chip].1 }
    private var key: String { OtGiphyBook.key(stickers, word) }
    private var book: OtGiphyBook { .shared }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                tab("GIF", false); tab("스티커", true)
                Spacer(minLength: 8)
                (Text("Powered by ").foregroundStyle(Color(uiColor: OtColor.ink4)) + Text("GIPHY").foregroundStyle(Color(uiColor: OtColor.ink3)).bold()).font(.system(size: 11))
            }
            .padding(.leading, 12).padding(.trailing, 18).padding(.top, 8).frame(height: 50)
            chips
            grid
        }
        .onChange(of: key, initial: true) { book.open(stickers, word) }
    }

    private func tab(_ title: String, _ sticker: Bool) -> some View {
        let on = stickers == sticker
        return Button { FTHaptic.select(); if on { toTop += 1 } else { withAnimation(.ftSnappy) { stickers = sticker } } } label: {
            Text(title).ft(16, on ? .bold : .medium, on ? .ftInk : Color(uiColor: OtColor.ink3)).padding(.horizontal, 8).frame(height: 38)
                .overlay(alignment: .bottom) { if on { Capsule().fill(Color.ftInk).frame(height: 2).padding(.horizontal, 8).padding(.bottom, 2).matchedGeometryEffect(id: "line", in: line) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.96)).accessibilityAddTraits(on ? .isSelected : [])
    }
    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.chips.indices, id: \.self) { i in
                        let on = i == chip
                        Button { FTHaptic.select(); if on { toTop += 1 } else { withAnimation(.ftSnappy) { chip = i; proxy.scrollTo(i, anchor: .center) } } } label: {
                            HStack(spacing: 4) {
                                if i == 0 { OfIcon("emojiFire", 14, on ? .white : Color(uiColor: OtColor.ink2)) }
                                Text(Self.chips[i].0).ft(14, on ? .bold : .medium, on ? .white : Color(uiColor: OtColor.ink2))
                            }
                            .padding(.horizontal, 13).frame(height: 32).ftButtonGlass(on ? Color.ftInk : Color(uiColor: OtColor.bubble), in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(FTPress(scale: 0.95)).id(i).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, 14)
            }
            .ftChipScroll()
        }
        .frame(height: 32).padding(.bottom, 10)
    }

    private var grid: some View {
        let page = book.page(key)
        return ZStack(alignment: .top) {
            OtGifGrid(key: key, items: page?.items ?? [], sticker: stickers, more: page?.more ?? .idle, toTop: toTop, bottom: bottom, onMore: { book.more(stickers, word) }) { model.send(gif: $0.attachment) }
                .opacity(page?.items.isEmpty == false ? 1 : 0)
            if page == nil { bones.transition(.opacity) }
            else if let problem = page?.problem {
                VStack(spacing: 12) {
                    Text(problem).ft(15, .semibold, Color(uiColor: OtColor.ink2)).multilineTextAlignment(.center)
                    Button { FTHaptic.tap(); book.open(stickers, word, again: true) } label: {
                        HStack(spacing: 6) { OfIcon("refresh", 14); Text("다시 시도").ft(14, .bold) }.padding(.horizontal, 16).frame(height: 38).ftButtonGlass(Color(uiColor: OtColor.bubble), in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(FTPress(scale: 0.95))
                }
                .padding(.horizontal, 20).padding(.top, 30).transition(.opacity)
            } else if page?.items.isEmpty == true {
                Text("\(stickers ? "스티커가" : "GIF 가") 없어요").ft(15, .regular, Color(uiColor: OtColor.ink3)).padding(.top, 36).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.ftOut(0.24), value: page == nil)
    }
    private var bones: some View {
        GeometryReader { box in
            let n = OtGifGrid.columns(box.size.width - 20), shapes: [[CGFloat]] = [[118, 86, 140, 96], [92, 132, 80, 120], [104, 140, 90, 110], [130, 96, 120, 84], [88, 120, 104, 136], [122, 90, 132, 98]]
            HStack(alignment: .top, spacing: 6) {
                ForEach(0..<n, id: \.self) { c in VStack(spacing: 6) { ForEach(shapes[c].indices, id: \.self) { FTSkeleton(nil, shapes[c][$0], radius: 12) } } }
            }
            .padding(.horizontal, 10)
        }
        .clipped()
    }
}

/// 벽돌 격자 — 차례대로 가장 낮은 열에 쌓는다. 화면에 보이는 칸만 움직인다
struct OtGifGrid: UIViewRepresentable {
    let key: String
    let items: [OtGif]
    let sticker: Bool
    let more: OtGiphyBook.More
    let toTop: Int
    let bottom: CGFloat
    let onMore: () -> Void
    let onPick: (OtGif) -> Void

    static func columns(_ width: CGFloat) -> Int { max(2, min(6, Int((width / 170).rounded(.down)))) }
    func makeUIView(context: Context) -> Grid { Grid() }
    func updateUIView(_ v: Grid, context: Context) { v.update(self) }

    final class Grid: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
        private let layout = Bricks()
        private lazy var list = UICollectionView(frame: .zero, collectionViewLayout: layout)
        private let foot = UIView(), spin = UIActivityIndicatorView(style: .medium), retry = UIButton(type: .system)
        private var now: OtGifGrid?
        private var sent: (id: String, at: Double)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            list.backgroundColor = .clear
            list.dataSource = self
            list.delegate = self
            list.alwaysBounceVertical = true
            list.contentInsetAdjustmentBehavior = .never
            list.showsVerticalScrollIndicator = false
            list.register(OtGifCell.self, forCellWithReuseIdentifier: "gif")
            addSubview(list)
            var c: UIButton.Configuration
            if #available(iOS 26.0, *) { c = .glass() } else { c = .plain(); c.background.backgroundColor = OtColor.bubble }
            c.attributedTitle = AttributedString("더 불러오기", attributes: AttributeContainer([.font: UIFont.ft(14, .semibold), .foregroundColor: OtColor.ink2]))
            c.image = ChatGlyph.image("of-refresh", 13, OtColor.ink2); c.imagePadding = 5
            c.cornerStyle = .capsule
            retry.configuration = c
            retry.addAction(UIAction { [weak self] _ in FTHaptic.tap(); self?.now?.onMore() }, for: .touchUpInside)
            foot.addSubview(spin); foot.addSubview(retry)
            list.addSubview(foot)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        func update(_ next: OtGifGrid) {
            let old = now
            now = next
            layout.ratios = next.items.map(\.ratio)
            if old?.key != next.key || (old?.items.count ?? 0) > next.items.count {
                list.reloadData()
                list.setContentOffset(CGPoint(x: 0, y: -list.contentInset.top), animated: false)
            } else if let old, old.items.count < next.items.count {
                if old.items.isEmpty { list.reloadData() }
                else { UIView.performWithoutAnimation { list.insertItems(at: (old.items.count..<next.items.count).map { IndexPath(item: $0, section: 0) }) } }
            }
            if let old, old.toTop != next.toTop { list.setContentOffset(CGPoint(x: 0, y: -list.contentInset.top), animated: true) }
            if next.more == .busy { spin.startAnimating() } else { spin.stopAnimating() }
            retry.isHidden = next.more != .failed
            setNeedsLayout()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            if list.frame != bounds { list.frame = bounds; layout.invalidateLayout() }
            let h = layout.collectionViewContentSize.height, waiting = now?.more != .idle
            list.contentInset.bottom = (now?.bottom ?? 0) + 10 + (waiting ? 46 : 0)
            foot.frame = CGRect(x: 0, y: h, width: bounds.width, height: 46)
            spin.center = CGPoint(x: bounds.midX, y: 26)
            retry.sizeToFit()
            retry.center = CGPoint(x: bounds.midX, y: 28)
            // 첫 쪽이 판을 다 못 채우면 바로 다음 쪽
            if let now, !now.items.isEmpty, now.more == .idle, bounds.height > 0, h <= bounds.height + 60 { DispatchQueue.main.async { now.onMore() } }
        }
        func scrollViewDidScroll(_ s: UIScrollView) {
            guard let now, now.more == .idle, !now.items.isEmpty, s.contentSize.height - s.contentOffset.y - s.bounds.height < 420 else { return }
            now.onMore()
        }
        func collectionView(_ v: UICollectionView, numberOfItemsInSection section: Int) -> Int { now?.items.count ?? 0 }
        func collectionView(_ v: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
            let cell = v.dequeueReusableCell(withReuseIdentifier: "gif", for: i) as! OtGifCell
            if let now { cell.show(now.items[i.item], sticker: now.sticker) }
            return cell
        }
        func collectionView(_ v: UICollectionView, didSelectItemAt i: IndexPath) {
            guard let now, now.items.indices.contains(i.item) else { return }
            let g = now.items[i.item], t = CACurrentMediaTime()
            // 실수로 두 번 누른 것은 한 번만
            if let sent, sent.id == g.id, t - sent.at < 0.7 { return }
            sent = (g.id, t)
            FTHaptic.tap()
            (v.cellForItem(at: i) as? OtGifCell)?.mark()
            now.onPick(g)
        }
    }

    final class Bricks: UICollectionViewLayout {
        var ratios: [CGFloat] = [] { didSet { if ratios != oldValue { invalidateLayout() } } }
        private var boxes: [UICollectionViewLayoutAttributes] = []
        private var size = CGSize.zero
        override func prepare() {
            guard let width = collectionView?.bounds.width, width > 40 else { boxes = []; return }
            let n = OtGifGrid.columns(width - 20), w = (width - 20 - 6 * CGFloat(n - 1)) / CGFloat(n)
            var tops = [CGFloat](repeating: 0, count: n)
            boxes = ratios.enumerated().map { i, r in
                let c = tops.indices.min { tops[$0] < tops[$1] }!, h = (w * r).rounded()
                let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
                a.frame = CGRect(x: 10 + CGFloat(c) * (w + 6), y: tops[c], width: w, height: h)
                tops[c] += h + 6
                return a
            }
            size = CGSize(width: width, height: max(0, (tops.max() ?? 0) - 6))
        }
        override var collectionViewContentSize: CGSize { size }
        override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? { boxes.filter { $0.frame.intersects(rect) } }
        override func layoutAttributesForItem(at i: IndexPath) -> UICollectionViewLayoutAttributes? { boxes.indices.contains(i.item) ? boxes[i.item] : nil }
        override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool { b.width != collectionView?.bounds.width }
    }
}

final class OtGifCell: UICollectionViewCell {
    private let gif = OtGifView(frame: .zero), veil = UIView(), check = UIImageView(image: ChatGlyph.image("of-check", 18, .white))
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 12
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true
        contentView.addSubview(gif)
        veil.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        veil.alpha = 0
        check.backgroundColor = OtColor.mine
        check.contentMode = .center
        check.layer.cornerRadius = 17
        veil.addSubview(check)
        contentView.addSubview(veil)
        gif.onReady = { [weak self] _ in
            guard let self else { return }
            UIView.animate(withDuration: 0.25) { self.gif.alpha = 1; self.contentView.backgroundColor = .clear }
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func show(_ g: OtGif, sticker: Bool) {
        accessibilityLabel = sticker ? "스티커 보내기" : "GIF 보내기"
        gif.layer.contentsGravity = sticker ? .resizeAspect : .resizeAspectFill
        gif.alpha = 0
        contentView.backgroundColor = OtColor.field
        gif.show(OtGifBook.sources(g.preview), px: Int(bounds.width * UIScreen.main.scale))
    }
    func mark() {
        check.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        UIView.animate(springDuration: 0.3, bounce: 0.35) { self.veil.alpha = 1; self.check.transform = .identity }
        UIView.animate(withDuration: 0.2, delay: 0.9) { self.veil.alpha = 0 }
    }
    override func prepareForReuse() { super.prepareForReuse(); gif.clear(); veil.layer.removeAllAnimations(); veil.alpha = 0 }
    override func layoutSubviews() {
        super.layoutSubviews()
        gif.frame = contentView.bounds; veil.frame = contentView.bounds
        check.bounds = CGRect(x: 0, y: 0, width: 34, height: 34); check.center = CGPoint(x: veil.bounds.midX, y: veil.bounds.midY)
    }
    override var isHighlighted: Bool { didSet { UIView.animate(springDuration: 0.26, bounce: 0.1, options: [.beginFromCurrentState, .allowUserInteraction]) { self.contentView.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity } } }
}
