import SwiftUI

/// 글쓰기 화면(/community/write, 웹의 ?compose=1) — 분야 · 태그 · 사진 · 투표 · OX 퀴즈 · 블라인드.
/// 나가도 쓰던 글은 남는다. 다른 화면이 글을 채워 보내면(text) 그 글만 따로 쓴다
struct CommunityWriteScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var draft: CommunityDraft
    @State private var mission = CommunityFirstPost()
    @State private var picking = false
    @State private var dragging: UUID?
    @FocusState private var writing: Bool
    private let slug: String
    private let temporary: Bool
    private var me: CommunityMe { .shared }

    init(text: String = "", group: String = "") {
        slug = group
        temporary = !text.isEmpty
        _draft = State(initialValue: text.isEmpty ? .shared : CommunityDraft(text: text))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                main
                    .padding(.leading, 52)
                    .background(alignment: .topLeading) {
                        Capsule().fill(Color.ftFill).frame(width: 2).padding(.top, 46).padding(.bottom, 6).offset(x: 19)
                    }
                    .overlay(alignment: .topLeading) { CommunityMyFace(size: 40) }
                Button { writing = true } label: {
                    HStack(spacing: 12) { CommunityMyFace(size: 26).padding(.leading, 7); Text("스레드에 추가").ft(15, .regular, .ftHint) }
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
                .padding(.top, 8)
                if !draft.message.isEmpty { Text(draft.message).ft(13.5, .semibold, .ftRed, lh: 1.45).padding(.top, 10).transition(.opacity) }
            }
            .padding(16)
            .ftReadable(640)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar {
            FTButton(draft.posting ? "게시 중…" : "게시", loading: draft.posting, enabled: canPost) { submit() }.frame(maxWidth: 640)
        }
        .ftBar("새로운 스레드", items: draft.isEmpty ? [] : [.more([FTMenuItem("모두 지우기", icon: "icon-toss-bin", danger: true) { clear() }])], onBack: leave)
        .ftSheet(isPresented: $mission.rulesOpen, onDismiss: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { writing = true } }) { CommunityMissionRules(mission: mission) }
        .task {
            async let a: Void = CommunityStore.shared.loadGroups()
            async let b: Void = me.load()
            async let c: Void = mission.load()
            _ = await (a, b, c)
            if !slug.isEmpty, draft.groupId.isEmpty, let g = CommunityStore.shared.groups.flatMap(\.children).first(where: { $0.slug == slug }) { draft.choose(group: g.id) }
        }
        .task(id: draft.suggestKey) { await draft.suggestSoon() }
        .task { try? await Task.sleep(for: .seconds(0.5)); if FTSession.shared.isLoggedIn { writing = true } }
    }

    // MARK: 쓰는 칸

    private var main: some View {
        VStack(alignment: .leading, spacing: 0) {
            FTFlow(gap: 5, lineGap: 4) {
                CommunityPersona { Text($0).ft(15, .bold, .ftInk).lineLimit(1) }.frame(minHeight: 24)
                Text("›").ft(15, .regular, .ftHint).frame(height: 24)
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.45)) { picking.toggle() } } label: {
                    HStack(spacing: 4) {
                        if draft.source == .ai, draft.sub != nil { FTAiIcon(size: 16) }
                        Text(draft.sub.map { "\(draft.major?.name ?? "") › \($0.name)" } ?? "커뮤니티 또는 주제").ft(15, draft.sub == nil ? .medium : .semibold, draft.sub == nil ? .ftHint : .ftBlue).lineLimit(1)
                    }
                    .frame(height: 24).contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(FTPress())
            }
            if picking { CommunityGroupPicker(draft: draft) { withAnimation(.ftOut(0.45)) { picking = false } }.padding(.top, 10).transition(.opacity) }
            tags
            TextField("", text: $draft.content, prompt: Text("새로운 소식이 있나요?").font(.ft(16)).foregroundStyle(Color.ftHint), axis: .vertical)
                .ft(16, .regular, .ftInk, lh: 1.5)
                .lineLimit(2...)
                .focused($writing)
                .padding(.top, 8)
                .frame(minHeight: 56, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture { writing = true }
                .onChange(of: writing) { _, on in if on, me.editor == nil, mission.entered() { writing = false } }
            if me.editor == nil { CommunityMissionMeter(mission: mission, content: draft.content).padding(.top, 10) }
            if !draft.photos.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(draft.photos) { photo in
                        CommunityPhotoThumb(draft: draft, photo: photo).aspectRatio(1, contentMode: .fit).communityReorder(photo.id, draft: draft, dragging: $dragging)
                    }
                }
                .padding(.top, 10)
                .transition(.opacity)
            }
            if draft.pollOn {
                VStack(alignment: .leading, spacing: 8) { CommunityPollEditor(draft: draft); CommunityComposeHint("2~4개 항목을 입력하세요. 1인 1표로 투표됩니다.") }
                    .padding(.top, 12).transition(.opacity.combined(with: .offset(y: -6)))
            }
            if draft.quizOn { CommunityQuizEditor(draft: draft).padding(.top, 12).transition(.opacity.combined(with: .offset(y: -6))) }
            FTFlow(gap: 8, lineGap: 10) {
                Button { FTHaptic.tap(); Task { await draft.addPhotos() } } label: { Image("icon-toss-picture").resizable().scaledToFit().frame(width: 26, height: 26).frame(width: 40, height: 40).contentShape(Circle()) }
                    .buttonStyle(FTPress(scale: 0.92)).accessibilityLabel("사진")
                CommunityAttachChip(title: "투표", icon: "icon-compose-vote", on: draft.pollOn) { withAnimation(.ftOut(0.45)) { draft.togglePoll(free: true) } }
                CommunityAttachChip(title: "OX퀴즈", icon: "icon-compose-ox", on: draft.quizOn) { withAnimation(.ftOut(0.45)) { draft.toggleQuiz() } }
                CommunityBlindChip(draft: draft)
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.ftOut(0.4), value: draft.photos.isEmpty)
    }

    /// 분야를 고르면 그 대분류의 태그를 직접 켜고 끈다. AI 가 단 태그는 켜진 채로 보인다
    @ViewBuilder private var tags: some View {
        if let all = draft.major?.tags, !all.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    FTAiIcon(size: 20, spin: draft.analyzing).id(draft.analyzing)
                    Text(draft.analyzing ? "AI가 태그를 고르는 중…" : "태그 \(draft.tags.count)/\(CommunityDraft.maxTags)").ft(13, .semibold, .ftHint).contentTransition(.numericText())
                }
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(all) { tag in
                        let on = draft.tags.contains(tag)
                        Button {
                            guard on || draft.tags.count < CommunityDraft.maxTags else { FTHaptic.warn(); FTToast.show("태그는 \(CommunityDraft.maxTags)개까지 고를 수 있어요"); return }
                            FTHaptic.select()
                            withAnimation(.ftSnappy) { draft.toggle(tag: tag) }
                        } label: {
                            Text("#\(tag.name)").ft(13, .semibold, on ? .ftBlue : .ftInk3).padding(.horizontal, 10).frame(height: 30)
                                .background(on ? Color.ftBlueSoft : .white, in: Capsule())
                                .overlay { Capsule().strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: 1) }
                        }
                        .buttonStyle(FTPress(scale: 0.95))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .padding(.top, 10)
            .transition(.opacity)
        }
    }

    // MARK: 올리기 · 나가기

    private var canPost: Bool {
        draft.canPost && (!draft.pollOn || draft.poll.filter { !CommunityText.trim($0.text).isEmpty }.count >= 2)
            && (!draft.quizOn || draft.quiz.contains { !CommunityText.trim($0.text).isEmpty })
    }
    private func submit() {
        ftHideKeyboard()
        guard FTSession.shared.isLoggedIn else { FTNav.shared.presentLogin(); draft.message = "로그인하면 글을 올릴 수 있어요."; return }
        Task {
            guard await draft.post() != nil else {
                if draft.groupId.isEmpty { withAnimation(.ftOut(0.45)) { picking = true } }
                return
            }
            draft.clear()
            nav.pop()
            FTToast.show("글을 올렸어요")
            await CommunityFeed.shared.load(fresh: 0)
        }
    }
    private func leave() -> Bool {
        guard !draft.isEmpty else { return true }
        ftHideKeyboard()
        Task {
            if await nav.confirm("글쓰기를 그만할까요?", temporary ? "지금 나가면 쓰던 글이 사라져요." : "쓰던 글은 저장해 둘게요. 다시 열면 이어서 쓸 수 있어요.", ok: "나가기", cancel: "계속 쓰기") { nav.pop() }
        }
        return false
    }
    private func clear() {
        Task { if await nav.confirm("쓰던 글을 모두 지울까요?", "지운 글은 되돌릴 수 없어요.", ok: "지우기") { withAnimation(.ftSpring) { draft.clear(); picking = false } } }
    }
}

