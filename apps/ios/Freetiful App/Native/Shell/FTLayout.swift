import Observation
import SwiftUI
import UIKit

/// 지금 화면 모양 — 보통 아이폰 / 아이폰 듀오(접음 · 펼침). SwiftUI 화면은 `FTLayout.shared` 를 그대로 읽으면 된다(바뀌면 다시 그려진다).
///  · rail  = 듀오의 옆 기둥(시계 · 카메라가 서는 칸). 있으면 탭 막대와 머리 단추가 그 기둥으로 간다(FTRootController)
///  · isWide = 듀오를 펼친 가로(PC 화면 배치): 목록 | 상세 두 칸, 카드 여러 단
///  · isRoomy = 폭 600 이상(펼친 세로 포함): 카드 2~3단
@MainActor
@Observable
final class FTLayout {
    static let shared = FTLayout()
    enum Rail: String { case left, right }

    fileprivate(set) var rail: Rail?
    fileprivate(set) var railWidth: CGFloat = 0
    /// 쓸 수 있는 폭 · 높이(기둥 · 안전영역 뺀 안쪽)
    fileprivate(set) var width: CGFloat = 393
    fileprivate(set) var height: CGFloat = 760
    fileprivate(set) var isWide = false
    /// 기둥에서 시계 · 카메라가 차지한 아래 끝(창 좌표). 기둥이 없으면 0 — 이보다 아래에서 시작하는 시트는 기둥 폭까지 써도 된다
    private(set) var railClear: CGFloat = 0
    func setRailClear(_ y: CGFloat) { if abs(railClear - y) > 0.5 { railClear = y } }

    var hasRail: Bool { rail != nil }
    var isRoomy: Bool { width >= 600 }
    /// 접은 가로처럼 높이가 아주 낮을 때
    var isShort: Bool { height < 420 }

    /// 카드 몇 단으로 놓을지 — 한 칸이 `min` 보다 좁아지지 않게
    func columns(min: CGFloat, max limit: Int = 4, in width: CGFloat? = nil, gap: CGFloat = 12) -> Int {
        let w = (width ?? self.width) - FT.gutter * 2
        return Swift.max(1, Swift.min(limit, Int((w + gap) / (min + gap))))
    }

    /// 시스템이 한쪽에만 비워 둔 옆 기둥 — 안전영역 한쪽 ≥ 60 · 다른 쪽 < 20 인 아이폰(듀오). 보통 아이폰 가로(양쪽 같음) · 세로는 nil
    static func systemRail(_ s: UIEdgeInsets) -> (side: Rail, width: CGFloat)? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        if s.right >= 60, s.left < 20 { return (.right, s.right) }
        if s.left >= 60, s.right < 20 { return (.left, s.left) }
        return nil
    }

    /// 돌려받는 값 = 두 칸 배치가 켜지거나 꺼졌는가
    @discardableResult
    func update(bounds b: CGSize, safe: UIEdgeInsets) -> Bool {
        guard b.width > 0, b.height > 0 else { return false }
        let found = Self.systemRail(safe)
        let w = (b.width - safe.left - safe.right).rounded(.down)
        let h = (b.height - safe.top - safe.bottom).rounded(.down)
        #if targetEnvironment(macCatalyst)
        let wide = w >= 700
        #else
        let wide = UIDevice.current.userInterfaceIdiom == .phone && min(b.width, b.height) >= 560 && b.width > b.height && w >= 700
        #endif
        if rail != found?.side { rail = found?.side }
        if railWidth != (found?.width ?? 0) { railWidth = found?.width ?? 0 }
        if width != w { width = w }
        if height != h { height = h }
        guard isWide != wide else { return false }
        isWide = wide
        return true
    }
}

extension View {
    /// 머리 그림 · 색 바탕을 듀오 기둥 밑까지 잇는다(글이 아니라 바탕에만 쓴다 — 기둥 단추는 유리라 그 위에 뜬다)
    @MainActor func ftUnderRail() -> some View {
        let l = FTLayout.shared
        return padding(.trailing, l.rail == .right ? -l.railWidth : 0).padding(.leading, l.rail == .left && !l.isWide ? -l.railWidth : 0)
    }
}
