import SwiftUI

/// 펼친 듀오에서 목록을 둔 채 오른쪽에 여는 글 — 웹 PC 의 옆 패널(글 주소로 넘어가지 않아 목록 자리가 그대로 남는다)
struct CommunityPanel: View {
    let post: CommunityPost
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Text(post.groupName).ft(17, .bold, .ftInk, ls: -0.3).lineLimit(1)
                Spacer(minLength: 8)
                Button { FTHaptic.tap(); CommunityStore.shared.share(post) } label: { glyph(FTBarItem.share {}) }.buttonStyle(FTPress(scale: 0.9)).accessibilityLabel("공유하기")
                Menu { CommunityMenu(items: CommunityPostMenu.items(post, onGone: onClose)) } label: { glyph(FTBarItem.more([])) }.accessibilityLabel("더보기")
                Button { FTHaptic.tap(); onClose() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ftInk).frame(width: 42, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel("글 닫기")
            }
            .padding(.leading, 20).padding(.trailing, 6)
            .frame(height: 56)
            CommunityDetail(post: post, onGone: onClose)
        }
        .background(Color.white.ignoresSafeArea())
        .overlay(alignment: .leading) { Color.ftFill.frame(width: 1).ignoresSafeArea() }
    }
    @ViewBuilder private func glyph(_ item: FTBarItem) -> some View {
        if let image = item.image { Image(uiImage: image).renderingMode(.template).foregroundStyle(Color.ftInk).frame(width: 42, height: 44).contentShape(Rectangle()) }
    }
}
