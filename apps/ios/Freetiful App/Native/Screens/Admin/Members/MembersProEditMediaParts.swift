import SwiftUI
import UniformTypeIdentifiers

/// 사진 — 누르면 대표, 길게 눌러 끌면 순서. 대표는 사진을 따라간다
struct MbPhotoGrid: View {
    let edit: MbProEdit
    @Binding var form: MbProForm
    let look: () -> Void
    @State private var held: String?

    var body: some View {
        AdSec("사진", count: "\(form.photos.count)/\(MbProForm.mostPhotos)", help: "누르면 대표 사진이 되고, 길게 눌러 끌면 순서가 바뀌어요. 대표 사진은 프로필과 채팅에도 쓰여요.") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Array(form.photos.enumerated()), id: \.element) { i, src in cell(src, i) }
                if form.photos.count < MbProForm.mostPhotos {
                    Button { Task { await edit.addPhotos(); look() } } label: {
                        VStack(spacing: 4) {
                            if edit.adding { ProgressView() } else { Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.ftSub) }
                            Text(edit.adding ? "올리는 중" : "더하기").ft(12, .semibold, .ftSub)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(1, contentMode: .fit)
                        .ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress()).disabled(edit.adding).accessibilityLabel("사진 더하기")
                }
            }
        }
    }

    private func cell(_ src: String, _ i: Int) -> some View {
        let main = i == form.main, shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button { if !main { FTHaptic.select(); withAnimation(.ftSnappy) { form.main = i }; look() } } label: {
            Color.ftFill.aspectRatio(1, contentMode: .fit)
                .overlay { FTImage(src, side: 130, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.ftBlue, lineWidth: 2.5).opacity(main ? 1 : 0) }
                .overlay(alignment: .bottomLeading) {
                    if main { Text("대표").ft(11, .bold, .white).padding(.horizontal, 7).frame(height: 20).background(Color.ftBlue, in: Capsule()).padding(6).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                }
        }
        .buttonStyle(FTPress())
        .contentShape(.dragPreview, shape)
        .opacity(held == src ? 0.35 : 1)
        .onDrag {
            held = src
            FTHaptic.press()
            let bag = Carried(object: src as NSString)
            bag.ended = { withAnimation(.easeOut(duration: 0.15)) { held = nil } }
            return bag
        }
        .onDrop(of: [.text], delegate: Move(src: src, held: $held) { from in
            guard let to = form.photos.firstIndex(of: src) else { return }
            FTHaptic.select()
            edit.movePhoto(from, to: to)
        })
        .accessibilityLabel(main ? "\(i + 1)번째 사진, 대표" : "\(i + 1)번째 사진, 눌러서 대표로")
        .accessibilityAction(named: "앞으로") { edit.movePhoto(src, to: i - 1) }
        .accessibilityAction(named: "뒤로") { edit.movePhoto(src, to: i + 1) }
        .overlay(alignment: .topTrailing) {
            Button { FTHaptic.tap(); edit.removePhoto(src); look() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).frame(width: 22, height: 22).ftPhotoGlass(.black.opacity(0.5), in: Circle()).padding(5).contentShape(Rectangle())
            }
            .buttonStyle(FTPress()).accessibilityLabel("\(i + 1)번째 사진 빼기")
        }
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }

    /// 칸 밖에 놓거나 끌기가 취소돼도 흐린 채로 남지 않게 — 짐이 버려질 때 끝난 것으로 본다
    private final class Carried: NSItemProvider, @unchecked Sendable {
        var ended: (() -> Void)?
        deinit { if let ended { DispatchQueue.main.async(execute: ended) } }
    }
    /// 끌고 지나가는 칸으로 바로 옮긴다
    private struct Move: DropDelegate {
        let src: String
        @Binding var held: String?
        let move: (String) -> Void
        func validateDrop(info: DropInfo) -> Bool { held != nil }
        func dropEntered(info: DropInfo) { if let held, held != src { move(held) } }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
        func performDrop(info: DropInfo) -> Bool { held = nil; return true }
    }
}

