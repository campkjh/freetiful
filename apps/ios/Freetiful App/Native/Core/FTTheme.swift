import SwiftUI
import UIKit

// 프리티풀 앱 디자인 값 — 웹(tailwind.config.ts · globals.css)과 같은 색 · 글꼴 · 움직임을 한곳에.
// 화면 코드는 숫자를 새로 만들지 말고 여기 것을 쓴다(색이 조금씩 어긋나지 않게).

// MARK: - 색

extension UIColor {
    convenience init(ft hex: UInt32, _ alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(ft hex: UInt32, _ alpha: Double = 1) { self.init(uiColor: UIColor(ft: hex, alpha)) }

    /// 글자 — 진한 것부터
    static let ftInk = Color(ft: 0x191F28)
    static let ftInk2 = Color(ft: 0x333D4B)
    static let ftInk3 = Color(ft: 0x4E5968)
    static let ftSub = Color(ft: 0x6B7684)
    static let ftHint = Color(ft: 0x8B95A1)
    static let ftMute = Color(ft: 0xB0B8C1)
    /// 선 · 바탕
    static let ftDash = Color(ft: 0xD1D6DB)
    static let ftLine = Color(ft: 0xE5E8EB)
    static let ftFill = Color(ft: 0xF2F4F6)
    static let ftFillSoft = Color(ft: 0xF9FAFB)
    /// 브랜드 · 상태
    static let ftBlue = Color(ft: 0x3182F6)
    static let ftBlueDeep = Color(ft: 0x2272EB)
    static let ftBlueSoft = Color(ft: 0xE8F3FF)
    static let ftPrimary = Color(ft: 0x3180F7)
    static let ftRed = Color(ft: 0xF04452)
    static let ftRedSoft = Color(ft: 0xFFEEEE)
    static let ftGreen = Color(ft: 0x03B26C)
    static let ftGreenSoft = Color(ft: 0xE4F8EE)
    static let ftOrange = Color(ft: 0xFE9800)
    static let ftOrangeSoft = Color(ft: 0xFFF3E0)
    static let ftStar = Color(ft: 0xFFC342)
}

extension UIColor {
    static let ftInk = UIColor(ft: 0x191F28)
    static let ftInk3 = UIColor(ft: 0x4E5968)
    static let ftSub = UIColor(ft: 0x6B7684)
    static let ftHint = UIColor(ft: 0x8B95A1)
    static let ftFill = UIColor(ft: 0xF2F4F6)
    static let ftLine = UIColor(ft: 0xE5E8EB)
    static let ftBlue = UIColor(ft: 0x3182F6)
    static let ftRed = UIColor(ft: 0xF04452)
}

// MARK: - 글꼴(프리텐다드 — 웹과 같은 글꼴 · 굵기는 최대 700)

enum FTWeight: String {
    case regular = "Pretendard-Regular"
    case medium = "Pretendard-Medium"
    case semibold = "Pretendard-SemiBold"
    case bold = "Pretendard-Bold"

    var system: UIFont.Weight {
        switch self { case .regular: .regular; case .medium: .medium; case .semibold: .semibold; case .bold: .bold }
    }
}

extension UIFont {
    static func ft(_ size: CGFloat, _ weight: FTWeight = .regular) -> UIFont {
        #if targetEnvironment(macCatalyst)
        let size = size * FTTextZoom.scale
        #endif
        return UIFont(name: weight.rawValue, size: size) ?? .systemFont(ofSize: size, weight: weight.system)
    }
}

extension Font {
    static func ft(_ size: CGFloat, _ weight: FTWeight = .regular) -> Font {
        #if targetEnvironment(macCatalyst)
        return .custom(weight.rawValue, fixedSize: size * FTTextZoom.scale)
        #else
        return .custom(weight.rawValue, fixedSize: size)
        #endif
    }
}

#if targetEnvironment(macCatalyst)
/// 맥의 글자 크기(⌘+ · ⌘- · ⌘0)
enum FTTextZoom { nonisolated(unsafe) static var scale: CGFloat = 1 }
#endif

/// 웹 글자 줄맞춤 그대로 — `text-[15px] font-medium leading-[1.5] tracking-[-0.2px]` = `.ft(15, .medium, lh: 1.5, ls: -0.2)`
private struct FTTextStyle: ViewModifier {
    let size: CGFloat
    let weight: FTWeight
    let color: Color?
    let lh: CGFloat?
    let ls: CGFloat

    func body(content: Content) -> some View {
        // 프리텐다드의 기본 줄 높이는 글자 크기의 1.193배 — CSS line-height 와의 차이를 줄 사이와 위아래에 나눠 준다
        let extra = lh.map { max(0, size * $0 - size * 1.193) } ?? 0
        content
            .font(.ft(size, weight))
            .tracking(ls)
            .lineSpacing(extra)
            .padding(.vertical, extra / 2)
            .foregroundStyle(color ?? .ftInk)
    }
}

extension View {
    /// 글자 모양 한 번에: 크기 · 굵기 · 색 · 줄높이(배수) · 자간(px)
    func ft(_ size: CGFloat, _ weight: FTWeight = .regular, _ color: Color? = nil, lh: CGFloat? = nil, ls: CGFloat? = nil) -> some View {
        modifier(FTTextStyle(size: size, weight: weight, color: color, lh: lh, ls: ls ?? (size >= 20 ? -0.4 : -0.2)))
    }
}

// MARK: - 움직임(웹 cubic-bezier 와 같은 결)

extension Animation {
    /// 웹 기본 이징 cubic-bezier(0.16, 1, 0.3, 1)
    static func ftOut(_ duration: Double = 0.5) -> Animation { .timingCurve(0.16, 1, 0.3, 1, duration: duration) }
    /// 판 · 칸이 미끄러질 때 cubic-bezier(0.22, 1, 0.36, 1)
    static func ftSlide(_ duration: Double = 0.42) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }
    static let ftSpring = Animation.spring(response: 0.36, dampingFraction: 0.82)
    static let ftSnappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
}

// MARK: - 치수

enum FT {
    /// 목록 · 본문 좌우 여백(웹 px-4)
    static let gutter: CGFloat = 16
    /// 하단 버튼 — 높이 48 · 모서리 14 · 글자 17/600 · 사이 8 (사장 지정, 바꾸지 말 것)
    static let buttonHeight: CGFloat = 48
    static let buttonRadius: CGFloat = 14
    static let buttonGap: CGFloat = 8
}

// MARK: - 햅틱

@MainActor
enum FTHaptic {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    static func tap() { light.impactOccurred() }
    static func press() { medium.impactOccurred() }
    static func select() { selection.selectionChanged() }
    static func success() { notice.notificationOccurred(.success) }
    static func warn() { notice.notificationOccurred(.warning) }
    static func error() { notice.notificationOccurred(.error) }
}
