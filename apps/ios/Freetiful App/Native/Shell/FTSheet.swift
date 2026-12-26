import SwiftUI
import UIKit

/// 시트 안쪽 한 장: 제목 21/700 · 설명 16 · 본문 · 아래 고정 버튼. 높이는 내용만큼(길면 본문만 스크롤).
///   .ftSheet(isPresented: $open) {
///       FTSheet("날짜를 골라 주세요") { DatePicker(…) } footer: { FTButton("확인") { open = false } }
///   }
struct FTSheet<Content: View, Footer: View>: View {
    var title: String?
    var desc: String?
    /// 본문 좌우 여백(목록처럼 끝까지 닿아야 하면 0)
    var inset: CGFloat = 24
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    init(_ title: String? = nil, desc: String? = nil, inset: CGFloat = 24, @ViewBuilder content: @escaping () -> Content, @ViewBuilder footer: @escaping () -> Footer) {
        self.title = title; self.desc = desc; self.inset = inset; self.content = content; self.footer = footer
    }

    @Environment(\.ftSheetHeight) private var report
    @Environment(\.ftSheetLarge) private var large
    @Environment(\.ftSheetGlass) private var glass
    @State private var bodyHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    /// 자판이 올라오면 창도 그만큼 떠오른다
    @State private var keyboard: CGFloat = 0
    /// 지금 쓰는 칸
    @State private var typing: UUID?

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                FTSheetScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        if title != nil || desc != nil {
                            VStack(alignment: .leading, spacing: 8) {
                                if let title { Text(title).ft(21, .bold, lh: 1.42, ls: -0.4) }
                                if let desc { Text(desc).ft(16, .regular, .ftSub, lh: 1.55) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                            .padding(.bottom, Content.self == EmptyView.self ? 0 : 20)
                        }
                        content().padding(.horizontal, inset)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 30)
                    .padding(.bottom, 20)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bodyHeight = $0; send() }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .environment(\.ftReveal) { field, on in
                    if on { typing = field; follow(reader) } else if typing == field { typing = nil }
                }
                // 자판이 올라오거나 다른 자판으로 바뀌면 보이는 높이가 달라진다 — 그때마다 쓰는 칸을 따라간다
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in follow(reader) }
            }
            footer()
                .padding(.horizontal, 24)
                .padding(.bottom, Footer.self == EmptyView.self ? 0 : 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0; send() }
        }
        .ignoresSafeArea(.container, edges: free ? .horizontal : [])
        .background(Color.white.opacity(glass ? 0 : 1).ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            guard FTLayout.shared.railClear > 0, let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            withAnimation(.ftOut(0.3)) { keyboard = max(0, frame.height - 34) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            if keyboard > 0 { withAnimation(.ftOut(0.3)) { keyboard = 0 } }
        }
    }
    private func follow(_ reader: ScrollViewProxy) {
        guard let typing else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(.ftOut(0.25)) { reader.scrollTo(typing) }
        }
    }
    private func send() { if bodyHeight > 0 { report?((bodyHeight + footerHeight).rounded(.up)) } }

    /// 듀오: 시트가 기둥의 시계 · 카메라 아래에서 시작하면 기둥 폭까지 다 쓴다(오른쪽이 비어 치우쳐 보이지 않게)
    private var free: Bool {
        let clear = FTLayout.shared.railClear
        guard !large, clear > 0, let height = FTNav.shared.root?.view.bounds.height else { return false }
        return height - 34 - keyboard - bodyHeight - footerHeight >= clear - 68
    }
}

#if targetEnvironment(macCatalyst)
/// 맥은 시트를 띄우기 전에 크기를 알아야 한다 — 잴 때는 스크롤 없이 펼쳐 제 키를 답하게 한다
private struct FTSheetScroll<V: View>: View {
    @ViewBuilder let content: () -> V
    @Environment(\.ftSheetMeasuring) private var measuring
    var body: some View { if measuring { content() } else { ScrollView { content() } } }
}
#else
private typealias FTSheetScroll = ScrollView
#endif

extension FTSheet where Footer == EmptyView {
    init(_ title: String? = nil, desc: String? = nil, inset: CGFloat = 24, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, desc: desc, inset: inset, content: content, footer: { EmptyView() })
    }
}
extension FTSheet where Content == EmptyView {
    /// 버튼만 있는 창 — 꼭 `footer:` 를 밝혀 쓴다. 밝히지 않은 `FTSheet("제목") { … }` 는 늘 본문이다
    /// (밝히지 않아도 되게 두었더니 긴 본문이 아래 고정 버튼 자리로 들어가 스크롤이 안 됐다)
    @_disfavoredOverload
    init(_ title: String, desc: String? = nil, @ViewBuilder footer: @escaping () -> Footer) {
        self.init(title, desc: desc, content: { EmptyView() }, footer: footer)
    }
}

