import SwiftUI

/// 내 리뷰 관리 — 웹 my/reviews. 사회자는 받은 리뷰(답글 쓰기까지), 고객은 내가 쓴 리뷰
struct MyReviewsScreen: View {
    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        let image: String?
        let seed: String
        let date: Date?
        let rating: Double
        let text: String
        let photos: [String]
        var reply: String?
        init(_ j: J) {
            id = j.id.str
            let pro = j.proProfile
            name = pro.user.name.text ?? j.reviewer.name.text ?? "고객"
            image = (pro.images.arr.first { $0.isPrimary.bool } ?? pro.images.arr.first)?.imageUrl.text ?? pro.user.profileImageUrl.text ?? j.reviewer.profileImageUrl.text
            seed = pro.id.text ?? j.reviewer.id.text ?? id
            date = j.createdAt.date
            let values = FTReview.parts.compactMap { j[$0.1].d }.filter { $0 > 0 }
            rating = values.isEmpty ? j.avgRating.d ?? 0 : values.reduce(0, +) / Double(values.count)
            text = j.comment.str.trimmingCharacters(in: .whitespacesAndNewlines)
            photos = (j.images.arr.isEmpty ? j.photos.arr : j.images.arr).compactMap { $0.text ?? $0.imageUrl.text ?? $0.url.text }
            reply = j.proReply.text ?? j.reply.text
        }
    }
    private struct Page { var items: [Item]; let total: Int; let average: Double }

    @State private var list = FTResource<Page>("my.reviews", user: true, fetch: { try await FTAPI.get("/review/mine", ["page": 1, "limit": 50], fresh: true) }, map: { j in
        let items = j.rows.map(Item.init).filter { !$0.id.isEmpty }
        return Page(items: items, total: max(j.total.i ?? 0, items.count), average: j.avgRating.d ?? (items.isEmpty ? 0 : items.reduce(0) { $0 + $1.rating } / Double(items.count)))
    })
    @State private var replying: Item?
    private let isPro = FTSession.shared.user?.isPro == true || FTSession.shared.user?.raw.proProfile.status.str == "approved"

    var body: some View {
        MyPage("내 리뷰 관리", isPro ? "고객이 남긴 리뷰를 모아 봤어요" : "내가 남긴 리뷰를 모아 봤어요", refresh: { await list.load(force: true) }) {
            FTLoad(resource: list) { page in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        stat("전체 리뷰", page.total.comma)
                        Rectangle().fill(Color.ftLine).frame(width: 1, height: 40)
                        HStack(alignment: .bottom, spacing: 6) {
                            stat("평균 평점", page.items.isEmpty ? "-" : String(format: "%.1f", page.average), star: true)
                        }
                    }
                    .padding(.vertical, 20)
                    .myCard()
                    .mySlide(0)
                    if page.items.isEmpty {
                        MyEmpty(title: "아직 리뷰가 없습니다", message: isPro ? "거래가 완료되고 리뷰가 작성되면\n이곳에서 관리할 수 있습니다" : "행사가 끝나면 사회자에게 리뷰를 남길 수 있어요")
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(page.items.enumerated()), id: \.element.id) { i, item in
                                row(item).mySlide(i + 1)
                                if i < page.items.count - 1 { Rectangle().fill(Color.ftFill).frame(height: 1) }
                            }
                        }
                        .padding(.top, 8)
                    }
                }
            } skeleton: {
                VStack(spacing: 24) {
                    FTSkeleton(nil, 96, radius: 16)
                    FTReviewSkeleton(count: 3)
                }
            }
        }
        .task { await list.load() }
        .ftSheet(item: $replying) { item in
            MyReplySheet(item: item) { text in
                list.mutate { page in if let i = page.items.firstIndex(where: { $0.id == item.id }) { page.items[i].reply = text } }
            }
        }
    }

    private func stat(_ label: String, _ value: String, star: Bool = false) -> some View {
        VStack(spacing: 6) {
            Text(label).ft(13, .regular, .ftHint)
            HStack(spacing: 4) {
                if star { Image(systemName: "star.fill").font(.system(size: 19)).foregroundStyle(Color.ftStar) }
                Text(value).ft(24, .bold, .ftInk).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                FTAvatar(item.image, seed: item.seed, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).ft(16, .semibold, .ftInk2)
                    HStack(spacing: 6) {
                        FTStars(rating: item.rating, size: 14)
                        Text(FTDate.text(item.date, "yyyy. M. d.")).ft(13, .regular, .ftHint)
                    }
                }
                Spacer(minLength: 0)
            }
            if !item.text.isEmpty { Text(item.text).ft(15, .regular, .ftInk3, lh: 1.6).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            if !item.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(item.photos.enumerated()), id: \.offset) { i, src in
                            Button { FTPhotoViewer.show(item.photos, at: i) } label: { FTImage(src, side: 88).frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)) }.buttonStyle(FTPress())
                        }
                    }
                }
            }
            if let reply = item.reply {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isPro ? "내 답글" : "사회자 답글").ft(13, .bold, .ftBlue)
                    Text(reply).ft(14, .regular, .ftInk3, lh: 1.55).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(ft: 0xF2F7FF), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if isPro { FTPill(title: item.reply == nil ? "답글 쓰기" : "답글 고치기", height: 36) { replying = item } }
        }
        .padding(.vertical, 20)
    }
}

/// 답글 — 쓰면 고객에게 알림이 간다
private struct MyReplySheet: View {
    let item: MyReviewsScreen.Item
    let onDone: (String) -> Void
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false
    @Environment(\.ftDismissSheet) private var dismiss
    var body: some View {
        FTSheet("\(item.name)님에게 답글", desc: "리뷰 아래에 보이고, 고객에게 알림이 가요.") {
            FTTextArea(nil, "감사한 마음을 전해 보세요", text: $text, minLines: 5, limit: 500, error: error)
        } footer: {
            FTButton(item.reply == nil ? "답글 남기기" : "고치기", loading: busy, enabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { Task { await send() } }
        }
        .onAppear { if text.isEmpty { text = item.reply ?? "" } }
    }
    private func send() async {
        let next = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !next.isEmpty else { return }
        ftHideKeyboard()
        busy = true
        defer { busy = false }
        do {
            try await FTAPI.post("/review/\(item.id)/reply", ["reply": next])
            FTHaptic.success()
            onDone(next)
            dismiss()
            FTToast.show("답글을 남겼어요")
        } catch { if let m = error.ftMessage { FTHaptic.error(); withAnimation { self.error = m } } }
    }
}
