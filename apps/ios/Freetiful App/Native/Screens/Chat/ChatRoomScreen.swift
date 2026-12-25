import SwiftUI
import UIKit

/// 대화방 — 웹 (main)/chat/[id]. 글 목록 · 입력 막대는 UIKit(ChatRoomController), 머리판 · 카드 · 시트는 SwiftUI
struct ChatRoomScreen: View {
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var model: ChatRoomModel
    @State private var headHeight: CGFloat = 0
    @State private var compact = false

    init(_ c: FTRoutes.Context) { _model = State(initialValue: ChatRoomModel(c)) }

    var body: some View {
        let thread = model.thread
        ChatRoomHost(model: model, head: headHeight, compact: $compact)
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                ChatRoomHead(model: model, compact: compact)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            }
            .overlay { state(thread) }
            .background(Color.white.ignoresSafeArea())
            .ftBar("", items: [model.searching ? closeSearch : .more(model.menu)], hidesBack: model.searching, onBack: leaveSearch)
            .onAppear { model.nav = nav; model.open() }
            .onChange(of: screen?.isVisible, initial: true) { _, on in model.visible(on == true) }
    }

    /// 검색 줄은 머리를 다 덮는다(← 없이 닫기만). 접은 듀오의 기둥에는 글자가 못 들어가 X 로 세운다
    private var closeSearch: FTBarItem {
        FTBarItem("close", FTLayout.shared.hasRail && !FTLayout.shared.isWide ? .symbol("xmark") : .text("닫기"), "검색 닫기") { model.endSearch() }
    }

    /// 검색 중의 뒤로(기둥의 ← · 밀어서 나가기)는 검색부터 닫는다
    private var leaveSearch: (() -> Bool)? { model.searching ? { model.endSearch(); return false } : nil }

    /// 아직 글이 없을 때 — 뼈대 · 실패 · 첫 인사
    @ViewBuilder
    private func state(_ thread: ChatThread) -> some View {
        let _ = thread.revision
        if thread.messages.isEmpty {
            Group {
                if thread.loading { ChatRoomSkeleton().transition(.opacity) } else if let code = thread.errorCode {
                    VStack(spacing: 14) {
                        Text("메시지를 불러오지 못했어요 (\(code))").ft(14, .regular, Color(ft: 0x9CA3AF)).multilineTextAlignment(.center)
                        FTPill(title: "다시 시도", fg: .white, bg: .ftBlue, height: 44) { thread.retryLoad() }
                    }
                } else {
                    VStack(spacing: 0) {
                        ChatAvatar(src: thread.partner.image, size: 64).padding(.bottom, 12)
                        Text(thread.partner.name).ft(15, .bold)
                        Text("대화를 시작해보세요").ft(13, .regular, Color(ft: 0x9CA3AF)).padding(.top, 4)
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, headHeight)
        }
    }
}

struct ChatRoomSkeleton: View {
    private let rows: [(mine: Bool, width: CGFloat, height: CGFloat)] = [(false, 0.6, 56), (true, 0.45, 40), (false, 0.7, 80), (true, 0.55, 40), (false, 0.5, 48)]
    var body: some View {
        GeometryReader { box in
            VStack(spacing: 20) {
                ForEach(rows.indices, id: \.self) { i in
                    let r = rows[i]
                    HStack(alignment: .top, spacing: 8) {
                        if r.mine { Spacer(minLength: 0) } else { FTSkeleton(40, 40, radius: 20) }
                        FTSkeleton(max(60, min(box.size.width, 680) * r.width - 40), r.height, radius: 20)
                        if !r.mine { Spacer(minLength: 0) }
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityLabel("대화를 불러오는 중")
    }
}

struct ChatRoomHost: UIViewControllerRepresentable {
    let model: ChatRoomModel
    let head: CGFloat
    @Binding var compact: Bool

    func makeUIViewController(context: Context) -> ChatRoomController {
        let c = ChatRoomController(model)
        c.onCompact = { on in if compact != on { compact = on } }
        model.stage = c
        return c
    }
    func updateUIViewController(_ c: ChatRoomController, context: Context) {
        c.head = head
        c.sync()
    }
    static func dismantleUIViewController(_ c: ChatRoomController, coordinator: ()) { c.model.closed() }
}
