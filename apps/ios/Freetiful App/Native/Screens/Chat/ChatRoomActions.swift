import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 답장 · 고치기 · + 시트에서 하는 일
extension ChatRoomController {
    func reply(to m: ChatMessage) {
        let type = m.json["type"] as? String ?? "text"
        let r = ChatMessage.Reply(id: m.id, content: ChatText.reply(type: type, content: m.content), senderId: m.senderId, type: type)
        bar.setMode(.reply(r, name: m.senderId == model.thread.me ? "나" : model.partnerName))
    }
    func edit(_ m: ChatMessage) { bar.setMode(.edit(id: m.id, text: m.content)) }

    private var ready: Bool {
        if model.thread.isPending { FTToast.show("채팅방을 준비 중입니다. 잠시 후 다시 시도해주세요", error: true); return false }
        return true
    }

    func openAttach() {
        guard ready else { return }
        view.endEditing(true)
        let thread = model.thread
        FTDialog.present { [weak self] close in
            ChatAttachSheet(isPro: thread.isPro) { act in
                close {
                    guard let self else { return }
                    switch act {
                    case .send(let list): thread.send(media: list)
                    case .camera: self.openCamera()
                    case .album: Task { thread.send(media: await FTPhotos.pick(limit: 10, videos: true)) }
                    case .stickers: self.openStickers()
                    case .place: self.openPlace()
                    case .quote: self.model.writeQuote()
                    case .voice: self.startRecording()
                    case .file: self.openFiles()
                    case .phrases: self.openPhrases()
                    }
                }
            }
        }
    }

    func openStickers() {
        guard ready else { return }
        view.endEditing(true)
        FTDialog.present { [model] close in ChatStickerSheet { path in model.thread.sendSticker(path); close(nil) } }
    }

    private func openCamera() {
        FTDialog.present { [model] close in
            FTSheet("카메라", inset: 0) {
                VStack(spacing: 0) {
                    FTSheetRow("사진 촬영", icon: "icon-chat-attach-camera") { close { Task { if let one = await FTPhotos.camera() { model.thread.send(media: [one]) } } } }
                    FTSheetRow("동영상 촬영", icon: "icon-chat-attach-video") { close { Task { if let one = await ChatMovieCamera.take() { model.thread.send(media: [one]) } } } }
                }
            }
        }
    }

    private func openPlace() {
        FTDialog.present(large: true) { [model] close in
            ChatPlaceSheet { place in
                do {
                    try await model.thread.sendPlace(name: place.name, address: place.address, lat: place.lat, lng: place.lng)
                    close { FTToast.show("장소를 보냈어요") }
                    return true
                } catch {
                    if ChatGuard.show(error) { return false }
                    FTToast.show("위치 전송 실패\(error.ftMessage.map { " (\($0))" } ?? "") · 잠시 후 다시 시도해 주세요", error: true)
                    return false
                }
            }
        }
    }

    private func openPhrases() {
        FTDialog.present(large: true) { [weak self] close in
            ChatPhraseSheet { text in
                close {
                    guard let self else { return }
                    let now = self.bar.text
                    self.bar.text = now.isEmpty ? text : now + (now.hasSuffix("\n") || now.hasSuffix(" ") ? "" : " ") + text
                    self.bar.field.becomeFirstResponder()
                }
            }
        }
    }

    // MARK: 파일

    private func openFiles() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.overrideUserInterfaceStyle = .light
        let hand = ChatFileHand { [model] urls in
            for url in urls {
                let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                model.thread.send(file: url, name: url.lastPathComponent, mime: UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream", bytes: bytes)
            }
        }
        picker.delegate = hand
        objc_setAssociatedObject(picker, &ChatFileHand.key, hand, .OBJC_ASSOCIATION_RETAIN)
        (FTNav.shared.top ?? self).present(picker, animated: true)
    }
}

private final class ChatFileHand: NSObject, UIDocumentPickerDelegate {
    static var key: UInt8 = 0
    private let done: ([URL]) -> Void
    init(_ done: @escaping ([URL]) -> Void) { self.done = done }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done(urls) }
}

extension ChatRoomModel {
    /// 답장이 가리키는 글로 — 아직 안 받은 옛 글이면 조금 더 받아 본다
    func find(_ id: String) async {
        for _ in 0..<6 where thread.message(id) == nil && thread.hasMore { guard await thread.loadOlder() else { break } }
        guard thread.message(id) != nil else { FTToast.show("이 메시지는 불러오지 못했어요"); return }
        stage?.jump(to: id)
    }
}
