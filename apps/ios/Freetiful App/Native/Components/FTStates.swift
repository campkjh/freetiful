import SwiftUI

// MARK: - 불러오는 중 뼈대(웹 .skeleton — 옅은 회색에 밝은 띠가 지나간다)

struct FTSkeleton: View {
    var width: CGFloat?
    var height: CGFloat = 16
    var radius: CGFloat = 8
    init(_ width: CGFloat? = nil, _ height: CGFloat = 16, radius: CGFloat = 8) { self.width = width; self.height = height; self.radius = radius }
    var body: some View { FTShimmer().frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
}

/// 지나가는 띠는 화면 장치(Core Animation)가 민다. SwiftUI 의 withAnimation(.repeatForever) 로 켜면 같은 순간 바뀐 다른 화면에까지
/// 반복이 옮겨붙어, 다 불러온 뒤에도 앱이 매 장면을 다시 그린다(261226 맥 · 폰 배터리)
struct FTShimmer: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeUIView(context: Context) -> Band { Band() }
    func updateUIView(_ v: Band, context: Context) { v.still = still }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Band, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }

    final class Band: UIView {
        private let band = CAGradientLayer()
        private var drawn = CGSize.zero
        var still = false { didSet { if still != oldValue { run() } } }
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            clipsToBounds = true
            backgroundColor = UIColor(ft: 0xF3F4F6)
            let light = UIColor(ft: 0xE5E7EB)
            band.colors = [light.withAlphaComponent(0).cgColor, light.cgColor, light.withAlphaComponent(0).cgColor]
            band.startPoint = CGPoint(x: 0, y: 0.5)
            band.endPoint = CGPoint(x: 1, y: 0.5)
            layer.addSublayer(band)
            NotificationCenter.default.addObserver(self, selector: #selector(run), name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() { super.didMoveToWindow(); run() }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != drawn else { return }
            drawn = bounds.size
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            band.bounds = CGRect(x: 0, y: 0, width: max(80, bounds.width * 0.7), height: bounds.height)
            band.position = CGPoint(x: bounds.midX - bounds.width * 1.2, y: bounds.midY)
            CATransaction.commit()
            run()
        }
        @objc private func run() {
            band.removeAnimation(forKey: "run")
            guard window != nil, !still, bounds.width > 0 else { return }
            let move = CABasicAnimation(keyPath: "position.x")
            move.fromValue = bounds.midX - bounds.width * 1.2
            move.toValue = bounds.midX + bounds.width * 1.2
            move.duration = 1.5
            move.repeatCount = .infinity
            band.add(move, forKey: "run")
        }
    }
}

/// 숨 쉬듯 커졌다 작아지는 옅은 동그라미(그래프의 오늘 점 둘레) — 이것도 화면 장치가 돌린다
struct FTHalo: UIViewRepresentable {
    let color: Color
    var size: CGFloat = 24
    @Environment(\.accessibilityReduceMotion) private var still
    func makeUIView(context: Context) -> Dot { Dot() }
    func updateUIView(_ v: Dot, context: Context) { v.dot.backgroundColor = UIColor(color.opacity(0.18)).cgColor; v.still = still }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Dot, context: Context) -> CGSize? { CGSize(width: size, height: size) }

    final class Dot: UIView {
        let dot = CALayer()
        var still = false { didSet { if still != oldValue { run() } } }
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            layer.addSublayer(dot)
            NotificationCenter.default.addObserver(self, selector: #selector(run), name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() { super.didMoveToWindow(); run() }
        override func layoutSubviews() {
            super.layoutSubviews()
            dot.bounds = bounds
            dot.position = CGPoint(x: bounds.midX, y: bounds.midY)
            dot.cornerRadius = bounds.width / 2
        }
        @objc private func run() {
            dot.removeAnimation(forKey: "breathe")
            guard window != nil, !still else { return }
            let breathe = CABasicAnimation(keyPath: "transform.scale")
            breathe.fromValue = 0.7
            breathe.toValue = 1
            breathe.duration = 1.2
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
            dot.add(breathe, forKey: "breathe")
        }
    }
}

// MARK: - 비었을 때 · 실패했을 때

struct FTEmpty: View {
    var icon: String?
    var image: String?
    let title: String
    var message: String?
    var button: String?
    /// 어드민의 종이 그림 크기 — 좁은 칸은 64, 비어 있는 게 아니라 못 불러왔거나 먼저 할 일이 있을 때는 0(그림 없음)
    var paper: CGFloat
    var action: () -> Void = {}
    @Environment(\.ftPaper) private var admin

