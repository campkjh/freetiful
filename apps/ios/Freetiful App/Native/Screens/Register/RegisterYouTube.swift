import SwiftUI

/// 유튜브 채널을 찾아 영상을 고르는 화면 — 신청 5단계와 프로필 수정이 같이 쓴다(웹과 같이 글 몇 개만 다르다)
struct RegisterYouTube: View {
    struct Pick {
        /// 프로필 수정에서 열었는가
        let edit: Bool
        /// 지금 들어 있는 영상들
        let urls: () -> [String]
        let add: (String) -> Void
    }
    private struct Channel: Identifiable { let id: String, title: String, thumb: String, desc: String }
    private struct Video: Identifiable { let id: String, title: String, thumb: String; var url: String { "https://www.youtube.com/watch?v=\(id)" } }

    /// 부른 화면 위로 밀어 넣는다(웹에서는 따로 주소가 없는 전체 화면이다)
    static func open(_ pick: Pick, from nav: FTNavProxy) {
        guard let host = nav.host as? FTScreenController, let stack = host.navigationController else { return }
        let screen = FTScreenController(path: host.path, route: host.route, content: AnyView(RegisterYouTube(pick: pick)))
        screen.prepare(in: host.view.bounds)
        stack.pushViewController(screen, animated: true)
    }

    let pick: Pick
    @State private var query = ""
    /// 마지막으로 찾은 말 — 비어 있으면 아직 찾지 않았다
    @State private var asked = ""
    @State private var channels: [Channel] = []
    @State private var channel: Channel?
    @State private var videos: [Video] = []
    @State private var loading = false
    @State private var work: Task<Void, Never>?
    @FocusState private var focus: Bool?
    @Environment(\.ftNav) private var nav

    var body: some View {
        let count = pick.urls().count
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if loading {
                    ProgressView().controlSize(.regular).tint(.ftBlue).frame(maxWidth: .infinity).padding(.vertical, 56).transition(.opacity)
                } else if channel != nil {
                    videoList
                } else if !channels.isEmpty {
                    channelList
                } else if asked.isEmpty {
                    start
                } else {
                    Text(pick.edit ? "검색 결과가 없어요" : "검색 결과가 없습니다").ft(15, .regular, .ftHint).frame(maxWidth: .infinity).padding(.vertical, 56).transition(.opacity)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .top, spacing: 0) { search }
        .background(Color.white.ignoresSafeArea())
        .registerBar(shown: count > 0) { FTButton("완료 (\(count)개 영상)") { nav.pop() } }
        .animation(.mySoft(0.3), value: count > 0)
        .ftBar("YouTube 영상 검색", style: FTLayout.shared.hasRail ? .hidden : .title)
        .onAppear { if asked.isEmpty { focus = true } }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 14) {
            if FTLayout.shared.hasRail { Text("YouTube 영상 검색").ft(24, .semibold, .ftInk, lh: 1.4, ls: -0.4).accessibilityAddTraits(.isHeader) }
            HStack(spacing: 8) {
                RegisterInput(placeholder: "채널명을 검색하세요", text: $query, key: true, focus: $focus, submit: .search, onSubmit: find)
                Button(action: find) {
                    Text("검색").ft(17, .semibold, .white).padding(.horizontal, 20).frame(height: 52).ftButtonGlass(Color.ftBlue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.97))
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.top, FTLayout.shared.hasRail ? 24 : 8).padding(.bottom, 16)
        .background(Color.white.ignoresSafeArea())
    }

