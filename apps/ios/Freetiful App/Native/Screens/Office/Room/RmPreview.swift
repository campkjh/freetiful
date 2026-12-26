import AVKit
import Observation
import PDFKit
import QuickLook
import SwiftUI

/// 첨부 열기 — 사진 · GIF · 동영상은 크게 보기, 그 밖은 파일 미리보기
@MainActor
enum OtPreview {
    static func open(_ m: OtMessage) { open(m, among: [m]) }
    /// among = 옆으로 넘겨 볼 것들, source = 누른 그림(그 자리에서 커지며 열린다)
    static func open(_ m: OtMessage, among list: [OtMessage], from source: UIView? = nil) {
        if m.isViewable { RmViewer.show(m, among: list.filter(\.isViewable), from: source) }
        else if let a = m.attachment, a.kind != .gif { file(m) }
    }
    static func file(_ m: OtMessage) { RmNav.push("/chat/office/\(m.roomId)/file", seed: m) }
}

/// 파일 하나를 받아 무엇으로 보일지 정한다
@MainActor
@Observable
final class RmFileModel {
    enum Face {
        case loading, building
        case quick(URL), pdf(PDFDocument), text(String, more: Bool), doc([RmHwpx.Block], more: Bool), video(URL), audio(URL)
        /// hint = '아래 [사파리에서 크게 보기]로 열 수 있어요'
        case card(String, hint: Bool = true, error: Bool = false)
    }
    private struct Links { let inline, download: String?; let safe: Bool; let at: Date }
    static let limit = 30 << 20

    let m: OtMessage
    let file: OtAttachment
    private(set) var face = Face.loading
    private(set) var progress = 0.0
    /// 공유할 파일을 받는 중
    private(set) var saving = false
    @ObservationIgnored private var links: Links?
    @ObservationIgnored private var saved: URL?
    @ObservationIgnored private var getting: Task<URL?, Never>?

    init(_ m: OtMessage, _ a: OtAttachment) { self.m = m; file = a }
    deinit { if let saved { try? FileManager.default.removeItem(at: saved.deletingLastPathComponent()) } }

