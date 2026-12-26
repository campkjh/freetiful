import Observation
import SwiftUI
import UIKit

/// 사진 자르기 — 검은 전체 화면. 두 손가락 · 확대 막대로 키우고 끌어서 자리를 맞춘다
@MainActor
enum RegisterCrop {
    private final class Host: UIHostingController<RegisterCropView> {
        override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    }

    static func open(_ image: UIImage, done: @escaping (UIImage) -> Void) {
        guard let top = FTNav.shared.top else { return }
        let model = RegisterCropModel(image)
        weak var shown: UIViewController?
        let host = Host(rootView: RegisterCropView(model: model) { cut in
            shown?.dismiss(animated: true)
            if let cut { done(cut) }
        })
        host.modalPresentationStyle = .fullScreen
        host.modalTransitionStyle = .crossDissolve
        host.view.backgroundColor = .black
        shown = host
        top.present(host, animated: true)
    }
}

@MainActor
@Observable
final class RegisterCropModel {
    let image: UIImage
    /// 자르는 칸 비율. 자유(free)면 사진 비율에서 시작해 모서리를 끌어 정한다
    fileprivate(set) var ratio: CGFloat = 1
    fileprivate(set) var free = false
    fileprivate(set) var zoom: CGFloat = 1
    @ObservationIgnored fileprivate weak var canvas: RegisterCropCanvas?

    init(_ image: UIImage) { self.image = image }
    func pick(_ ratio: CGFloat?) {
        free = ratio == nil
        self.ratio = ratio ?? image.size.width / max(1, image.size.height)
        canvas?.refit(animated: true)
    }
}

private struct RegisterCropView: View {
    @Bindable var model: RegisterCropModel
    let close: (UIImage?) -> Void
    private static let ratios: [(String, CGFloat?)] = [("1:1", 1), ("3:4", 3 / 4), ("4:3", 4 / 3), ("16:9", 16 / 9), ("9:16", 9 / 16), ("자유", nil)]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("사진 크롭").ft(16, .bold, .white).accessibilityAddTraits(.isHeader)
                HStack {
                    text("취소", .medium, .white) { close(nil) }.keyboardShortcut(.cancelAction)
                    Spacer()
                    text("완료", .bold, .ftBlue) { FTHaptic.success(); close(model.canvas?.cut()) }.keyboardShortcut(.defaultAction)
                }
            }
            .frame(height: 52)
            .padding(.horizontal, 4)
            RegisterCropBoard(model: model).accessibilityLabel("사진 자르는 칸")
            HStack(spacing: 8) {
                ForEach(Self.ratios, id: \.0) { title, ratio in
                    let on = ratio == nil ? model.free : !model.free && model.ratio == ratio
                    Button { FTHaptic.select(); withAnimation(.easeOut(duration: 0.15)) { model.pick(ratio) } } label: {
                        Text(title).ft(12, .bold, on ? .white : Color(ft: 0x9CA3AF)).padding(.horizontal, 12).padding(.vertical, 6)
                            .ftPhotoGlass(on ? Color.ftBlue : .white.opacity(0.1), in: Capsule())
                            .padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.9))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
            HStack(spacing: 12) {
                Text("-").ft(12, .regular, Color(ft: 0x9CA3AF)).accessibilityHidden(true)
                Slider(value: Binding { min(3, model.zoom) } set: { model.canvas?.zoom(to: $0) }, in: 1...3).tint(.ftBlue).accessibilityLabel("확대")
                Text("+").ft(12, .regular, Color(ft: 0x9CA3AF)).accessibilityHidden(true)
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 32).padding(.vertical, 12)
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }
    private func text(_ title: String, _ weight: FTWeight, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).ft(14, weight, color).padding(.horizontal, 12).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.9))
    }
}

