import UIKit
import UniformTypeIdentifiers

/// 톡방의 맥 손짓 — 오른쪽 클릭 메뉴 · 파일 끌어 놓기 · 붙여넣기 · Esc · [+] 메뉴 · 검색 머리줄
@MainActor
final class MacRoomHands: NSObject, UIContextMenuInteractionDelegate, UIDropInteractionDelegate {
    private unowned let room: OtRoomController
    private var model: OtRoomModel { room.model }
    private let strip = UIView(), line = UIView(), drop = MacDropView()
    /// 큰 창에서는 방 이름이 방 위에(창 제목은 칸 이름) · 따로 띄운 창은 창 제목이 곧 방 이름
    private let caption = OtTitleView(frame: .zero)
    private var plusMenu: ChatMenuButton?

    init(_ room: OtRoomController) { self.room = room; super.init() }

    func attach() {
        room.feed.list.addInteraction(UIContextMenuInteraction(delegate: self))
        room.view.addInteraction(UIDropInteraction(delegate: self))
        room.bar.field.onPasteFiles = { [weak self] in self?.send($0) }
        room.bar.field.onPasteImages = { [weak self] in self?.paste($0) }
        room.bar.onReturn = { [weak self] in
            guard let self, let first = self.model.mentions.first else { return false }
            self.room.insert(mention: first.name, replacing: true)
            return true
        }
        room.titleView.field.layer.cornerRadius = 10
        room.titleView.field.clipsToBounds = true
        caption.isUserInteractionEnabled = false
        room.view.addSubview(caption)
        strip.backgroundColor = .white
        line.backgroundColor = .ftLine
        strip.addSubview(room.titleView)
        strip.addSubview(line)
        strip.isHidden = true
        drop.isHidden = true
        room.view.addSubview(strip)
        room.view.addSubview(drop)
    }
    /// 방이 열리면 바로 쓸 수 있게
    func entered() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.model.locked, self.room.view.window?.rootViewController?.presentedViewController == nil else { return }
            self.room.bar.field.becomeFirstResponder()
        }
    }

    // MARK: 머리줄(대화 검색 · 캡처)

    func name(_ title: String, _ count: Int?) { caption.show(title, count: count) }
    func lay(_ r: CGRect) {
        caption.isHidden = room.view.window == nil || room.view.window !== FTNav.shared.root?.viewIfLoaded?.window
        caption.frame = CGRect(x: r.minX + 16, y: 4, width: max(80, r.width - 190), height: 44)
        strip.frame = r
        room.titleView.frame = CGRect(x: 14, y: 0, width: r.width - 28, height: r.height)
        line.frame = CGRect(x: 0, y: r.height - 0.5, width: r.width, height: 0.5)
        drop.frame = CGRect(x: r.minX, y: r.minY, width: r.width, height: room.view.bounds.height - r.minY)
    }
    func head(_ on: Bool) {
        if on { strip.isHidden = false; strip.alpha = 0 }
        UIView.animate(withDuration: 0.2) { self.strip.alpha = on ? 1 : 0 } completion: { _ in self.strip.isHidden = self.strip.alpha == 0 }
    }

    // MARK: 자판

    var keys: [UIKeyCommand] {
        guard model.panel != nil || model.reply != nil || model.searching || model.picked != nil else { return [] }
        let k = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(OtRoomController.macEscape))
        k.wantsPriorityOverSystemBehavior = true
        return [k]
    }
    func escape() {
        if model.panel != nil { model.close(panel: true) }
        else if model.picked != nil { model.endCapture() }
        else if model.searching { model.closeSearch(); entered() }
        else { model.cancelReply() }
    }

    // MARK: 오른쪽 클릭

    func contextMenuInteraction(_ i: UIContextMenuInteraction, configurationForMenuAtLocation p: CGPoint) -> UIContextMenuConfiguration? {
        guard model.picked == nil, let list = i.view, let cell = room.feed.cell(at: list.convert(p, to: room.feed)) as? OtBubbleCell, let m = cell.box?.message, !m.pending, !m.failed else { return nil }
        switch cell.part(at: list.convert(p, to: cell.contentView)) {
        case .none, .face, .retry, .discard, .reactAdd, .share: return nil
        default: break
        }
        return UIContextMenuConfiguration(actionProvider: { [model] _ in OtMenus.bubble(m, model) })
    }

    // MARK: [+]

    func plus() {
        let from = room.bar.plusView
        plusMenu?.removeFromSuperview()
        let b = ChatMenuButton(frame: from.convert(from.bounds, to: room.view))
        b.menu = plusItems()
        b.onClose = { [weak self, weak b] in b?.removeFromSuperview(); if self?.plusMenu === b { self?.plusMenu = nil } }
        room.view.addSubview(b)
        plusMenu = b
        b.performPrimaryAction()
    }
    func plusItems() -> UIMenu {
        let model = model
        func row(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> UIAction { UIAction(title: title, image: ChatGlyph.image("of-" + icon, 18, OtColor.ink2)) { _ in run() } }
        func act(_ title: String, _ icon: String, _ a: OtPlusSheet.Act) -> UIAction { row(title, icon) { OtPlus.run(a, model) } }
        func part(_ rows: [UIMenuElement]) -> UIMenu { UIMenu(options: .displayInline, children: rows) }
        var ai = [act("푸리링 정리", "robot", .summary)]
        if !model.isDm { ai += [act("푸리링 이슈", "twinkle", .issues), act("계정정보", "key", .account)] }
        return UIMenu(children: [
            part([row("파일 보내기…", "file") { Task { model.send(files: await OtPick.files()) } }, act("사진 보관함에서…", "picture", .photo), act("최근에 보낸 파일 · 사내 파일함…", "folderCloud", .file)]),
            part([act("예약 메시지", "alarm", .schedule), act("책갈피", "bookmark", .bookmarks), act("공지", "loudspeaker", .notice)]),
            part([act("일정", "calendarCheck", .calendar), act("게시판", "board", .board), act("올라온 파일", "folderCloud", .files)]),
            part(ai),
            part([act("말풍선 캡처", "crop", .capture), act("날짜로 이동", "calendar31", .days), act("대화상대", "userTwo", .members)]),
        ])
    }

    // MARK: 끌어 놓기 · 붙여넣기

    func dropInteraction(_ i: UIDropInteraction, canHandle s: UIDropSession) -> Bool { s.localDragSession == nil && !model.locked && s.hasItemsConforming(toTypeIdentifiers: [UTType.item.identifier]) && !s.items.allSatisfy { $0.itemProvider.registeredTypeIdentifiers.allSatisfy { UTType($0)?.conforms(to: .text) == true || UTType($0)?.conforms(to: .url) == true && UTType($0)?.conforms(to: .fileURL) != true } } }
    func dropInteraction(_ i: UIDropInteraction, sessionDidEnter s: UIDropSession) { drop.show(true) }
    func dropInteraction(_ i: UIDropInteraction, sessionDidExit s: UIDropSession) { drop.show(false) }
    func dropInteraction(_ i: UIDropInteraction, sessionDidEnd s: UIDropSession) { drop.show(false) }
    func dropInteraction(_ i: UIDropInteraction, sessionDidUpdate s: UIDropSession) -> UIDropProposal { UIDropProposal(operation: .copy) }
    func dropInteraction(_ i: UIDropInteraction, performDrop s: UIDropSession) {
        drop.show(false)
        take(s.items.map(\.itemProvider))
    }
    func take(_ list: [NSItemProvider]) {
        Task {
            var files: [URL] = [], folders = 0
            for p in list { switch await Self.read(p) { case .file(let u): files.append(u); case .folder: folders += 1; case .none: break } }
            if folders > 0 { ofToast("폴더는 압축해서 보내 주세요", error: true) }
            else if files.isEmpty { ofToast("읽지 못한 파일이 있어요", error: true) }
            send(files)
        }
    }
    private enum Got { case file(URL), folder, none }
    /// 원래 자리에서 바로 읽어 이름을 지킨다. 자리를 안 알려 주는 것(브라우저 그림 · 메일 첨부)은 받아서 옮겨 둔다(곧 사라진다)
    private static func read(_ p: NSItemProvider) async -> Got {
        let types = p.registeredTypeIdentifiers.compactMap { UTType($0) }
        if types.contains(where: { $0.conforms(to: .folder) && !$0.conforms(to: .package) }) { return .folder }
        if types.contains(.fileURL), let url = await original(p) { return kind(url) }
        guard let type = types.first(where: { !$0.conforms(to: .url) }) else { return .none }
        let name = p.suggestedName
        return await withCheckedContinuation { done in
            p.loadInPlaceFileRepresentation(forTypeIdentifier: type.identifier) { url, inPlace, _ in
                guard let url else { return done.resume(returning: .none) }
                if inPlace { return done.resume(returning: kind(url)) }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("drop-\(UUID().uuidString)", isDirectory: true)
                let ext = url.pathExtension, plain = (name ?? "").replacingOccurrences(of: "/", with: "-")
                let full = plain.isEmpty ? url.lastPathComponent : ext.isEmpty || plain.lowercased().hasSuffix("." + ext.lowercased()) ? plain : "\(plain).\(ext)"
                let to = dir.appendingPathComponent(full)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                done.resume(returning: (try? FileManager.default.copyItem(at: url, to: to)) != nil ? .file(to) : .none)
            }
        }
    }
    private static func original(_ p: NSItemProvider) async -> URL? {
        await withCheckedContinuation { done in
            p.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }?.standardizedFileURL
                done.resume(returning: url.flatMap { $0.isFileURL && FileManager.default.isReadableFile(atPath: $0.path) ? $0 : nil })
            }
        }
    }
    nonisolated private static func kind(_ url: URL) -> Got {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey])
        return v?.isDirectory == true ? .folder : .file(url)
    }
    private func paste(_ images: [UIImage]) {
        let stamp = FTDate.text(Date(), "yyyy-MM-dd HHmmss")
        let picked = images.enumerated().compactMap { i, im in FTPhotos.picked(im, maxSide: 4096, quality: 0.92, name: images.count > 1 ? "붙여넣기 \(stamp) \(i + 1).jpg" : "붙여넣기 \(stamp).jpg") }.map(OtUpload.init)
        ask(picked, "그림 \(picked.count)장", nil)
    }
    func send(_ files: [URL]) {
        guard !files.isEmpty else { return }
        Task {
            var list: [OtUpload] = []
            for f in files { if let u = await OtPick.upload(f) { list.append(u) } }
            if list.count < files.count { ofToast("읽지 못한 파일이 있어요", error: true) }
            ask(list, files.count == 1 ? files[0].lastPathComponent : "파일 \(list.count)개", files.count > 1 ? files.prefix(5).map(\.lastPathComponent).joined(separator: "\n") + (files.count > 5 ? "\n외 \(files.count - 5)개" : "") : nil)
        }
    }
    /// 엉뚱한 방에 바로 나가지 않게 한 번 묻는다
    private func ask(_ list: [OtUpload], _ what: String, _ more: String?) {
        guard !list.isEmpty, !model.locked else { return }
        let model = model
        Task { if await MacAsk.ask("'\(model.room?.title ?? "채팅")'에 보낼까요?", more.map { "\(what)\n\($0)" } ?? what, ok: "보내기", cancel: "취소") { model.send(files: list) } }
    }
}