    var meta: String {
        [OtFileKind.label(file.name, file.mime), file.size > 0 ? file.sizeLabel : "", m.senderName, "\(OtFormat.stamp(m.at))"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// 화면이 보이는 동안 4분마다 — 받기 주소는 5분이면 끝난다
    func refresh() async {
        let r = await OfficeAPI.call("file_url", ["id": m.id, "mode": "preview"], timeout: 15)
        guard !r.cancelled else { return }
        if let j = r.j, j.inline_url.text != nil || j.download_url.text != nil {
            let first = links == nil
            links = Links(inline: j.inline_url.text, download: j.download_url.text, safe: j.inline_safe.bool, at: Date())
            if first { await build() }
        } else if links == nil { set(.card(r.fail?.say("파일 주소를 받지 못했어요") ?? "파일 주소를 받지 못했어요", hint: false, error: true)) }
    }
    private func set(_ next: Face) { withAnimation(.ftSnappy) { face = next } }

    // MARK: 보이기

    private func build() async {
        let kind = OtFileKind(name: file.name, mime: file.mime), quick = RmFile.quickLook(file.name, file.mime)
        if kind == .card, !quick { set(.card(OtFileKind.unsupported(file.name))); return }
        if kind == .video || kind == .audio, let url = links?.inline.flatMap(URL.init(string:)) { set(kind == .video ? .video(url) : .audio(url)); return }
        if file.size > Self.limit { set(.card("파일이 커서(\(file.sizeLabel)) 미리보기는 건너뛰었어요")); return }
        guard let url = await fetch() else { if case .loading = face { set(.card("미리보기를 만들 수 없어요", error: true)) }; return }
        set(.building)
        let name = file.name
        let next = await Task.detached(priority: .userInitiated) { Self.read(url, name: name, kind: kind) }.value
        set(next)
    }
    nonisolated private static func read(_ url: URL, name: String, kind: OtFileKind) -> Face {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return .card("미리보기를 만들 수 없어요", error: true) }
        switch kind {
        case .image: return UIImage(data: data) == nil ? .card("그림 파일이 아니거나 미리보기를 지원하지 않는 그림이에요", error: true) : .quick(url)
        case .text:
            if OtFileKind.ext(name) == "rtf" { return .quick(url) }
            let more = data.count > 1 << 20
            return .text(RmText.pretty(name, RmText.decode(more ? data.prefix(1 << 20) : data)), more: more)
        case .csv:
            // 시스템 미리보기는 UTF-8 로만 읽는다 — 한글 엑셀이 저장한 것(EUC-KR)도 깨지지 않게 바꿔 준다
            let copy = url.deletingLastPathComponent().appendingPathComponent("미리보기." + OtFileKind.ext(name))
            guard (try? (Data([0xEF, 0xBB, 0xBF]) + Data(RmText.decode(data).utf8)).write(to: copy)) != nil else { return .quick(url) }
            return .quick(copy)
        case .pdf:
            guard let doc = PDFDocument(url: url), doc.pageCount > 0 || doc.isLocked else { return .card("미리보기를 만들 수 없어요", error: true) }
            return doc.isLocked ? .card("암호가 걸린 PDF 는 미리보기를 만들 수 없어요", error: true) : .pdf(doc)
        case .hwpx:
            guard let doc = RmHwpx.read(data) else { return .card("미리보기를 만들 수 없어요", error: true) }
            return .doc(doc.blocks, more: doc.more)
        case .xlsx, .pptx, .docx:
            // 암호를 건 오피스 문서는 겉이 옛 형식이다
            return data.starts(with: [0xD0, 0xCF, 0x11, 0xE0]) ? .card("암호가 걸린 문서는 미리보기를 만들 수 없어요", error: true) : .quick(url)
        default: return .quick(url)
        }
    }

    /// 파일 받아 두기(한 번만) — 미리보기와 공유가 같이 쓴다
    private func fetch() async -> URL? {
        if let saved { return saved }
        if let getting { return await getting.value }
        guard let from = (links?.inline ?? links?.download).flatMap(URL.init(string:)) else { return nil }
        let name = file.name
        let task = Task { () -> URL? in
            let watch = RmDownload { [weak self] v in Task { @MainActor in self?.progress = v } }
            guard let (tmp, res) = try? await URLSession.shared.download(from: from, delegate: watch), ((res as? HTTPURLResponse)?.statusCode ?? 200) < 400 else { return nil }
            guard let slot = RmShare.file(name, Data()) else { return nil }
            try? FileManager.default.removeItem(at: slot)
            return (try? FileManager.default.moveItem(at: tmp, to: slot)) == nil ? nil : slot
        }
        getting = task
        saved = await task.value
        getting = nil
        return saved
    }

    // MARK: 아래 단추

    func save() {
        guard links != nil else { ofToast("파일 주소를 받는 중이에요 — 잠시 뒤 다시 눌러 주세요"); return }
        guard !saving else { return }
        saving = true
        Task {
            let url = await fetch()
            saving = false
            guard let url else { ofToast("받지 못했어요", error: true); return }
            OtShare.show([url])
        }
    }
    func openOutside() {
        guard let l = links else { ofToast("파일 주소를 받는 중이에요 — 잠시 뒤 다시 눌러 주세요"); return }
        let age = Date().timeIntervalSince(l.at)
        let raw = RmFile.external(file.name, file.mime, inline: age < 3540 ? l.inline : nil, download: age < 280 ? l.download : nil, safe: l.safe)
        guard let raw, let url = URL(string: raw) else {
            if age >= 280 { ofToast("주소를 새로 받는 중이에요 — 잠시 뒤 다시 눌러 주세요"); Task { await refresh() } } else { ofToast("열 수 있는 주소가 없어요") }
            return
        }
        UIApplication.shared.open(url) { if !$0 { ofToast("열지 못했어요", error: true) } }
    }
}

/// 받는 만큼 알린다
private final class RmDownload: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let tell: @Sendable (Double) -> Void
    private var watch: NSKeyValueObservation?
    init(_ tell: @escaping @Sendable (Double) -> Void) { self.tell = tell }
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        watch = task.progress.observe(\.fractionCompleted) { [tell] p, _ in tell(p.fractionCompleted) }
    }
}