private struct RegisterCropBoard: UIViewRepresentable {
    let model: RegisterCropModel
    func makeUIView(context: Context) -> RegisterCropCanvas { RegisterCropCanvas(model) }
    func updateUIView(_ view: RegisterCropCanvas, context: Context) {}
}

/// 자르는 칸 크기의 스크롤뷰 — 사진이 늘 칸을 가득 덮는다
final class RegisterCropCanvas: UIView, UIScrollViewDelegate {
    private let model: RegisterCropModel
    private let scroll = UIScrollView()
    private let photo: UIImageView
    private let shade = CAShapeLayer()
    private let border = UIView()
    private let handles = (0..<4).map { _ in UIView() }
    private var laid = CGSize.zero
    private var size: CGSize { model.image.size }

    init(_ model: RegisterCropModel) {
        self.model = model
        photo = UIImageView(image: model.image)
        super.init(frame: .zero)
        model.canvas = self
        clipsToBounds = true
        backgroundColor = .black
        scroll.delegate = self
        scroll.clipsToBounds = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.decelerationRate = .fast
        photo.frame = CGRect(origin: .zero, size: size)
        scroll.contentSize = size
        scroll.addSubview(photo)
        addSubview(scroll)
        shade.fillRule = .evenOdd
        shade.fillColor = UIColor.black.withAlphaComponent(0.5).cgColor
        layer.addSublayer(shade)
        border.isUserInteractionEnabled = false
        border.layer.borderWidth = 2
        border.layer.borderColor = UIColor.ftBlue.cgColor
        addSubview(border)
        for handle in handles {
            handle.bounds.size = CGSize(width: 44, height: 44)
            handle.alpha = 0
            let dot = UIView(frame: CGRect(x: 14, y: 14, width: 16, height: 16))
            dot.backgroundColor = .white
            dot.layer.cornerRadius = 8
            dot.layer.borderWidth = 3
            dot.layer.borderColor = UIColor.ftBlue.cgColor
            dot.isUserInteractionEnabled = false
            handle.addSubview(dot)
            handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(stretch)))
            addSubview(handle)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { model.zoom = scroll.zoomScale / max(scroll.minimumZoomScale, 0.0001) }

