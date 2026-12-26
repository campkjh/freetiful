import SwiftUI

/// 피드의 댓글 시트 — 인스타 릴스 댓글과 같은 결(글자 · 간격은 웹 comment-sheet.css 값 그대로). 반쯤 떴다가 위로 끌면 가득 찬다
struct CommunityCommentSheet: View {
    @State private var thread: CommunityThread
    @State private var detent = PresentationDetent.fraction(0.7)
    @FocusState private var typing: Bool
    private static let half = PresentationDetent.fraction(0.7)

    init(post: CommunityPost) { _thread = State(initialValue: CommunityThread(post: post)) }

    var body: some View {
        VStack(spacing: 0) {
            head
            list
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { CommunitySheetInput(thread: thread, typing: $typing) }
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: detent == Self.half ? .horizontal : [])   // 듀오: 시계 아래에서 시작하는 동안은 기둥 폭까지
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([Self.half, .large], selection: $detent)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(34)
        .presentationBackground(.white)
        .presentationContentInteraction(.scrolls)
        .task { async let a: Void = thread.load(); async let b: Void = CommunityMe.shared.load(); _ = await (a, b) }
        .onChange(of: typing) { _, on in if on { withAnimation(.ftSpring) { detent = .large } } }
        .onChange(of: thread.target) { _, next in if next != nil { typing = true } }
        .onChange(of: thread.editing) { _, next in if next != nil { typing = true } }
    }