enum RmText {
    /// UTF-16 · UTF-8 · EUC-KR
    static func decode(_ data: Data) -> String {
        if data.starts(with: [0xFF, 0xFE]) { return String(data: data.dropFirst(2), encoding: .utf16LittleEndian) ?? "" }
        if data.starts(with: [0xFE, 0xFF]) { return String(data: data.dropFirst(2), encoding: .utf16BigEndian) ?? "" }
        let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        // 앞부분만 자른 글은 마지막 글자가 반쪽일 수 있다
        for cut in 0..<4 where body.count > cut { if let s = String(data: body.dropLast(cut), encoding: .utf8) { return s } }
        let korean = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosKorean.rawValue)))
        for cut in 0..<2 where body.count > cut { if let s = String(data: body.dropLast(cut), encoding: korean) { return s } }
        return String(decoding: body, as: UTF8.self)
    }
    /// JSON 은 줄을 나눠 보기 좋게 — 시스템 변환은 칸 차례를 섞어서, 글은 그대로 두고 들여쓰기만 다시 한다
    static func pretty(_ name: String, _ text: String) -> String {
        guard OtFileKind.ext(name) == "json", (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)) != nil else { return text }
        let all = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView(), depth = 0, quoted = false, escaped = false, i = 0
        func line() { out.append("\n"); for _ in 0..<depth { out.append(contentsOf: "  ".unicodeScalars) } }
        while i < all.count {
            let c = all[i]
            i += 1
            if quoted {
                out.append(c)
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { quoted = false }
                continue
            }
            switch c {
            case " ", "\n", "\r", "\t": break
            case "\"": quoted = true; out.append(c)
            case "{", "[":
                out.append(c)
                while i < all.count, [" ", "\n", "\r", "\t"].contains(all[i]) { i += 1 }
                if i < all.count, all[i] == "}" || all[i] == "]" { out.append(all[i]); i += 1 } else { depth += 1; line() }
            case "}", "]": depth -= 1; line(); out.append(c)
            case ",": out.append(c); line()
            case ":": out.append(c); out.append(" ")
            default: out.append(c)
            }
        }
        return String(out)
    }
}

// MARK: - 화면

/// 파일 미리보기 — 머리 = 파일 이름, 아래 [공유 · 저장] | [사파리에서 크게 보기]
struct RmFileScreen: View {
    @State private var model: RmFileModel?
    init(_ m: OtMessage?) { _model = State(initialValue: m.flatMap { m in m.attachment.map { RmFileModel(m, $0) } }) }

    var body: some View {
        if let model {
            RmFileFace(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .rmGray()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HStack(spacing: FT.buttonGap) {
                        FTButton(rmSave, .secondary, loading: model.saving) { model.save() }
                        FTButton(rmBig) { model.openOutside() }
                    }
                    .frame(maxWidth: 560).frame(maxWidth: .infinity).padding(.horizontal, FT.gutter).padding(.vertical, 10)
                    .background(Color.white.ignoresSafeArea())
                    .overlay(alignment: .top) { Color.ftLine.frame(height: 0.5) }
                }
                .ftBar(model.file.name)
                .officeEvery(240, id: model.m.id) { await model.refresh() }
        } else {
            OfBlank("file", "열 수 있는 주소가 없어요", top: 120).frame(maxHeight: .infinity, alignment: .top).ftBar("파일")
        }
    }
}

#if targetEnvironment(macCatalyst)
let rmSave = "다운로드"
private let rmBig = "브라우저에서 크게 보기"
#else
let rmSave = "공유 · 저장"
private let rmBig = "사파리에서 크게 보기"
#endif

