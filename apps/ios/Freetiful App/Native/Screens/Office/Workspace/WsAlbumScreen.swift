import SwiftUI

/// 사진첩 표지 — 네 장이면 2×2, 아니면 한 장, 없으면 그림 아이콘
struct WsCover: View {
    let album: WsAlbum?
    @State private var bad: Set<String> = []
    var body: some View {
        let ok = (album?.covers ?? []).filter { !bad.contains($0) }
        ZStack {
            Color(ft: 0xEDF4FF)
            if ok.count >= 4 {
                VStack(spacing: 1) { HStack(spacing: 1) { one(ok[0], 26); one(ok[1], 26) }; HStack(spacing: 1) { one(ok[2], 26); one(ok[3], 26) } }
            } else if let first = ok.first { one(first, 52) } else { OfIcon("picture", 22, .ftPrimary) }
        }
        .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }
    private func one(_ src: String, _ side: CGFloat) -> some View { FTImage(src, side: side, placeholder: Color(ft: 0xEDF4FF), onFail: { bad.insert(src) }) }

    /// 사진 128+ · 영상 12 · 폴더 3
    static func line(_ a: WsAlbum?) -> String {
        guard let a else { return "불러오는 중…" }
        if let e = a.error { return e }
        let parts = [a.images > 0 ? "사진 \(a.images.formatted())\(a.more ? "+" : "")" : nil, a.videos > 0 ? "영상 \(a.videos.formatted())" : nil, a.folders > 0 ? "폴더 \(a.folders)" : nil].compactMap { $0 }
        return parts.isEmpty ? "비어 있어요" : parts.joined(separator: " · ")
    }
}

/// 사진첩 한 폴더의 자료 — 끝까지 내리면 다음 120장
@MainActor
@Observable
final class WsAlbumModel {
    let source: String
    let folder: (id: String, ft: String)?
    private(set) var role = ""
    private(set) var album = ""
    private(set) var name: String?
    private(set) var drive: String?
    private(set) var folders: [WsFolder] = []
    private(set) var items: [WsMedia] = []
    private(set) var next: String?
    private(set) var loading = false
    private(set) var error: String?
    private(set) var ready = false

    init(source: String, folder: (id: String, ft: String)?, seed: J?) {
        self.source = source
        self.folder = folder
        if let seed { take(seed, more: false) }
    }
    var images: Int { items.count { !$0.isVideo } }

    static func fetch(_ source: String, _ folder: (id: String, ft: String)?, cursor: String? = nil) async -> Result<J, OfficeAPI.Fail> {
        var body: [String: Any] = ["source_id": source]
        if let folder { body["folder_id"] = folder.id; body["ft"] = folder.ft }
        if let cursor { body["cursor"] = cursor }
        return await OfficeAPI.call("ws_media_list", body, timeout: 45)
    }

    func load(more: Bool = false) async {
        guard !loading, !more || next != nil else { return }
        loading = true
        if !more { error = nil }
        let r = await Self.fetch(source, folder, cursor: more ? next : nil)
        loading = false
        guard let j = r.j else {
            if !r.cancelled { let e = r.fail?.code == "FORBIDDEN" ? "이 사진첩을 볼 권한이 없어요" : r.fail?.say("사진을 불러오지 못했어요"); withAnimation(.ftOut(0.3)) { error = e } }
            return
        }
        if more { take(j, more: true) } else { withAnimation(.ftOut(0.3)) { take(j, more: false) } }
    }
    private func take(_ j: J, more: Bool) {
        role = j.source.role.str; album = j.source.title.str; name = j.folder_name.text; drive = j.folder_id.text ?? j.source.drive_id.text
        let fs = j.folders.arr.map { WsFolder(id: $0.id.str, name: $0.name.str, ft: $0.ft.str) }, xs = j["items"].arr.map(WsMedia.init)
        if more {
            let a = Set(folders.map(\.id)), b = Set(items.map(\.id))
            folders += fs.filter { !a.contains($0.id) }
            items += xs.filter { !b.contains($0.id) }
        } else { folders = fs; items = xs }
        next = j.next.text
        error = nil
        ready = true
    }
}

/// 사진첩 — 하위 폴더 줄 → 정사각 격자. 누르면 크게 보기
struct WsAlbumScreen: View {
    @State private var model: WsAlbumModel
    private let hint: String?
    /// 위 폴더 길('사진첩 › 봄 행사')
    private let trail: String?
    @Environment(\.ftNav) private var nav

    init(id: String, query: [String: String], seed: J?) {
        let folder = query["f"].flatMap { f in query["t"].map { (id: f, ft: $0) } }
        _model = State(initialValue: WsAlbumModel(source: id, folder: folder, seed: seed))
        hint = query["title"]; trail = query["up"]
    }
    private var title: String { model.folder == nil ? model.album.ofNil ?? hint ?? "사진첩" : model.name ?? hint ?? "폴더" }