extension EnvironmentValues {
    /// 시트 안쪽이 자기 높이를 알리는 길
    @Entry var ftSheetHeight: ((CGFloat) -> Void)?
    /// 늘 화면 끝까지 올라오는 시트인가(large: true)
    @Entry var ftSheetLarge = false
    /// 바탕을 시스템 유리에 맡기는 시트인가(FTDialog.present(glass: true))
    @Entry var ftSheetGlass = false
    @Entry var ftDismissSheet: () -> Void = {}
    @Entry var ftSheetMeasuring = false
}

/// 내용 높이만큼 올라오는 시스템 시트(끌어 내려 닫기 · 뒤 어둡게 모두 시스템 그대로)
private struct FTSheetSizer<Content: View>: View {
    let content: Content
    let large: Bool
    @State private var height: CGFloat = 320
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if targetEnvironment(macCatalyst)
        // 맥의 시트는 창에 붙는 작은 창이라 크기를 우리가 정한다
        sheet.ftPlain().modifier(FTMacSheet.Esc()).frame(width: FTMacSheet.size(height, large).width, height: FTMacSheet.size(height, large).height).presentationSizing(.fitted)
        #else
        sheet
        #endif
    }
    private var sheet: some View {
        content
            .environment(\.ftSheetHeight) { next in
                guard abs(next - height) > 0.5 else { return }
                height = next
            }
            .environment(\.ftDismissSheet) { dismiss() }
            .environment(\.ftSheetLarge, large)
            .presentationDetents(large ? [.large] : [.height(height)])
            .presentationDragIndicator(.visible)
            .presentationBackground(.white)
            .ftSheetCorner()
            .tint(.ftBlue)
            .environment(\.colorScheme, .light)
    }
}

extension View {
    func ftSheet<Content: View>(isPresented: Binding<Bool>, large: Bool = false, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { FTSheetSizer(content: content(), large: large) }
    }
    func ftSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, large: Bool = false, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: onDismiss) { FTSheetSizer(content: content($0), large: large) }
    }
    /// iOS 26 부터는 시스템이 기기 곡률에 맞춘다 — 그 전만 24
    @ViewBuilder fileprivate func ftSheetCorner() -> some View {
        if #available(iOS 26.0, *) { self } else { presentationCornerRadius(24) }
    }
}

#if targetEnvironment(macCatalyst)
@MainActor
enum FTMacSheet {
    /// Esc = 닫기(고치던 것이 있거나 보내는 중이라 못 닫게 해 둔 시트는 그대로)
    struct Esc: ViewModifier {
        func body(content: Content) -> some View {
            content.background { Button("닫기") { (MacWindows.key ?? MacWindows.mainScene)?.back() }.keyboardShortcut(.cancelAction).opacity(0).allowsHitTesting(false).accessibilityHidden(true) }
        }
    }
    static func size(_ height: CGFloat, _ large: Bool) -> CGSize {
        let room = max(420, ((MacWindows.key ?? MacWindows.mainScene)?.window?.bounds.height ?? 800) - 60)
        return large ? CGSize(width: 640, height: min(760, room)) : CGSize(width: 480, height: min(max(120, height), room))
    }
}
#endif

/// 코드에서 바로 띄우는 시트 · 확인 창
@MainActor
enum FTDialog {
    /// 확인 창 — 누른 값(취소 = false)
    static func ask(_ title: String, _ message: String? = nil, ok: String = "확인", cancel: String? = "취소") async -> Bool {
        await choose(title, message, [cancel, ok].compactMap { $0 }) == ok
    }

