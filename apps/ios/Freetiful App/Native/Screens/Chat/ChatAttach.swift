import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// + 시트 — 최근 사진 · 카메라 · 그 밖에 보낼 것
struct ChatAttachSheet: View {
    enum Act { case send([FTPicked]), camera, album, stickers, place, quote, voice, file, phrases }
    let isPro: Bool
    let run: (Act) -> Void
    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false
    /// 처음에는 시스템의 '사진에 비공개 접근' 안내가 이 줄 안에 뜬다 — 한 번 고르기 전까지는 '확인'이 잘리지 않게 높게
    @State private var tile: CGFloat = FTStore.bool("chat.galleryUsed") ? 88 : 120

    var body: some View {
        FTSheet(inset: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("최근 갤러리").ft(19, .bold)
                    Button { FTHaptic.tap(); run(.album) } label: {
                        HStack(spacing: 2) {
                            Text("전체보기").ft(14, .medium, .ftSub)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ftMute)
                        }
                        .frame(height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.96)).disabled(loading)
                    Spacer(minLength: 0)
                    Button { send() } label: {
                        ZStack {
                            Text("보내기\(picked.isEmpty ? "" : " \(picked.count)")").ft(15, .bold, picked.isEmpty ? Color(ft: 0xC4C9D0) : .white).monospacedDigit().contentTransition(.numericText()).opacity(loading ? 0 : 1)
                            if loading { ProgressView().tint(.white).controlSize(.small) }
                        }
                        .padding(.horizontal, 16).frame(height: 36).ftButtonGlass(picked.isEmpty ? Color.ftFill : .ftBlue, in: Capsule())
                    }
                    .buttonStyle(FTPress(scale: 0.95)).disabled(picked.isEmpty || loading)
                    .animation(.ftSnappy, value: picked.count)
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
                HStack(spacing: 8) {
                    Button { FTHaptic.tap(); run(.camera) } label: {
                        Image(uiImage: ChatGlyph.image("icon-chat-kr-camera", 30, .ftInk) ?? UIImage()).frame(width: 88, height: tile).ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.95)).accessibilityLabel("카메라").padding(.leading, 20)
                    // 시스템이 그려 주는 최근 사진 줄 — 사진첩 허락 없이도 보이고, 고른 것만 앱에 온다
                    PhotosPicker(selection: $picked, maxSelectionCount: 10, selectionBehavior: .continuousAndOrdered, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current) { EmptyView() }
                        .photosPickerStyle(.compact)
                        .photosPickerDisabledCapabilities([.search, .collectionNavigation, .stagingArea, .selectionActions])
                        .photosPickerAccessoryVisibility(.hidden, edges: .all)
                        .frame(height: tile)
                        .onChange(of: picked.isEmpty) { _, none in if !none { FTStore.set("chat.galleryUsed", true) } }
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, style: .continuous))
                }
                .disabled(loading)
                .modifier(ChatPopIn(index: 0, delay: 0.12))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 18) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { i, a in
                        Button { FTHaptic.tap(); run(a.act) } label: {
                            VStack(spacing: 7) {
                                Image(uiImage: ChatGlyph.image(a.icon, 28, UIColor(ft: a.color)) ?? UIImage()).frame(width: 58, height: 58).ftButtonGlass(Color(ft: 0xF4F5F7), in: Circle())
                                Text(a.title).ft(14, .regular, .ftInk3).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.95))
                        .modifier(ChatPopIn(index: i + 1, delay: 0.12))
                    }
                }
                .padding(.horizontal, 8).padding(.top, 24)
            }
        }
    }

    private var actions: [(title: String, icon: String, color: UInt32, act: Act)] {
        [("앨범", "icon-chat-kr-gallery", 0x4E5968, .album), ("이모티콘", "icon-chat-kr-emoji", 0x3182F6, .stickers), ("장소", "icon-chat-kr-pin", 0x15B86C, .place)]
            + (isPro ? [("견적서", "icon-chat-kr-quote", 0x3182F6, .quote)] : [])
            + [("음성", "icon-chat-kr-mic", 0x3182F6, .voice), ("파일", "chat-Document", 0x4E5968, .file), ("자주 쓰는 문구", "lu-FileText", 0x3182F6, .phrases)]
    }

    private func send() {
        guard !loading, !picked.isEmpty else { return }
        FTHaptic.tap()
        loading = true
        let items = picked
        Task {
            var out: [FTPicked] = []
            for item in items { if let one = await ChatPick.load(item) { out.append(one) } }
            if out.count < items.count { FTToast.show("읽지 못한 파일이 있어요", error: true) }
            loading = false
            run(.send(out))
        }
    }
}