    var body: some View {
        GeometryReader { geo in
            let columns = max(3, Int(geo.size.width / 150)), side = (geo.size.width - CGFloat(columns - 1) * 2) / CGFloat(columns)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    line.padding(.horizontal, 20).padding(.bottom, 4)
                    if !model.folders.isEmpty {
                        LazyVStack(spacing: 0) { ForEach(Array(model.folders.enumerated()), id: \.element.id) { i, f in folder(f, i) } }.padding(.horizontal, 20).padding(.bottom, 8)
                    }
                    if !model.items.isEmpty {
                        Text([model.images > 0 ? "사진 \(model.images.formatted())" : nil, model.items.count > model.images ? "영상 \((model.items.count - model.images).formatted())" : nil].compactMap { $0 }.joined(separator: " · ") + (model.next == nil ? "" : "+"))
                            .ft(13.5, .semibold, .ftHint).padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 10)
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 2), count: columns), spacing: 2) {
                            ForEach(Array(model.items.enumerated()), id: \.element.id) { i, m in
                                WsThumb(item: m, side: side) { WsMediaViewer.show(model, at: i) }
                                    .onAppear { if i >= model.items.count - columns * 6 { Task { await model.load(more: true) } } }
                            }
                        }
                    }
                    if !model.ready, model.error == nil {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 2), count: columns), spacing: 2) { ForEach(0..<(columns * 4), id: \.self) { _ in FTShimmer().frame(height: side) } }.padding(.top, 30)
                    }
                    if let e = model.error { WsFailed(text: e) { Task { await model.load() } }.padding(.horizontal, 20).padding(.vertical, 24) }
                    if model.ready, model.items.isEmpty, model.folders.isEmpty, model.error == nil {
                        Text("이 폴더엔 사진·영상이 없어요").ft(14.5, .regular, .ftHint).padding(.vertical, 60).frame(maxWidth: .infinity)
                    }
                    if model.loading, !model.items.isEmpty { Text("더 불러오는 중…").ft(13, .regular, .ftMute).padding(16).frame(maxWidth: .infinity) }
                }
                .padding(.bottom, 24)
            }
            .refreshable { await model.load() }
        }
        .background(Color.white)
        .ftBar(title, items: model.drive.map { d in [FTBarItem("open", .icon("of-share"), "구글 드라이브로 열기") { ofOpenGoogle("https://drive.google.com/drive/folders/\(d)") }] } ?? [])
        .task { if !model.ready { await model.load() } }
    }

    private var line: some View {
        let sub = model.folder == nil ? WsCover.line(WsStore.shared.albums[model.source] ?? counted) : trail ?? model.album
        return (Text(model.role).font(.ft(12, .bold)).foregroundStyle(Color.ftPrimary) + Text(model.role.isEmpty ? sub : " · \(sub)").font(.ft(12)).foregroundStyle(Color.ftHint)).lineLimit(1).truncationMode(.head)
    }
    /// 홈을 거치지 않고 열었으면 지금 받은 것으로 센다
    private var counted: WsAlbum? {
        guard model.ready else { return nil }
        return WsAlbum(images: model.images, videos: model.items.count - model.images, folders: model.folders.count, more: model.next != nil)
    }
    private func folder(_ f: WsFolder, _ i: Int) -> some View {
        WsLine(title: f.name, divider: i > 0) {
            nav.push(FTRoutes.path("/office/album/\(model.source)", ["f": f.id, "t": f.ft, "title": f.name, "up": model.folder == nil ? title : "\(trail ?? model.album) › \(title)"]))
        } lead: { WsBadge(icon: "folder") } sub: { EmptyView() } tail: { OfIcon("arrowRight", 18, .ftMute) }
    }
}

private struct WsThumb: View {
    let item: WsMedia
    let side: CGFloat
    let action: () -> Void
    /// 구글 그림이 안 뜨면 서버 대리로, 그것도 안 되면 아이콘
    @State private var step = 0
    var body: some View {
        let sources = [item.thumb, item.tp.ofNil].compactMap { $0 }
        Button { action() } label: {
            ZStack {
                Color.ftFill
                if let src = sources[safe: step] { FTImage(src, side: side, onFail: { step += 1 }) } else { OfIcon(item.isVideo ? "video" : "picture", 22, .ftMute) }
            }
            .frame(width: side, height: side).clipped()
            .overlay(alignment: .bottomTrailing) {
                if item.isVideo {
                    HStack(spacing: 2) { OfIcon("play", 12, .white); Text(WsMedia.clock(item.dur) ?? "영상").ft(11.5, .semibold, .white, ls: 0) }
                        .padding(.leading, 4).padding(.trailing, 6).frame(height: 20).background(Color.black.opacity(0.55), in: Capsule()).padding(5)
                }
            }
            .ftZoomSource("ws-\(item.id)", radius: 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(WsDim())
        .accessibilityLabel("\(item.isVideo ? "영상" : "사진") \(item.name)")
    }
    private struct WsDim: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed) }
    }
}