extension OtRoomController {
    @objc func macEscape() { macHands.escape() }
}

/// 파일을 끌고 들어왔을 때의 덮개
private final class MacDropView: UIView {
    private let box = UIView(), text = UILabel(), icon = UIImageView(image: UIImage(systemName: "arrow.down.doc", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34, weight: .medium)))
    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = UIColor.white.withAlphaComponent(0.86)
        box.layer.borderColor = UIColor(ft: 0x3182F6).cgColor
        box.layer.borderWidth = 2
        box.layer.cornerRadius = 20
        box.layer.cornerCurve = .continuous
        box.backgroundColor = UIColor(ft: 0xE8F3FF).withAlphaComponent(0.7)
        text.text = "여기에 놓으면 이 방으로 보내요"
        text.font = .ft(17, .semibold)
        text.textColor = UIColor(ft: 0x2272EB)
        text.textAlignment = .center
        icon.tintColor = UIColor(ft: 0x3182F6)
        icon.contentMode = .center
        [box, icon, text].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        box.frame = bounds.insetBy(dx: 14, dy: 14)
        icon.frame = CGRect(x: 0, y: bounds.midY - 50, width: bounds.width, height: 50)
        text.frame = CGRect(x: 0, y: bounds.midY + 8, width: bounds.width, height: 24)
    }
    func show(_ on: Bool) {
        if on { isHidden = false; superview?.bringSubviewToFront(self) }
        UIView.animate(withDuration: 0.16) { self.alpha = on ? 1 : 0 } completion: { _ in self.isHidden = self.alpha == 0 }
    }
}
