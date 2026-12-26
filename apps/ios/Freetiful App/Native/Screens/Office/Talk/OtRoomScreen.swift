import SwiftUI
import UIKit

/// 사내 채팅방 — 웹 office-chat/chat/ChatRoom. 글 목록 · 입력은 UIKit(OtRoomController), 공지 띠 · 뼈대 · 시트는 SwiftUI
struct OtRoomScreen: View {
    @Environment(\.ftScreen) private var screen
    @Environment(\.ftNav) private var nav
    @State private var model: OtRoomModel
    @State private var noticeHeight: CGFloat = 0

    init(_ c: FTRoutes.Context) { _model = State(initialValue: OtRoomModel(c["id"])) }

    private var layout: FTLayout { .shared }
    private var paper: OtWallpaper { OtWallpaper(model.room?.prefs.wallpaper) }

    var body: some View {
        OtRoomHost(model: model, head: noticeHeight, nav: nav)
            .ignoresSafeArea()
            .overlay(alignment: .top) { notice }
            .overlay { state }
            .background(paper.color.ignoresSafeArea())
            #if targetEnvironment(macCatalyst)
            .ftBar(model.room?.title ?? "", items: items)
            #else
            .ftBar("", items: items, hidesBack: model.searching || model.picked != nil || counted)
            #endif
            .officeEvery(3, id: model.id) { await model.poll() }
            #if targetEnvironment(macCatalyst)
            // 맥은 창이 떠 있어도 다른 일을 하고 있을 수 있다 — 이 창이 앞에 있을 때만 읽은 것으로
            .onChange(of: screen?.isVisible == true && MacFocus.shared.isFront(nav.host), initial: true) { _, on in model.visible(on) }
            #else
            .onChange(of: screen?.isVisible, initial: true) { _, on in model.visible(on == true) }
            #endif
    }

    // MARK: 머리

    /// 다른 방에 안 읽은 글이 있으면 ← 옆에 그 수(보통 아이폰 — 두 칸이면 목록이 보이고, 접은 듀오는 기둥의 ← 를 쓴다)
    private var others: Int { layout.isWide || layout.hasRail ? 0 : OtStore.shared.otherUnread(model.id) }
    private var counted: Bool { others > 0 }
    private var items: [FTBarItem] {
        if model.searching { return [FTBarItem("close", layout.hasRail && !layout.isWide ? .symbol("xmark") : .text("닫기"), "검색 닫기") { model.closeSearch() }] }
        if model.picked != nil { return [FTBarItem("close", .icon("of-close"), "캡처 그만") { model.endCapture() }] }
        return [FTBarItem("search", .icon("of-search"), "대화 검색") { model.openSearch() }, FTBarItem("menu", .icon("of-menu"), "채팅방 서랍") { model.openDrawer() }]
    }

    @ViewBuilder
    private var notice: some View {
        if let n = model.room?.notice, !model.searching, model.picked == nil {
            OtNoticeBar(notice: n, hidden: Binding { model.noticeHidden } set: { model.noticeHidden = $0 }) { model.goNotice() } remove: { Task { await model.talk.notice(nil) } }
                .id(n.id)
                .padding(.top, 4)
                .onAppear { noticeHeight = 56 }
                .onDisappear { noticeHeight = 0 }
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // MARK: 글이 없을 때

    @ViewBuilder
    private var state: some View {
        let talk = model.talk
        switch talk.state {
        case .notReady: OfNotReady(what: "사내 채팅").frame(maxHeight: .infinity, alignment: .top)
        case .login: Text("다시 로그인해 주세요").ft(15, .regular, Color(uiColor: OtColor.ink3)).padding(.top, 80).frame(maxHeight: .infinity, alignment: .top)
        case .loading: if talk.messages.isEmpty { OtRoomBones().transition(.opacity) }
        case .ready: if talk.isEmpty { empty.transition(.opacity) }
        case .gone: EmptyView()
        }
    }
    private var empty: some View {
        let room = model.room
        return VStack(spacing: 0) {
            OfIcon("chat", 28, Color(uiColor: OtColor.ink3)).frame(width: 64, height: 64).background(Color(uiColor: OtColor.field), in: Circle())
            Text(model.isMemo ? "나에게 보낸 메시지가 여기에 모여요" : model.isDm ? "\(room?.title ?? "")님과 1:1 대화를 시작해 보세요" : "첫 메시지를 남겨 보세요").ft(16, .bold).padding(.top, 14)
            Text(model.isMemo ? "나만 보는 메모예요\n푸리링(AI)이 읽거나 정리하지 않아요" : model.isDm ? "두 사람만 볼 수 있어요" : "버그·추가개발·미팅 일정·계정 정보를 보내면\nAI 가 알아서 정리해요")
                .ft(13.5, .regular, Color(uiColor: OtColor.ink3), lh: 1.6).padding(.top, 6)
        }
        .multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 90)
        .ftRise(0)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }
}

private struct OtRoomHost: UIViewControllerRepresentable {
    let model: OtRoomModel
    let head: CGFloat
    let nav: FTNavProxy

