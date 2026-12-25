import AppKit
import SwiftUI

/// 직접 그리는 알림 판(화면 오른쪽 위) — 시스템 알림을 아직 못 쓸 때만 쓴다(허용할지 아직 안 정함 · 시스템이 이 자리의 프로그램을 안 받아 줌).
/// 사람이 시스템 설정에서 알림을 껐으면 이것도 안 띄운다. 창을 빼앗지 않고, 누르면 그 방 · 6초 뒤 사라짐 · 마우스를 올리면 기다린다.
final class Popups: ObservableObject {
    static let shared = Popups()
    struct Item: Identifiable { let id = UUID(); let room, title, sub, body: String }

    @Published fileprivate var items: [Item] = []
    var onOpen: ((String) -> Void)?
    private var panel: NSPanel?
    private var timers: [UUID: Timer] = [:]
    private static let size = NSSize(width: 372, height: 330)

    func show(room: String, title: String, sub: String, body: String) {
        let it = Item(room: room, title: title, sub: sub, body: body)
        items.insert(it, at: 0)
        for old in items.dropFirst(3) { drop(old.id) }
        place()
        wait(it.id)
        if Prefs.notifySound { NSSound(named: "Pop")?.play() }
    }
    func clear(_ room: String) { items.filter { $0.room == room }.forEach { drop($0.id) } }
    func clearAll() { items.forEach { drop($0.id) } }

    fileprivate func open(_ it: Item) { clear(it.room); onOpen?(it.room) }
    #if DEBUG
    /// 시험용 — 맨 위 알림을 누른 것처럼
    func tapFirst() -> String { guard let it = items.first else { return "알림 없음" }; open(it); return it.room }
    #endif
    fileprivate func hold(_ on: Bool) { for it in items { if on { timers[it.id]?.invalidate() } else { wait(it.id, 3) } } }
    fileprivate func drop(_ id: UUID) {
        timers.removeValue(forKey: id)?.invalidate()
        items.removeAll { $0.id == id }
        if items.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if self.items.isEmpty { self.panel?.orderOut(nil) } } }
    }
    private func wait(_ id: UUID, _ s: Double = 6) {
        timers[id]?.invalidate()
        timers[id] = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.drop(id) }
    }

    private func place() {
        let p = panel ?? make()
        panel = p
        guard let f = NSScreen.main?.visibleFrame else { return }
        p.setFrame(NSRect(x: f.maxX - Self.size.width - 4, y: f.maxY - Self.size.height, width: Self.size.width, height: Self.size.height), display: true)
        p.orderFrontRegardless()
    }
    private func make() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.title = "알림"
        let v = NSHostingView(rootView: PopupList(box: self))
        p.contentView = v
        return p
    }
}

private struct PopupList: View {
    @ObservedObject var box: Popups
    var body: some View {
        VStack(spacing: 8) {
            ForEach(box.items) { it in
                PopupCard(it: it, box: box)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity.combined(with: .scale(scale: 0.97))))
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 10).padding(.horizontal, 12)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: box.items.map(\.id))
    }
}

private struct PopupCard: View {
    let it: Popups.Item
    let box: Popups
    @State private var over = false
    var body: some View {
        Button { box.open(it) } label: {
            HStack(alignment: .top, spacing: 11) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(it.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Tone.t1).lineLimit(1)
                        if !it.sub.isEmpty { Text(it.sub).font(.system(size: 12)).foregroundStyle(Tone.t3).lineLimit(1) }
                    }
                    Text(it.body).font(.system(size: 13)).foregroundStyle(Tone.t2).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white).shadow(color: .black.opacity(0.18), radius: 12, y: 4))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.black.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topLeading) {
            if over {
                Button { box.drop(it.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Tone.t2).frame(width: 20, height: 20)
                        .background(Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 3))
                }
                .buttonStyle(.plain).offset(x: -6, y: -6).accessibilityLabel("알림 닫기")
            }
        }
        .onHover { over = $0; box.hold($0) }
        .environment(\.colorScheme, .light)
    }
}
