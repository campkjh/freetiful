import AppKit
import SwiftUI
import WebKit

/// 파일 받기 — '다운로드' 폴더로. 받는 동안·받은 뒤를 창 아래에 작은 판으로 보여 주고, 거기서 바로 열거나 폴더를 연다.
final class Downloads: NSObject, ObservableObject, WKDownloadDelegate {
    static let shared = Downloads()

    struct Item: Identifiable {
        enum State { case going, done, failed }
        let id = UUID()
        var name = ""
        var file: URL?
        var fraction = 0.0
        var state = State.going
    }
    @Published private(set) var items: [Item] = []
    private var ids: [ObjectIdentifier: UUID] = [:]
    private var kept: [ObjectIdentifier: WKDownload] = [:]
    private var watch: [UUID: NSKeyValueObservation] = [:]
    private var panel: NSView?

    static var folder: URL {
        #if DEBUG
        if let v = Debug.value("--downloads") { return URL(fileURLWithPath: v, isDirectory: true) }
        #endif
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    func take(_ d: WKDownload, over host: NSView) {
        let it = Item()
        items = items.filter { $0.state == .going } + [it]
        ids[ObjectIdentifier(d)] = it.id
        kept[ObjectIdentifier(d)] = d
        d.delegate = self
        watch[it.id] = d.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted
            DispatchQueue.main.async { self?.change(it.id) { $0.fraction = f } }
        }
        attach(to: host)
    }

    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let folder = Self.folder
        let name = Self.safe(suggestedFilename)
        let ns = name as NSString
        var url = folder.appendingPathComponent(name)
        var n = 1
        while FileManager.default.fileExists(atPath: url.path) && n < 1000 {
            let base = ns.deletingPathExtension, ext = ns.pathExtension
            url = folder.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        edit(d) { $0.name = url.lastPathComponent; $0.file = url }
        completionHandler(url)
    }

    func downloadDidFinish(_ d: WKDownload) {
        edit(d) { it in
            it.state = .done
            it.fraction = 1
            guard var u = it.file else { return }
            // 인터넷에서 받은 파일 표시 — 실행 파일이면 맥이 열기 전에 확인하게
            var v = URLResourceValues()
            v.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String, kLSQuarantineAgentNameKey as String: App.name]
            try? u.setResourceValues(v)
            DistributedNotificationCenter.default().post(name: Notification.Name("com.apple.DownloadFileFinished"), object: u.resolvingSymlinksInPath().path)
        }
        end(d)
    }

    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) {
        edit(d) { if $0.name.isEmpty { $0.name = "파일" }; $0.state = .failed }
        end(d)
    }

    // 받는 길도 https 만(우리 사이트가 서명 주소로 넘겨도 된다)
    func download(_ d: WKDownload, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, decisionHandler: @escaping (WKDownload.RedirectPolicy) -> Void) {
        decisionHandler(q.url?.scheme?.lowercased() == "https" || Site.isOurs(q.url) ? .allow : .cancel)
    }

    private func edit(_ d: WKDownload, _ f: (inout Item) -> Void) { if let id = ids[ObjectIdentifier(d)] { change(id, f) } }
    private func change(_ id: UUID, _ f: (inout Item) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        f(&items[i])
    }
    private func end(_ d: WKDownload) {
        guard let id = ids.removeValue(forKey: ObjectIdentifier(d)) else { return }
        kept[ObjectIdentifier(d)] = nil
        watch[id] = nil
    }

    func open(_ it: Item) { if let f = it.file { NSWorkspace.shared.open(f) }; dismiss(it.id) }
    func reveal(_ it: Item) { if let f = it.file { NSWorkspace.shared.activateFileViewerSelecting([f]) }; dismiss(it.id) }
    func dismiss(_ id: UUID) {
        items.removeAll { $0.id == id && $0.state != .going }
        if items.isEmpty { panel?.removeFromSuperview(); panel = nil }
    }

    private func attach(to host: NSView) {
        if panel?.superview === host { return }
        panel?.removeFromSuperview()
        let v = NSHostingView(rootView: DownloadPanel(box: self))
        v.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(v)
        NSLayoutConstraint.activate([
            v.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            v.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -96),
            v.widthAnchor.constraint(lessThanOrEqualTo: host.widthAnchor, constant: -24),
        ])
        panel = v
    }

    /// 받을 이름 — 경로·숨김 파일·글 방향 뒤집기(확장자 속이기)를 막는다
    static func safe(_ s: String) -> String {
        var t = Clean.text(s, 160).replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        while t.hasPrefix(".") { t.removeFirst() }
        while t.utf8.count > 200 { t = String(t.dropFirst()) }
        return t.isEmpty ? "파일" : t
    }
}

private struct DownloadPanel: View {
    @ObservedObject var box: Downloads
    var body: some View {
        VStack(spacing: 6) { ForEach(box.items) { DownloadRow(it: $0, box: box) } }
            .animation(.easeOut(duration: 0.2), value: box.items.count)
    }
}

private struct DownloadRow: View {
    let it: Downloads.Item
    let box: Downloads
    @State private var over = false
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: it.state == .failed ? "exclamationmark.circle.fill" : it.state == .done ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                .font(.system(size: 18)).foregroundStyle(it.state == .failed ? Tone.red : Tone.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(it.name.isEmpty ? "파일을 받는 중이에요" : it.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Tone.t1).lineLimit(1).truncationMode(.middle)
                Text(it.state == .done ? "다운로드 폴더에 받았어요" : it.state == .failed ? "받지 못했어요 — 다시 눌러 주세요" : "\(Int(it.fraction * 100))% 받는 중").font(.system(size: 12)).monospacedDigit().foregroundStyle(Tone.t3)
            }
            .frame(maxWidth: 260, alignment: .leading)
            if it.state == .done {
                Button("열기") { box.open(it) }.buttonStyle(SmallButton(main: true))
                Button("폴더 보기") { box.reveal(it) }.buttonStyle(SmallButton())
            }
            if it.state != .going {
                Button { box.dismiss(it.id) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Tone.t3).frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("닫기")
            }
        }
        .padding(.leading, 14).padding(.trailing, 10).frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white).shadow(color: .black.opacity(0.16), radius: 14, y: 5))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.black.opacity(0.06)))
        .padding(8)
        .onHover { over = $0 }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .task(id: "\(it.state)\(over)") {
            guard it.state != .going, !over else { return }
            try? await Task.sleep(nanoseconds: 9_000_000_000)
            if !Task.isCancelled { box.dismiss(it.id) }
        }
    }
}