    func makeUIViewController(context: Context) -> OtRoomController {
        let c = OtRoomController(model)
        model.stage = c
        model.start()
        return c
    }
    func updateUIViewController(_ c: OtRoomController, context: Context) {
        let item = nav.host?.navigationItem
        c.sync(item)
        c.head = head
        #if !targetEnvironment(macCatalyst)
        back(item)
        #endif
    }
    static func dismantleUIViewController(_ c: OtRoomController, coordinator: ()) { c.model.closed() }

    /// '‹ 12' — 다른 방의 안 읽은 수를 단 뒤로
    private func back(_ item: UINavigationItem?) {
        guard let item else { return }
        let l = FTLayout.shared, n = l.isWide || l.hasRail || model.searching || model.picked != nil ? 0 : OtStore.shared.otherUnread(model.id)
        guard n > 0 else { if item.leftBarButtonItem is OtBackItem { item.leftBarButtonItem = nil }; return }
        let text = n > 999 ? "999+" : "\(n)"
        if let now = item.leftBarButtonItem as? OtBackItem { now.show(text); return }
        let host = nav.host
        item.leftBarButtonItem = OtBackItem(text) { FTNav.shared.pop(from: host) }
    }
}

/// 화살표와 수가 한 유리 안에 든 뒤로 단추
private final class OtBackItem: UIBarButtonItem {
    private let button = UIButton(type: .system)
    convenience init(_ text: String, _ run: @escaping () -> Void) {
        self.init()
        var c = UIButton.Configuration.plain()
        c.image = UIImage(systemName: "chevron.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))?.withTintColor(OtColor.ink, renderingMode: .alwaysOriginal)
        c.imagePadding = 5
        c.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 9)
        button.configuration = c
        button.addAction(UIAction { _ in FTHaptic.tap(); run() }, for: .touchUpInside)
        customView = button
        show(text)
    }
    func show(_ text: String) {
        guard button.configuration?.title != text else { return }
        button.configuration?.attributedTitle = AttributedString(text, attributes: AttributeContainer([.font: UIFont.ft(17, .medium), .foregroundColor: OtColor.ink]))
        button.accessibilityLabel = "뒤로 · 다른 방 안 읽은 \(text)개"
        button.sizeToFit()
    }
}

/// 방을 처음 열 때의 뼈대
struct OtRoomBones: View {
    private let widths: [CGFloat] = [0.46, 0.30, 0.40, 0.58, 0.26, 0.36, 0.48]
    private let mine: Set<Int> = [2, 4, 6]
    var body: some View {
        GeometryReader { box in
            VStack(spacing: 14) {
                ForEach(widths.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 6) {
                        if mine.contains(i) { Spacer(minLength: 0) } else { FTSkeleton(36, 36, radius: 14) }
                        FTSkeleton(box.size.width * widths[i], 34, radius: 16).padding(.top, mine.contains(i) ? 0 : 20)
                        if !mine.contains(i) { Spacer(minLength: 0) }
                    }
                }
            }
            .padding(.horizontal, 12).padding(.top, 24)
        }
        .allowsHitTesting(false)
        .accessibilityLabel("대화를 불러오는 중")
    }
}