/// 고른 사진 · 영상 읽기 — 파일로 받아 줄인다(큰 사진 여러 장도 메모리를 먹지 않게)
enum ChatPick {
    private struct Movie: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { FileRepresentation(importedContentType: .movie) { Movie(url: try ChatPick.keep($0.file)) } }
    }
    private struct Photo: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { FileRepresentation(importedContentType: .image) { Photo(url: try ChatPick.keep($0.file)) } }
    }
    fileprivate static func keep(_ url: URL) throws -> URL {
        let to = FileManager.default.temporaryDirectory.appendingPathComponent("chat-\(UUID().uuidString)." + (url.pathExtension.isEmpty ? "dat" : url.pathExtension))
        try FileManager.default.copyItem(at: url, to: to)
        return to
    }

    @MainActor
    static func load(_ item: PhotosPickerItem) async -> FTPicked? {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }), !item.supportedContentTypes.contains(where: { $0.conforms(to: .image) }) {
            guard let movie = try? await item.loadTransferable(type: Movie.self) else { return nil }
            return await FTPhotos.video(movie.url, name: "video")
        }
        guard let photo = try? await item.loadTransferable(type: Photo.self) else {
            // 파일로 못 주는 사진(편집본 · 옮겨지는 중)은 그림으로 한 번 더
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return nil }
            return FTPhotos.picked(image)
        }
        defer { try? FileManager.default.removeItem(at: photo.url) }
        let url = photo.url
        guard let image = await Task.detached(priority: .userInitiated, operation: { FTPhotos.downsample(url, maxSide: 1600) }).value else { return nil }
        return FTPhotos.picked(image)
    }
}

/// 동영상 찍기
@MainActor
enum ChatMovieCamera {
    private static var key: UInt8 = 0
    static func take() async -> FTPicked? {
        guard UIImagePickerController.isSourceTypeAvailable(.camera), let top = FTNav.shared.top else {
            FTToast.show("이 기기에서는 카메라를 쓸 수 없어요", error: true)
            return nil
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            if await FTDialog.ask("카메라 권한이 필요해요", "설정에서 카메라를 켜 주세요", ok: "설정 열기", cancel: "닫기"), let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
            return nil
        }
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        let file: URL? = await withCheckedContinuation { done in
            let camera = UIImagePickerController()
            camera.sourceType = .camera
            camera.mediaTypes = [UTType.movie.identifier]
            camera.videoQuality = .typeHigh
            let hand = Hand { done.resume(returning: $0) }
            camera.delegate = hand
            objc_setAssociatedObject(camera, &key, hand, .OBJC_ASSOCIATION_RETAIN)
            camera.modalPresentationStyle = .fullScreen
            top.present(camera, animated: true)
        }
        guard let file else { return nil }
        return await FTPhotos.video(file, name: "video")
    }

    private final class Hand: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let done: (URL?) -> Void
        init(_ done: @escaping (URL?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let kept = (info[.mediaURL] as? URL).flatMap { try? ChatPick.keep($0) }
            picker.dismiss(animated: true) { self.done(kept) }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) { self.done(nil) } }
    }
}

/// 이모티콘 — 누르면 바로 보낸다
struct ChatStickerSheet: View {
    static let paths = (1...12).map { "/images/chat-stickers/freeti/freeti-\($0).png" }
    let send: (String) -> Void
    var body: some View {
        FTSheet(inset: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Array(Self.paths.enumerated()), id: \.element) { i, path in
                    Button { FTHaptic.tap(); send(path) } label: {
                        FTImage(path, side: 96, fit: .fit, placeholder: .clear).aspectRatio(1, contentMode: .fit).padding(6).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.9))
                    .ftRise(Double(i) * 0.02, distance: 10)
                    .accessibilityLabel("프리티 이모티콘 \(i + 1)")
                }
            }
        }
    }
}
