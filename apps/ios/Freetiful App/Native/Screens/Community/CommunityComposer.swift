import SwiftUI
import UniformTypeIdentifiers

/// 피드 위 글쓰기 칸 — 누르면 그 자리에서 줄마다 조금씩 늦게 펼쳐지며 아래 목록을 밀어낸다. 접어도 쓰던 글은 남는다
struct CommunityComposer: View {
    let feed: CommunityFeed
    /// 펼치기 전에 할 일(맨 위로 올리기) — 기다릴 시간을 돌려준다
    let beforeOpen: () -> Double
    let onPosted: () -> Void
    @State private var draft = CommunityDraft.shared
    @State private var mission = CommunityFirstPost()
    @State private var picking = false
    @FocusState private var writing: Bool
    private var me: CommunityMe { .shared }
    private var open: Bool { feed.composing }
    private var big: Bool { FTLayout.shared.isRoomy }

    init(feed: CommunityFeed, beforeOpen: @escaping () -> Double, onPosted: @escaping () -> Void) {
        self.feed = feed; self.beforeOpen = beforeOpen; self.onPosted = onPosted
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: open ? 20 : 16, style: .continuous)
        ZStack(alignment: .top) {
            if open { editor.transition(.opacity) } else { bar.transition(.opacity) }
        }
        .frame(maxWidth: .infinity)
        .background(Color.white, in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color(ft: open ? 0xE8EBED : 0xEEF0F3), lineWidth: 1) }
        .shadow(color: Color(ft: 0x111827, open ? 0.08 : 0.03), radius: open ? 25 : 2, y: open ? 18 : 1)
        .task(id: CommunityStore.shared.generation) { await mission.load() }
        .ftSheet(isPresented: $mission.rulesOpen, onDismiss: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { writing = true } }) { CommunityMissionRules(mission: mission) }
    }

    // MARK: 접힌 모습

    private var bar: some View {
        Button(action: unfold) {
            HStack(spacing: 10) {
                CommunityMyFace(size: big ? 38 : 34)
                Text(draft.firstLine.isEmpty ? "오늘 결혼 준비 어떠세요?" : draft.firstLine)
                    .ft(big ? 17 : 15.5, .medium, draft.firstLine.isEmpty ? .ftHint : .ftInk3, ls: -0.3).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("의견 남기기").ft(big ? 16 : 14.5, .semibold, .ftInk2, ls: -0.3).fixedSize()
                    .padding(.horizontal, big ? 16 : 12).frame(height: big ? 44 : 38)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: big ? 12 : 10, style: .continuous))
            }
            .padding(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.99))
        .accessibilityLabel("게시글 작성하기")
    }

    private func unfold() {
        guard FTSession.shared.isLoggedIn else { FTNav.shared.presentLogin(); return }
        FTHaptic.tap()
        draft.adopt(context: feed.filter.group)
        let wait = beforeOpen()
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            withAnimation(.ftOut(0.56)) { feed.composing = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { writing = true }
        }
    }
    private func fold() {
        ftHideKeyboard()
        withAnimation(.ftOut(0.5)) { feed.composing = false; picking = false; draft.message = "" }
    }
    private func submit() {
        ftHideKeyboard()
        Task {
            guard await draft.post() != nil else {
                if draft.groupId.isEmpty { withAnimation(.ftOut(0.45)) { picking = true } }
                return
            }
            fold()
            FTToast.show("글을 올렸어요")
            onPosted()
            // 접힌 뒤에 비운다 — 내용이 먼저 사라지면 접힘이 덜컥거린다
            try? await Task.sleep(for: .seconds(0.52))
            draft.clear()
            await mission.load()
        }
    }

    // MARK: 펼친 모습

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                CommunityMyFace(size: big ? 38 : 34)
                VStack(alignment: .leading, spacing: 4) {
                    CommunityPersona { Text($0).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1) }
                    CommunityGroupButton(draft: draft, open: $picking)
                }
                Spacer(minLength: 0)
                Button { FTHaptic.tap(); fold() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftHint).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.9))
                .accessibilityLabel("작성 칸 접기")
            }
            .ftRise(0.05, distance: -10)
            if picking { CommunityGroupPicker(draft: draft) { withAnimation(.ftOut(0.45)) { picking = false } }.padding(.top, 14).transition(.opacity) }
            TextField("", text: $draft.content, prompt: Text("오늘 결혼 준비 어떠세요? 자유롭게 이야기를 나눠 보세요.").font(.ft(big ? 17 : 16)).foregroundStyle(Color.ftMute), axis: .vertical)
                .ft(big ? 17 : 16, .regular, .ftInk, lh: 1.6)
                .lineLimit(3...14)
                .focused($writing)
                .padding(.top, 14)
                .frame(minHeight: 96, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture { writing = true }
                .onChange(of: writing) { _, on in if on, me.editor == nil, mission.entered() { writing = false } }
                .ftRise(0.09, distance: -10)
            if me.editor == nil { CommunityMissionMeter(mission: mission, content: draft.content).padding(.top, 12) }
            if !draft.photos.isEmpty { CommunityPhotoStrip(draft: draft).padding(.top, 12).transition(.opacity) }
            if draft.pollOn { CommunityPollEditor(draft: draft).padding(.top, 12).transition(.opacity.combined(with: .offset(y: -6))) }
            // 글쓰기 화면에서 켜 둔 것(같은 초안)
            if draft.quizOn { CommunityQuizEditor(draft: draft).padding(.top, 12).transition(.opacity.combined(with: .offset(y: -6))) }
            if draft.blinded { CommunityBlindChip(draft: draft).padding(.top, 12) }
            CommunityTagLine(draft: draft).padding(.top, 12).ftRise(0.17, distance: -10)
            if !draft.message.isEmpty { Text(draft.message).ft(13.5, .semibold, .ftRed, lh: 1.4).padding(.top, 10).transition(.opacity) }
            foot.ftRise(0.21, distance: -10)
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 12, trailing: 14))
        .animation(.ftOut(0.45), value: draft.photos.isEmpty)
        .task(id: draft.suggestKey) { await draft.suggestSoon() }
    }

    private var foot: some View {
        HStack(spacing: 2) {
            CommunityPhotoButton(draft: draft)
            CommunityPollButton(draft: draft)
            Spacer(minLength: 6)
            HStack(spacing: 8) {
                CommunitySmallButton(title: "취소", primary: false) { FTHaptic.tap(); fold() }
                CommunitySmallButton(title: draft.posting ? "올리는 중" : "올리기", primary: true) { submit() }
                    .disabled(!draft.canPost).opacity(draft.canPost ? 1 : 0.4)
            }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Color.ftFill.frame(height: 1) }
        .padding(.top, 14)
    }
}

