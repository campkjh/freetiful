import CoreGraphics

/// 듀오 옆 기둥 나누기 — 시계 · 카메라(라이브 활동이 뜨면 길어진다) 아래부터 홈 막대 위까지를
/// [머리 단추 알약] · [←] · [탭 알약] 이 겹치지 않게 나눈다. 어떤 높이에서도 머리 단추를 시스템 머리줄에 넘기지 않는다
/// (넘기면 시스템이 그 단추를 다시 기둥에 세워 ← · 탭과 겹친다 — 261226 사장 사진).
/// 모자랄수록: 탭 칸 56 → 46 · 단추 칸 52 → 44 · 단추는 ⋯ 하나로 · 탭은 아이콘만(46 → 36) · 탭까지 ⋯ 안으로
struct FTRailPlan: Equatable {
    /// 탭 한 칸 높이(0 = 탭 알약을 접고 ⋯ 메뉴에 담는다)
    var tab: CGFloat
    /// 세울 수 있는 머리 단추 수(넘치면 ⋯)
    var capacity: Int
    /// 머리 단추 한 칸 높이
    var slot: CGFloat

    static let tabMax: CGFloat = 56, tabMin: CGFloat = 46, iconMin: CGFloat = 36
    static let slotMax: CGFloat = 52, slotMin: CGFloat = 44
    /// 알약 위아래 안쪽(탭 · 단추 같음) · ← 와 그 틈 · 단추 알약과의 틈
    static let pad: CGFloat = 12, back: CGFloat = 66, gap: CGFloat = 8

    var foldsTabs: Bool { tab == 0 }
    /// 탭 알약 + (서 있으면) ← 의 길이
    func bar(tabs n: Int, back shown: Bool) -> CGFloat {
        guard tab > 0 else { return shown ? Self.back - 10 : 0 }
        return CGFloat(max(1, n)) * tab + Self.pad + (shown ? Self.back : 0)
    }
    func cluster(_ count: Int) -> CGFloat { count == 0 ? 0 : CGFloat(count) * slot + Self.pad }

    /// height = 쓸 수 있는 길이. ← 가 없는 화면에서도 그 몫을 비워 두고 재서, 상세 ↔ 탭을 오갈 때 단추가 들락거리지 않는다
    static func make(height: CGFloat, tabs count: Int) -> FTRailPlan {
        let n = CGFloat(max(1, count)), room = height - back - gap
        func left(_ tab: CGFloat) -> CGFloat { room - n * tab - pad - pad }   // 머리 단추 칸들이 나눠 가질 길이
        if left(tabMin) >= slotMin * 2 {
            let slot = min(slotMax, left(tabMin) / 2)
            let tab = min(tabMax, max(tabMin, (room - pad * 2 - slot * 2) / n))
            return FTRailPlan(tab: tab, capacity: max(2, Int((left(tab) + 0.01) / slot)), slot: slot)
        }
        if left(tabMin) >= slotMin { return FTRailPlan(tab: tabMin, capacity: 1, slot: min(slotMax, left(tabMin))) }
        if left(iconMin) >= slotMin { return FTRailPlan(tab: min(tabMin - 1, (room - pad * 2 - slotMin) / n), capacity: 1, slot: slotMin) }
        return FTRailPlan(tab: 0, capacity: max(1, Int((room + 10 - pad) / slotMin)), slot: slotMin)
    }
}