    private var head: some View {
        ZStack(alignment: .top) {
            Capsule().fill(Color(ft: 0x6A6F75)).frame(width: 34, height: 2.5).padding(.top, 15)
            Text("댓글").ft(14, .bold, Color(ft: 0x0A0B0C)).frame(height: 20).padding(.top, 29).accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 60, alignment: .top)
        .overlay(alignment: .topTrailing) {
            if thread.count >= 2 {
                Menu {
                    ForEach([CommunityThread.Sort.popular, .newest], id: \.self) { s in
                        Toggle(s.title, isOn: Binding(get: { thread.sort == s }, set: { _ in Task { await thread.change(sort: s, detail: false) } }))
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(thread.sort.title).ft(11.5, .semibold, Color(ft: 0x6A6E73))
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(Color(ft: 0x6A6E73))
                    }
                    .padding(.horizontal, 8).frame(height: 34).contentShape(Rectangle())
                }
                .padding(.top, 22).padding(.trailing, 10)
                .accessibilityLabel("댓글 정렬 \(thread.sort.title)")
            }
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let comments = thread.comments {
                    if comments.isEmpty {
                        VStack(spacing: 8) {
                            Image("icon-toss-sleeping").resizable().scaledToFit().frame(width: 44, height: 44)
                            Text("댓글이 자고있나봐요\n깨워주세요!").ft(13, .semibold, .ftHint, lh: 1.5).multilineTextAlignment(.center)
                        }
                        .padding(.top, 48).frame(maxWidth: .infinity)
                    } else {
                        let names = thread.names
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(comments) { root in
                                CommunitySheetRow(thread: thread, comment: root, names: names, reply: false).id(root.id)
                                ForEach(thread.shown(root)) { r in
                                    CommunitySheetRow(thread: thread, comment: r, names: names, reply: true).id(r.id)
                                        .transition(.opacity.combined(with: .offset(y: -6)))
                                }
                                if root.replies.count >= 3 { more(root) }
                            }
                        }
                        .padding(.top, 14)
                        .padding(.bottom, 14)
                        .opacity(thread.reloading ? 0.45 : 1)
                    }
                } else if let error = thread.error {
                    FTErrorView(message: error) { Task { await thread.load() } }.frame(minHeight: 280)
                } else {
                    skeleton
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: thread.focus) { _, id in
                guard let id else { return }
                thread.focus = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation(.ftOut(0.4)) { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private func more(_ root: CommunityComment) -> some View {
        Button { thread.toggle(root) } label: {
            HStack(spacing: 12) {
                Color(ft: 0xC8CBD0).frame(width: 24, height: 1)
                Text(thread.isOpen(root) ? "답글 숨기기" : "답글 \(root.replies.count - 2)개 더 보기").ft(10.2, .semibold, Color(ft: 0x6A6E73))
            }
            .padding(.leading, 84).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(FTPress())
        .padding(.top, 2).padding(.bottom, 4)
    }

    /// 32 동그라미 + 막대 두 줄, 67 간격
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<9, id: \.self) { _ in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(Color(ft: 0xF1F2F6)).frame(width: 32, height: 32)
                    GeometryReader { box in
                        VStack(alignment: .leading, spacing: 6) {
                            Capsule().fill(Color(ft: 0xF1F2F6)).frame(width: box.size.width * 0.72, height: 14)
                            Capsule().fill(Color(ft: 0xF1F2F6)).frame(width: box.size.width * 0.43, height: 14)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 67, alignment: .top)
            }
        }
        .padding(.top, 34)
        .phaseAnimator([1.0, 0.55]) { view, a in view.opacity(a) } animation: { _ in .easeInOut(duration: 0.9) }
        .accessibilityLabel("댓글을 불러오는 중")
    }
}

// MARK: - 한 줄

private struct CommunitySheetRow: View {
    let thread: CommunityThread
    let comment: CommunityComment
    let names: [String]
    let reply: Bool
    private let grey = Color(ft: 0x6A6E73)

    var body: some View {
        let c = comment
        VStack(alignment: .leading, spacing: 4.2) {
            HStack(alignment: .top, spacing: reply ? 10 : 8) {
                CommunityAvatar(src: c.avatar, name: c.nickname, size: reply ? 24 : 32, bg: Color(ft: 0xF1F2F6)).padding(.top, reply ? 4 : 0)
                VStack(alignment: .leading, spacing: 2.3) {
                    if c.isPinned {
                        HStack(spacing: 3) { Image("icon-pin-star").resizable().scaledToFit().frame(width: 11, height: 11); Text("고정된 댓글").ft(10, .semibold, grey) }.frame(height: 14)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(c.nickname).ft(11.25, .semibold, Color(ft: 0x222427)).lineLimit(1)
                        if let role = c.role { Text(role).ft(10, .semibold, .ftBlue).fixedSize() }
                        Text(meta).ft(10, .regular, grey).fixedSize()
                    }
                    .frame(minHeight: 16)
                    Text(c.isDead ? AttributedString(c.content) : CommunityMention.text(c.content, names: names, size: 12.2, tint: Color(ft: 0x3949D4), emoji: 1.17))
                        .ft(12.2, .regular, Color(ft: c.isDead ? 0xA0A5AB : 0x0D0E10), lh: 1.16, ls: 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, reply ? 50 : 12)
            .padding(.trailing, 56)
            if !c.isDead {
                Button { thread.reply(to: c, mention: true) } label: {
                    Text("답글 달기").ft(10.2, .semibold, grey).frame(height: 14).contentShape(Rectangle().inset(by: -8))
                }
                .buttonStyle(FTPress())
                .padding(.leading, reply ? 84 : 52)
            }
        }
        .padding(.top, 9)
        .padding(.bottom, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(thread.flash == c.id ? Color(ft: 0xE8F7FE) : .white)
        .overlay(alignment: .topTrailing) {
            if !c.isDead {
                Button { thread.like(c) } label: {
                    VStack(spacing: 5) {
                        CommunityHeart(on: c.liked, size: 18.7, off: Color(ft: 0x64696F)).frame(width: 32, height: 22)
                        Text("\(c.likes)").ft(9.6, .medium, grey).monospacedDigit().contentTransition(.numericText(value: Double(c.likes))).opacity(c.likes > 0 ? 1 : 0)
                    }
                    .contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(FTPress(scale: 0.86))
                .padding(.top, 25).padding(.trailing, 12)
                .accessibilityLabel("댓글 좋아요 \(c.likes)개")
                .accessibilityAddTraits(c.liked ? .isSelected : [])
            }
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu { CommunityMenu(items: thread.menu(c, detail: false)) }
    }
    private var meta: String {
        var parts = [CommunityText.time(comment.createdAt)]
        if comment.isPostAuthor, !comment.isDead { parts.append("작성자") }
        if comment.isEdited, !comment.isDead { parts.append("수정됨") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 입력 칸

private struct CommunitySheetInput: View {
    @Bindable var thread: CommunityThread
    var typing: FocusState<Bool>.Binding
    @State private var selection: TextSelection?
    private static let emojis = ["❤️", "🙌", "🔥", "👏", "😢", "😍", "😮", "😂"]

    var body: some View {
        VStack(spacing: 0) {
            Color(ft: 0xE3E3E5).frame(height: 0.5)
            CommunityNicknameBar().padding(.horizontal, 16).padding(.top, 8)
            HStack(spacing: 0) {
                ForEach(Self.emojis, id: \.self) { e in
                    Button { put(e) } label: { Text(e).font(.system(size: 23)).frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle()) }
                        .buttonStyle(FTPress(scale: 0.82))
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            HStack(alignment: .bottom, spacing: 8) {
                CommunityMyFace(size: 44)
                VStack(spacing: 0) {
                    if let label = barText {
                        HStack(spacing: 8) {
                            label.ft(10.3, .regular, Color(ft: 0x6A6E73)).lineLimit(1)
                            Spacer(minLength: 0)
                            Button { FTHaptic.tap(); thread.cancelTarget() } label: {
                                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(ft: 0x64696F)).frame(width: 34, height: 38).contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress(scale: 0.88))
                            .accessibilityLabel("그만두기")
                        }
                        .padding(.leading, 12).frame(height: 38).background(Color(ft: 0xF1F2F6))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    HStack(alignment: .bottom, spacing: 6) {
                        TextField("", text: $thread.text, selection: $selection, prompt: Text("\(thread.post.nickname)님에게 댓글 추가").font(.ft(12.5)).foregroundStyle(Color(ft: 0x6A6E73)), axis: .vertical)
                            .ft(12.5, .regular, Color(ft: 0x0A0B0C), lh: 1.44, ls: 0)
                            .tint(Color(ft: 0x465EFF))
                            .lineLimit(1...4)
                            .focused(typing)
                            .padding(.vertical, 12)
                        if !CommunityText.trim(thread.text).isEmpty {
                            Button(action: send) {
                                ZStack {
                                    if thread.sending { ProgressView().controlSize(.small).tint(.white) }
                                    else { Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white) }
                                }
                                .frame(width: 49, height: 30).ftButtonGlass(Color(ft: 0x465EFF), in: Capsule())
                            }
                            .buttonStyle(FTPress(scale: 0.92))
                            .disabled(!thread.canSend)
                            .padding(.bottom, 6)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                            .accessibilityLabel("댓글 올리기")
                        }
                    }
                    .padding(.leading, 13).padding(.trailing, 7)
                    .frame(minHeight: 42)
                }
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(ft: 0xE7EAED), lineWidth: 1) }
                .contentShape(Rectangle())
                .onTapGesture { typing.wrappedValue = true }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, typing.wrappedValue ? 12 : 4)
        }
        .background(Color.white.ignoresSafeArea(edges: .bottom))
        .animation(.ftSnappy, value: thread.text.isEmpty)
        .onChange(of: thread.filled) { CommunityCaret.toEnd($selection, thread) }
        .overlay {
            // 로그인 전이면 입력칸 어디를 눌러도 로그인 창
            if !FTSession.shared.isLoggedIn {
                Color.clear.contentShape(Rectangle()).onTapGesture { _ = CommunityStore.signedIn("로그인하면 댓글을 남길 수 있어요") { typing.wrappedValue = true } }
                    .accessibilityLabel("로그인하고 댓글 남기기").accessibilityAddTraits(.isButton)
            }
        }
    }

    private var barText: Text? {
        if let t = thread.target { return Text(t.nickname).font(.ft(10.3, .semibold)) + Text("님에게 답글 남기는 중") }
        return thread.editing == nil ? nil : Text("댓글 수정 중")
    }
    private func put(_ emoji: String) {
        FTHaptic.tap()
        if case .selection(let r)? = selection?.indices, r.lowerBound <= thread.text.endIndex, r.upperBound <= thread.text.endIndex {
            let at = thread.text.distance(from: thread.text.startIndex, to: r.lowerBound) + emoji.count
            thread.text.replaceSubrange(r, with: emoji)
            selection = TextSelection(insertionPoint: thread.text.index(thread.text.startIndex, offsetBy: min(at, thread.text.count)))
        } else { thread.text += emoji }
        typing.wrappedValue = true
    }
    private func send() {
        Task { if await thread.send(detail: false) { typing.wrappedValue = false } }
    }
}