// MARK: - 글쓰기 칸 · 글쓰기 화면이 같이 쓰는 조각

/// 카드 안 작은 단추(높이 40)
struct CommunitySmallButton: View {
    let title: String
    let primary: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).ft(15, .semibold, primary ? .white : .ftBlueDeep).fixedSize()
                .padding(.horizontal, primary ? 18 : 14).frame(height: 40)
                .background(primary ? Color.ftBlue : .ftBlueSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.96))
    }
}

/// 내 프로필 동그라미(로그인 전이면 사람 그림)
struct CommunityMyFace: View {
    var size: CGFloat = 34
    var body: some View {
        let me = CommunityMe.shared
        if FTSession.shared.isLoggedIn, me.avatar != nil {
            CommunityAvatar(src: me.avatar, name: me.name, size: size, bg: .ftLine)
        } else {
            Circle().fill(Color.ftLine).frame(width: size, height: size)
                .overlay {
                    Image(systemName: "person.fill").resizable().scaledToFit().foregroundStyle(.white).frame(width: size * 0.62).offset(y: size * 0.1)
                }
                .clipShape(Circle())
                .accessibilityHidden(true)
        }
    }
}

/// '대분류 · 소분류' 알약 — 누르면 아래로 분야 목록이 펼쳐진다. AI 가 골랐으면 별이 붙는다
struct CommunityGroupButton: View {
    let draft: CommunityDraft
    @Binding var open: Bool
    var body: some View {
        let sub = draft.sub
        Button { FTHaptic.tap(); withAnimation(.ftOut(0.5)) { open.toggle() } } label: {
            HStack(spacing: 4) {
                if draft.source == .ai, sub != nil { FTAiIcon(size: 18) }
                Text(sub.map { "\(draft.major?.name ?? "") · \($0.name)" } ?? (draft.analyzing ? "카테고리 찾는 중…" : "카테고리 선택"))
                    .ft(13.5, .semibold, sub == nil ? .ftSub : .ftBlue).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .bold)).foregroundStyle(sub == nil ? Color.ftSub : .ftBlue).rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.leading, 9).padding(.trailing, 8).frame(height: 28)
            .background(sub == nil ? Color.ftFill : .ftBlueSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.97))
        .accessibilityLabel(sub.map { "카테고리 \($0.name)" } ?? "카테고리 선택")
    }
}