/// 소개 영상 — 유튜브에서 찾기 · 영상 파일 · 주소
struct MbVideoList: View {
    let edit: MbProEdit
    @Binding var form: MbProForm
    let look: () -> Void
    @State private var url = ""
    @State private var finding = false
    @Environment(\.ftNav) private var nav

    var body: some View {
        AdSec("소개 영상") {
            VStack(spacing: 10) {
                ForEach(form.videos, id: \.self) { v in
                    row(v).transition(.offset(y: 8).combined(with: .opacity))
                }
                FTButton("유튜브에서 찾기", .secondary) { ftHideKeyboard(); finding = true }
                FTButton(sendText, .secondary, enabled: edit.sending == nil) { ftHideKeyboard(); Task { await edit.uploadVideo(); look() } }
                    .contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: edit.sending)
                FTField(nil, "영상 주소 붙여 넣기", text: $url, keyboard: .URL, content: .URL, onSubmit: add)
                    .onChange(of: url) { was, now in if now.count > was.count + 8, FTVideo.youtube(now) != nil { add() } }
            }
        }
        .ftSheet(isPresented: $finding, large: true, onDismiss: look) { MbYouTubeSheet(edit: edit) }
    }
    private var sendText: String { edit.sending.map { $0 < 1 ? "올리는 중 \(Int($0 * 100))%" : "마무리하는 중" } ?? "영상 파일 올리기" }
    private func add() { if edit.addVideo(url) { url = ""; look() } }

    private func row(_ v: String) -> some View {
        let tube = FTVideo.youtube(v)
        return HStack(spacing: 12) {
            Button { if let to = FTAPI.asset(v) { nav.open(to.absoluteString) } } label: {
                HStack(spacing: 12) {
                    MbVideoThumb(src: v, tube: tube).frame(width: 96, height: 54).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tube == nil ? "올린 영상" : "유튜브").ft(15, .semibold, .ftInk)
                        Text(v.replacingOccurrences(of: "^https?://(www\\.)?", with: "", options: .regularExpression)).ft(13, .medium, .ftSub).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.985))
            Button { FTHaptic.tap(); withAnimation(.ftSpring) { form.videos.removeAll { $0 == v } }; look() } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ftSub).frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(FTPress()).accessibilityLabel("이 영상 빼기")
        }
    }
}
private struct MbVideoThumb: View {
    let src: String
    let tube: String?
    @State private var first: UIImage?
    var body: some View {
        if let tube { FTImage("https://i.ytimg.com/vi/\(tube)/mqdefault.jpg", side: 100) } else {
            Color.ftInk2.overlay { if let first { Image(uiImage: first).resizable().scaledToFill().transition(.opacity) } }.clipped()
                .task { let got = await FTVideoFrame.of(src); withAnimation(.easeOut(duration: 0.2)) { first = got } }
        }
    }
}

/// 유튜브에서 찾기 — 채널을 고르고, 영상을 눌러 넣거나 뺀다
private struct MbYouTubeSheet: View {
    private struct Item: Identifiable { let id: String, title: String, desc: String, thumb: String
        init?(_ j: J) { guard let id = j.id.text else { return nil }; self.id = id; title = j.title.str; desc = j.description.str; thumb = j.thumbnail.str } }
    let edit: MbProEdit
    @State private var query = ""
    /// 마지막으로 찾은 말
    @State private var asked = ""
    @State private var channels: [Item]?
    @State private var channel: Item?
    @State private var clips: [Item]?
    @State private var busy = false
    @State private var bad = false
    @Environment(\.ftDismissSheet) private var dismiss

    private var picked: Set<String> { Set((edit.form?.videos ?? []).compactMap(FTVideo.youtube)) }

