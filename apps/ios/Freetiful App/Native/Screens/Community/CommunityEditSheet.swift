import SwiftUI

/// 올린 글 고치기 — 제목 · 내용 · 사진 · 투표 선택지
struct CommunityEditSheet: View {
    let post: CommunityPost
    let close: ((() -> Void)?) -> Void
    @State private var title: String
    @State private var content: String
    @State private var draft = CommunityDraft()
    @State private var options: [Option]
    @State private var message = ""
    @State private var saving = false
    private struct Option: Identifiable, Equatable { let id = UUID(); var server: String?; var text: String }

    static func show(_ post: CommunityPost) { FTDialog.present(large: true) { close in CommunityEditSheet(post: post, close: close) } }

    init(post: CommunityPost, close: @escaping ((() -> Void)?) -> Void) {
        self.post = post; self.close = close
        _title = State(initialValue: post.title)
        _content = State(initialValue: post.content)
        _options = State(initialValue: post.poll?.options.map { Option(server: $0.id, text: $0.text) } ?? [])
    }

    var body: some View {
        FTSheet("게시글 수정") {
            VStack(alignment: .leading, spacing: 18) {
                FTField("제목", "제목을 입력하세요", text: $title, limit: 120)
                FTTextArea("내용", "내용을 입력하세요", text: $content, minLines: 6)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("사진").ft(15, .semibold, .ftInk2)
                        Spacer()
                        if draft.photos.count < CommunityDraft.maxPhotos {
                            FTPill(title: draft.uploading ? "업로드 중..." : "이미지 추가", height: 34) { FTHaptic.tap(); Task { await draft.addPhotos() } }.disabled(draft.uploading)
                        }
                    }
                    if !draft.photos.isEmpty { CommunityPhotoStrip(draft: draft, side: 88) }
                }
                if post.poll != nil { poll }
                let text = message.isEmpty ? draft.message : message
                if !text.isEmpty { Text(text).ft(14, .semibold, .ftRed, lh: 1.45).transition(.opacity) }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { cancel() }
                FTButton("저장", loading: saving, enabled: !draft.uploading) { save() }
            }
        }
        .onAppear { if draft.photos.isEmpty { draft.photos = post.images.map { .init(url: $0, state: .done) } } }
        .interactiveDismissDisabled(changed)
    }

    private var poll: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("투표 선택지").ft(15, .semibold, .ftInk2)
            ForEach($options) { $option in
                HStack(spacing: 8) {
                    TextField("", text: $option.text, prompt: Text("선택지").font(.ft(16)).foregroundStyle(Color.ftMute)).font(.ft(16)).foregroundStyle(Color.ftInk)
                        .onChange(of: option.text) { _, next in if next.count > 80 { option.text = String(next.prefix(80)) } }
                    if options.count > 2 {
                        Button { FTHaptic.tap(); withAnimation(.ftSpring) { options.removeAll { $0.id == option.id } } } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .black)).foregroundStyle(Color.ftSub).frame(width: 24, height: 24).background(Color.ftLine, in: Circle()).contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(FTPress(scale: 0.9))
                        .accessibilityLabel("선택지 빼기")
                    }
                }
                .padding(.leading, 14).padding(.trailing, 10).frame(height: 48)
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1) }
            }
            if options.count < 4 {
                Button { FTHaptic.tap(); withAnimation(.ftSpring) { options.append(Option(text: "")) } } label: {
                    Text("선택지 추가").ft(14.5, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44)
                        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftDash, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }.contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.98))
            }
            Text("선택지를 삭제하면 그 선택지에 담긴 표도 함께 사라집니다.").ft(13, .regular, .ftHint, lh: 1.5)
        }
    }

    private var changed: Bool {
        title != post.title || content != post.content || (!draft.photos.isEmpty || !post.images.isEmpty) && draft.photos.compactMap(\.url) != post.images
            || options.map(\.text) != (post.poll?.options.map(\.text) ?? [])
    }
    private func cancel() {
        guard changed else { close(nil); return }
        Task { if await FTDialog.ask("수정을 그만할까요?", "바꾼 내용은 저장되지 않아요.", ok: "그만하기", cancel: "계속 쓰기") { close(nil) } }
    }
    private func fail(_ text: String) { FTHaptic.error(); withAnimation(.ftSnappy) { message = text } }

    private func save() {
        let t = CommunityText.trim(title), c = CommunityText.trim(content)
        message = ""
        guard !t.isEmpty, !c.isEmpty else { return fail("제목과 내용을 입력해주세요.") }
        let filled = options.filter { !CommunityText.trim($0.text).isEmpty }
        if post.poll != nil, filled.count < 2 { return fail("투표 선택지는 2개 이상 입력해주세요.") }
        if draft.photos.contains(where: { $0.state == .failed }) { return fail("이미지 업로드에 실패했습니다.") }
        saving = true
        var body: [String: Any] = ["title": t, "content": c, "imageUrls": draft.photos.compactMap(\.url)]
        if post.poll != nil {
            body["pollOptions"] = filled.map { o in
                var row: [String: Any] = ["text": CommunityText.trim(o.text)]
                if let id = o.server { row["id"] = id }
                return row
            }
        }
        Task {
            defer { saving = false }
            do {
                try await FTAPI.patch("/community/posts/\(post.id)", body)
                if let j = try? await FTAPI.get("/community/posts/\(post.id)", fresh: true) { CommunityStore.shared.take(j.post, detail: true) }
                FTHaptic.success()
                close { FTToast.show("게시글을 수정했어요") }
            } catch { if let text = error.ftMessage { fail(text) } }
        }
    }
}