// MARK: - 조각

private struct CommunityComposeHint: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(12.5, .medium, .ftHint, lh: 1.5) }
}

/// 첨부 줄의 칩(아이콘 + 글자)
struct CommunityAttachChip: View {
    let title: String
    let icon: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 6) {
                Image(icon).resizable().scaledToFit().frame(width: 20, height: 20)
                Text(title).ft(14, .bold, on ? .ftBlue : .ftInk3)
            }
            .padding(.leading, 12).padding(.trailing, 15).frame(height: 40)
            .background(on ? Color.ftBlueSoft : .white, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? .clear : Color.ftLine, lineWidth: 1) }
        }
        .buttonStyle(FTPress(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// 사진 가리기 — 목록과 상세에서 눌러야 첫 사진이 보인다
struct CommunityBlindChip: View {
    @Bindable var draft: CommunityDraft
    var body: some View { CommunityAttachChip(title: "블라인드", icon: "icon-compose-blind", on: draft.blinded) { withAnimation(.ftSnappy) { draft.blinded.toggle() } } }
}

/// OX 퀴즈 만들기(최대 5문제)
struct CommunityQuizEditor: View {
    @Bindable var draft: CommunityDraft
    @FocusState private var at: UUID?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array($draft.quiz.enumerated()), id: \.element.id) { i, $item in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("", text: $item.text, prompt: Text("문제 \(i + 1)").font(.ft(16)).foregroundStyle(Color.ftMute), axis: .vertical)
                            .ft(16, .regular, .ftInk, lh: 1.4).lineLimit(1...4)
                            .focused($at, equals: item.id)
                            .onChange(of: item.text) { _, next in if next.count > 200 { item.text = String(next.prefix(200)) } }
                            .padding(.horizontal, 13).padding(.vertical, 11)
                            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(at == item.id ? Color.ftBlue : .ftLine, lineWidth: at == item.id ? 1.5 : 1) }
                        if draft.quiz.count > 1 {
                            Button { FTHaptic.tap(); withAnimation(.ftSpring) { draft.quiz.removeAll { $0.id == item.id } } } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .black)).foregroundStyle(Color.ftSub).frame(width: 24, height: 24).background(Color.ftLine, in: Circle()).contentShape(Rectangle().inset(by: -8))
                            }
                            .buttonStyle(FTPress(scale: 0.9))
                            .accessibilityLabel("문제 \(i + 1) 빼기")
                        }
                    }
                    HStack(spacing: 7) {
                        ForEach([true, false], id: \.self) { o in
                            let on = item.answer == o, tint = Color(ft: o ? 0x3182F6 : 0xF04452)
                            Button { FTHaptic.select(); withAnimation(.ftSnappy) { item.answer = o } } label: {
                                CommunityOXMark(o: o, color: tint).frame(width: 20, height: 20).frame(width: 44, height: 44)
                                    .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(tint.opacity(on ? 0.55 : 0), lineWidth: 2) }
                                    .opacity(on ? 1 : 0.45)
                            }
                            .buttonStyle(FTPress(scale: 0.92))
                            .accessibilityLabel(o ? "정답 O" : "정답 X")
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                        Text("정답을 골라주세요").ft(12.5, .semibold, .ftHint).padding(.leading, 2)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
            if draft.quiz.count < CommunityDraft.maxQuiz {
                Button {
                    FTHaptic.tap()
                    let item = CommunityDraft.Quiz()
                    withAnimation(.ftSpring) { draft.quiz.append(item) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { at = item.id }
                } label: { Text("+ 문제 추가").ft(14, .bold, .ftBlue).frame(minHeight: 32).contentShape(Rectangle()) }
                    .buttonStyle(FTPress())
            }
            CommunityComposeHint("문제마다 정답을 O 또는 X로 고르세요. 한 글에 최대 \(CommunityDraft.maxQuiz)문제까지 낼 수 있어요." + (draft.quizLeft.map { " 오늘은 \($0)개 더 올릴 수 있어요." } ?? " OX 퀴즈는 하루에 3개까지 올릴 수 있어요."))
        }
    }
}
