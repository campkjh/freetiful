import SwiftUI

// 웨딩숲 공용 조각 — 피드 카드 · 상세 · 댓글이 같은 것을 쓴다

/// 프로필 동그라미. 사진이 없으면 이름 첫 글자(웹 .tcard-ava)
struct CommunityAvatar: View {
    let src: String?
    let name: String
    var size: CGFloat = 42
    var bg: Color = .ftFill

    var body: some View {
        ZStack {
            bg
            if let src { FTImage(src, side: size, placeholder: bg) } else { Text(String(name.prefix(1))).ft(size * 0.38, .bold, .ftHint) }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct CommunityBadgeView: View {
    let badge: CommunityBadge
    var small = false
    var body: some View {
        Text(badge.label).ft(small ? 12 : 13.5, .semibold, badge.colors.fg)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, small ? 6 : 7)
            .frame(height: small ? 20 : 24)
            .background(badge.colors.bg, in: RoundedRectangle(cornerRadius: small ? 5 : 6, style: .continuous))
    }
}

/// 이름 · 배지 · 시간 · 팔로워 + 팔로우 단추
struct CommunityAuthor: View {
    let post: CommunityPost
    var bio = false
    private var big: Bool { FTLayout.shared.isRoomy }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                FTFlow(gap: 6, lineGap: 2) {
                    Text(post.nickname).ft(big ? 17 : 16, .bold, .ftInk, ls: -0.3).lineLimit(1)
                    if let badge = post.badges.first { CommunityBadgeView(badge: badge) }
                }
                HStack(spacing: 4) {
                    Text(CommunityText.time(post.createdAt) + (post.isEdited ? " (수정됨)" : ""))
                    Text("·")
                    Text("팔로워 \(post.followers.comma)").contentTransition(.numericText(value: Double(post.followers)))
                }
                .ft(big ? 15 : 14, .regular, .ftHint)
                .lineLimit(1)
                if bio, let text = post.bio { Text(text).ft(13, .medium, .ftSub, lh: 1.5).padding(.top, 2) }
            }
            .padding(.top, 1)
            Spacer(minLength: 0)
            if !post.isMine, !post.userId.isEmpty { follow }
        }
    }

    private var follow: some View {
        Button { CommunityStore.shared.follow(post) } label: {
            Text(post.following ? "팔로잉" : "팔로우")
                .ft(big ? 16 : 15, .semibold, post.following ? .ftSub : .ftBlue)
                .fixedSize()
                .padding(.horizontal, big ? 14 : 12)
                .frame(height: big ? 38 : 34)
                .ftButtonGlass(post.following ? Color.ftFill : .ftBlueSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(FTPress())
        .accessibilityLabel("\(post.nickname)님 \(post.following ? "팔로우 취소" : "팔로우")")
    }
}

/// 프로필 동그라미 + 그 아래 역할(사회자 · 운영팀)
struct CommunityAuthorFace: View {
    let post: CommunityPost
    var size: CGFloat { FTLayout.shared.isRoomy ? 48 : 42 }
    var body: some View {
        VStack(spacing: 6) {
            CommunityAvatar(src: post.avatar, name: post.nickname, size: size)
            if let role = post.role { Text(role).ft(13.5, .semibold, .ftBlue).fixedSize() }
        }
        .frame(width: size)
    }
}

/// 분야 · #태그
struct CommunityChips: View {
    let post: CommunityPost
    var body: some View {
        if !post.groupName.isEmpty || !post.tags.isEmpty {
            FTFlow(gap: 8, lineGap: 6) {
                if !post.groupName.isEmpty {
                    Text(post.groupName).ft(13, .semibold, .ftSub)
                        .padding(.horizontal, 9).frame(height: 25)
                        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                ForEach(post.tags) { Text("#\($0.name)").ft(14, .semibold, .ftBlue).frame(height: 25) }
            }
        }
    }
}

/// 좋아요 누른 사람 프로필 겹침 — 내가 누르면 맨 앞에 톡 붙는다
struct CommunityLikers: View {
    let post: CommunityPost
    var body: some View {
        let show = Array(post.likers.prefix(4))
        if post.likes > 0, !show.isEmpty {
            HStack(spacing: 8) {
                HStack(spacing: -8) {
                    ForEach(Array(show.enumerated()), id: \.element.id) { i, who in
                        CommunityAvatar(src: who.avatar, name: who.name, size: 24)
                            .background(Circle().fill(.white).padding(-2))
                            .zIndex(Double(show.count - i))
                            .transition(.scale(scale: 0.35).combined(with: .opacity))
                    }
                }
                (Text("\(post.likes.comma)명").font(.ft(13.5, .semibold)).foregroundStyle(Color.ftInk2) + Text("이 좋아요를 눌렀어요"))
                    .ft(13.5, .regular, .ftSub)
                    .contentTransition(.numericText(value: Double(post.likes)))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(post.likes)명이 좋아요를 눌렀어요")
        }
    }
}

/// 하트 · 댓글 · 링크 복사 · 공유
struct CommunityActions: View {
    let post: CommunityPost
    let onComments: () -> Void
    private var store: CommunityStore { .shared }
    private var big: Bool { FTLayout.shared.isRoomy }

    var body: some View {
        HStack(spacing: big ? 20 : 18) {
            button("좋아요", value: post.likes, on: post.liked) { CommunityHeart(on: post.liked) } _: { store.like(post) }
            button("댓글", value: post.comments) { FTIcon("wf-TossComment", 24, .ftSub) } _: { FTHaptic.tap(); onComments() }
            button("링크 복사") { FTIcon("wf-TossRepost", 24, .ftSub) } _: { store.copyLink(post) }
            button("공유") { FTIcon("wf-TossShare", 24, .ftSub) } _: { FTHaptic.tap(); store.share(post) }
        }
    }

    private func button(_ label: String, value: Int? = nil, on: Bool = false, @ViewBuilder icon: () -> some View, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon()
                if let value {
                    Text(CommunityText.count(value)).ft(big ? 17 : 16, .medium, on ? .ftRed : .ftSub)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(value)))
                }
            }
            .padding(.horizontal, 2).frame(minWidth: 28, minHeight: 36)
            .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(FTPress(scale: 0.92))
        .accessibilityLabel(value.map { "\(label) \($0)개" } ?? label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 누르면 톡 튀며 차는 하트
struct CommunityHeart: View {
    let on: Bool
    var size: CGFloat = 24
    var off: Color = .ftSub
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            FTIcon("wf-TossHeart", size, off).opacity(on ? 0 : 1)
            FTIcon("wf-TossHeartFill", size, .ftRed).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.4)
        }
        .keyframeAnimator(initialValue: 1.0, trigger: on) { view, scale in
            view.scaleEffect(still ? 1 : scale)
        } keyframes: { _ in
            SpringKeyframe(on ? 1.28 : 0.86, duration: 0.14, spring: .snappy)
            SpringKeyframe(1, duration: 0.34, spring: .bouncy)
        }
    }
}