/// 방 위의 공지 띠 — 누르면 펼쳐지고, 접으면 확성기 단추만 남는다
struct OtNoticeBar: View {
    let notice: OtMessage
    @Binding var hidden: Bool
    let jump: () -> Void
    let remove: () -> Void
    @State private var open = false

    private var text: String { OtText.workspace(notice.body)?.text ?? (notice.body.ofNil ?? (notice.attachment.map { $0.kind == .file && !$0.isVideo ? "파일 · \($0.name)" : $0.label } ?? "")) }
    var body: some View {
        HStack {
            if hidden {
                Spacer(minLength: 0)
                Button { FTHaptic.tap(); withAnimation(.ftSpring) { hidden = false } } label: { OfIcon("loudspeaker", 18, .ftBlue).frame(width: 40, height: 40).contentShape(Circle()) }
                    .buttonStyle(FTPress(scale: 0.9)).ftGlass(Circle(), interactive: true).accessibilityLabel("공지 보기")
                    .transition(.scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity))
            } else { banner.transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity)) }
        }
        .padding(.horizontal, 12)
    }
    private var banner: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { FTHaptic.tap(); withAnimation(.ftSpring) { open.toggle() } } label: {
                HStack(alignment: open ? .top : .center, spacing: 10) {
                    OfIcon("loudspeaker", 18, .ftBlue).padding(.top, open ? 1 : 0)
                    if open {
                        OtCap(most: 180) { ScrollView { Text(text).ft(14, .regular, .ftInk, lh: 1.5).frame(maxWidth: .infinity, alignment: .leading) }.scrollBounceBehavior(.basedOnSize) }
                    } else { Text(text.replacingOccurrences(of: "\n", with: " ")).ft(14, .regular, .ftInk).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
                    OfIcon("arrowDown", 16, Color(uiColor: OtColor.ink3)).rotationEffect(.degrees(open ? 180 : 0)).padding(.top, open ? 2 : 0)
                }
                .padding(.horizontal, 14).padding(.vertical, 14).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("공지, \(text)").accessibilityHint(open ? "접기" : "펼치기")
            if open {
                HStack(spacing: 6) {
                    Text("\(notice.senderName) · \(OtFormat.monthDay(notice.at))").ft(12, .regular, Color(uiColor: OtColor.ink3)).lineLimit(1)
                    Spacer(minLength: 4)
                    pill("원문") { withAnimation(.ftSpring) { open = false }; jump() }
                    pill("접기") { withAnimation(.ftSpring) { open = false; hidden = true } }
                    pill("내리기", OtColor.red) { remove() }
                }
                .padding(.leading, 42).padding(.trailing, 12).padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .background(.white.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .ftGlass(RoundedRectangle(cornerRadius: 18, style: .continuous), tint: .white.opacity(0.75))
    }
    private func pill(_ title: String, _ ink: UIColor = OtColor.ink, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: { Text(title).ft(12.5, .semibold, Color(uiColor: ink)).padding(.horizontal, 12).frame(height: 30).background(Color.black.opacity(0.06), in: Capsule()).contentShape(Capsule()) }
            .buttonStyle(FTPress(scale: 0.94))
    }
}

/// 내용만큼만 크고, 많아도 most 까지(넘치면 안에서 스크롤)
private struct OtCap: Layout {
    let most: CGFloat
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.first?.sizeThatFits(ProposedViewSize(width: p.width, height: nil)) ?? .zero
        return CGSize(width: p.width ?? s.width, height: min(most, s.height))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews.first?.place(at: b.origin, proposal: ProposedViewSize(b.size)) }
}
