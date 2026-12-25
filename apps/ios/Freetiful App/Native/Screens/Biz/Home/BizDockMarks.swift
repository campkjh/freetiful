import SwiftUI

/// 왼쪽 눈금(웹 DockIndicator) — 웹과 같이 넓은 배치에서만. 장면마다 한 줄, 닿은 곳이 길어지고 누르면 그 장면으로
struct BizDockMarks: View {
    let scroll: BizScroll
    var body: some View { Color.clear.frame(width: 0) }
}
