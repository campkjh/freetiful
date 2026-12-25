import SwiftUI

/// 사회자 리뷰 한 줄 — 웹 lib/pro-reviews.ts 와 같은 가리기 규칙(이름 '김**' · 익명)
struct FTReview: Identifiable, Equatable {
    let id: String
    let name: String
    let avatar: String?
    let rating: Double
    let date: Date?
    let text: String
    let photos: [String]
    let reply: String?
    let replyDate: Date?
    let authorId: String
    let raw: J

    init(_ j: J) {
        raw = j
        id = j.id.str
        let anonymous = j.isAnonymous.bool || j.isAnonymous.str == "true"
        name = anonymous ? "익명" : j.reviewer.name.text.map { "\($0.prefix(1))**" } ?? "고객"
        avatar = anonymous ? nil : j.reviewer.profileImageUrl.text
        rating = min(5, max(0, j.avgRating.d ?? 0))
        date = j.createdAt.date
        text = (j.comment.text ?? j.content.text ?? j.body.text ?? j.review.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        photos = (j.images.arr.isEmpty ? j.photos.arr : j.images.arr).compactMap { $0.text ?? $0.imageUrl.text ?? $0.url.text }
        reply = j.proReply.text
        replyDate = j.proRepliedAt.date ?? j.updatedAt.date
        authorId = j.reviewer.id.str
    }
    /// 항목별 점수 — 이름 · 서버 칸(웹 SCORE_KEYS 차례)
    static let parts = [("경력", "ratingExperience"), ("만족도", "ratingSatisfaction"), ("구성력", "ratingComposition"), ("위트", "ratingWit"), ("발성", "ratingVoice"), ("이미지", "ratingAppearance")]
    var scores: [(name: String, value: Double)] { Self.parts.compactMap { part in (raw[part.1].d ?? 0) > 0 ? (part.0, raw[part.1].d ?? 0) : nil } }
    static func == (a: FTReview, b: FTReview) -> Bool { a.id == b.id && a.text == b.text && a.reply == b.reply && a.rating == b.rating }

    struct Page: Equatable {
        var items: [FTReview]
        var total: Int
        var average: Double { items.isEmpty ? 0 : items.reduce(0) { $0 + $1.rating } / Double(items.count) }
    }
    static func page(_ j: J) -> Page {
        var seen = Set<String>()
        let items = j.rows.map(FTReview.init).filter { !$0.id.isEmpty && seen.insert($0.id).inserted }.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        let total = j.meta.total.i ?? j.total.i ?? j.data.meta.total.i ?? j.data.total.i ?? items.count
        return Page(items: items, total: max(total, items.count))
    }
}

/// 사회자마다 하나씩 — 리뷰와 AI 스타일 소개(같은 사회자를 다시 열면 바로)
@MainActor
final class FTReviewStore {
    struct Style: Equatable { let summary: String; let keywords: [String] }
    let reviews: FTResource<FTReview.Page>
    let style: FTResource<Style?>
    private static var kept: [String: FTReviewStore] = [:]
    static func of(_ pro: String) -> FTReviewStore {
        if let hit = kept[pro] { return hit }
        let made = FTReviewStore(pro)
        kept[pro] = made
        return made
    }
    private init(_ pro: String) {
        reviews = FTResource(nil, fetch: { try await FTAPI.get("/review/pro/\(pro)", ["limit": 100]) }, map: FTReview.page)
        style = FTResource(nil, fetch: { try await FTAPI.get("/review/pro/\(pro)/summary") }, map: { j in
            let d = j.data.isObject ? j.data : j
            return d.summary.text.map { Style(summary: $0, keywords: d.keywords.strings) }
        })
    }
}

/// 리뷰 한 줄(댓글 결) — 프사 36 · 이름 15 + 별 · 본문 16 · 사진 · 시각, 사회자 답글은 한 칸 들여
struct FTReviewRow<Menu: View>: View {
    let review: FTReview
    let proName: String
    let proImage: String
    let proId: String
    var first = false
    /// 항목별 점수도 보인다(리뷰 전체보기)
    var scored = false
    @ViewBuilder var menu: () -> Menu

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            FTAvatar(review.avatar, seed: review.id, size: 36)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(review.name).ft(15, .bold, .ftInk2, ls: -0.2)
                    if review.rating > 0 { FTStars(rating: review.rating.rounded(), size: 11.5) }
                    Spacer(minLength: 0)
                    menu()
                }
                .frame(minHeight: 20)
                if scored, !review.scores.isEmpty {
                    FTFlow(gap: 4, lineGap: 4) {
                        ForEach(review.scores, id: \.name) { item in
                            HStack(spacing: 4) {
                                Text(item.name).ft(12, .medium, .ftSub)
                                Text(item.value.formatted(.number.precision(.fractionLength(0...1)))).ft(12, .bold, .ftBlue)
                            }
                            .padding(.horizontal, 7).frame(height: 22)
                            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                    .padding(.top, 6)
                }
                if !review.text.isEmpty { Text(review.text).ft(16, .regular, .ftInk, lh: 1.6).textSelection(.disabled).padding(.top, scored ? 8 : 4) }
                if !review.photos.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(review.photos.prefix(6).enumerated()), id: \.offset) { i, src in
                                Button { FTHaptic.tap(); FTPhotoViewer.show(review.photos, at: i) } label: {
                                    FTImage(src, side: 84).frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(FTPress())
                            }
                        }
                    }
                    .scrollClipDisabled()
                    .padding(.top, 10)
                }
                if let date = review.date { Text(FTDate.relative(date)).ft(13.5, .regular, .ftHint).padding(.top, 6) }
                if let reply = review.reply {
                    HStack(alignment: .top, spacing: 8) {
                        FTAvatar(proImage, seed: proId, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(proName).ft(14.5, .bold, .ftInk2)
                                Text("사회자").ft(12, .bold, .ftBlue, ls: 0).padding(.horizontal, 6).frame(height: 20).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            Text(reply).ft(15, .regular, .ftInk, lh: 1.6)
                            if let at = review.replyDate { Text(FTDate.relative(at)).ft(13, .regular, .ftHint).padding(.top, 2) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 12)
                }
            }
        }
        .padding(.vertical, 16)
        .overlay(alignment: .top) { if !first { Rectangle().fill(Color.ftFill).frame(height: 1) } }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension FTReviewRow where Menu == EmptyView {
    init(review: FTReview, proName: String, proImage: String, proId: String, first: Bool = false) {
        self.init(review: review, proName: proName, proImage: proImage, proId: proId, first: first) { EmptyView() }
    }
}

