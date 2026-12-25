import SwiftUI
import UIKit

/// 톡방에 떠 있는 것들의 유리 — 뒤 대화가 비치게 흰 기운을 넣지 않은 시스템 유리. 누르면 유리가 스스로 반응한다.
/// iOS 26 전에는 밝은 흐림, '투명도 줄이기' 를 켰으면 불투명한 칸
final class OtGlass: UIVisualEffectView {
    private let tone: UIColor?
    private let plate = UIView()
    private(set) var isOn: Bool
    private var token: NSObjectProtocol?

    init(radius: CGFloat, tint: UIColor? = nil, on: Bool = true) {
        tone = tint
        isOn = on
        super.init(effect: nil)
        plate.isUserInteractionEnabled = false
        plate.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        plate.layer.cornerRadius = radius
        plate.layer.cornerCurve = .continuous
        plate.layer.borderWidth = 0.5
        plate.layer.borderColor = UIColor.black.withAlphaComponent(0.09).cgColor
        contentView.addSubview(plate)
        if #available(iOS 26.0, *) { cornerConfiguration = .corners(radius: .fixed(radius)) } else {
            layer.cornerRadius = radius
            layer.cornerCurve = .continuous
            clipsToBounds = true
        }
        apply()
        token = NotificationCenter.default.addObserver(forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.apply() } }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    deinit { if let token { NotificationCenter.default.removeObserver(token) } }

    /// 유리가 맺히고 녹는다(투명도 대신 효과를 바꿔야 중간이 깨지지 않는다). 움직임 블록 안에서 부른다
    func show(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        apply()
    }
    private func apply() {
        let solid = UIAccessibility.isReduceTransparencyEnabled
        if #available(iOS 26.0, *), !solid {
            let glass = UIGlassEffect(style: .regular)
            glass.isInteractive = true
            glass.tintColor = tone
            effect = isOn ? glass : nil
            plate.alpha = 0
        } else {
            effect = isOn && !solid ? UIBlurEffect(style: .systemThinMaterialLight) : nil
            plate.backgroundColor = tone ?? .white.withAlphaComponent(solid ? 1 : 0.62)
            plate.alpha = isOn ? 1 : 0
        }
    }
}

/// 이 안의 유리들은 `spacing` 보다 가까워지면 물방울처럼 붙고, 멀어지면 갈라진다
final class OtGlassGroup: UIVisualEffectView {
    private let melt: UIVisualEffect?
    /// 끄면 유리가 저마다 따로 그려진다(떨어져 있을 때의 모습은 같다)
    var melts = true { didSet { if melts != oldValue { UIView.performWithoutAnimation { effect = melts ? melt : nil } } } }
    init(spacing: CGFloat) {
        if #available(iOS 26.0, *) { let e = UIGlassContainerEffect(); e.spacing = spacing; melt = e } else { melt = nil }
        super.init(effect: melt)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

private struct OtGlassSkin<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !solid { content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape) } else {
            content.background { shape.fill(.white.opacity(solid ? 1 : 0.62)).background(.ultraThinMaterial, in: shape).overlay(shape.strokeBorder(.black.opacity(0.09), lineWidth: 0.5)) }
        }
    }
}
extension View {
    /// OtGlass 와 같은 유리(SwiftUI)
    func otGlass<S: InsettableShape>(_ shape: S, interactive: Bool = false) -> some View { modifier(OtGlassSkin(shape: shape, interactive: interactive)) }
}
