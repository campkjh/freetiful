import SwiftUI

/// 저절로 저장한 뒤 6초 동안 뜨는 유리 알약 — 되돌리기
@MainActor @Observable
final class OpsUndo {
    fileprivate var text: String?
    @ObservationIgnored fileprivate var back: () -> Void = {}
    @ObservationIgnored private var hide: Task<Void, Never>?
    func show(_ text: String, back: @escaping () -> Void) {
        hide?.cancel()
        self.back = back
        withAnimation(.ftSpring) { self.text = text }
        hide = Task { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled { close() } }
    }
    fileprivate func close() { hide?.cancel(); withAnimation(.ftSpring) { text = nil } }
}
private struct OpsUndoPill: ViewModifier {
    let undo: OpsUndo
    func body(content: Content) -> some View {
        content.preference(key: OpsUndoKey.self, value: undo.text.map { OpsUndoKey.Item(text: $0, undo: undo) })
    }
}
/// 알약은 스크롤 안이 아니라 상세 판 아래에 붙어야 한다 — 글과 되돌릴 일을 위로 올려 보낸다
struct OpsUndoKey: PreferenceKey {
    struct Item: Equatable { let text: String; let undo: OpsUndo
        static func == (a: Item, b: Item) -> Bool { a.text == b.text && a.undo === b.undo } }
    static let defaultValue: Item? = nil
    static func reduce(value: inout Item?, nextValue: () -> Item?) { value = value ?? nextValue() }
}
extension View {
    func opsUndo(_ undo: OpsUndo) -> some View { modifier(OpsUndoPill(undo: undo)) }
    /// 알약이 뜨는 자리(상세 판)
    func opsUndoHost() -> some View {
        overlayPreferenceValue(OpsUndoKey.self, alignment: .bottom) { item in
            if let item {
                HStack(spacing: 14) {
                    Text(item.text).ft(15, .semibold, .ftInk)
                    Button("되돌리기") { FTHaptic.tap(); item.undo.close(); item.undo.back() }.font(.ft(15, .bold)).foregroundStyle(Color.ftBlueDeep).frame(minHeight: 44)
                }
                .padding(.leading, 20).padding(.trailing, 18).frame(height: 48).ftToastGlass(Capsule())
                .padding(.bottom, AdLook.desk ? 24 : 84).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
    /// 입력칸을 벗어났을 때
    func opsLeave(_ run: @escaping () -> Void) -> some View { modifier(OpsLeave(run: run)) }
}
private struct OpsLeave: ViewModifier {
    let run: () -> Void
    @Environment(\.ftReveal) private var reveal
    func body(content: Content) -> some View {
        content.environment(\.ftReveal) { field, typing in reveal?(field, typing); if !typing { run() } }
    }
}
