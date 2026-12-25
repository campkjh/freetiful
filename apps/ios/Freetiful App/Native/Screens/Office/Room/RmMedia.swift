import SwiftUI

/// 모아 보기 — [사진/동영상 | 파일 | 링크](웹 RoomDrawer 의 MediaPage)
struct RmMediaScreen: View {
    enum Kind: String, CaseIterable {
        case image, file, link
        var title: String { switch self { case .image: "사진/동영상"; case .file: "파일"; case .link: "링크" } }
        var none: String { switch self { case .image: "사진·동영상이 없어요"; case .file: "파일이 없어요"; case .link: "링크가 없어요" } }
    }
    private struct Link: Identifiable { let id: String; let url: String; let from: OtMessage }

    let roomId: String
    @State private var kind: Kind
    @State private var items: [Kind: [OtMessage]] = [:]
    @State private var failed: Set<Kind> = []
    init(roomId: String, kind: String?) {
        self.roomId = roomId
        _kind = State(initialValue: kind.flatMap(Kind.init(rawValue:)) ?? .image)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                RmSegment(items: Kind.allCases.map { ($0, $0.title) }, selection: $kind)
                    .frame(maxWidth: 640).frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
                if let list = items[kind] {
                    if list.isEmpty { OfBlank(kind == .image ? "picture" : kind.rawValue, kind.none, top: 90) }
                    else { page(list).transition(.opacity) }
                } else if failed.contains(kind) {
                    FTErrorView(message: "불러오지 못했어요") { failed.remove(kind); Task { await load(kind) } }.padding(.top, 40)
                } else { waiting }
            }
            .padding(.bottom, 24)
        }
        .ftBar("모아 보기")
        .task(id: kind) { await load(kind) }
    }

    @ViewBuilder private func page(_ list: [OtMessage]) -> some View {
        switch kind {
        case .image:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 2)], spacing: 2) {
                ForEach(list) { m in
                    Button { FTHaptic.tap(); OtPreview.open(m, among: list.filter(\.isViewable)) } label: {
                        Color.clear.aspectRatio(1, contentMode: .fit).overlay { RmThumb(m: m, side: 130) }.clipped().contentShape(Rectangle()).ftZoomSource("rm-\(m.id)", radius: 0)
                    }
                    .buttonStyle(FTPress(scale: 0.97)).accessibilityLabel(m.isVideo ? "동영상 보기" : m.attachment?.name ?? "사진")
                }
            }
        case .file:
            ForEach(Array(list.enumerated()), id: \.element.id) { i, m in
                row { OtPreview.open(m) } mark: { RmBadge(name: m.attachment?.name ?? "", mime: m.attachment?.mime ?? "", size: 42, radius: 12) } text: {
                    Text(m.attachment?.name ?? "").ft(15, .semibold, .ftInk, ls: -0.2).lineLimit(1).truncationMode(.middle)
                    Text("\(m.attachment?.sizeLabel ?? "") · \(m.senderName) · \(OtFormat.monthDay(m.at))").ft(12.5, .regular, .ftHint, ls: 0).lineLimit(1)
                } tail: { OfIcon("download", 18, .ftHint) }
                .ftRise(Double(min(i, 12)) * 0.018, distance: 8)
            }
        case .link:
            ForEach(links(list)) { l in
                row { FTNav.shared.openExternal(l.url) } mark: {
                    OfIcon("link", 19, .ftBlue).frame(width: 42, height: 42).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } text: {
                    Text(l.url.replacing(/^https?:\/\//.ignoresCase(), with: "")).ft(15, .semibold, .ftInk, ls: -0.2).lineLimit(1)
                    Text("\(l.from.senderName) · \(OtFormat.stamp(l.from.at))").ft(12.5, .regular, .ftHint, ls: 0).lineLimit(1)
                } tail: { EmptyView() }
            }
        }
    }
    private func links(_ list: [OtMessage]) -> [Link] { list.flatMap { m in m.links.enumerated().map { Link(id: "\(m.id)-\($0.offset)", url: $0.element, from: m) } } }

    private func row<Mark: View, Words: View, Tail: View>(_ action: @escaping () -> Void, @ViewBuilder mark: () -> Mark, @ViewBuilder text: () -> Words, @ViewBuilder tail: () -> Tail) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 12) {
                mark()
                VStack(alignment: .leading, spacing: 2) { text() }.frame(maxWidth: .infinity, alignment: .leading)
                tail()
            }
            .padding(.horizontal, 20).padding(.vertical, 6).frame(minHeight: 62)
        }
        .buttonStyle(FTRowPress()).ftReadable()
    }

    @ViewBuilder private var waiting: some View {
        if kind == .image {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 2)], spacing: 2) {
                ForEach(0..<12, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit).overlay { FTShimmer() } }
            }
        } else {
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 12) {
                    FTSkeleton(42, 42, radius: 12)
                    VStack(alignment: .leading, spacing: 7) { FTSkeleton(180, 14, radius: 5); FTSkeleton(120, 11, radius: 5) }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20).frame(height: 62).ftReadable()
            }
        }
    }

    private func load(_ kind: Kind) async {
        guard items[kind] == nil, !failed.contains(kind) else { return }
        let r = await OfficeAPI.call("media", ["room_id": roomId, "kind": kind.rawValue, "video": true], timeout: 20)
        guard !r.cancelled else { return }
        withAnimation(.ftSnappy) {
            if let j = r.j { items[kind] = j.items.arr.map(OtMessage.init) } else { failed.insert(kind) }
        }
    }
}
