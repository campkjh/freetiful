import SwiftUI

/// 프로필 수정의 묶음들 — 위 칩 줄의 차례이자 주소 끝 #pe-<이름>
enum ProEditPart: String, CaseIterable, Identifiable {
    case basic, visibility, intro, career, region, photo, lang, video, press, detail
    var id: String { "pe-" + rawValue }
    var label: String {
        switch self {
        case .basic: "기본 정보"
        case .visibility: "공개 설정"
        case .intro: "한줄 소개"
        case .career: "경력"
        case .region: "지역"
        case .photo: "사진"
        case .lang: "언어"
        case .video: "영상"
        case .press: "언론 기사"
        case .detail: "상세설명"
        }
    }
}

/// 사회자가 자기 프로필을 고치는 화면 — 웹 my/pro-edit.
/// 위 칩을 누르면 그 묶음으로 미끄러지고, 내려가면 지금 보는 묶음 칩이 켜진다
struct ProEditScreen: View {
    /// 주소로 바로 찾아온 묶음
    private let target: ProEditPart?
    @State private var model = ProEditModel()
    @State private var now = ProEditPart.basic
    /// 칩 줄 아래 선을 지나간 묶음들
    @State private var passed: Set<ProEditPart> = []
    @State private var atEnd = false
    /// 칩을 눌러 미끄러지는 동안은 누른 칩 그대로
    @State private var sliding: Date?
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
                    MyHead(title: "프로필 수정", sub: "고객에게 보이는 사회자 프로필이에요")
                        .frame(maxWidth: 640).frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, FTLayout.shared.hasRail ? 20 : 4)
                        .padding(.bottom, 12)
                        .id("pe-top")
                    if model.shown {
                        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                            Section { parts } header: { ProEditChips(now: now) { slide(proxy, to: $0) } }
                        }
                        .transition(.opacity)
                        .onAppear { arrive(proxy) }
                    } else if let error = model.error {
                        FTErrorView(message: error) { Task { await model.load() } }.padding(.top, 60)
                    } else { waiting }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - 4 } action: { _, on in atEnd = on; follow() }
            .onChange(of: screen?.scrollToTop) { withAnimation(.ftOut(0.5)) { proxy.scrollTo("pe-top", anchor: .top) } }
        }
        // 보통 아이폰 — 붙은 칩 줄 위(시계 · 머리줄 자리)로 지나가는 본문이 비치지 않게
        .overlay(alignment: .top) { if !FTLayout.shared.hasRail { Color.white.frame(height: 0).background(Color.white, ignoresSafeAreaEdges: .top) } }
        .background(Color.white.ignoresSafeArea())
        .registerBar { FTButton("저장하기", loading: model.saving, enabled: model.dirty && model.upload.progress == nil, action: save) }
        .ftBar("프로필 수정", style: FTLayout.shared.hasRail ? .hidden : .clear, onBack: leave)
        .task { await model.load() }
    }

    private var parts: some View {
        let wide = size.width >= 600
        return VStack(spacing: 44) {
            ProEditBasics(model: model).part(.basic, 0, mark)
            ProEditVisibility(model: model).part(.visibility, 1, mark)
            ProEditIntro(model: model).part(.intro, 2, mark)
            ProEditCareer(model: model).part(.career, 3, mark)
            ProEditRegions(model: model, wide: wide).part(.region, 4, mark)
            ProEditPhotos(model: model, wide: wide, retry: save).part(.photo, 5, mark)
            ProEditLanguages(model: model).part(.lang, 6, mark)
            ProEditVideos(model: model, tall: size.height * 0.7).part(.video, 7, mark)
            ProEditPress(model: model).part(.press, 8, mark)
            ProEditSection("상세설명", "프로필 상세페이지에 보이는 자기소개예요") { RegisterEditor(model: model.editor, edit: true) }.part(.detail, 9, mark)
            Button { Task { await withdraw() } } label: { Text("회원 탈퇴").ft(13, .medium, .ftRed.opacity(0.7)).padding(14).contentShape(Rectangle()) }
                .buttonStyle(FTPress(scale: 0.96))
                .padding(.vertical, -14)
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 32)
        .registerTapAway()
    }

    /// 처음 받는 동안의 뼈대
    private var waiting: some View {
        VStack(alignment: .leading, spacing: 28) {
            FTSkeleton(nil, 36, radius: 18)
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 10) { FTSkeleton(84, 16); FTSkeleton(nil, 52, radius: 14) }
            }
        }
        .frame(maxWidth: 640).frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.top, 8)
        .accessibilityLabel("불러오는 중")
    }

    // MARK: 칩과 묶음 맞추기

    private func mark(_ part: ProEditPart, _ on: Bool) {
        if on { passed.insert(part) } else { passed.remove(part) }
        follow()
    }
    private func follow() {
        if let sliding, Date() < sliding { return }
        let next = atEnd && !passed.isEmpty ? .detail : ProEditPart.allCases.last { passed.contains($0) } ?? .basic
        if next != now { now = next }
    }
    private func slide(_ proxy: ScrollViewProxy, to part: ProEditPart) {
        FTHaptic.select()
        ftHideKeyboard()
        sliding = Date().addingTimeInterval(0.9)
        now = part
        withAnimation(.ftOut(0.55)) { jump(proxy, part) }
    }
    /// 칩 줄(52) 아래 16 만큼 떨어진 자리에 묶음 제목이 오게
    private func jump(_ proxy: ScrollViewProxy, _ part: ProEditPart) { proxy.scrollTo(part.id, anchor: UnitPoint(x: 0.5, y: 68 / max(300, size.height))) }
    /// 주소로 찾아온 묶음으로 — 그림 · 글이 들어와 높이가 바뀌므로 잠시 뒤 한 번 더
    private func arrive(_ proxy: ScrollViewProxy) {
        guard let target, sliding == nil else { return }
        sliding = Date().addingTimeInterval(1.6)
        now = target
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            jump(proxy, target)
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.ftOut(0.4)) { jump(proxy, target) }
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

private extension View {
    /// 묶음의 시작 자리를 알려 주고, 오른쪽에서 차례로 들어오게 한다
    func part(_ part: ProEditPart, _ i: Int, _ mark: @escaping (ProEditPart, Bool) -> Void) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0).id(part.id)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY < 84 } action: { mark(part, $0) }
            self.mySlide(min(i, 4))
        }
    }
}

/// 위에 붙어 따라오는 칩 줄 — 켜진 칩이 줄 가운데로 온다
private struct ProEditChips: View {
    let now: ProEditPart
    let pick: (ProEditPart) -> Void
    @State private var at = ScrollPosition(idType: ProEditPart.self)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ProEditPart.allCases) { part in
                    let on = part == now
                    Button { pick(part) } label: {
                        Text(part.label).ft(14, .semibold, on ? .white : .ftInk3).padding(.horizontal, 14).frame(height: 36)
                            .background(on ? Color.ftInk : .ftFill, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(FTPress(scale: 0.95))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .id(part)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 24).padding(.vertical, 8)
            .animation(.easeOut(duration: 0.18), value: now)
        }
        .scrollPosition($at)
        .onChange(of: now) { _, next in withAnimation(.ftOut(0.4)) { at.scrollTo(id: next, anchor: .center) } }
        .onAppear { if now != .basic { at.scrollTo(id: now, anchor: .center) } }
        .registerFade()
        .frame(height: 52)
        .background(Color.white)
        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1) }
    }
}