    private var start: some View {
        VStack(spacing: 0) {
            if pick.edit {
                RegisterYouTubeMark(32, plate: Color(ft: 0xDCEBFF), play: .ftBlue).frame(width: 64, height: 64).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Text("채널명을 검색해주세요").ft(15, .regular, .ftHint).padding(.top, 16)
            } else {
                RegisterYouTubeMark(48, plate: .ftBlueSoft, play: .ftBlue)
                Text("채널명을 검색해주세요").ft(15, .semibold, .ftInk3).padding(.top, 16)
                Text("검색 후 영상을 선택할 수 있습니다").ft(13, .regular, .ftHint).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .transition(.opacity)
    }

    private func head(_ title: String) -> some View {
        Text(title).ft(pick.edit ? 15 : 13, .semibold, pick.edit ? .ftInk3 : .ftHint).accessibilityAddTraits(.isHeader)
    }
    private var channelList: some View {
        VStack(alignment: .leading, spacing: 12) {
            head("채널 선택")
            VStack(spacing: 10) {
                ForEach(Array(channels.enumerated()), id: \.element.id) { i, one in
                    Button { load(one) } label: {
                        HStack(spacing: 14) {
                            FTImage(one.thumb, side: 44).frame(width: 44, height: 44).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title).ft(16, .semibold, pick.edit ? .ftInk : .ftInk2).lineLimit(1)
                                if !one.desc.isEmpty { Text(one.desc).ft(13, .regular, .ftHint).lineLimit(1) }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ftMute)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .myCard()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.985))
                    .mySlide(i, from: 0, step: 0.04)
                }
            }
        }
    }
    private var videoList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                head("영상 선택")
                Spacer()
                Button { FTHaptic.tap(); work?.cancel(); withAnimation(.mySoft(0.25)) { channel = nil; videos = [] } } label: {
                    Text("채널 다시 선택").ft(pick.edit ? 14 : 13, .semibold, .ftBlue).padding(.vertical, 10).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.96))
                .padding(.vertical, -10)
            }
            if videos.isEmpty { Text(pick.edit ? "검색 결과가 없어요" : "검색 결과가 없습니다").ft(15, .regular, .ftHint).frame(maxWidth: .infinity).padding(.vertical, 56) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: FTLayout.shared.isRoomy && !pick.edit ? 2 : 1), spacing: 12) {
                ForEach(Array(videos.enumerated()), id: \.element.id) { i, one in card(one).mySlide(i, from: 0, step: 0.04) }
            }
        }
    }
    private func card(_ one: Video) -> some View {
        let on = pick.urls().contains(one.url)
        return Button { if !on { FTHaptic.success(); withAnimation(.mySoft(0.2)) { pick.add(one.url) } } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.ftFill.aspectRatio(16 / 9, contentMode: .fit).overlay { FTImage(one.thumb, side: 400) }.clipped()
                    .overlay { if on { Color.ftBlue.opacity(0.1) } }
                    .overlay(alignment: .topTrailing) {
                        if on {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white).frame(width: 28, height: 28)
                                .background(Color.ftBlue, in: Circle()).shadow(color: .ftBlue.opacity(0.4), radius: 4, y: 2)
                                .padding(10).transition(.scale(scale: 0.4).combined(with: .opacity).animation(.ftSpring))
                        }
                    }
                Text(one.title).ft(15, .semibold, on ? .ftBlue : pick.edit ? .ftInk : .ftInk2, lh: 1.45).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
            }
            .background(on ? Color(ft: 0xEDF4FF) : .white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: 1.5))
        }
        .buttonStyle(FTPress(scale: 0.985))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: 찾기(웹처럼 실패는 조용히 빈 결과)

    private func find() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        focus = nil
        run {
            channels = []; channel = nil; videos = []
        } get: {
            try await FTAPI.get("/api/youtube", ["action": "searchChannels", "q": q])
        } put: { j in
            asked = q
            channels = j.channels.rows.compactMap { c in c.id.text.map { Channel(id: $0, title: c.title.str, thumb: c.thumbnail.str, desc: c.description.str) } }
        }
    }
    private func load(_ one: Channel) {
        FTHaptic.tap()
        focus = nil
        run { channel = one; videos = [] } get: {
            try await FTAPI.get("/api/youtube", ["action": "channelVideos", "channelId": one.id])
        } put: { j in
            videos = j.videos.rows.compactMap { v in v.id.text.map { Video(id: $0, title: v.title.str, thumb: v.thumbnail.str) } }
        }
    }
    private func run(_ clear: () -> Void, get: @escaping () async throws -> J, put: @escaping (J) -> Void) {
        work?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { clear(); loading = true }
        work = Task {
            let j = try? await get()
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { put(j ?? J(nil)); loading = false }
        }
    }
}

/// 유튜브 그림(판 + 세모) — 웹 화면의 그림과 같은 좌표
struct RegisterYouTubeMark: View {
    let size: CGFloat
    var plate: Color = .ftBlue
    var play: Color = .white
    init(_ size: CGFloat, plate: Color = .ftBlue, play: Color = .white) { self.size = size; self.plate = plate; self.play = play }
    var body: some View {
        Canvas { ctx, box in
            let k = box.width / 24
            ctx.fill(Path(roundedRect: CGRect(x: 2 * k, y: 4 * k, width: 20 * k, height: 16 * k), cornerRadius: 4 * k), with: .color(plate))
            ctx.fill(Path { p in p.move(to: CGPoint(x: 10 * k, y: 8.5 * k)); p.addLine(to: CGPoint(x: 16 * k, y: 12 * k)); p.addLine(to: CGPoint(x: 10 * k, y: 15.5 * k)); p.closeSubpath() }, with: .color(play))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
