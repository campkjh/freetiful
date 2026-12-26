import SwiftUI
import UIKit

/// 긴 목록용 시트 — 처음엔 화면 몇 할 높이로 뜨고, 끌거나 목록을 올리면 끝까지 펴진다(공용 FTDialog 는 내용 높이에 맞춘 창)
@MainActor
enum OtSheet {
    /// height = 화면 높이의 몇 할(1 = 처음부터 끝까지). close(뒤에 할 일) 로 닫는다 — 할 일은 창이 다 내려간 뒤 돈다
    static func present<V: View>(_ height: CGFloat = 0.6, onDismiss: (() -> Void)? = nil, @ViewBuilder _ content: (_ close: @escaping ((() -> Void)?) -> Void) -> V) {
        guard let top = FTNav.shared.top else { onDismiss?(); return }
        weak var shown: UIViewController?
        let host = Host(AnyView(content { then in shown?.dismiss(animated: true) { then?() } }), height)
        host.onDismiss = onDismiss
        shown = host
        top.present(host, animated: true)
    }

    private final class Host: UIHostingController<AnyView> {
        var onDismiss: (() -> Void)?
        init(_ content: AnyView, _ height: CGFloat) {
            super.init(rootView: AnyView(EmptyView()))
            overrideUserInterfaceStyle = .light
            modalPresentationStyle = .pageSheet
            #if targetEnvironment(macCatalyst)
            traitOverrides.activeAppearance = .active
            #endif
            rootView = AnyView(content.modifier(OtSheetWide(free: height < 1)).ftPlain().tint(.ftBlue).environment(\.ftNav, FTNavProxy()).environment(\.ftDismissSheet) { [weak self] in self?.dismiss(animated: true) })
            view.backgroundColor = .white
            guard let sheet = sheetPresentationController else { return }
            sheet.detents = height >= 1 ? [.large()] : [.custom(identifier: .init("part")) { $0.maximumDetentValue * height }, .large()]
            sheet.prefersGrabberVisible = height < 1
            if #unavailable(iOS 26.0) { sheet.preferredCornerRadius = 24 }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            if isBeingDismissed { onDismiss?(); onDismiss = nil }
        }
    }
}

/// 접은 듀오: 시트가 기둥의 시계 · 카메라 아래에서 시작하는 동안은 기둥 폭까지 쓴다(공용 FTSheet 와 같은 규칙). 끝까지 펴면 비켜 선다
private struct OtSheetWide: ViewModifier {
    @State var free: Bool
    func body(content: Content) -> some View {
        content
            .ignoresSafeArea(.container, edges: free ? .horizontal : [])
            .background {
                Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    let clear = FTLayout.shared.railClear, all = FTNav.shared.root?.view.bounds.height ?? 0
                    let next = clear > 0 && all - height >= clear
                    if height > 0, next != free { withAnimation(.ftOut(0.25)) { free = next } }
                }
                .ignoresSafeArea()
            }
    }
}

/// 긴 목록 시트의 머리 — 제목(왼쪽)과 오른쪽 단추
struct OtSheetHead<Right: View>: View {
    let title: String
    @ViewBuilder var right: () -> Right
    var body: some View {
        HStack(spacing: 8) {
            Text(title).ft(21, .bold, lh: 1.42, ls: -0.4).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            right()
        }
        .padding(.leading, 24).padding(.trailing, 16).padding(.top, 28).frame(minHeight: 74, alignment: .bottom).padding(.bottom, 8)
    }
}
extension OtSheetHead where Right == EmptyView { init(_ title: String) { self.init(title: title) { EmptyView() } } }
