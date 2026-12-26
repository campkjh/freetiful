import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 고른 사진 · 영상 한 개
struct FTPicked: Identifiable {
    let id = UUID()
    /// 미리보기(사진은 올릴 크기 그대로 · 영상은 첫 장면)
    var image: UIImage
    /// 올릴 JPEG(영상이면 비어 있다 — fileURL 을 올린다)
    var data = Data()
    var name = "photo.jpg"
    var mime = "image/jpeg"
    var isVideo = false
    var fileURL: URL?
    var seconds: Double = 0
    var bytes: Int = 0

    var dataURL: String { "data:\(mime);base64,\(data.base64EncodedString())" }
}

/// 사진 고르기 · 찍기 · 줄이기. 보관함은 시스템 고르기 창이라 권한을 묻지 않는다.
///   let picked = await FTPhotos.pick(limit: 5)          // 보관함
///   let one = await FTPhotos.choose()                   // '사진 찍기 | 보관함' 물어보고 한 장
@MainActor
enum FTPhotos {
    /// 보관함에서 고르기(고른 차례대로). 못 읽은 것은 빠진다
    static func pick(limit: Int = 1, videos: Bool = false, onlyVideos: Bool = false, maxSide: CGFloat = 1600) async -> [FTPicked] {
        guard limit > 0, let top = FTNav.shared.top else { return [] }
        var config = PHPickerConfiguration()
        config.selectionLimit = limit
        config.selection = .ordered
        config.filter = onlyVideos ? .videos : videos ? .any(of: [.images, .videos]) : .images
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.overrideUserInterfaceStyle = .light
        let providers: [NSItemProvider] = await withCheckedContinuation { done in
            let delegate = PickerDelegate { done.resume(returning: $0) }
            picker.delegate = delegate
            picker.presentationController?.delegate = delegate
            objc_setAssociatedObject(picker, &key, delegate, .OBJC_ASSOCIATION_RETAIN)
            top.present(picker, animated: true)
        }
        guard !providers.isEmpty else { return [] }
        var out: [FTPicked] = []
        for provider in providers {
            if let one = await load(provider, maxSide: maxSide) { out.append(one) }
        }
        if out.count < providers.count { FTToast.show("읽지 못한 파일이 있어요", error: true) }
        return out
    }

    /// 사진 찍기
    static func camera(maxSide: CGFloat = 1600) async -> FTPicked? {
        guard UIImagePickerController.isSourceTypeAvailable(.camera), let top = FTNav.shared.top else {
            FTToast.show("이 기기에서는 카메라를 쓸 수 없어요", error: true)
            return nil
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            if await FTDialog.ask("카메라 권한이 필요해요", "설정에서 카메라를 켜 주세요", ok: "설정 열기", cancel: "닫기"), let url = URL(string: UIApplication.openSettingsURLString) {
                await UIApplication.shared.open(url)
            }
            return nil
        }
        let shot: UIImage? = await withCheckedContinuation { done in
            let camera = UIImagePickerController()
            camera.sourceType = .camera
            let delegate = CameraDelegate { done.resume(returning: $0) }
            camera.delegate = delegate
            objc_setAssociatedObject(camera, &key, delegate, .OBJC_ASSOCIATION_RETAIN)
            camera.modalPresentationStyle = .fullScreen
            top.present(camera, animated: true)
        }
        guard let shot else { return nil }
        return picked(shot, maxSide: maxSide)
    }