struct FTReviewSkeleton: View {
    var count = 4
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    FTSkeleton(36, 36, radius: 18)
                    VStack(alignment: .leading, spacing: 9) {
                        FTSkeleton(96, 15, radius: 6)
                        FTSkeleton(nil, 15, radius: 6).padding(.trailing, 36)
                        FTSkeleton(nil, 15, radius: 6).padding(.trailing, 110)
                    }
                }
                .padding(.vertical, 16)
                .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Color.ftFill).frame(height: 1) } }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 사회자 카드의 '리뷰'를 누르면 뜨는 시트 — 웹 ProReviewsSheet
struct FTProReviewsSheet: View {
    let pro: FTPro
    @State private var shown = 15

    var body: some View {
        let store = FTReviewStore.of(pro.id)
        let page = store.reviews.value
        let average = (page?.average ?? 0) > 0 ? page?.average ?? 0 : pro.rating
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                (Text("리뷰 ").foregroundStyle(Color.ftInk) + Text("\(max(page?.total ?? 0, pro.reviews))").foregroundStyle(Color.ftBlue)).font(.ft(19, .bold)).tracking(-0.4)
                HStack(spacing: 6) {
                    if average > 0 {
                        FTStars(rating: average.rounded(), size: 11.5)
                        Text(String(format: "%.1f", average)).ft(14, .semibold, .ftInk3)
                        Text("·").ft(14, .regular, .ftHint)
                    }
                    Text(pro.name).ft(14, .regular, .ftHint).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 12)
            Rectangle().fill(Color.ftFill).frame(height: 1)
            ScrollView {
                if let page {
                    if page.items.isEmpty {
                        FTEmpty(pro.reviews > 0 ? "후기 본문은 아직 없어요" : "아직 리뷰가 없어요",
                                pro.reviews > 0 ? "별점만 남긴 후기예요. 본문이 등록되면 여기에 보여요" : "행사를 마친 고객의 후기가 여기에 쌓여요").padding(.top, 80)
                    } else {
                        LazyVStack(spacing: 0) {
                            FTStyleCard(style: store.style.value ?? nil, loading: store.style.isLoading).padding(.top, 16)
                            ForEach(Array(page.items.prefix(shown).enumerated()), id: \.element.id) { i, review in
                                FTReviewRow(review: review, proName: pro.name, proImage: pro.avatar, proId: pro.id, first: i == 0)
                                    .ftRise(i < 8 ? 0.1 + Double(i) * 0.04 : 0)
                                    .onAppear { if i >= shown - 4, shown < page.items.count { shown += 15 } }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                } else if store.reviews.error != nil {
                    FTEmpty("리뷰를 불러오지 못했어요", "잠시 후 다시 시도해 주세요", button: "다시 시도") { Task { await store.reviews.load(force: true) } }.padding(.top, 80)
                } else {
                    FTReviewSkeleton().padding(.horizontal, 20)
                }
            }
        }
        .ftReadable(560)
        .background(Color.white.ignoresSafeArea())
        .task {
            if pro.reviews >= 2 { Task { await store.style.load(fresh: 600) } }
            await store.reviews.load(fresh: 300)
        }
    }
}

// MARK: - AI

/// 프리티풀 AI 아이콘(보라 → 하늘 네 갈래 별) — 웹 components/icons/AiIcon
struct FTAiIcon: View {
    var size: CGFloat = 24
    var tile = true
    var spin = false
    @State private var turn = false
    var body: some View {
        ZStack {
            if tile {
                RoundedRectangle(cornerRadius: size * 0.31, style: .continuous).fill(LinearGradient(colors: [Color(ft: 0xF8FBFF), Color(ft: 0xEDF3FE)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous).strokeBorder(Color(ft: 0xE3EBFA), lineWidth: max(0.5, size * 0.033)))
            }
            FTStarShape().fill(LinearGradient(stops: [.init(color: Color(ft: 0xA9A4FA), location: 0), .init(color: Color(ft: 0x6A6CF6), location: 0.42), .init(color: Color(ft: 0x4F86F4), location: 0.72), .init(color: Color(ft: 0x7BD0FA), location: 1)],
                                              startPoint: UnitPoint(x: 0.24, y: 0.05), endPoint: UnitPoint(x: 0.66, y: 1)))
                .frame(width: size * (tile ? 0.6 : 0.8), height: size * (tile ? 0.6 : 0.8))
                .rotationEffect(.degrees(spin && turn ? 360 : 0))
                .animation(spin ? .linear(duration: 2.4).repeatForever(autoreverses: false) : .default, value: turn)
        }
        .frame(width: size, height: size)
        .onAppear { turn = true }
        .accessibilityHidden(true)
    }
}
private struct FTStarShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), k = r.width / 19
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + (x - 2.5) * k, y: r.minY + (y - 2.5) * k) }
        var path = Path()
        path.move(to: p(12, 2.5))
        path.addCurve(to: p(21.5, 12), control1: p(12.8, 8.4), control2: p(15.4, 11.1))
        path.addCurve(to: p(12, 21.5), control1: p(15.4, 12.9), control2: p(12.8, 15.6))
        path.addCurve(to: p(2.5, 12), control1: p(11.2, 15.6), control2: p(8.6, 12.9))
        path.addCurve(to: p(12, 2.5), control1: p(8.6, 11.1), control2: p(11.2, 8.4))
        path.closeSubpath()
        _ = c
        return path
    }
}