    /// 칸 바깥(어두운 곳)을 끌어도 사진이 움직인다
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? scroll : hit
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laid, bounds.width > 60, bounds.height > 60 else { return }
        let first = laid == .zero
        laid = bounds.size
        if first { fit(center: CGPoint(x: size.width / 2, y: size.height / 2), scale: nil) } else { refit(animated: false) }
    }

    /// 이 비율로 놓을 수 있는 가장 큰 칸
    private var box: CGRect {
        let area = bounds.insetBy(dx: 16, dy: 16)
        let w = min(area.width, area.height * model.ratio)
        return CGRect(x: area.midX - w / 2, y: area.midY - w / model.ratio / 2, width: w, height: w / model.ratio)
    }
    private var cover: CGFloat { max(box.width / size.width, box.height / size.height) }

    /// 보던 가운데와 확대 정도를 지키며 칸을 다시 맞춘다
    func refit(animated: Bool) {
        let at = CGPoint(x: (scroll.contentOffset.x + scroll.bounds.width / 2) / scroll.zoomScale, y: (scroll.contentOffset.y + scroll.bounds.height / 2) / scroll.zoomScale)
        let run = { self.fit(center: at, scale: self.cover * self.model.zoom) }
        guard animated, !UIAccessibility.isReduceMotionEnabled else { run(); return }
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState], animations: run)
    }

    private func fit(center: CGPoint, scale: CGFloat?) {
        let box = box, least = cover
        scroll.frame = box
        scroll.minimumZoomScale = least
        scroll.maximumZoomScale = max(least * 3, scale ?? least)
        scroll.zoomScale = max(least, scale ?? least)
        let z = scroll.zoomScale
        scroll.contentOffset = CGPoint(x: min(max(0, center.x * z - box.width / 2), max(0, size.width * z - box.width)),
                                       y: min(max(0, center.y * z - box.height / 2), max(0, size.height * z - box.height)))
        model.zoom = z / least
        mark(box)
    }

    /// 파란 테두리 · 바깥 어둡게 · 모서리 손잡이를 이 칸에 맞춘다
    private func mark(_ box: CGRect) {
        border.frame = box.insetBy(dx: -2, dy: -2)
        let path = UIBezierPath(rect: bounds)
        path.append(UIBezierPath(rect: box))
        if UIView.inheritedAnimationDuration > 0 {
            let move = CABasicAnimation(keyPath: "path")
            move.fromValue = shade.presentation()?.path ?? shade.path
            move.duration = UIView.inheritedAnimationDuration
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            shade.add(move, forKey: "path")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.path = path.cgPath
        CATransaction.commit()
        for (i, corner) in [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)].enumerated() {
            handles[i].center = corner
            handles[i].alpha = model.free ? 1 : 0
        }
    }

    func zoom(to value: CGFloat) {
        let z = scroll.minimumZoomScale * value
        let at = CGPoint(x: (scroll.contentOffset.x + scroll.bounds.width / 2) / scroll.zoomScale, y: (scroll.contentOffset.y + scroll.bounds.height / 2) / scroll.zoomScale)
        scroll.zoomScale = z
        scroll.contentOffset = CGPoint(x: min(max(0, at.x * z - scroll.bounds.width / 2), max(0, size.width * z - scroll.bounds.width)),
                                       y: min(max(0, at.y * z - scroll.bounds.height / 2), max(0, size.height * z - scroll.bounds.height)))
    }

    /// 자유 — 모서리를 끄는 동안은 칸만 바뀌고, 놓으면 그 칸이 화면에 다시 가득 차게 맞춘다
    @objc private func stretch(_ pan: UIPanGestureRecognizer) {
        guard let i = handles.firstIndex(where: { $0 === pan.view }) else { return }
        let box = border.frame.insetBy(dx: 2, dy: 2)
        switch pan.state {
        case .changed:
            let limit = convert(photo.bounds, from: photo).intersection(bounds.insetBy(dx: 8, dy: 8))
            let far = CGPoint(x: i % 2 == 0 ? box.maxX : box.minX, y: i < 2 ? box.maxY : box.minY)
            var p = pan.location(in: self)
            p.x = i % 2 == 0 ? min(max(p.x, limit.minX), far.x - 72) : max(min(p.x, limit.maxX), far.x + 72)
            p.y = i < 2 ? min(max(p.y, limit.minY), far.y - 72) : max(min(p.y, limit.maxY), far.y + 72)
            mark(CGRect(x: min(p.x, far.x), y: min(p.y, far.y), width: abs(p.x - far.x), height: abs(p.y - far.y)))
        case .ended, .cancelled:
            let part = convert(box, to: photo)
            model.ratio = box.width / max(1, box.height)
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.3, delay: 0.05, options: .curveEaseInOut) {
                self.fit(center: CGPoint(x: part.midX, y: part.midY), scale: self.box.width / max(1, part.width))
            }
        default: break
        }
    }

    /// 칸에 보이는 만큼 잘라 낸다(가장 긴 변 1200)
    func cut() -> UIImage? {
        let z = max(scroll.zoomScale, 0.0001)
        let part = CGRect(x: scroll.contentOffset.x / z, y: scroll.contentOffset.y / z, width: scroll.bounds.width / z, height: scroll.bounds.height / z)
            .intersection(CGRect(origin: .zero, size: size))
        guard part.width > 1, part.height > 1 else { return nil }
        let k = min(1, 1200 / max(part.width, part.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: (part.width * k).rounded(), height: (part.height * k).rounded()), format: format).image { _ in
            model.image.draw(in: CGRect(x: -part.minX * k, y: -part.minY * k, width: size.width * k, height: size.height * k))
        }
    }
}
