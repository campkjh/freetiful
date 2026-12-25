import SwiftUI

/// 피드 카드 — 토스식(프로필 · 이름 · 배지 · 팔로우 / 본문 / 투표 · 사진 / 분야 · 태그 / 액션)
struct CommunityCard: View {
    let post: CommunityPost
    /// 펼친 듀오: 옆 칸에서 읽고 있는 글
    var reading = false
    let onOpen: () -> Void
    let onComments: () -> Void
    private var big: Bool { FTLayout.shared.isRoomy }

    var body: some View {
        HStack(alignment: .top, spacing: big ? 12 : 10) {
            CommunityAuthorFace(post: post)
            VStack(alignment: .leading, spacing: 0) {
                CommunityAuthor(post: post)
                text
                if post.poll != nil { CommunityPollView(post: post).padding(.top, 14) }
                if post.quiz != nil { CommunityQuizView(post: post).padding(.top, 14) }
                photos
                CommunityChips(post: post).padding(.top, 12)
                CommunityLikers(post: post).padding(.top, 12)
                CommunityActions(post: post, onComments: onComments).padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, big ? 4 : 2)
        .padding(.top, big ? 22 : 18)
        .padding(.bottom, big ? 14 : 10)
        .background {
            let shape = RoundedRectangle(cornerRadius: reading ? 18 : 0, style: .continuous)
            shape.fill(reading ? Color.ftFillSoft : .white).overlay { shape.strokeBorder(reading ? Color.ftLine : .clear) }.padding(.horizontal, -10)
        }
        .contentShape(Rectangle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 20, style: .continuous).inset(by: -10))
        .onTapGesture(perform: onOpen)
        .contextMenu {
            CommunityMenu(items: [
                FTMenuItem("링크 복사", symbol: "link") { CommunityStore.shared.copyLink(post) },
                FTMenuItem("공유하기", symbol: "square.and.arrow.up") { CommunityStore.shared.share(post) },
            ] + (post.isMine || post.userId.isEmpty ? [] : FTReport.items(.post(post.id), userId: post.userId, name: post.nickname) {
                CommunityStore.shared.drop { $0.userId == post.userId }
            }))
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "글 보기", onOpen)
    }

    @ViewBuilder private var text: some View {
        let body = post.v.body
        if !body.isEmpty {
            Text(body).ft(big ? 17.5 : 16.5, .regular, .ftInk, lh: 1.65, ls: -0.3)
                .lineLimit(post.isLong ? 8 : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
            if post.isLong { Text("더보기").ft(15.5, .medium, .ftHint).padding(.top, 2) }
        }
    }

    @ViewBuilder private var photos: some View {
        let list = post.images
        if let first = list.first {
            Group {
                if list.count == 1 {
                    CommunityPhoto(src: first, maxHeight: 600, hidden: post.hidden, onReveal: reveal)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                        ForEach(Array(list.prefix(4).enumerated()), id: \.offset) { i, src in cell(src, i, extra: i == 3 ? list.count - 4 : 0) }
                    }
                }
            }
            .background(Color.ftFill)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .frame(maxWidth: 528, alignment: .leading)
            .padding(.top, 14)
        }
    }

    private func cell(_ src: String, _ index: Int, extra: Int) -> some View {
        Color.ftFill
            .aspectRatio(1, contentMode: .fit)
            .overlay { FTImage(src, side: 270).blur(radius: post.hidden ? 18 : 0).scaleEffect(post.hidden ? 1.05 : 1) }
            .overlay {
                if post.hidden { CommunityBlindCover(onReveal: reveal).transition(.opacity) }
                else if extra > 0 { Color.black.opacity(0.42).overlay { Text("+\(extra)").ft(20, .bold, .white) } }
            }
            .clipped()
    }

    private func reveal() { withAnimation(.easeOut(duration: 0.35)) { post.revealed = true } }
}

/// FTMenuItem 묶음을 길게 누르기 · Menu 안에 그린다
struct CommunityMenu: View {
    let items: [FTMenuItem]
    private let fresh = FTFresh()
    /// 글자는 골라지지 않는다 — 복사는 길게 눌러서
    @MainActor static func copy(_ text: String) -> FTMenuItem {
        FTMenuItem("복사하기", symbol: "doc.on.doc") { UIPasteboard.general.string = text; FTHaptic.success(); FTToast.show("복사했어요") }
    }
    var body: some View {
        ForEach(FTSlot.all(items)) { slot in
            let item = slot.item
            if item.separated { Divider() }
            Button(role: item.danger ? .destructive : nil, action: item.action) {
                if item.on { Label(item.title, systemImage: "checkmark") }
                else if let symbol = item.symbol { Label(item.title, systemImage: symbol) }
                else if let icon = item.icon, let image = FTGlyph.image(icon, 22) { Label { Text(item.title) } icon: { Image(uiImage: image) } }
                else { Text(item.title) }
            }
        }
    }
}

struct CommunityCardSkeleton: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            FTSkeleton(42, 42, radius: 21)
            VStack(alignment: .leading, spacing: 10) {
                FTSkeleton(120, 16)
                FTSkeleton(84, 13)
                FTSkeleton(nil, 15).padding(.top, 6)
                FTSkeleton(nil, 15)
                FTSkeleton(180, 15)
                HStack(spacing: 20) { FTSkeleton(44, 20); FTSkeleton(44, 20); FTSkeleton(24, 20) }.padding(.top, 8)
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1) }
    }
}
