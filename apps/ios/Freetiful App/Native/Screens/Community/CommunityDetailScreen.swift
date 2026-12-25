import SwiftUI

/// 글 상세 주소(/community/:id) — 목록에서 온 글은 아는 만큼 바로 그리고, 나머지를 받아 채운다
struct CommunityDetailScreen: View {
    let id: String
    let seed: CommunityPost?
    @Environment(\.ftNav) private var nav
    @State private var post: CommunityPost?
    @State private var error: String?
    @State private var missing = false

    init(id: String, seed: CommunityPost? = nil) {
        self.id = id; self.seed = seed
        _post = State(initialValue: seed ?? CommunityStore.shared.post(id))
    }

    var body: some View {
        Group {
            if let post {
                CommunityDetail(post: post, onGone: { nav.pop() })
                    .ftBar(post.groupName, items: [.share { CommunityStore.shared.share(post) }, .more(CommunityPostMenu.items(post) { nav.pop() })])
            } else {
                Group {
                    if missing { FTEmpty("게시글을 찾을 수 없어요.", image: "icon-toss-sleeping").frame(maxHeight: .infinity) }
                    else if let error { FTErrorView(message: error) { Task { await load() } } }
                    else { skeleton }
                }
                .ftBar("")
            }
        }
        .background(Color.white.ignoresSafeArea())
        .task { if post == nil { await load() } }
    }

    private func load() async {
        error = nil
        do {
            let j = try await FTAPI.get("/community/posts/\(id)", fresh: true)
            guard j.post.isObject else { missing = true; return }
            withAnimation(.easeOut(duration: 0.2)) { post = CommunityStore.shared.take(j.post, detail: true) }
        } catch {
            if (error as? FTAPI.Failure)?.status == 404 { missing = true } else { self.error = error.ftMessage }
        }
    }
    private var skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    FTSkeleton(42, 42, radius: 21)
                    VStack(alignment: .leading, spacing: 8) { FTSkeleton(120, 16); FTSkeleton(90, 13) }
                }
                FTSkeleton(nil, 16).padding(.top, 10)
                FTSkeleton(nil, 16)
                FTSkeleton(200, 16)
                FTSkeleton(nil, 220, radius: 16).padding(.top, 8)
            }
            .padding(FT.gutter)
        }
        .scrollDisabled(true)
        .accessibilityLabel("게시글을 불러오는 중")
    }
}

/// 글의 ⋯ 메뉴 — 내 글 · 관리자는 고치기 · 지우기, 남의 글은 신고 · 차단
@MainActor
enum CommunityPostMenu {
    static func items(_ post: CommunityPost, onGone: @escaping () -> Void) -> [FTMenuItem] {
        let admin = FTSession.shared.user?.isAdmin == true
        var list: [FTMenuItem] = []
        if post.isMine || admin {
            list.append(FTMenuItem(post.isMine ? "수정하기" : "수정하기 (관리자 권한)", icon: "icon-toss-pencil") { CommunityEditSheet.show(post) })
            list.append(FTMenuItem(post.isMine ? "삭제하기" : "삭제하기 (관리자 권한)", icon: "icon-toss-bin", danger: true) { Task { await remove(post, onGone) } })
        }
        if !post.isMine, !post.userId.isEmpty {
            list += FTReport.items(.post(post.id), userId: post.userId, name: post.nickname) {
                CommunityStore.shared.drop { $0.userId == post.userId }
                onGone()
            }
        }
        return list
    }
    private static func remove(_ post: CommunityPost, _ onGone: @escaping () -> Void) async {
        if post.rewardLocked { FTHaptic.warn(); FTToast.show("이벤트 리워드를 받은 글은 삭제할 수 없어요", error: true); return }
        guard await FTDialog.ask("게시글을 삭제할까요?", "삭제하면 되돌릴 수 없어요.", ok: "삭제") else { return }
        do {
            try await FTAPI.delete("/community/posts/\(post.id)")
            FTHaptic.success()
            CommunityStore.shared.drop { $0.id == post.id }
            onGone()
            FTToast.show("게시글을 삭제했어요")
        } catch { if let text = error.ftMessage { FTHaptic.error(); FTToast.show(text, error: true) } }
    }
}

/// 글 + 댓글 + 입력 막대. 화면(주소)과 펼친 듀오의 오른쪽 칸이 같은 것을 쓴다
struct CommunityDetail: View {
    let post: CommunityPost
    /// 지우거나 차단해서 더 볼 것이 없을 때
    let onGone: () -> Void
    @State private var thread: CommunityThread
    @FocusState private var typing: Bool
    private var big: Bool { FTLayout.shared.isRoomy }
    private var side: CGFloat { big ? 20 : FT.gutter }