/// 분야 고르기 — 대분류마다 소분류 칩
struct CommunityGroupPicker: View {
    let draft: CommunityDraft
    let onPick: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(CommunityStore.shared.groups) { major in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        if major.icon != nil { Image(major.emoji).resizable().scaledToFit().frame(width: 18, height: 18) }
                        Text(major.name).ft(13, .bold, .ftSub)
                    }
                    FTFlow(gap: 6, lineGap: 6) {
                        ForEach(major.children) { sub in
                            let on = draft.groupId == sub.id
                            Button { FTHaptic.select(); draft.choose(group: sub.id); onPick() } label: {
                                Text(sub.name).ft(13.5, .semibold, on ? .white : .ftInk3).padding(.horizontal, 12).frame(height: 34)
                                    .background(on ? Color.ftInk : .white, in: Capsule())
                                    .overlay { Capsule().strokeBorder(on ? Color.ftInk : .ftLine, lineWidth: 1) }
                            }
                            .buttonStyle(FTPress(scale: 0.95))
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .padding(.bottom, 4)
    }
}

/// AI 태그 줄 — 글을 쓰고 잠시 멈추면 달린다. 누르면 뺀다
struct CommunityTagLine: View {
    let draft: CommunityDraft
    var body: some View {
        FTFlow(gap: 6, lineGap: 6) {
            HStack(spacing: 6) {
                FTAiIcon(size: 24, spin: draft.analyzing).id(draft.analyzing)
                Text("AI 태그").ft(13, .bold, Color(ft: 0x5B6CF9))
            }
            .frame(height: 28).padding(.trailing, 4)
            ForEach(draft.tags) { tag in
                Button { FTHaptic.tap(); withAnimation(.ftSpring) { draft.remove(tag: tag) } } label: {
                    HStack(spacing: 5) {
                        Text("#\(tag.name)").ft(13.5, .semibold, .ftBlue)
                        Image(systemName: "xmark").font(.system(size: 8.5, weight: .black)).foregroundStyle(Color.ftBlue.opacity(0.6))
                    }
                    .padding(.leading, 10).padding(.trailing, 9).frame(height: 28).background(Color.ftBlueSoft, in: Capsule())
                }
                .buttonStyle(FTPress(scale: 0.94))
                .transition(.scale(scale: 0.86).combined(with: .opacity))
                .accessibilityLabel("\(tag.name) 태그 빼기")
            }
            if draft.analyzing {
                FTSkeleton(56, 28, radius: 14)
                if draft.tags.isEmpty { FTSkeleton(72, 28, radius: 14) }
            } else if draft.tags.isEmpty {
                Text(draft.trimmed.count < 8 ? "글을 쓰면 AI가 태그를 달아드려요" : "어울리는 태그가 없어요").ft(13, .regular, .ftMute).frame(height: 28)
            }
        }
        .animation(.ftSpring, value: draft.analyzing)
    }
}

struct CommunityPhotoButton: View {
    let draft: CommunityDraft
    var body: some View {
        let full = draft.photos.count >= CommunityDraft.maxPhotos
        Button { FTHaptic.tap(); Task { await draft.addPhotos() } } label: {
            HStack(spacing: 6) {
                FTIcon("tm-TossPicture", 22, .ftMute)
                Text("사진").ft(14.5, .semibold, .ftInk3)
                Text("\(draft.photos.count)/\(CommunityDraft.maxPhotos)").ft(13, .medium, .ftMute).monospacedDigit().contentTransition(.numericText())
            }
            .padding(.leading, 8).padding(.trailing, 8).frame(height: 38).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.96))
        .disabled(full).opacity(full ? 0.4 : 1)
        .accessibilityLabel("사진 넣기, \(draft.photos.count)장")
    }
}

