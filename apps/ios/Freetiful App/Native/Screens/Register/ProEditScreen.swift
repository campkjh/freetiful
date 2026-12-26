import SwiftUI

/// 사회자가 자기 프로필을 고치는 화면 — 웹 my/pro-edit. 모양은 원라인 직원앱 '사규세팅' 과 같다(부품 = ProEditKit).
/// 위 메뉴 카드를 누르면 그 묶음으로 미끄러지고, 카드가 머리 뒤로 숨으면 머리가 밑줄 메뉴로 바뀐다
struct ProEditScreen: View {
    /// 주소로 바로 찾아온 묶음
    private let target: ProEditPart?
    @State private var model = ProEditModel()
    @State private var guide = ProEditGuide()
    @State private var arrived = false
    @State private var size = CGSize(width: 393, height: 700)
    @State private var letGo = false
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen

    init(_ path: String) {
        target = path.range(of: "#pe-").flatMap { ProEditPart(rawValue: String(path[$0.upperBound...])) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ground.frame(height: PE.head + 4).id("pe-top")
                    if model.shown {
                        VStack(spacing: 0) {
                            ProEditMenu(wide: size.width >= 600) { slide(proxy, to: $0) }
                                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("pe")).maxY } action: { guide.menuEnd = $0 }
                                .padding(.bottom, 20).background { ground }
                            parts
                        }
                        .transition(.opacity)
                        .onAppear { arrive(proxy) }
                    } else if let error = model.error {
                        FTErrorView(message: error) { Task { await model.load() } }.padding(.top, 60)
                    } else { waiting }
                }
                .coordinateSpace(.named("pe"))
            }
            .scrollTargetBehavior(ProEditSnap(guide: guide))
            .scrollDismissesKeyboard(.interactively)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onScrollGeometryChange(for: Place.self) { Place(y: $0.contentOffset.y + $0.contentInsets.top, end: $0.visibleRect.maxY >= $0.contentSize.height - 2) } action: { _, now in guide.move(now.y, end: now.end) }
            .simultaneousGesture(TapGesture().onEnded { guide.close() })
            .onChange(of: screen?.scrollToTop) { top(proxy) }
            .overlay(alignment: .bottomTrailing) { up(proxy) }
            .overlay(alignment: .top) { ProEditHead(guide: guide, back: { if leave() { nav.pop() } }) { slide(proxy, to: $0) } }
        }
        // 위로 더 당기면 회색, 아래로 더 당기면 흰 면이 이어진다
        .background { VStack(spacing: 0) { PE.ground; Color.white }.ignoresSafeArea() }
        .environment(guide)
        .registerBar { FTButton("저장하기", loading: model.saving, enabled: model.dirty && model.upload.progress == nil, action: save) }
        .ftBar("프로필 수정", style: .hidden, onBack: leave)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in guide.typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in guide.typing = false }
        .task { await model.load() }
    }
    private struct Place: Equatable { let y: CGFloat, end: Bool }
    /// 메뉴 카드 뒤 바탕 — 듀오에서는 옆 기둥 밑까지
    private var ground: some View { PE.ground.ignoresSafeArea(edges: .horizontal) }

    /// 흰 면 한 장 — 제목 · 내용 · 아래 선이 이어진다
    private var parts: some View {
        let wide = size.width >= 600
        return VStack(spacing: 0) {
            ProEditBasics(model: model)
            ProEditVisibility(model: model)
            ProEditIntro(model: model)
            ProEditCareer(model: model)
            ProEditRegions(model: model, wide: wide)
            ProEditPhotos(model: model, wide: wide, retry: save)
            ProEditLanguages(model: model)
            ProEditVideos(model: model, tall: size.height * 0.7)
            ProEditPress(model: model)
            ProEditSection(.detail, "상세설명", info: "프로필 상세페이지에 보이는 자기소개예요.") { RegisterEditor(model: model.editor, edit: true) }
            Button { Task { await withdraw() } } label: { Text("회원 탈퇴").ft(15, .medium, .ftHint).padding(.horizontal, 16).frame(height: 48).contentShape(Rectangle()) }
                .buttonStyle(FTPress(scale: 0.96))
        }
        .frame(maxWidth: PE.width)
        .padding(.horizontal, PE.side).padding(.bottom, 40)
        .frame(maxWidth: .infinity)
        .background { Color.white.ignoresSafeArea(edges: .horizontal) }
        .registerTapAway()
    }

    /// 처음 받는 동안의 뼈대 — 메뉴 카드 여섯 칸 + 흰 면
    private var waiting: some View {
        let wide = size.width >= 600
        return VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: wide ? 12 : 10), count: wide ? 3 : 2), spacing: wide ? 12 : 10) {
                ForEach(0..<6, id: \.self) { _ in RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white).frame(height: 104) }
            }
            .padding(.horizontal, FT.gutter).frame(maxWidth: PE.width + FT.gutter * 2)
            .padding(.bottom, 20).frame(maxWidth: .infinity).background { ground }
            VStack(alignment: .leading, spacing: 32) {
                ForEach(0..<4, id: \.self) { _ in VStack(alignment: .leading, spacing: 16) { FTSkeleton(96, 20); FTSkeleton(nil, 44, radius: 12) } }
            }
            .frame(maxWidth: PE.width, minHeight: max(300, size.height - 420), alignment: .topLeading)
            .padding(.horizontal, PE.side).padding(.vertical, 28)
            .frame(maxWidth: .infinity)
            .background { Color.white.ignoresSafeArea(edges: .horizontal) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    /// [맨 위로] — 올릴 때만
    private func up(_ proxy: ScrollViewProxy) -> some View {
        Button { FTHaptic.tap(); top(proxy) } label: {
            FTIcon("icon-line-up", 22, .ftInk3).frame(width: 48, height: 48).ftGlass(Circle(), interactive: true).contentShape(Circle())
        }
        .buttonStyle(FTPress(scale: 0.93))
        .accessibilityLabel("맨 위로")
        .padding(.trailing, 16).padding(.bottom, 12)
        .opacity(guide.away ? 1 : 0).scaleEffect(guide.away ? 1 : 0.9).offset(y: guide.away ? 0 : 12)
        .allowsHitTesting(guide.away).accessibilityHidden(!guide.away)
        .animation(.peHead, value: guide.away)
    }

    // MARK: 묶음으로 가기

    private func top(_ proxy: ScrollViewProxy) { withAnimation(.ftOut(0.5)) { proxy.scrollTo("pe-top", anchor: .top) } }
    private func slide(_ proxy: ScrollViewProxy, to part: ProEditPart) {
        FTHaptic.select()
        ftHideKeyboard()
        guide.go(part, hold: 0.9)
        withAnimation(.ftOut(0.55)) { jump(proxy, part) }
    }
    /// 머리(56) 바로 밑에 묶음 첫머리가 오게
    private func jump(_ proxy: ScrollViewProxy, _ part: ProEditPart) { proxy.scrollTo(part.id, anchor: UnitPoint(x: 0.5, y: PE.head / max(300, size.height))) }
    /// 주소로 찾아온 묶음으로 — 그림 · 글이 들어와 높이가 바뀌므로 잠시 뒤 한 번 더
    private func arrive(_ proxy: ScrollViewProxy) {
        guard let target, !arrived else { return }
        arrived = true
        guide.go(target, hold: 1.6)
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            jump(proxy, target)
            try? await Task.sleep(for: .milliseconds(900))
            if guide.isGoing { withAnimation(.ftOut(0.4)) { jump(proxy, target) } }
        }
    }

    // MARK: 저장 · 나가기 · 탈퇴

    private func save() {
        guard !model.saving else { return }
        ftHideKeyboard()
        nav.toast("프로필 저장 중...")
        Task {
            switch await model.save() {
            case .saved(let id):
                FTHaptic.success()
                nav.toast("저장되었습니다")
                letGo = true
                try? await Task.sleep(for: .seconds(1))
                // 상세가 옛 값으로 열렸다 바뀌지 않게 새 값을 잠깐 기다린다(길어야 2초)
                for _ in 0..<20 where !model.detailReady { try? await Task.sleep(for: .milliseconds(100)) }
                if let id, screen?.isVisible == true { nav.replace("/pros/\(id)") }
            case .photos(let text), .failed(let text):
                guard !text.isEmpty else { return }
                FTHaptic.error()
                nav.toast(text, error: true)
            }
        }
    }
    /// 고친 채로 나가려 하면 한 번 묻는다
    private func leave() -> Bool {
        guard model.dirty || model.upload.progress != nil, !model.saving, !letGo else { return true }
        Task {
            guard await nav.confirm("저장하지 않고 나갈까요?", "바꾼 내용이 사라져요.", ok: "나가기", cancel: "계속 쓰기") else { return }
            letGo = true
            nav.pop()
        }
        return false
    }
    private func withdraw() async {
        FTHaptic.tap()
        guard await nav.confirm("정말 탈퇴하시겠어요?", "탈퇴 시 모든 데이터가 삭제되며\n복구할 수 없습니다.", ok: "탈퇴하기", cancel: "아니오") else { return }
        do {
            _ = try await FTAPI.post("/users/delete-account")
            letGo = true
            await FTSession.shared.signOut()
            nav.toast("회원 탈퇴가 완료되었습니다")
        } catch { if error.ftMessage != nil { nav.toast("탈퇴 처리에 실패했습니다", error: true) } }
    }
}