    init(_ title: String, _ message: String? = nil, icon: String? = nil, image: String? = nil, button: String? = nil, paper: CGFloat = 96, action: @escaping () -> Void = {}) {
        self.title = title; self.message = message; self.icon = icon; self.image = image; self.button = button; self.paper = paper; self.action = action
    }
    var body: some View {
        VStack(spacing: 0) {
            if admin, icon == nil, image == nil, paper > 0 { FTPaper(size: paper).padding(.bottom, paper > 70 ? 12 : 6) }
            else if let image { Image(image).resizable().scaledToFit().frame(width: 96, height: 96).padding(.bottom, 16) }
            else if let icon { FTIcon(icon, 44, .ftDash).padding(.bottom, 14) }
            Text(title).ft(17, .semibold, .ftInk2).multilineTextAlignment(.center)
            if let message { Text(message).ft(15, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 6) }
            if let button { FTPill(title: button, height: 40, action: action).padding(.top, 20) }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }
}

struct FTErrorView: View {
    var message: String
    var retry: () -> Void
    var body: some View {
        FTEmpty(message, "연결되면 다시 시도를 눌러 주세요", icon: "lu-CloudOff", button: "다시 시도", action: retry)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
    }
}

/// FTResource 를 그대로 그리기 — 처음엔 뼈대, 실패하면 다시 시도, 받으면 내용
struct FTLoad<Value, Content: View, Skeleton: View>: View {
    let resource: FTResource<Value>
    @ViewBuilder let content: (Value) -> Content
    @ViewBuilder let skeleton: () -> Skeleton

    var body: some View {
        if let value = resource.value { content(value) }
        else if let error = resource.error { FTErrorView(message: error) { Task { await resource.load(force: true) } }.frame(minHeight: 360) }
        else { skeleton() }
    }
}

// MARK: - 별점 · 글자 줄바꿈 칸

struct FTStars: View {
    let rating: Double
    var size: CGFloat = 16
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                let part = min(1, max(0, rating - Double(i)))
                Image(systemName: "star.fill").font(.system(size: size)).foregroundStyle(Color.ftLine)
                    .overlay(alignment: .leading) {
                        GeometryReader { box in
                            Image(systemName: "star.fill").font(.system(size: size)).foregroundStyle(Color.ftStar)
                                .frame(width: box.size.width, height: box.size.height, alignment: .leading)
                                .mask(alignment: .leading) { Rectangle().frame(width: box.size.width * part) }
                        }
                    }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(format: "별점 %.1f", rating))
    }
}

/// 칩처럼 폭이 제각각인 것들을 줄 바꿔 놓기
struct FTFlow: Layout {
    var gap: CGFloat = 8
    var lineGap: CGFloat = 8
    var maxLines: Int?
    /// 줄마다 가운데로
    var centered = false

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(Int, CGSize)]] {
        var rows: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for i in subviews.indices {
            var size = subviews[i].sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width + 0.5 {
                if let maxLines, rows.count == maxLines { break }
                rows.append([]); x = 0
            }
            rows[rows.count - 1].append((i, size))
            x += size.width + gap
        }
        return rows
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 10000
        let lines = rows(width, subviews)
        let height = lines.reduce(0) { $0 + ($1.map(\.1.height).max() ?? 0) } + CGFloat(max(0, lines.count - 1)) * lineGap
        let used = lines.map { $0.reduce(0) { $0 + $1.1.width } + CGFloat(max(0, $0.count - 1)) * gap }.max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        var placed = Set<Int>()
        for line in rows(bounds.width, subviews) {
            let used = line.reduce(0) { $0 + $1.1.width } + CGFloat(max(0, line.count - 1)) * gap
            var x = bounds.minX + (centered ? max(0, (bounds.width - used) / 2) : 0)
            let h = line.map(\.1.height).max() ?? 0
            for (i, size) in line {
                subviews[i].place(at: CGPoint(x: x, y: y + (h - size.height) / 2), proposal: ProposedViewSize(size))
                placed.insert(i)
                x += size.width + gap
            }
            y += h + lineGap
        }
        for i in subviews.indices where !placed.contains(i) { subviews[i].place(at: CGPoint(x: -10000, y: -10000), proposal: .zero) }
    }
}

/// 처음 보일 때 아래에서 살짝 떠오르기(웹 fadeSlideUp) — 한 번만
private struct FTRise: ViewModifier {
    let delay: Double
    let distance: CGFloat
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(y: shown || still ? 0 : distance)
            .onAppear { withAnimation(.ftOut(0.6).delay(delay)) { shown = true } }
    }
}

extension View {
    func ftRise(_ delay: Double = 0, distance: CGFloat = 14) -> some View { modifier(FTRise(delay: delay, distance: distance)) }
}

/// 구분 띠(웹 h-2 bg-#F2F4F6)
struct FTBand: View {
    var height: CGFloat = 8
    var body: some View { Color.ftFill.frame(height: height) }
}
