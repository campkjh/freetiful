import SwiftUI

/// 공지사항 — 웹 my/announcements(뉴스룸 카드). 넓으면 두 줄, 누르면 본문 시트
struct MyNoticesScreen: View {
    struct Notice: Identifiable {
        let id: String, tag: String, date: String, title: String, text: String, pinned: Bool, art: FTNewsArt
    }
    static func list(_ j: J) -> [Notice] {
        let rows = j.rows
        let arts = FTNoticeArt.deal(rows.map { ($0.id.str, $0.imageUrl.text) })
        return zip(rows, arts).map { n, art in
            Notice(id: n.id.str, tag: n.tag.text ?? "안내", date: FTDate.text(n.publishedAt.date ?? n.createdAt.date, "yyyy.MM.dd"), title: n.title.str, text: n.content.str, pinned: n.isPinned.bool, art: art)
        }
    }

    @State private var data = FTResource<[Notice]>("notices", fetch: { try await FTAPI.get("/announcements") }, map: MyNoticesScreen.list)
    @State private var open: Notice?

    var body: some View {
        MyPage(title: "공지사항", inset: 20, width: 1100, refresh: { await data.load(force: true) }) {
            Text("공지사항").ft(30, .bold, .ftInk, lh: 1.25, ls: -0.8).myTitleIn().accessibilityAddTraits(.isHeader)
        } content: {
            FTLoad(resource: data) { items in
                if items.isEmpty { MyEmpty(title: "등록된 공지사항이 없습니다", message: "새로운 소식이 생기면 이곳에 알려드릴게요.") }
                else {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, n in
                            FTNewsCard(art: n.art, tag: n.tag, date: n.date, title: n.title, pin: n.pinned ? "고정" : nil) { open = n }
                                .mySlide(i, from: 0.22, step: 0.05)
                        }
                    }
                }
            } skeleton: {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(0..<4, id: \.self) { _ in FTShimmer().aspectRatio(4 / 3, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) }
                }
            }
        }
        .task { await data.load() }
        .ftSheet(item: $open) { MyNoticeSheet(notice: $0) }
    }
    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 300), spacing: 16)] }
}

private struct MyNoticeSheet: View {
    let notice: MyNoticesScreen.Notice
    @Environment(\.ftDismissSheet) private var dismiss
    var body: some View {
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    FTImage(notice.art.src, side: 48, placeholder: Color(ft: notice.art.bg)).frame(width: 48, height: 48)
                        .background(Color(ft: notice.art.bg))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    (Text(notice.tag).font(.ft(13, .semibold)).foregroundStyle(Color.ftInk3) + Text(" · \(notice.date)").font(.ft(13)).foregroundStyle(Color.ftHint))
                }
                Text(notice.title).ft(21, .bold, .ftInk, lh: 1.4, ls: -0.5).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                FTLinkText(notice.text, 16, .regular, .ftInk3, lh: 1.75).padding(.top, 12)
            }
        } footer: {
            FTButton("닫기", .secondary) { dismiss() }
        }
    }
}
