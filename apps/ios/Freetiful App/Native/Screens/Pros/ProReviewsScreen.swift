import SwiftUI

/// 리뷰를 쓸 수 있는가 — 이 사회자와 끝낸 결제가 있고 아직 안 썼거나, 내 프로필이거나
enum ProReviewRight: Equatable {
    case checking, none, payment(String), mine
    var canWrite: Bool { switch self { case .payment, .mine: true; default: false } }

    static func check(_ id: String) async -> ProReviewRight {
        guard await FTSession.shared.isLoggedIn else { return .none }
        if let j = try? await FTAPI.get("/payment", ["limit": 100]) {
            let done = j.rows.first { p in
                p.status.str == "completed" && p.reviewId.text == nil
                    && (p.proProfileId.str == id || p.proProfile.id.str == id || p.quotations.arr.contains { $0.proProfileId.str == id })
            }
            if let done { return .payment(done.id.str) }
        }
        if await FTSession.shared.user?.isPro == true, let me = try? await FTAPI.get("/pro/profile"), !me.id.str.isEmpty, me.id.str == id || me.userId.str == id { return .mine }
        return .none
    }
}

/// 리뷰 전체보기 — 웹 (main)/pros/[id]/reviews. 넓으면 왼쪽 점수 칸 | 오른쪽 리뷰 줄
struct ProReviewsScreen: View {
    let id: String
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var store: ProDetailStore
    @State private var pro: ProDetail?
    @State private var right = ProReviewRight.checking
    @State private var hidden = ProReviewGuard.hidden
    @State private var shown = 15
    @State private var width: CGFloat = 0
    @State private var grown = false

    init(_ c: FTRoutes.Context) {
        id = c["id"]
        _store = State(initialValue: ProDetailStore(c["id"]))
        _pro = State(initialValue: c.seed as? ProDetail)
    }