private struct RmFileFace: View {
    let model: RmFileModel
    var body: some View {
        switch model.face {
        case .loading: card { bar(model.progress, "불러오는 중 \(Int(model.progress * 100))%") }
        case .building: card { bar(1, "미리보기를 만드는 중이에요") }
        case .quick(let url): paper(model.meta) { RmQuickLook(url: url) }
        case .pdf(let doc): RmPdf(doc: doc).transition(.opacity)
        case .text(let text, let more): paper(more ? "\(model.meta)\n처음 1MB 만 보여요" : model.meta) { RmTextView(text: text.isEmpty ? "(빈 파일)" : text, plain: ["txt", "md", ""].contains(OtFileKind.ext(model.file.name))) }
        case .doc(let blocks, let more): RmDocView(blocks: blocks, more: more, meta: model.meta).transition(.opacity)
        case .video(let url):
            VStack(spacing: 12) {
                RmPlayer(url: url).aspectRatio(ratio, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).frame(maxWidth: 900)
                Text(model.meta).ft(12.5, .regular, .ftHint, ls: 0).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 12).padding(.vertical, 16).frame(maxHeight: .infinity).transition(.opacity)
        case .audio(let url): card { RmAudio(url: url).padding(.top, 18) }
        case .card(let reason, let hint, let error):
            card {
                Text(reason).ft(14, .medium, error ? .ftRed : .ftInk3, lh: 1.5).multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 11).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 18)
                if hint { Text("아래 [\(rmBig)]로 열 수 있어요").ft(13, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 10) }
            }
        }
    }
    /// 문서 한 장 — 위에 파일 정보, 아래는 끝까지 이어진 흰 종이
    private func paper<Content: View>(_ meta: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(meta).ft(12.5, .regular, .ftHint, lh: 1.5, ls: 0).padding(.horizontal, 6)
            content().background(.white).clipShape(UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16, style: .continuous))
        }
        .padding(.horizontal, 12).padding(.top, 4).frame(maxWidth: 980).transition(.opacity)
    }
    private var ratio: CGFloat {
        guard let w = model.file.w, let h = model.file.h, w > 0, h > 0 else { return 16 / 9 }
        return CGFloat(w) / CGFloat(h)
    }
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                RmBadge(name: model.file.name, mime: model.file.mime, size: 64)
                Text(model.file.name).ft(17, .bold, .ftInk, lh: 1.4).multilineTextAlignment(.center).padding(.top, 16)
                Text(model.meta).ft(13, .regular, .ftHint, lh: 1.5, ls: 0).multilineTextAlignment(.center).padding(.top, 6)
                content()
            }
            .frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 24)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .frame(maxWidth: 380).padding(20).containerRelativeFrame(.vertical).ftRise(0, distance: 10)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
    private func bar(_ value: Double, _ text: String) -> some View {
        VStack(spacing: 10) {
            GeometryReader { box in
                Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(Color.ftBlue).frame(width: box.size.width * max(0.06, value)) }
            }
            .frame(height: 6).animation(.easeOut(duration: 0.2), value: value)
            Text(text).ft(13.5, .regular, .ftInk3, ls: 0).contentTransition(.numericText())
        }
        .padding(.top, 20)
    }
}

/// 시스템 문서 보기를 화면 속에
private struct RmQuickLook: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Source { Source(url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        c.view.backgroundColor = UIColor(ft: 0xF2F4F6)
        return c
    }
    func updateUIViewController(_ c: QLPreviewController, context: Context) {}
    final class Source: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(_ url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}

/// 글 파일 — 길어도 끊기지 않게 시스템 글 칸으로. 코드 · 자료(json · xml …)는 글자 폭이 같은 글꼴
private struct RmTextView: UIViewRepresentable {
    let text: String
    let plain: Bool
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isSelectable = false
        v.backgroundColor = .white
        v.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 28, right: 12)
        v.alwaysBounceVertical = true
        let p = NSMutableParagraphStyle()
        p.lineSpacing = plain ? 7 : 5
        v.attributedText = NSAttributedString(string: text, attributes: [.font: plain ? UIFont.ft(15) : .monospacedSystemFont(ofSize: 13, weight: .regular), .foregroundColor: UIColor.ftInk, .paragraphStyle: p])
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {}
}