    /// '사진 찍기 | 보관함에서 고르기' 를 묻고 고른다(카메라가 없으면 바로 보관함)
    static func choose(limit: Int = 1, maxSide: CGFloat = 1600) async -> [FTPicked] {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return await pick(limit: limit, maxSide: maxSide) }
        let way: Int = await withCheckedContinuation { done in
            // 고른 값은 먼저 적어 두고 창이 다 내려간 뒤 돌려준다(내려가는 창 위에는 고르는 창이 뜨지 못한다)
            var way = 0, answered = false
            FTDialog.present(onDismiss: {
                guard !answered else { return }
                answered = true
                done.resume(returning: way)
            }) { close in
                FTSheet("사진을 어떻게 올릴까요?", inset: 0) {
                    VStack(spacing: 0) {
                        FTSheetRow("보관함에서 고르기", icon: "tm-TossPicture") { way = 1; close(nil) }
                        FTSheetRow("사진 찍기", icon: "tm-TossCamera") { way = 2; close(nil) }
                    }
                }
            }
        }
        switch way {
        case 1: return await pick(limit: limit, maxSide: maxSide)
        case 2: return await camera(maxSide: maxSide).map { [$0] } ?? []
        default: return []
        }
    }

    /// 줄여서 JPEG 로(웹 compressImageForUpload 와 같은 값: 긴 변 1600 · 0.85)
    nonisolated static func picked(_ image: UIImage, maxSide: CGFloat = 1600, quality: CGFloat = 0.85, name: String = "photo.jpg") -> FTPicked? {
        let small = shrink(image, maxSide: maxSide)
        guard let data = small.jpegData(compressionQuality: quality) else { return nil }
        return FTPicked(image: small, data: data, name: name, bytes: data.count)
    }

    nonisolated static func shrink(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        let k = min(1, maxSide / max(w, h, 1))
        guard k < 1 || image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: (w * k).rounded(), height: (h * k).rounded()), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: CGSize(width: w * k, height: h * k)))
            image.draw(in: CGRect(x: 0, y: 0, width: w * k, height: h * k))
        }
    }

    // MARK: 읽기

    private static func load(_ provider: NSItemProvider, maxSide: CGFloat) async -> FTPicked? {
        let base = (provider.suggestedName ?? "photo").replacingOccurrences(of: "/", with: "-")
        if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
            guard let url = await copy(provider, UTType.movie) else { return nil }
            return await video(url, name: base)
        }
        // 파일에서 바로 줄여 읽는다 — 큰 사진 여러 장도 메모리를 안 먹고, HEIC · 회전도 시스템이 풀어 준다
        if let url = await copy(provider, UTType.image) {
            defer { try? FileManager.default.removeItem(at: url) }
            if let image = await Task.detached(priority: .userInitiated, operation: { downsample(url, maxSide: maxSide) }).value,
               let data = image.jpegData(compressionQuality: 0.85) {
                return FTPicked(image: image, data: data, name: base + ".jpg", bytes: data.count)
            }
        }
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        let image: UIImage? = await withCheckedContinuation { done in
            provider.loadObject(ofClass: UIImage.self) { value, _ in done.resume(returning: value as? UIImage) }
        }
        return image.flatMap { picked($0, maxSide: maxSide, name: base + ".jpg") }
    }

    /// 영상 파일 → 첫 장면 · 길이까지
    static func video(_ url: URL, name: String) async -> FTPicked? {
        let asset = AVURLAsset(url: url)
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 1200, height: 1200)
        let first = try? await maker.image(at: .zero).image
        let seconds = (try? await asset.load(.duration))?.seconds ?? 0
        let ext = url.pathExtension.lowercased()
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return FTPicked(image: first.map { UIImage(cgImage: $0) } ?? UIImage(), name: name + "." + (ext.isEmpty ? "mov" : ext),
                        mime: UTType(filenameExtension: ext)?.preferredMIMEType ?? "video/quicktime", isVideo: true, fileURL: url,
                        seconds: seconds.isFinite ? seconds : 0, bytes: size)
    }

    private static func copy(_ provider: NSItemProvider, _ type: UTType) async -> URL? {
        await withCheckedContinuation { done in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { done.resume(returning: nil); return }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("picked", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let to = dir.appendingPathComponent(UUID().uuidString + "." + (url.pathExtension.isEmpty ? "dat" : url.pathExtension))
                do { try FileManager.default.copyItem(at: url, to: to); done.resume(returning: to) } catch { done.resume(returning: nil) }
            }
        }
    }

    nonisolated static func downsample(_ url: URL, maxSide: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxSide]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private static var key: UInt8 = 0

    private final class PickerDelegate: NSObject, PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
        private var done: (([NSItemProvider]) -> Void)?
        init(_ done: @escaping ([NSItemProvider]) -> Void) { self.done = done }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            finish(results.map(\.itemProvider))
        }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish([]) }
        private func finish(_ value: [NSItemProvider]) { done?(value); done = nil }
    }

    private final class CameraDelegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private var done: ((UIImage?) -> Void)?
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            picker.dismiss(animated: true)
            finish(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true); finish(nil) }
        private func finish(_ value: UIImage?) { done?(value); done = nil }
    }
}

/// 시트 안 고르는 줄 — 아이콘 · 글 · (고름 표시)
struct FTSheetRow: View {
    let title: String
    var sub: String?
    var icon: String?
    var symbol: String?
    var on: Bool
    let action: () -> Void
    init(_ title: String, sub: String? = nil, icon: String? = nil, symbol: String? = nil, on: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.sub = sub; self.icon = icon; self.symbol = symbol; self.on = on; self.action = action
    }
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 14) {
                if let icon { FTIcon(icon, 24, .ftInk3) }
                else if let symbol { Image(systemName: symbol).font(.system(size: 19, weight: .medium)).foregroundStyle(Color.ftInk3).frame(width: 24) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).ft(17, on ? .semibold : .medium, on ? .ftBlue : .ftInk)
                    if let sub { Text(sub).ft(14, .regular, .ftHint) }
                }
                Spacer(minLength: 8)
                if on { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ftBlue) }
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 56)
        }
        .buttonStyle(FTRowPress())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