    private var wide: Bool { width >= 760 }
    private var info: ProDetail? { pro ?? store.detail.value }
    private var list: [FTReview] { store.list.filter { !hidden.contains($0.authorId) } }
    private var total: Int { max(store.reviews.reviews.value?.total ?? 0, store.list.count, info?.reviewCount ?? 0) }
    /// 받은 리뷰의 평균(없으면 상세 별점)
    private var average: Double {
        let all = store.list
        return all.isEmpty ? info?.rating ?? 0 : (all.reduce(0) { $0 + $1.rating } / Double(all.count) * 10).rounded() / 10
    }
    private var loading: Bool { store.reviews.reviews.showsSkeleton && store.list.isEmpty }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("top")
                    if wide {
                        HStack(alignment: .top, spacing: 36) {
                            Color.clear.frame(width: 280, height: 1)
                            rows
                        }
                        .padding(.horizontal, 24).padding(.top, 8)
                    } else {
                        summary.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
                        Rectangle().fill(Color.ftFill).frame(height: 1)
                        rows.padding(.horizontal, 20).ftReadable(680)
                    }
                }
                .padding(.bottom, 40)
            }
            .overlay(alignment: .topLeading) { if wide { summary.frame(width: 280).padding(.leading, 24).padding(.top, 20) } }
            .refreshable { await load(force: true) }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.white.ignoresSafeArea())
        .ftBar("리뷰 전체보기")
        .task {
            await load()
            right = await ProReviewRight.check(id)
        }
    }

    private func load(force: Bool = false) async {
        async let a: Void = store.reviews.reviews.load(force: force, fresh: 60)
        // 상세에서 넘어왔으면 상세를 다시 받지 않는다(받을 때마다 조회 수가 오른다)
        if pro == nil { await store.detail.load(fresh: 300) }
        await a
        withAnimation(.ftOut(0.9)) { grown = true }
    }

    // MARK: 점수

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                FTStars(rating: average, size: 21)
                Text(String(format: "%.1f", average)).ft(26, .bold, .ftInk)
                Text("(\(total.comma))").ft(15, .regular, .ftHint)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: wide ? 1 : 2), spacing: 12) {
                ForEach(Array(FTReview.parts.enumerated()), id: \.offset) { i, part in
                    let value = score(part.1)
                    HStack(spacing: 8) {
                        Text(part.0).ft(13, .regular, .ftSub).frame(width: 40, alignment: .leading)
                        Capsule().fill(Color.ftLine).frame(height: 6)
                            .overlay(alignment: .leading) {
                                GeometryReader { box in
                                    Capsule().fill(LinearGradient(colors: [Color(ft: 0x3180F7), Color(ft: 0x6BA5FA)], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: box.size.width * (grown ? value / 5 : 0))
                                        .animation(.ftOut(0.9).delay(Double(i) * 0.05), value: grown)
                                }
                            }
                        Text(String(format: "%.1f", value)).ft(13, .bold, .ftInk).monospacedDigit().frame(width: 24, alignment: .trailing)
                    }
                }
            }
            .padding(.top, 16)
            write.padding(.top, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func score(_ key: String) -> Double {
        let values = store.list.map { $0.raw[key].d ?? 0 }.filter { $0 > 0 }
        let v = values.isEmpty ? info?.rating ?? 0 : values.reduce(0, +) / Double(values.count)
        return min(5, (v * 10).rounded() / 10)
    }

    @ViewBuilder
    private var write: some View {
        if right.canWrite {
            FTButton(right == .mine ? "본인 리뷰 작성하기" : "리뷰 작성하기") { nav.push("/pros/\(id)/reviews/write?from=list") }
        } else if right == .none, FTSession.shared.isLoggedIn {
            Text("행사 완료 후 리뷰를 작성할 수 있습니다").ft(15, .semibold, .ftHint).frame(maxWidth: .infinity).frame(height: 48)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: 줄

    @ViewBuilder
    private var rows: some View {
        if loading {
            FTReviewSkeleton(count: 5)
        } else if store.list.isEmpty, let error = store.reviews.reviews.error {
            FTEmpty("리뷰를 불러오지 못했어요", error, button: "다시 시도") { Task { await load(force: true) } }.padding(.top, 72)
        } else if list.isEmpty {
            if total > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        FTStars(rating: average, size: 13)
                        Text(String(format: "%.1f", average)).ft(13, .bold, .ftInk)
                        Text("(\(total.comma))").ft(12, .regular, .ftHint)
                    }
                    Text("상세 후기 본문은 아직 등록되지 않았습니다. 등록된 평점과 리뷰 수를 기준으로 표시합니다.").ft(14, .regular, .ftInk3, lh: 1.7)
                }
                .padding(.horizontal, 16).padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 24)
            } else {
                FTEmpty("아직 표시할 리뷰가 없습니다", "리뷰가 등록되면 이곳에 바로 보여집니다", icon: "tm-TossChatBubble").padding(.top, 72)
            }
        } else {
            LazyVStack(spacing: 0) {
                if total > store.list.count {
                    Text("나머지 \((total - store.list.count).comma)개 리뷰 상세를 동기화하고 있습니다.").ft(13, .semibold, .ftPrimary)
                        .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(ft: 0xF5F8FF), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.top, 16)
                }
                ForEach(Array(list.prefix(shown).enumerated()), id: \.element.id) { i, review in
                    FTReviewRow(review: review, proName: info?.name ?? "사회자", proImage: info?.avatar ?? "", proId: id, first: i == 0, scored: true) {
                        ProReviewMenu(review: review, pro: info?.name ?? id) { withAnimation(.ftOut(0.35)) { hidden = ProReviewGuard.hidden } }
                    }
                    .ftRise(i < 8 ? 0.05 + Double(i) * 0.05 : 0)
                    .onAppear { if i >= shown - 4, shown < list.count { shown += 15 } }
                }
            }
        }
    }
}