/// '이 사회자의 스타일을 소개합니다' — 실제 리뷰 AI 요약. 칸이 펼쳐지고 문장이 낱말마다 또렷해진다. 웨딩 파트너 상세도 같은 카드
struct FTStyleCard: View {
    let style: FTReviewStore.Style?
    var loading = false
    var title = "이 사회자의 스타일을 소개합니다"
    var waiting = "리뷰를 읽고 있어요…"
    @State private var open = false
    @State private var breathe = false

    var body: some View {
        if loading || style != nil {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    FTAiIcon(size: 20, tile: false, spin: style == nil)
                    Text(title).font(.ft(17, .bold)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(LinearGradient(colors: [Color(ft: 0x8A1F3D), Color(ft: 0x6A2C8F), Color(ft: 0x4A3AA8)], startPoint: .leading, endPoint: .trailing))
                }
                if let style {
                    if open {
                        let words = style.summary.split(whereSeparator: \.isWhitespace).map(String.init)
                        FTWords(words: words).padding(.top, 12)
                        if !style.keywords.isEmpty {
                            FTFlow(gap: 6, lineGap: 6) {
                                ForEach(Array(style.keywords.enumerated()), id: \.offset) { i, word in
                                    Text(word).ft(13, .semibold, Color(ft: 0x6A4BB8)).padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color(ft: 0xEFE6FB)))
                                        .ftRise(0.35 + Double(words.count) * 0.045 + Double(i) * 0.08, distance: 8)
                                }
                            }
                            .padding(.top, 12)
                        }
                    }
                } else {
                    Text(waiting).ft(14, .regular, Color(ft: 0x9A8FAE)).padding(.top, 10).opacity(breathe ? 0.45 : 1)
                        .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { breathe = true } }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(ft: 0xFFF7FA), Color(ft: 0xFBF7FF), Color(ft: 0xF6F8FF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(ft: 0xF5E4EE)))
            .task(id: style != nil) {
                guard style != nil, !open else { return }
                try? await Task.sleep(for: .milliseconds(200))
                withAnimation(.ftOut(0.6)) { open = true }
            }
        }
    }
}

/// 낱말마다 흐림 → 또렷
private struct FTWords: View {
    let words: [String]
    @State private var at = Date()
    @State private var done = false
    var body: some View {
        TimelineView(.animation(paused: done)) { clock in
            let t = clock.date.timeIntervalSince(at) - 0.15
            words.enumerated().reduce(Text("")) { all, item in
                let a = done ? 1 : min(1, max(0, (t - Double(item.offset) * 0.045) / 0.4))
                return all + Text(item.element + " ").foregroundStyle(Color(ft: 0x333D4B, a))
            }
            .font(.ft(15.5)).tracking(-0.3).lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            at = Date()
            try? await Task.sleep(for: .seconds(0.7 + Double(words.count) * 0.045))
            done = true
        }
        .accessibilityElement()
        .accessibilityLabel(words.joined(separator: " "))
    }
}
