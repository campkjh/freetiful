import SwiftUI
import UIKit

/// 옆으로 미는 쪽 넘김 — 탭과 함께 쓴다(손가락을 따라 밀리고, 놓으면 반드시 한 쪽에 붙는다).
///   FTPager(ids: Tab.allCases, selection: $tab) { item in … }
/// 쪽은 처음 볼 때 만들고(옆 쪽은 멈춘 뒤 미리), 한 번 만든 쪽은 스크롤 자리까지 그대로 남는다.
/// 쪽 안은 안전영역이 0 이다 — 넘김에 .ignoresSafeArea 를 걸었으면 쪽 안에서 여백을 직접 준다.
/// 첫 쪽에서 오른쪽으로 밀면 넘김이 손가락을 잡지 않아 '뒤로 밀기'가 그대로 된다.
struct FTPager<ID: Hashable, Page: View>: UIViewControllerRepresentable {
    let ids: [ID]
    @Binding var selection: ID
    let page: (ID) -> Page

    init(ids: [ID], selection: Binding<ID>, @ViewBuilder page: @escaping (ID) -> Page) {
        self.ids = ids; _selection = selection; self.page = page
    }

    func makeUIViewController(context: Context) -> FTPagerController<ID> { FTPagerController() }
    func updateUIViewController(_ c: FTPagerController<ID>, context: Context) {
        let env = context.environment
        c.onSelect = { next in withAnimation(.ftSnappy) { selection = next } }
        c.update(ids: ids, selected: selection) { id in AnyView(page(id).environment(\.self, env)) }
    }
}

final class FTPagerController<ID: Hashable>: UIViewController, UIScrollViewDelegate {
    var onSelect: (ID) -> Void = { _ in }
    private let scroll = FTPagerScroll()
    private var ids: [ID] = []
    private var current: ID?
    private var hosts: [ID: UIHostingController<AnyView>] = [:]
    private var content: (ID) -> AnyView = { _ in AnyView(EmptyView()) }
    private var laid: CGSize = .zero
    private var moving = false
    private var preload: Task<Void, Never>?

    override func loadView() {
        scroll.isPagingEnabled = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.scrollsToTop = false
        scroll.bounces = false
        scroll.delaysContentTouches = true
        scroll.clipsToBounds = true
        scroll.delegate = self
        view = scroll
    }

    func update(ids next: [ID], selected: ID, content: @escaping (ID) -> AnyView) {
        self.content = content
        loadViewIfNeeded()
        if next != ids {
            for (id, host) in hosts where !next.contains(id) { drop(host); hosts[id] = nil }
            ids = next
            laid = .zero
            view.setNeedsLayout()
        }
        for (id, host) in hosts { host.rootView = content(id) }
        guard selected != current, let i = ids.firstIndex(of: selected) else { return }
        let from = current.flatMap(ids.firstIndex(of:))
        current = selected
        guard laid != .zero, let from, view.window != nil else { place(); return }
        go(from, i)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.size != laid, view.bounds.width > 0 else { return }
        laid = view.bounds.size   // 접고 펼 때도 보던 쪽에 그대로 붙어 있게
        place()
    }

    /// 모든 쪽 자리를 다시 잡고 지금 쪽으로
    private func place() {
        guard laid.width > 0, let current, let i = ids.firstIndex(of: current) else { return }
        moving = false
        scroll.contentSize = CGSize(width: laid.width * CGFloat(ids.count), height: laid.height)
        make(i)
        for (id, host) in hosts { if let n = ids.firstIndex(of: id) { host.view.frame = slot(n) } }
        scroll.contentOffset = CGPoint(x: laid.width * CGFloat(i), y: 0)
        settle()
    }
    private func slot(_ i: Int) -> CGRect { CGRect(x: laid.width * CGFloat(i), y: 0, width: laid.width, height: laid.height) }

    private func make(_ i: Int) {
        guard ids.indices.contains(i), hosts[ids[i]] == nil else { return }
        let id = ids[i]
        let host = UIHostingController(rootView: content(id))
        host.safeAreaRegions = .keyboard
        host.view.backgroundColor = .clear
        host.view.frame = slot(i)
        hosts[id] = host
        addChild(host)
        scroll.addSubview(host.view)
        host.didMove(toParent: self)
    }
    private func drop(_ host: UIViewController) {
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    /// 탭을 눌러 옮기기 — 두 칸 넘게 뛰어도 사이의 빈 쪽이 안 보이게 바로 옆에서 미끄러져 들어온다
    private func go(_ from: Int, _ to: Int) {
        make(to)
        scroll.layoutIfNeeded()
        let near = to > from ? to - 1 : to + 1
        let old = hosts[ids[from]]?.view
        if near != from {
            for (id, host) in hosts { host.view.isHidden = id != ids[from] && id != ids[to] }
            old?.frame = slot(near)
            scroll.contentOffset.x = laid.width * CGFloat(near)
        }
        moving = true
        UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0.4, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.scroll.contentOffset = CGPoint(x: self.laid.width * CGFloat(to), y: 0)
        } completion: { _ in
            guard self.moving, self.current == self.ids[safe: to] else { return }
            self.moving = false
            for (id, host) in self.hosts { host.view.isHidden = false; if let n = self.ids.firstIndex(of: id) { host.view.frame = self.slot(n) } }
            self.settle()
        }
    }

    // MARK: 손가락

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if moving {
            moving = false
            for (id, host) in hosts { host.view.isHidden = false; if let n = ids.firstIndex(of: id) { host.view.frame = slot(n) } }
        }
        let i = index
        make(i - 1); make(i + 1)
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !moving, laid.width > 0, scrollView.isDragging || scrollView.isDecelerating else { return }
        let i = index
        make(i)
        guard ids.indices.contains(i), ids[i] != current else { return }
        current = ids[i]
        FTHaptic.select()
        onSelect(ids[i])
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { snap(); settle() } }
    private var index: Int { laid.width > 0 ? max(0, min(ids.count - 1, Int((scroll.contentOffset.x / laid.width).rounded()))) : 0 }

    /// 어떤 까닭으로든 쪽 사이에 서 있으면 가까운 쪽에 붙인다
    private func snap() {
        let x = laid.width * CGFloat(index)
        if abs(scroll.contentOffset.x - x) > 0.5 { scroll.setContentOffset(CGPoint(x: x, y: 0), animated: true) }
    }
    private func settle() {
        snap()
        preload?.cancel()
        preload = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            let i = self.index
            if !self.scroll.isDragging, self.view.window != nil { self.make(i + 1); self.make(i - 1) }
            // 상태 막대를 누르면 보이는 쪽만 맨 위로
            for (id, host) in self.hosts { Self.toTop(host.view, id == self.current) }
        }
    }
    private static func toTop(_ v: UIView, _ on: Bool) {
        if let s = v as? UIScrollView { s.scrollsToTop = on && s.contentSize.height > s.bounds.height + 1 }
        for sub in v.subviews { toTop(sub, on) }
    }
}

/// 끝 쪽에서 더 갈 데가 없는 쪽으로 밀면 손가락을 잡지 않는다(뒤로 밀기 · 바깥 넘김이 이어받게)
private final class FTPagerScroll: UIScrollView {
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        if g === panGestureRecognizer {
            let v = panGestureRecognizer.velocity(in: self)
            if abs(v.x) <= abs(v.y) { return false }
            if v.x > 0, contentOffset.x <= 0.5 { return false }
            if v.x < 0, contentOffset.x >= contentSize.width - bounds.width - 0.5 { return false }
        }
        return super.gestureRecognizerShouldBegin(g)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