    init(post: CommunityPost, onGone: @escaping () -> Void) {
        self.post = post; self.onGone = onGone
        _thread = State(initialValue: .of(post))
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // 글은 늘 통째로 — 사진이 뒤늦게 커지는 글까지 게으르게 두면 높이 계산이 어긋나 아래가 빈다
                VStack(alignment: .leading, spacing: 0) {
                    article.padding(.horizontal, side).padding(.top, 10).padding(.bottom, 18)
                    Color.ftFill.frame(height: 10)
                    commentsHead.padding(.horizontal, side).padding(.top, 20).padding(.bottom, 4).id("comments")
                    // 댓글이 많을 때만 게으르게 — 적으면 통째로 두어 새 댓글 자리로 정확히 내려간다
                    Group {
                        if thread.count > 60 { LazyVStack(alignment: .leading, spacing: 0) { comments } } else { VStack(alignment: .leading, spacing: 0) { comments } }
                    }
                    .padding(.horizontal, side)
                }
                .ftReadable(720)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await thread.loadDetail() }
            .safeAreaInset(edge: .bottom, spacing: 0) { CommunityDetailInput(thread: thread, typing: $typing).ftReadable(720) }
            .onChange(of: thread.focus) { _, id in
                guard let id else { return }
                thread.focus = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { withAnimation(.ftOut(0.4)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.6)) } }
            }
            .environment(\.communityGoComments) { withAnimation(.ftSlide(0.4)) { proxy.scrollTo("comments", anchor: .top) }; if thread.count == 0 { typing = true } }
        }
        .onChange(of: thread.target) { _, next in if next != nil { typing = true } }
        .onChange(of: thread.editing) { _, next in if next != nil { typing = true } }
        .task(id: CommunityStore.shared.generation) {
            async let a: Void = thread.loadDetail()
            async let b: Void = CommunityMe.shared.load()
            _ = await (a, b)
        }
        .onChange(of: thread.missing) { _, gone in if gone { CommunityStore.shared.drop { $0.id == post.id }; FTToast.show("게시글을 찾을 수 없어요.", error: true); onGone() } }
    }

    // MARK: 글

    private var article: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                CommunityAuthorFace(post: post)
                CommunityAuthor(post: post, bio: true)
            }
            let text = post.v.body
            if !text.isEmpty {
                FTLinkText(text, big ? 17 : 16.5, .regular, .ftInk, lh: 1.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous).inset(by: -10))
                    .contextMenu { CommunityMenu(items: [CommunityMenu.copy(text)]) }
                    .padding(.top, 20)
            }
            if !post.images.isEmpty { photos.padding(.top, 16) }
            if post.quiz != nil { CommunityQuizView(post: post, big: true).padding(.top, 16) }
            if post.poll != nil { CommunityPollView(post: post).padding(.top, 16) }
            CommunityChips(post: post).padding(.top, 18)
            Text("조회 \(post.views.comma)").ft(14, .regular, .ftHint).contentTransition(.numericText(value: Double(post.views))).padding(.top, 14)
            CommunityLikers(post: post).padding(.top, 14)
            CommunityDetailActions(post: post)
                .padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Color.ftFill.frame(height: 1) }
                .padding(.top, 14)
        }
    }

    private var photos: some View {
        VStack(spacing: 8) {
            ForEach(Array(post.images.enumerated()), id: \.offset) { i, src in
                Button {
                    ftHideKeyboard()
                    FTPhotoViewer.show(post.images, at: i) { "community-photo-\(post.id)-\($0)" }
                } label: {
                    CommunityPhoto(src: src, maxHeight: 760, hidden: post.hidden && i == 0) { withAnimation(.easeOut(duration: 0.35)) { post.revealed = true } }
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .ftZoomSource("community-photo-\(post.id)-\(i)", radius: 16)
                }
                .buttonStyle(FTPress(scale: 0.99))
                .disabled(post.hidden)
                .overlay {
                    // 가린 글은 덮개만 눌린다(사진 크게 보기로 새지 않게)
                    if post.hidden { CommunityBlindCover { withAnimation(.easeOut(duration: 0.35)) { post.revealed = true } }.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).transition(.opacity) }
                }
                .accessibilityLabel("사진 \(i + 1)")
            }
        }
    }

    // MARK: 댓글

    private var commentsHead: some View {
        HStack {
            (Text("댓글").foregroundStyle(Color.ftInk) + Text(" \(thread.count.comma)").font(.ft(18, .semibold)).foregroundStyle(Color.ftHint))
                .ft(18, .bold, nil, ls: -0.3)
                .contentTransition(.numericText(value: Double(thread.count)))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if thread.count >= 2 {
                HStack(spacing: 6) {
                    ForEach([CommunityThread.Sort.popular, .newest], id: \.self) { s in
                        if s == .newest { Text("·").ft(13, .regular, .ftDash) }
                        let on = thread.sort == s
                        Button { Task { await thread.change(sort: s, detail: true) } } label: {
                            Text(s.title).ft(14.5, on ? .bold : .semibold, on ? .ftInk : .ftHint).padding(.vertical, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
        .frame(minHeight: 36)
    }

    @ViewBuilder private var comments: some View {
        if let list = thread.comments {
            if list.isEmpty {
                VStack(spacing: 12) {
                    Image("icon-toss-sleeping").resizable().scaledToFit().frame(width: 48, height: 48)
                    Text("아직 댓글이 없어요\n첫 댓글을 남겨보세요").ft(15, .regular, .ftHint, lh: 1.55).multilineTextAlignment(.center)
                }
                .padding(.top, 36).padding(.bottom, 52).frame(maxWidth: .infinity)
            } else {
                let names = thread.names
                ForEach(Array(list.enumerated()), id: \.element.id) { i, root in
                    VStack(alignment: .leading, spacing: 0) {
                        CommunityCommentRow(thread: thread, comment: root, names: names).id(root.id)
                        if !root.replies.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(thread.shown(root)) { r in
                                    CommunityCommentRow(thread: thread, comment: r, names: names, reply: true).id(r.id).padding(.top, 12)
                                        .transition(.opacity.combined(with: .offset(y: -6)))
                                }
                                if root.replies.count >= 3 {
                                    Button { thread.toggle(root) } label: {
                                        HStack(spacing: 10) {
                                            Color.ftDash.frame(width: 24, height: 1)
                                            Text(thread.isOpen(root) ? "답글 숨기기" : "답글 \(root.replies.count - 2)개 더 보기").ft(13.5, .semibold, .ftSub)
                                        }
                                        .padding(.leading, 38).frame(minHeight: 40).contentShape(Rectangle())
                                    }
                                    .buttonStyle(FTPress())
                                }
                            }
                            .padding(.leading, big ? 46 : 42)
                            .padding(.top, 4)
                        }
                    }
                    .padding(.vertical, 16)
                    .overlay(alignment: .top) { if i > 0 { Color.ftFill.frame(height: 1) } }
                }
                .opacity(thread.reloading ? 0.45 : 1)
            }
        } else if let error = thread.error {
            FTErrorView(message: error) { Task { await thread.loadDetail() } }.frame(minHeight: 240)
        } else {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(alignment: .top, spacing: 10) {
                        FTSkeleton(36, 36, radius: 18)
                        VStack(alignment: .leading, spacing: 8) { FTSkeleton(90, 14); FTSkeleton(nil, 15); FTSkeleton(120, 13) }
                    }
                }
            }
            .padding(.vertical, 16)
        }
    }
}

extension EnvironmentValues {
    /// 상세의 말풍선 단추 — 댓글 자리로 내려간다
    @Entry var communityGoComments: () -> Void = {}
}
private struct CommunityDetailActions: View {
    let post: CommunityPost
    @Environment(\.communityGoComments) private var go
    var body: some View { CommunityActions(post: post, onComments: go) }
}

// MARK: - 댓글 한 줄(상세)

struct CommunityCommentRow: View {
    let thread: CommunityThread
    let comment: CommunityComment
    let names: [String]
    var reply = false

    var body: some View {
        let c = comment
        HStack(alignment: .top, spacing: 10) {
            CommunityAvatar(src: c.avatar, name: c.nickname, size: reply ? 28 : 36)
            VStack(alignment: .leading, spacing: 0) {
                if c.isPinned {
                    HStack(spacing: 4) { Image("icon-pin-star").resizable().scaledToFit().frame(width: 14, height: 14); Text("고정된 댓글").ft(12.5, .bold, .ftBlue) }.padding(.bottom, 4)
                }
                FTFlow(gap: 5, lineGap: 4) {
                    Text(c.nickname).ft(15, .bold, .ftInk2).lineLimit(1)
                    if c.isPostAuthor, !c.isDead {
                        Text("작성자").ft(12, .bold, .ftSub).padding(.horizontal, 6).frame(height: 20).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    if let role = c.role { Text(role).ft(13, .semibold, .ftBlue).frame(height: 20) }
                    if let badge = c.badges.first { CommunityBadgeView(badge: badge, small: true) }
                }
                Text(c.isDead ? AttributedString(c.content) : CommunityMention.text(c.content, names: names, size: 16, tint: .ftBlue))
                    .ft(16, .regular, c.isDead ? .ftMute : .ftInk, lh: 1.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                meta.padding(.top, 4)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(thread.flash == c.id ? Color.ftBlueSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, -8).padding(.vertical, -4)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu { CommunityMenu(items: thread.menu(c, detail: true)) }
    }

    @ViewBuilder private var meta: some View {
        let c = comment
        HStack(alignment: .center, spacing: 0) {
            FTFlow(gap: 12, lineGap: 0) {
                Text(CommunityText.time(c.createdAt) + (c.isEdited && !c.isDead ? " (수정됨)" : "")).ft(13.5, .regular, .ftHint).frame(height: 28)
                if !c.isDead {
                    Button { thread.like(c) } label: {
                        HStack(spacing: 3) {
                            CommunityHeart(on: c.liked, size: 16, off: .ftHint)
                            Text(c.likes > 0 ? CommunityText.count(c.likes) : "좋아요").ft(13.5, .semibold, c.liked ? .ftRed : .ftHint).contentTransition(.numericText(value: Double(c.likes)))
                        }
                        .frame(height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.92))
                    .accessibilityLabel("댓글 좋아요 \(c.likes)개")
                    .accessibilityAddTraits(c.liked ? .isSelected : [])
                    act("답글 달기") { thread.reply(to: c, mention: false) }
                    if thread.canPin(c) { act(c.isPinned ? "고정 해제" : "고정") { thread.pin(c) } }
                    if thread.isMine(c) || thread.isAdmin {
                        act("수정") { thread.edit(c) }
                        act("삭제") { Task { await thread.remove(c, detail: true) } }
                    }
                }
            }
            Spacer(minLength: 0)
            if !c.isDead, !thread.isMine(c) {
                Menu {
                    let items = FTReport.items(.comment(c.id), userId: c.userId, name: c.nickname) { thread.blocked(c.userId, detail: true) }
                    CommunityMenu(items: c.userId.isEmpty ? Array(items.prefix(1)) : items)
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.ftMute).frame(width: 32, height: 28).contentShape(Rectangle())
                }
                .accessibilityLabel("신고 · 차단")
            }
        }
    }
    private func act(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Text(title).ft(13.5, .semibold, .ftHint).frame(height: 28).contentShape(Rectangle()) }.buttonStyle(FTPress())
    }
}

// MARK: - 유리 입력 막대(키보드에 붙는다)

private struct CommunityDetailInput: View {
    @Bindable var thread: CommunityThread
    var typing: FocusState<Bool>.Binding
    @State private var selection: TextSelection?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if CommunityMe.shared.canSet { CommunityNicknameBar().padding(.horizontal, 14).padding(.top, 8) }
            if let label = barText {
                HStack(spacing: 8) {
                    label.ft(13.5, .regular, .ftInk3).lineLimit(1)
                    Spacer(minLength: 0)
                    Button { FTHaptic.tap(); thread.cancelTarget() } label: { Text("취소").ft(13.5, .semibold, .ftSub).frame(minWidth: 36, minHeight: 34).contentShape(Rectangle()) }.buttonStyle(FTPress())
                }
                .padding(.leading, 16).padding(.trailing, 10).padding(.top, 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(alignment: .bottom, spacing: 8) {
                CommunityMyFace(size: 32).padding(.bottom, 8)
                TextField("", text: $thread.text, selection: $selection, prompt: Text(prompt).font(.ft(16)).foregroundStyle(Color.ftHint), axis: .vertical)
                    .ft(16, .regular, .ftInk, lh: 1.3)
                    .lineLimit(1...5)
                    .focused(typing)
                    .padding(.vertical, 13)
                let on = thread.canSend
                Button { Task { if await thread.send(detail: true) { typing.wrappedValue = false } } } label: {
                    Text(thread.sending ? "등록 중" : "등록").ft(16, .bold, on ? .ftBlue : .ftMute).fixedSize().frame(minWidth: 44, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.94))
                .disabled(!on)
            }
            .padding(.leading, 10).padding(.trailing, 6)
        }
        .ftGlass(shape, tint: .white.opacity(0.72), interactive: false)
        .onChange(of: thread.filled) { CommunityCaret.toEnd($selection, thread) }
        .overlay {
            if !FTSession.shared.isLoggedIn {
                Color.clear.contentShape(shape).onTapGesture { _ = CommunityStore.signedIn("로그인하면 댓글을 남길 수 있어요") { typing.wrappedValue = true } }
                    .accessibilityLabel("로그인하고 댓글을 남겨보세요").accessibilityAddTraits(.isButton)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.9)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
        }
    }
    private var prompt: String {
        if !FTSession.shared.isLoggedIn { return "로그인하고 댓글을 남겨보세요" }
        return thread.target != nil ? "답글을 입력하세요" : "댓글을 입력하세요"
    }
    private var barText: Text? {
        if let t = thread.target { return Text(t.nickname).font(.ft(13.5, .bold)).foregroundStyle(Color.ftInk) + Text("님에게 답글 남기는 중") }
        return thread.editing == nil ? nil : Text("댓글 수정 중")
    }
}
