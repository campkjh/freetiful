import UIKit

/// 받은 파일 · 그림은 공유 창 대신 다운로드 폴더로(맥에서 쓰던 대로)
@MainActor
enum MacFiles {
    static var folder: URL {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "--downloads"), CommandLine.arguments.indices.contains(i + 1) { return URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true) }
        #endif
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    /// 내보내려던 것이 모두 파일 · 그림이면 저장하고 true. 글 · 링크면 false(맥의 공유 메뉴가 뜬다)
    static func take(_ things: [Any], name: String = "프리티풀", done: ((Bool) -> Void)? = nil) -> Bool {
        var files: [URL] = []
        for t in things {
            if let u = t as? URL, u.isFileURL { files.append(u) }
            else if let im = t as? UIImage {
                let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(name) \(FTDate.text(Date(), "yyyy-MM-dd HHmmss")).png")
                guard let d = im.pngData(), (try? d.write(to: u)) != nil else { return false }
                files.append(u)
            } else { return false }
        }
        guard !files.isEmpty else { return false }
        save(files, done: done)
        return true
    }

    static func save(_ files: [URL], done: ((Bool) -> Void)? = nil) {
        guard let kit = MacDesk.shared.kit else { export(files, done); return }
        let put = files.compactMap { kit.keep($0, name: $0.lastPathComponent, folder: folder) }
        // 다운로드 폴더를 못 쓰게 해 두었으면 저장할 곳을 묻는다
        guard put.count == files.count, let last = put.last else { export(files, done); return }
        FTToast.show(put.count == 1 ? "다운로드 폴더에 저장했어요 · \(last.lastPathComponent)" : "다운로드 폴더에 \(put.count)개를 저장했어요")
        done?(true)
    }
    private static func export(_ files: [URL], _ done: ((Bool) -> Void)?) {
        FTNav.shared.top?.present(UIDocumentPickerViewController(forExporting: files, asCopy: true), animated: true)
        done?(true)
    }
    static func openFolder() { UIApplication.shared.open(folder) }
}

/// 맥 확인 창(Return = 확인 · Esc = 취소)
@MainActor
enum MacAsk {
    static func ask(_ title: String, _ message: String?, ok: String, cancel: String?) async -> Bool {
        guard let top = FTNav.shared.top else { return false }
        return await withCheckedContinuation { done in
            let c = UIAlertController(title: title, message: message, preferredStyle: .alert)
            if let cancel { c.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in done.resume(returning: false) }) }
            let yes = UIAlertAction(title: ok, style: .default) { _ in done.resume(returning: true) }
            c.addAction(yes)
            c.preferredAction = yes
            top.present(c, animated: true)
        }
    }
}
