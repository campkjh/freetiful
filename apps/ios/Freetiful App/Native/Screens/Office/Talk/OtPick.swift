import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// 보낼 파일 고르기 — 원본 그대로 올린다(앨범의 HEIC 만 어느 기기에서나 열리게 JPEG 로)
@MainActor
enum OtPick {
    private static var key: UInt8 = 0
    /// 사진 한 장의 긴 변 — 아이폰 사진 원본(4032)이 줄지 않는 크기
    private static let side: CGFloat = 4096

    /// 앨범에서 — 사진 · 동영상 열 개까지
    static func album(limit: Int = OtLimit.filesAtOnce, only: PHPickerFilter = .any(of: [.images, .videos])) async -> [OtUpload] {
        guard let top = FTNav.shared.top else { return [] }
        var config = PHPickerConfiguration()
        config.selectionLimit = limit
        config.selection = .ordered
        config.filter = only
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.overrideUserInterfaceStyle = .light
        let found: [NSItemProvider] = await withCheckedContinuation { done in
            let hand = AlbumHand { done.resume(returning: $0) }
            picker.delegate = hand
            picker.presentationController?.delegate = hand
            objc_setAssociatedObject(picker, &key, hand, .OBJC_ASSOCIATION_RETAIN)
            top.present(picker, animated: true)
        }
        var out: [OtUpload] = []
        for p in found { if let one = await read(p) { out.append(one) } }
        if out.count < found.count { ofToast("읽지 못한 파일이 있어요", error: true) }
        return out
    }
    /// + 판의 최근 사진 줄에서 고른 것
    static func read(_ items: [PhotosPickerItem]) async -> [OtUpload] {
        var out: [OtUpload] = []
        for item in items {
            let movie = item.supportedContentTypes.contains { $0.conforms(to: .movie) } && !item.supportedContentTypes.contains { $0.conforms(to: .image) }
            let url = movie ? try? await item.loadTransferable(type: Movie.self)?.url : try? await item.loadTransferable(type: Photo.self)?.url
            if let url, let one = await upload(url) { out.append(one) }
            else if !movie, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data), let p = FTPhotos.picked(image, maxSide: side, quality: 0.88) { out.append(OtUpload(p)) }
        }
        if out.count < items.count { ofToast("읽지 못한 파일이 있어요", error: true) }
        return out
    }
    static func camera() async -> [OtUpload] { await FTPhotos.camera(maxSide: side).map { [OtUpload($0)] } ?? [] }

    /// 파일 앱에서
    static func files(many: Bool = true) async -> [OtUpload] {
        guard let top = FTNav.shared.top else { return [] }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = many
        picker.overrideUserInterfaceStyle = .light
        let urls: [URL] = await withCheckedContinuation { done in
            let hand = FileHand { done.resume(returning: $0) }
            picker.delegate = hand
            objc_setAssociatedObject(picker, &key, hand, .OBJC_ASSOCIATION_RETAIN)
            top.present(picker, animated: true)
        }
        var out: [OtUpload] = []
        for url in urls { if let one = await upload(url) { out.append(one) } }
        return out
    }

    /// 문서 스캔 — 한 장이면 사진, 여러 장이면 PDF 한 개
    static func scan() async -> [OtUpload] {
        guard VNDocumentCameraViewController.isSupported, let top = FTNav.shared.top else { return await camera() }
        let camera = VNDocumentCameraViewController()
        let pages: [UIImage] = await withCheckedContinuation { done in
            let hand = ScanHand { done.resume(returning: $0) }
            camera.delegate = hand
            objc_setAssociatedObject(camera, &key, hand, .OBJC_ASSOCIATION_RETAIN)
            camera.modalPresentationStyle = .fullScreen
            top.present(camera, animated: true)
        }
        let name = "스캔 " + FTDate.text(Date(), "yyyy-MM-dd HHmm")
        guard pages.count > 1 else { return pages.first.flatMap { FTPhotos.picked($0, maxSide: 3000, quality: 0.85, name: name + ".jpg") }.map { [OtUpload($0)] } ?? [] }
        let data = await Task.detached(priority: .userInitiated) {
            UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { ctx in
                for page in pages {
                    let small = FTPhotos.shrink(page, maxSide: 2200), k = 595 / max(small.size.width, 1), box = CGRect(x: 0, y: 0, width: 595, height: (small.size.height * k).rounded())
                    ctx.beginPage(withBounds: box, pageInfo: [:])
                    (small.jpegData(compressionQuality: 0.8).flatMap(UIImage.init(data:)) ?? small).draw(in: box)
                }
            }
        }.value
        return [OtUpload(name: name + ".pdf", mime: "application/pdf", size: data.count, image: nil, source: .data(data))]
    }

    // MARK: 읽기

    /// 기기에 있는 파일 하나 → 올릴 것(사진은 크기, 동영상은 첫 장면 · 길이까지)
    static func upload(_ url: URL, name: String? = nil) async -> OtUpload? {
        let type = UTType(filenameExtension: url.pathExtension), name = name ?? url.lastPathComponent
        guard let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int else { return nil }
        if type?.conforms(to: .movie) == true, let v = await FTPhotos.video(url, name: name) {
            return OtUpload(name: name, mime: v.mime, size: size, image: v.image, source: .file(url), pixels: CGSize(width: v.image.size.width * v.image.scale, height: v.image.size.height * v.image.scale), seconds: v.seconds > 0 ? v.seconds : nil)
        }
        let mime = type?.preferredMIMEType ?? "application/octet-stream"
        guard type?.conforms(to: .image) == true, mime != "image/svg+xml" else { return OtUpload(name: name, mime: mime, size: size, image: nil, source: .file(url)) }
        let keep = ["image/jpeg", "image/png", "image/gif", "image/webp"].contains(mime), side = side
        guard let image = await Task.detached(priority: .userInitiated, operation: { FTPhotos.downsample(url, maxSide: keep ? 1600 : side) }).value else {
            return OtUpload(name: name, mime: mime, size: size, image: nil, source: .file(url))
        }
        if keep { return OtUpload(name: name, mime: mime, size: size, image: image, source: .file(url), pixels: pixels(url)) }
        guard let p = FTPhotos.picked(image, maxSide: side, quality: 0.88, name: (name as NSString).deletingPathExtension + ".jpg") else { return nil }
        return OtUpload(p)
    }
    /// 돌려 찍은 사진은 가로세로를 바꿔서
    private static func pixels(_ url: URL) -> CGSize? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let info = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = info[kCGImagePropertyPixelWidth] as? CGFloat, let h = info[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
        return (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
    }
    private static func read(_ p: NSItemProvider) async -> OtUpload? {
        let type: UTType = p.hasItemConformingToTypeIdentifier(UTType.movie.identifier) ? .movie : .image
        let url: URL? = await withCheckedContinuation { done in
            p.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in done.resume(returning: url.flatMap { try? keep($0) }) }
        }
        if let url { return await upload(url, name: p.suggestedName.map { ($0 as NSString).deletingPathExtension + "." + url.pathExtension }) }
        // 파일로 못 주는 사진(편집본 · 옮겨지는 중)은 그림으로 한 번 더
        guard type == .image else { return nil }
        let image: UIImage? = await withCheckedContinuation { done in _ = p.loadObject(ofClass: UIImage.self) { got, _ in done.resume(returning: got as? UIImage) } }
        return image.flatMap { FTPhotos.picked($0, maxSide: side, quality: 0.88) }.map(OtUpload.init)
    }
    /// 시스템이 준 파일은 곧 사라지니 옮겨 둔다(이름은 그대로)
    private nonisolated static func keep(_ url: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let to = dir.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: to)
        return to
    }

    private struct Movie: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { FileRepresentation(importedContentType: .movie) { Movie(url: try OtPick.keep($0.file)) } }
    }
    private struct Photo: Transferable {
        let url: URL
        static var transferRepresentation: some TransferRepresentation { FileRepresentation(importedContentType: .image) { Photo(url: try OtPick.keep($0.file)) } }
    }
    private final class AlbumHand: NSObject, PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
        private var done: (([NSItemProvider]) -> Void)?
        init(_ done: @escaping ([NSItemProvider]) -> Void) { self.done = done }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            let done = done
            self.done = nil
            picker.dismiss(animated: true) { done?(results.map(\.itemProvider)) }
        }
        func presentationControllerDidDismiss(_ c: UIPresentationController) { done?([]); done = nil }
    }
    private final class FileHand: NSObject, UIDocumentPickerDelegate {
        private var done: (([URL]) -> Void)?
        init(_ done: @escaping ([URL]) -> Void) { self.done = done }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done?(urls); done = nil }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { done?([]); done = nil }
    }
    private final class ScanHand: NSObject, VNDocumentCameraViewControllerDelegate {
        private var done: (([UIImage]) -> Void)?
        init(_ done: @escaping ([UIImage]) -> Void) { self.done = done }
        private func end(_ c: UIViewController, _ pages: [UIImage]) { let done = done; self.done = nil; c.dismiss(animated: true) { done?(pages) } }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) { end(c, (0..<scan.pageCount).map(scan.imageOfPage)) }
        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) { end(c, []) }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) { Task { @MainActor in ofToast("스캔하지 못했어요", error: true) }; end(c, []) }
    }
}