    /// 시스템 알림 창(iOS 26 부터 시스템 리퀴드 글래스) — 누른 단추의 글. 마지막 단추가 주 단추(파랑)다.
    /// 누르지 않고 닫히면(로그아웃 · 알림으로 화면이 통째로 바뀜) nil
    static func choose(_ title: String?, _ message: String? = nil, _ buttons: [String]) async -> String? {
        await withCheckedContinuation { done in
            let answer = Answer(done)
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for (i, name) in buttons.enumerated() {
                let main = i == buttons.count - 1
                let action = UIAlertAction(title: name, style: main ? .default : .cancel) { _ in FTHaptic.tap(); answer.give(name) }
                alert.addAction(action)
                if main { alert.preferredAction = action }
            }
            show(alert)
        }
    }
    /// 시스템 알림 창 띄우기 — 다른 창이 뜨거나 내려가는 중이면 끝난 뒤에
    static func show(_ alert: UIAlertController, tries: Int = 0) {
        alert.overrideUserInterfaceStyle = .light
        alert.view.tintColor = .ftBlue
        guard let top = FTNav.shared.top, tries < 40 else { return }
        if top.isBeingPresented || top.presentedViewController != nil || top.viewIfLoaded?.window == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { show(alert, tries: tries + 1) }
            return
        }
        top.present(alert, animated: true)
    }
    /// 답은 꼭 한 번 — 단추를 누르지 않고 창이 사라지면(단추들이 놓아 줄 때) nil 로 답한다. 기다리던 쪽이 영영 멈추지 않게
    private final class Answer: @unchecked Sendable {
        private var done: CheckedContinuation<String?, Never>?
        init(_ done: CheckedContinuation<String?, Never>) { self.done = done }
        func give(_ name: String?) { done?.resume(returning: name); done = nil }
        deinit { done?.resume(returning: nil) }
    }

    /// SwiftUI 내용을 시트로 — close(뒤에 할 일) 로 닫는다.
    /// 부르는 차례: onDismiss 가 먼저, close 뒤에 할 일이 나중 — 누른 값을 돌려줄 때는 닫기 전에 적어 두고 onDismiss 에서 돌려줄 것
    /// glass = 알림 성격의 시트(거래 정지 · 경고) — 흰 바탕을 걷어 iOS 26 의 시스템 유리 시트로
    static func present<Content: View>(large: Bool = false, glass: Bool = false, onDismiss: (() -> Void)? = nil, @ViewBuilder _ content: (_ close: @escaping ((() -> Void)?) -> Void) -> Content) {
        guard let top = FTNav.shared.top else { onDismiss?(); return }
        weak var shown: UIViewController?
        let close: ((() -> Void)?) -> Void = { then in shown?.dismiss(animated: true) { then?() } }
        let host = SheetHost(content: AnyView(content(close)), large: large, glass: glass && LiquidGlassEffectFactory.supportsNativeLiquidGlass)
        host.onDismiss = onDismiss
        shown = host
        top.present(host, animated: true)
    }

    private final class SheetHost: UIHostingController<AnyView>, UISheetPresentationControllerDelegate {
        var onDismiss: (() -> Void)?
        private var height: CGFloat = 260
        private var wide = false

        init(content: AnyView, large: Bool, glass: Bool) {
            super.init(rootView: AnyView(EmptyView()))
            overrideUserInterfaceStyle = .light
            modalPresentationStyle = .pageSheet
            rootView = AnyView(content
                .tint(.ftBlue)
                .environment(\.ftNav, FTNavProxy())
                .environment(\.ftDismissSheet) { [weak self] in self?.dismiss(animated: true) }
                .environment(\.ftSheetLarge, large)
                .environment(\.ftSheetGlass, glass)
                .environment(\.ftSheetHeight) { [weak self] next in self?.resize(next) })
            view.backgroundColor = glass ? .clear : .white
            #if targetEnvironment(macCatalyst)
            let real = rootView.ftPlain().modifier(FTMacSheet.Esc())
            rootView = AnyView(content.ftPlain().environment(\.ftSheetLarge, large).environment(\.ftSheetMeasuring, true))
            view.backgroundColor = .white
            modalPresentationStyle = .formSheet
            traitOverrides.activeAppearance = .active
            if !large { height = max(120, sizeThatFits(in: CGSize(width: 480, height: 10000)).height) }
            wide = large
            rootView = AnyView(real)
            preferredContentSize = FTMacSheet.size(height, large)
            #endif
            guard let sheet = sheetPresentationController else { return }
            sheet.delegate = self
            sheet.prefersGrabberVisible = true
            if #unavailable(iOS 26.0) { sheet.preferredCornerRadius = 24 }
            sheet.detents = large ? [.large()] : [.custom(identifier: .init("fit")) { [weak self] context in
                min(self?.height ?? 260, context.maximumDetentValue)
            }]
            if !large {
                // 첫 그림 전에 높이를 재 둔다(떠오르며 커지는 출렁임 없이)
                let width = min(FTNav.shared.root?.view.bounds.width ?? 393, 640)
                height = max(120, sizeThatFits(in: CGSize(width: width, height: 10000)).height)
            }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        private func resize(_ next: CGFloat) {
            guard abs(next - height) > 0.5 else { return }
            height = next
            #if targetEnvironment(macCatalyst)
            preferredContentSize = FTMacSheet.size(next, wide)
            #endif
            sheetPresentationController?.animateChanges { sheetPresentationController?.invalidateDetents() }
        }
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            if isBeingDismissed { onDismiss?(); onDismiss = nil }
        }
    }
}