struct CommunityPollButton: View {
    let draft: CommunityDraft
    var body: some View {
        let on = draft.pollOn, tint: Color = on ? .ftBlue : .ftMute
        Button { FTHaptic.tap(); withAnimation(.ftOut(0.45)) { draft.togglePoll(free: false) } } label: {
            HStack(spacing: 6) {
                // 막대 세 줄(웹 icon-graph-bar)
                VStack(alignment: .leading, spacing: 1.6) {
                    RoundedRectangle(cornerRadius: 1).fill(tint.opacity(0.4)).frame(width: 12.2, height: 4.4)
                    RoundedRectangle(cornerRadius: 1).fill(tint).frame(width: 7.9, height: 4.4)
                    RoundedRectangle(cornerRadius: 1).fill(tint.opacity(0.7)).frame(width: 16.6, height: 4.4)
                }
                .frame(width: 22, height: 22)
                Text("투표").ft(14.5, .semibold, on ? .ftBlue : .ftInk3)
            }
            .padding(.leading, 6).padding(.trailing, 10).frame(height: 38)
            .background(on ? Color.ftBlueSoft : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 투표 항목(2~4개)
struct CommunityPollEditor: View {
    @Bindable var draft: CommunityDraft
    @FocusState private var at: UUID?
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("투표 항목").ft(13.5, .bold, .ftInk3)
                Spacer()
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.45)) { draft.pollOn = false } } label: { Text("투표 빼기").ft(13, .semibold, .ftHint).padding(4) }.buttonStyle(FTPress())
            }
            .padding(.horizontal, 2)
            ForEach(Array($draft.poll.enumerated()), id: \.element.id) { i, $line in
                HStack(spacing: 8) {
                    TextField("", text: $line.text, prompt: Text("항목 \(i + 1)").font(.ft(16)).foregroundStyle(Color.ftMute))
                        .font(.ft(16)).foregroundStyle(Color.ftInk)
                        .focused($at, equals: line.id)
                        .submitLabel(i + 1 < draft.poll.count ? .next : .done)
                        .onSubmit { if i + 1 < draft.poll.count { at = draft.poll[i + 1].id } }
                        .onChange(of: line.text) { _, next in if next.count > 40 { line.text = String(next.prefix(40)) } }
                    if draft.poll.count > 2 {
                        Button { FTHaptic.tap(); withAnimation(.ftSpring) { draft.poll.removeAll { $0.id == line.id } } } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .black)).foregroundStyle(Color.ftSub).frame(width: 24, height: 24).background(Color.ftLine, in: Circle())
                                .contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(FTPress(scale: 0.9))
                        .accessibilityLabel("항목 \(i + 1) 빼기")
                    }
                }
                .padding(.leading, 14).padding(.trailing, 10).frame(height: 46)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(at == line.id ? Color.ftBlue : .ftLine, lineWidth: at == line.id ? 1.5 : 1) }
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
            if draft.poll.count < 4 {
                Button {
                    FTHaptic.tap()
                    let line = CommunityDraft.Line()
                    withAnimation(.ftSpring) { draft.poll.append(line) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { at = line.id }
                } label: {
                    Text("+ 항목 추가").ft(14.5, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44)
                        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftDash, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.98))
            }
        }
        .padding(12)
        .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task {
            // 막 켰을 때만 첫 항목으로(글을 되살린 경우엔 그대로)
            guard draft.poll.allSatisfy({ $0.text.isEmpty }) else { return }
            try? await Task.sleep(for: .seconds(0.26))
            at = draft.poll.first?.id
        }
    }
}

/// 넣은 사진 — 끌어서 순서를 바꾸고, ×로 뺀다
struct CommunityPhotoStrip: View {
    let draft: CommunityDraft
    var side: CGFloat = 84
    @State private var dragging: UUID?
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(draft.photos) { photo in
                    CommunityPhotoThumb(draft: draft, photo: photo, radius: 14)
                        .frame(width: side, height: side)
                        .communityReorder(photo.id, draft: draft, dragging: $dragging)
                        .transition(.scale(scale: 0.86).combined(with: .opacity))
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct CommunityPhotoThumb: View {
    let draft: CommunityDraft
    let photo: CommunityDraft.Photo
    var radius: CGFloat = 12
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Color.ftFill
            .overlay {
                if let image = photo.image { Image(uiImage: image).resizable().scaledToFill() } else { FTImage(photo.url, side: 200) }
            }
            .overlay {
                switch photo.state {
                case .uploading: Color.white.opacity(0.55).overlay { ProgressView().tint(.ftBlue) }
                case .failed:
                    Button { FTHaptic.tap(); draft.message = ""; Task { await draft.upload(photo.id) } } label: {
                        Color.black.opacity(0.45).overlay { Image(systemName: "arrow.clockwise").font(.system(size: 20, weight: .bold)).foregroundStyle(.white) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("다시 올리기")
                case .done: EmptyView()
                }
            }
            .clipShape(shape)
            .overlay(alignment: .topTrailing) {
                Button { FTHaptic.tap(); draft.remove(photo: photo.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .black)).foregroundStyle(.white).frame(width: 22, height: 22).background(Color(ft: 0x191F28, 0.62), in: Circle())
                        .padding(5).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.88))
                .accessibilityLabel("사진 빼기")
            }
            .contentShape(shape)
    }
}

private struct CommunityReorderDrop: DropDelegate {
    let id: UUID
    let draft: CommunityDraft
    @Binding var dragging: UUID?
    func dropEntered(info: DropInfo) { if let dragging { MainActor.assumeIsolated { draft.move(photo: dragging, to: id) } } }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { dragging = nil; return true }
}
extension View {
    /// 꾹 눌러 끌면 사진 순서가 바뀐다
    func communityReorder(_ id: UUID, draft: CommunityDraft, dragging: Binding<UUID?>) -> some View {
        onDrag { dragging.wrappedValue = id; return NSItemProvider(object: id.uuidString as NSString) }
            .onDrop(of: [.text], delegate: CommunityReorderDrop(id: id, draft: draft, dragging: dragging))
    }
}
