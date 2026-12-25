import SwiftUI

/// 사진 모아보기 — 이 방에서 주고받은 사진을 최근 것부터, 달마다 묶어서
struct ChatPhotosScreen: View {
    private struct Photo: Identifiable { let id: String; let src: String; let at: Date }
    private struct Month: Identifiable { let id: String; var list: [Photo] }

    let roomId: String
    @State private var photos: [Photo] = []
    @State private var page = 0
    @State private var more = true
    @State private var loading = false
    @State private var failed = false
    @State private var width: CGFloat = 0

    init(_ c: FTRoutes.Context) { roomId = c["id"] }

    private var columns: Int { max(3, Int(width / 150)) }
    private var side: CGFloat { max(60, (width - CGFloat(columns - 1) * 2) / CGFloat(columns)) }
    private var months: [Month] {
        var out: [Month] = []
        for p in photos {
            let name = FTDate.text(p.at, "yyyy년 M월")
            if out.last?.id == name { out[out.count - 1].list.append(p) } else { out.append(Month(id: name, list: [p])) }
        }
        return out
    }

    var body: some View {
        Group {
            if photos.isEmpty, failed { FTErrorView(message: "사진을 불러오지 못했어요") { Task { await load(reset: true) } } }
            else if photos.isEmpty, !more { FTEmpty("주고받은 사진이 없어요", icon: "icon-chat-kr-gallery").frame(maxWidth: .infinity, maxHeight: .infinity) }
            else { grid }
        }
        .background(Color.white.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .ftBar("사진 모아보기")
        .task { if photos.isEmpty { await load(reset: true) } }
    }

    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if photos.isEmpty {
                    LazyVGrid(columns: items, spacing: 2) { ForEach(0..<(columns * 5), id: \.self) { _ in FTSkeleton(side, side, radius: 0) } }.padding(.top, 48)
                }
                ForEach(months) { month in
                    Text(month.id).ft(16, .bold).padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 10)
                    LazyVGrid(columns: items, spacing: 2) {
                        ForEach(month.list) { p in
                            Button { open(p) } label: {
                                FTImage(p.src, side: side, placeholder: .ftFill).frame(width: side, height: side).clipped().contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress(scale: 0.98))
                            .ftZoomSource("chat-photo-\(p.id)", radius: 0)
                            .accessibilityLabel("사진, \(FTDate.text(p.at, "M월 d일"))")
                            .onAppear { if p.id == photos.last?.id { Task { await load(reset: false) } } }
                        }
                    }
                }
                if loading, !photos.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24) }
            }
        }
        .refreshable { await load(reset: true) }
    }
    private var items: [GridItem] { Array(repeating: GridItem(.fixed(side), spacing: 2), count: columns) }

    private func open(_ p: Photo) {
        guard let at = photos.firstIndex(where: { $0.id == p.id }) else { return }
        FTPhotoViewer.show(media: photos.map { FTMedia(src: $0.src) }, at: at) { i in "chat-photo-\(photos.indices.contains(i) ? photos[i].id : "")" }
    }

    private func load(reset: Bool) async {
        guard !loading, reset || more else { return }
        loading = true
        defer { loading = false }
        let next = reset ? 1 : page + 1
        do {
            let j = try await FTAPI.get("/chat/rooms/\(roomId)/photos", ["page": next, "limit": 30], fresh: true)
            let got = j.rows.compactMap { r -> Photo? in
                // 이모티콘도 사진으로 남아 있어 뺀다
                guard let id = r.id.text, let src = r.content.text, !src.contains("/images/chat-stickers/"), let at = r.createdAt.date else { return nil }
                return Photo(id: id, src: src, at: at)
            }
            let known = reset ? [] : Set(photos.map(\.id))
            photos = (reset ? [] : photos) + got.filter { !known.contains($0.id) }
            page = next
            more = j.hasMore.bool
            failed = false
            // 한 장이 통째로 이모티콘이면 다음 장을 바로
            if got.isEmpty, more { loading = false; await load(reset: false) }
        } catch { if error.ftMessage != nil { failed = true } }
    }
}