/// 동영상 — 화면 속 플레이어
private struct RmPlayer: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let c = AVPlayerViewController()
        c.allowsPictureInPicturePlayback = false
        c.player = AVPlayer(url: url)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        return c
    }
    func updateUIViewController(_ c: AVPlayerViewController, context: Context) {}
    static func dismantleUIViewController(_ c: AVPlayerViewController, coordinator: ()) { c.player?.pause() }
}

/// 음성 — 재생 · 끌어서 옮기기 · 시간
private struct RmAudio: View {
    let url: URL
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var now = 0.0
    @State private var length = 0.0
    @State private var dragging = false
    private let clock = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 8) {
            Slider(value: $now, in: 0...max(length, 0.1)) { on in
                dragging = on
                if !on { player?.seek(to: CMTime(seconds: now, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
            }
            .tint(.ftBlue).disabled(length == 0)
            HStack {
                Text(OtFormat.duration(now)).ft(12.5, .medium, .ftHint, ls: 0).monospacedDigit().frame(width: 54, alignment: .leading)
                Spacer()
                Button { FTHaptic.tap(); toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white).contentTransition(.symbolEffect(.replace))
                        .frame(width: 56, height: 56).ftButtonGlass(Color.ftBlue, in: Circle())
                }
                .buttonStyle(FTPress(scale: 0.94)).accessibilityLabel(playing ? "멈추기" : "재생")
                Spacer()
                Text(OtFormat.duration(length)).ft(12.5, .medium, .ftHint, ls: 0).monospacedDigit().frame(width: 54, alignment: .trailing)
            }
        }
        .task {
            let item = AVPlayerItem(url: url)
            player = AVPlayer(playerItem: item)
            if let d = try? await item.asset.load(.duration).seconds, d.isFinite { length = d }
        }
        .onReceive(clock) { _ in
            guard playing, !dragging, let p = player else { return }
            now = min(length, p.currentTime().seconds)
            if length > 0, now >= length - 0.05 { playing = false; now = 0; p.pause(); p.seek(to: .zero) }
        }
        .onDisappear { player?.pause(); playing = false }
    }
    private func toggle() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        if playing { player.pause() } else { player.play() }
        withAnimation(.ftSnappy) { playing.toggle() }
    }
}

/// 한글 문서 — 글과 표만
private struct RmDocView: View {
    let blocks: [RmHwpx.Block]
    let more: Bool
    let meta: String
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(meta).ft(12.5, .regular, .ftHint, ls: 0).padding(.horizontal, 4)
                HStack(spacing: 5) { OfIcon("info", 14, .ftInk3); Text("간단 미리보기 — 글과 표만 보여요").ft(12.5, .regular, .ftInk3) }
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                LazyVStack(alignment: .leading, spacing: 4) {
                    if blocks.isEmpty { Text("글이 없는 문서예요").ft(15, .regular, .ftHint).frame(maxWidth: .infinity) }
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                        switch b {
                        case .text(let t): if t.trimmingCharacters(in: .whitespaces).isEmpty { Color.clear.frame(height: 10) } else { Text(t).ft(15, .regular, .ftInk, lh: 1.72).fixedSize(horizontal: false, vertical: true) }
                        case .table(let rows): table(rows)
                        }
                    }
                    if more { Text("앞부분만 보여요 — 전체는 원본에서").ft(12.5, .regular, .ftHint).frame(maxWidth: .infinity).padding(.top, 16) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.vertical, 26)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: 860).frame(maxWidth: .infinity)
        }
    }
    private func table(_ rows: [[RmHwpx.Cell]]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, c in
                            Text(c.text).ft(13.5, .regular, .ftInk, lh: 1.5).frame(maxWidth: 260, maxHeight: .infinity, alignment: .topLeading).padding(.horizontal, 9).padding(.vertical, 6)
                                .overlay(Rectangle().strokeBorder(Color.ftDash, lineWidth: 0.5)).gridCellColumns(c.span)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}
