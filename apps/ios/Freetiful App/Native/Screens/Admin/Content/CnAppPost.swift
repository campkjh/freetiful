import SwiftUI

/// 앱 웨딩숲 글과 같은 모양(읽기만) — 커뮤니티 상세 · 닉네임 바꾸기 · 운영 글 미리보기가 같이 쓴다.
/// 앱처럼 제목이 본문 첫머리에 없으면 위에 붙여 보인다
struct CnLook {
    var name: String
    var avatar: String?
    /// 사진 아래 파란 글자(운영팀 · 사회자)
    var role: String?
    var bio: String?
    var when = "방금"
    var group: String?
    var title = ""
    var content = ""
    var images: [String] = []
    var likes = 0
    var comments = 0
    var views: Int?
    var text: String {
        let clean = CnText.trim(content)
        return clean.isEmpty ? "" : content.hasPrefix(title) ? content : "\(title)\n\n\(content)"
    }
}

struct CnAppPost<Side: View>: View {
    let look: CnLook
    /// 피드 카드(본문 다섯 줄 · 사진은 바둑판). 아니면 글 상세
    var feed = false
    /// 본문 자리에 회색 막대(이름만 보여 줄 때)
    var blank = false
    /// 아직 안 쓴 칸에 옅은 안내 글
    var hint = false
    let side: Side
    init(_ look: CnLook, feed: Bool = false, blank: Bool = false, hint: Bool = false, @ViewBuilder side: () -> Side = { EmptyView() }) {
        self.look = look; self.feed = feed; self.blank = blank; self.hint = hint; self.side = side()
    }

    private var desk: Bool { AdLook.desk }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 5) {
                    CommunityAvatar(src: look.avatar, name: look.name.isEmpty ? "?" : look.name, size: 42, bg: desk ? Color(ft: 0xF2F4F6) : .ftFill)
                    if let role = look.role { Text(role).ft(13, .semibold, .ftBlue).fixedSize() }
                }
                .frame(width: 44)
                VStack(alignment: .leading, spacing: desk ? 2 : 3) {
                    Text(look.name).ft(16, .bold, .ftInk, lh: 1.4, ls: -0.3).contentTransition(.opacity).animation(.ftSnappy, value: look.name)
                    Text(look.when).ft(14, .regular, .ftHint)
                    if !feed, let bio = look.bio { Text(bio).ft(13, .medium, .ftSub, lh: 1.5).padding(.top, desk ? 3 : 0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                side
            }
            words
            photos
            if let group = look.group, !group.isEmpty {
                Text(group).ft(13, .semibold, .ftSub).padding(.horizontal, 9).frame(height: 25)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous)).padding(.top, 14)
            }
            if !feed, let views = look.views { Text("조회 \(views.comma)").ft(14, .regular, .ftHint).padding(.top, 12) }
            HStack(spacing: 20) {
                count("wf-TossHeart", look.likes).accessibilityLabel("좋아요 \(look.likes)")
                count("wf-TossComment", look.comments).accessibilityLabel("댓글 \(look.comments)")
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var words: some View {
        if blank {
            GeometryReader { box in
                VStack(alignment: .leading, spacing: 10) {
                    ForEach([0.82, 0.94, 0.56], id: \.self) { part in Capsule().fill(Color.ftFill).frame(width: box.size.width * part, height: 12) }
                }
            }
            .frame(height: 56).padding(.top, 18).accessibilityHidden(true)
        } else if !look.text.isEmpty {
            Text(look.text).ft(16, .regular, .ftInk, lh: desk && !feed ? 1.7 : 1.65, ls: -0.2).lineLimit(feed ? 5 : nil).fixedSize(horizontal: false, vertical: desk).padding(.top, feed ? 12 : desk ? 18 : 16)
        } else if hint, look.images.isEmpty {
            Text(look.title.isEmpty ? "제목과 본문을 쓰면 여기에 보여요" : "\(look.title)\n\n본문을 쓰면 여기에 보여요").ft(16, .regular, .ftMute, lh: 1.65).padding(.top, desk ? 18 : 16)
        }
    }

    @ViewBuilder private var photos: some View {
        let list = look.images
        if desk, feed, list.count == 3 { three(list) } else if feed, list.count > 1 {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                ForEach(Array(list.prefix(4).enumerated()), id: \.offset) { i, src in
                    Color.ftFill.aspectRatio(1, contentMode: .fit).overlay { FTImage(src, side: 200) }
                        .overlay { if i == 3, list.count > 4 { Color.black.opacity(0.42).overlay { Text("+\(list.count - 4)").ft(20, .bold, .white) } } }
                        .clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.top, 16)
        } else if !list.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, src in
                    Button { FTPhotoViewer.show(list, at: i) { "cn-\(list[$0])" } } label: {
                        CommunityPhoto(src: src, maxHeight: 520).ftZoomSource("cn-\(src)").clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.985)).accessibilityLabel("사진 \(i + 1) 크게 보기")
                }
            }
            .padding(.top, 16)
        }
    }
    /// 석 장이면 첫 장이 두 줄을 차지한다
    private func three(_ list: [String]) -> some View {
        Color.clear.aspectRatio(1, contentMode: .fit).overlay {
            GeometryReader { box in
                let half = (box.size.width - 3) / 2
                HStack(spacing: 3) {
                    tile(list[0], half, box.size.height)
                    VStack(spacing: 3) { tile(list[1], half, half); tile(list[2], half, half) }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.top, 16)
    }
    private func tile(_ src: String, _ w: CGFloat, _ h: CGFloat) -> some View {
        Color(ft: 0xF2F4F6).overlay { FTImage(src, side: 300) }.frame(width: w, height: h).clipped()
    }
    private func count(_ icon: String, _ n: Int) -> some View {
        HStack(spacing: 6) { FTIcon(icon, 21, .ftSub); Text(n.comma).ft(15, .medium, .ftSub).monospacedDigit() }.accessibilityElement(children: .ignore)
    }
}

/// 앱 글을 담는 흰 상자
struct CnAppBox<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        if AdLook.desk { desk } else { phone }
    }
    /// 맥 — 그림자는 상자에만(안의 사진·이름표에는 번지지 않게)
    private var desk: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return content.padding(18)
            .background { shape.fill(.white).shadow(color: Color(ft: 0x14183C, 0.05), radius: 15, y: 10) }
            .overlay { shape.strokeBorder(Color(ft: 0xEFEFF3)).allowsHitTesting(false) }
    }
    private var phone: some View {
        content.padding(18).background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(ft: 0xEBEEF1)) }
            .shadow(color: Color(ft: 0x14183C, 0.05), radius: 15, y: 10)
    }
}

/// 이름 옆 연필 — 닉네임 바꾸기
struct CnPen: View {
    let author: CnAuthor?
    /// 맥 — 글 상자의 연필은 진하게
    var strong = false
    var body: some View {
        if let author, author.canRename, let id = author.id {
            if AdLook.desk {
                Button { CnNick.open(id) } label: { Mo("line-pencil", strong ? 16 : 15, strong ? DA.sub : Color(ft: 0xB4B4BE)).frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(DAPress(scale: 0.94)).help("닉네임 바꾸기").accessibilityLabel("\(author.nickname) 닉네임 바꾸기")
            } else {
            Button { FTHaptic.tap(); CnNick.open(id) } label: {
                FTIcon("lu-Pencil", 16, .ftHint).frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(FTPress()).padding(-8).accessibilityLabel("\(author.nickname) 닉네임 바꾸기")
            }
        }
    }
}