    var body: some View {
        FTSheet("유튜브에서 찾기") {
            VStack(alignment: .leading, spacing: 16) {
                FTSearchField("채널 이름", text: $query, autofocus: true) { Task { await find() } }
                Group {
                    if busy { VStack(spacing: 10) { ForEach(0..<4, id: \.self) { _ in FTSkeleton(nil, 56, radius: 12) } } }
                    else if bad { note("유튜브에서 답을 받지 못했어요", "잠시 뒤 다시 찾아 주세요") }
                    else if let channel { clipList(channel) }
                    else if let channels, !channels.isEmpty { VStack(spacing: 0) { ForEach(channels) { row($0) } } }
                    else if channels != nil { note("그런 이름의 채널이 없어요", nil) }
                    else { note("채널 이름으로 찾아보세요", "채널을 고르면 올린 영상이 나와요") }
                }
                .transition(.opacity)
            }
        } footer: { FTButton("다 골랐어요") { dismiss() } }
        // 치고 잠깐 쉬면 찾는다
        .task(id: query) { try? await Task.sleep(for: .milliseconds(450)); if !Task.isCancelled { await find() } }
    }
    private func note(_ title: String, _ desc: String?) -> some View { FTEmpty(title, desc, paper: title.hasSuffix("없어요") ? 64 : 0).frame(maxWidth: .infinity, minHeight: 200) }

    private func row(_ c: Item) -> some View {
        Button { Task { await enter(c) } } label: {
            HStack(spacing: 12) {
                FTImage(c.thumb, side: 44).frame(width: 44, height: 44).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).ft(16, .semibold, .ftInk).lineLimit(1)
                    if !c.desc.isEmpty { Text(c.desc).ft(13, .medium, .ftSub).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
            }
            .padding(.vertical, 10)
        }
        .buttonStyle(FTRowPress())
    }
    @ViewBuilder private func clipList(_ c: Item) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(c.title).ft(16, .bold, .ftInk).lineLimit(1)
                Spacer(minLength: 8)
                Button { withAnimation(.easeOut(duration: 0.2)) { channel = nil; clips = nil } } label: { Text("채널 다시 고르기").ft(14, .semibold, .ftBlueDeep).padding(.vertical, 8).contentShape(Rectangle()) }.buttonStyle(FTPress())
            }
            if let clips, clips.isEmpty { note("이 채널에는 영상이 없어요", nil) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 16) { ForEach(clips ?? []) { clip($0) } }
        }
    }
    private func clip(_ c: Item) -> some View {
        let on = picked.contains(c.id)
        return Button { FTHaptic.select(); edit.toggleYoutube(c.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color.ftFill.aspectRatio(16 / 9, contentMode: .fit).overlay { FTImage(c.thumb, side: 220) }
                    .overlay { if on { Color.ftBlue.opacity(0.18) } }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftBlue, lineWidth: 2.5).opacity(on ? 1 : 0) }
                    .overlay(alignment: .topTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).symbolRenderingMode(.palette).foregroundStyle(.white, Color.ftBlue).padding(7).transition(.scale.combined(with: .opacity)) } }
                Text(c.title).ft(14, .medium, .ftInk2, lh: 1.4).lineLimit(2).multilineTextAlignment(.leading)
            }
            .animation(.ftSnappy, value: on)
        }
        .buttonStyle(FTPress())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func ask(_ q: FTAPI.Query, _ key: String) async -> [Item] {
        withAnimation(.easeOut(duration: 0.15)) { busy = true; bad = false }
        defer { withAnimation(.easeOut(duration: 0.2)) { busy = false } }
        do { return try await FTAPI.get("/api/youtube", q)[key].arr.compactMap(Item.init) } catch {
            // 다시 찾을 수 있게 비워 둔다. 더 치느라 끊긴 것은 실패가 아니다
            asked = ""
            if !Task.isCancelled { bad = true }
            return []
        }
    }
    private func find() async {
        let q = query.mbTrim
        guard q != asked else { return }
        asked = q; channel = nil; clips = nil
        let got = q.isEmpty ? nil : await ask(["action": "searchChannels", "q": q], "channels")
        if asked == q { channels = got }
    }
    private func enter(_ c: Item) async {
        ftHideKeyboard()
        channel = c; clips = nil
        clips = await ask(["action": "channelVideos", "channelId": c.id], "videos")
    }
}