// MARK: - 블라인드(스포일러) 덮개

/// 가린 사진 위로 흐르는 잔결 + 사선 광택. 누르면 걷힌다
struct CommunityBlindCover: View {
    let onReveal: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sheen: CGFloat = -1.2

    var body: some View {
        Button { FTHaptic.tap(); onReveal() } label: {
            ZStack {
                Color(ft: 0x12141B, 0.44)
                TimelineView(.animation(minimumInterval: 0.1, paused: still)) { time in
                    let step = CGFloat(Int(time.date.timeIntervalSinceReferenceDate * 10) % 5)
                    Image(uiImage: Self.grain).resizable(resizingMode: .tile)
                        .padding(-80)
                        .offset(x: -14 * step, y: -11 * step)
                        .opacity(0.55).blendMode(.softLight)
                }
                if !still {
                    GeometryReader { box in
                        LinearGradient(colors: [.clear, .white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: box.size.width * 0.55, height: box.size.height * 1.4)
                            .rotationEffect(.degrees(8))
                            .offset(x: sheen * box.size.width * 0.55, y: -box.size.height * 0.2)
                    }
                }
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        FTIcon("icon-community-eye-off", 16, .white).opacity(0.9)
                        Text("스포일러").ft(13, .bold, .white.opacity(0.94), ls: -0.1)
                    }
                    .padding(.horizontal, 13).frame(height: 31)
                    .background(Color(ft: 0x0A0C12, 0.42), in: Capsule())
                    Text("탭하면 공개").ft(11, .semibold, .white.opacity(0.82)).shadow(color: .black.opacity(0.28), radius: 1, y: 1)
                }
            }
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onAppear { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.9).delay(1.5).repeatForever(autoreverses: false)) { sheen = 3.2 } }
        .accessibilityLabel("스포일러 사진")
        .accessibilityHint("누르면 보여요")
    }

    /// 회색 잔결 타일(150×150) 한 장
    private static let grain: UIImage = {
        let n = 150
        var seed: UInt32 = 7
        let px = (0..<(n * n)).map { _ -> UInt8 in seed = seed &* 1_103_515_245 &+ 12_345; return UInt8(60 + (seed >> 16) % 136) }
        guard let data = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return UIImage() }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }()
}

/// 사진 가로세로 비율을 기억한다 — 한 장 사진은 원래 비율로 보여서, 다시 그릴 때 줄이 출렁이지 않게
@MainActor
enum CommunityRatio {
    private static let key = "community.ratio.v1"
    private static var map: [String: Double] = (UserDefaults.standard.dictionary(forKey: "ft." + key) as? [String: Double]) ?? [:]
    static func of(_ src: String) -> CGFloat? { map[src].map { CGFloat($0) } }
    static func learn(_ src: String, _ image: UIImage) {
        guard map[src] == nil, image.size.height > 0 else { return }
        if map.count > 400 { map.removeAll() }
        map[src] = Double(image.size.width / image.size.height)
        FTStore.set(key, map)
    }
}

/// 원래 비율 그대로 보이는 사진(최대 높이까지만) — 블라인드면 흐리게 가린다
struct CommunityPhoto: View {
    let src: String
    let maxHeight: CGFloat
    var hidden = false
    var onReveal: () -> Void = {}
    @State private var ratio: CGFloat?

    var body: some View {
        let shape = ratio ?? CommunityRatio.of(src) ?? 4 / 3
        Color.ftFill
            .aspectRatio(shape, contentMode: .fit)
            .frame(maxHeight: maxHeight)
            .overlay {
                FTImage(src, side: 700) { image in
                    CommunityRatio.learn(src, image)
                    let next = CommunityRatio.of(src)
                    if ratio != next { ratio = next }
                }
                .blur(radius: hidden ? 18 : 0)
                .scaleEffect(hidden ? 1.05 : 1)
            }
            .overlay { if hidden { CommunityBlindCover(onReveal: onReveal).transition(.opacity) } }
            .clipped()
    }
}
