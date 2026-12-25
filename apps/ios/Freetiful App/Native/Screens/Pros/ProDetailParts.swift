import SwiftUI

// 사회자 상세의 부품들 — 섹션 머리 · 배지 · 반짝이는 별 · 경력 훑기 · 둥실 리뷰 · 기사 카드 · 펼치는 질문

/// 화면에 들어올 때 한 번 — 32 아래 · 흐림 4 에서 또렷하게(웹 Reveal)
private struct ProReveal: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        let on = shown || still
        content
            .opacity(on ? 1 : 0).blur(radius: on ? 0 : 4).offset(y: on ? 0 : 32)
            .onGeometryChange(for: Bool.self) { box in
                box.frame(in: .scrollView(axis: .vertical)).minY < (box.bounds(of: .scrollView(axis: .vertical))?.height ?? 900) * 0.94
            } action: { near in
                guard near, !shown else { return }
                withAnimation(.easeOut(duration: 0.7).delay(delay)) { shown = true }
            }
    }
}
extension View {
    func proReveal(_ delay: Double = 0) -> some View { modifier(ProReveal(delay: delay)) }
}

struct ProSectionHead: View {
    enum Size { case small, large, wide }
    let title: String
    let icon: String
    var size: Size = .large
    var body: some View {
        HStack(spacing: 6) {
            Image("icon-pro-detail-\(icon)").resizable().scaledToFit().frame(width: 24, height: 24).frame(width: 26, height: 26)
            Text(title).ft(size == .small ? 15 : size == .large ? 19 : 22, .bold, .ftInk, ls: -0.3)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 이름 옆 인증 배지 둘 — 파란 M · 금 트로피(웹 SVG 그대로)
struct ProVerifiedBadges: View {
    var size: CGFloat = 18
    var body: some View {
        HStack(spacing: 4) {
            Rosette().fill(Color(ft: 0x4A8DFF)).overlay { Text("M").font(.ft(size * 0.5, .bold)).foregroundStyle(.white) }.frame(width: size, height: size)
            Rosette().fill(Color(ft: 0x22242B)).overlay { Trophy().fill(Color(ft: 0xF5C451)) }.frame(width: size, height: size)
        }
        .accessibilityElement()
        .accessibilityLabel("인증 사회자")
    }
    private struct Rosette: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            for i in 0..<12 {
                let a = Double(i) / 12 * 2 * .pi, d = (i % 2 == 0 ? 12 : 10.4) / 24 * r.width
                let pt = CGPoint(x: r.midX + cos(a) * d, y: r.midY + sin(a) * d)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            p.closeSubpath()
            return p
        }
    }
    private struct Trophy: Shape {
        func path(in r: CGRect) -> Path {
            let k = r.width / 24
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: r.minX + x * k, y: r.minY + y * k, width: w * k, height: h * k) }
            var p = Path()
            p.move(to: pt(8.4, 6.4)); p.addLine(to: pt(15.6, 6.4)); p.addLine(to: pt(15.05, 10.3))
            p.addCurve(to: pt(8.95, 10.3), control1: pt(14.4, 14.1), control2: pt(9.6, 14.1))
            p.closeSubpath()
            p.addRoundedRect(in: box(5.4, 4.4, 2.75, 2.9), cornerSize: CGSize(width: 1.4 * k, height: 1.4 * k))
            p.addRoundedRect(in: box(15.85, 4.4, 2.75, 2.9), cornerSize: CGSize(width: 1.4 * k, height: 1.4 * k))
            p.addRect(box(11, 12.6, 2, 2.1))
            p.addRoundedRect(in: box(9.3, 15, 5.4, 1.15), cornerSize: CGSize(width: 0.4 * k, height: 0.4 * k))
            p.addRoundedRect(in: box(8.2, 16.35, 7.6, 1.15), cornerSize: CGSize(width: 0.4 * k, height: 0.4 * k))
            return p
        }
    }
}

/// '인증 사회자' 칩
struct ProVerifiedChip: View {
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing: 4) {
            Image("web-verified-pro").resizable().scaledToFit().frame(width: 14, height: 14)
            Text("인증 사회자").ft(size, .bold, .ftInk3, ls: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Color.ftFill, in: Capsule())
    }
}

struct ProTags: View {
    let tags: [String]
    var body: some View {
        FTFlow(gap: 6, lineGap: 6) {
            ForEach(tags, id: \.self) { Text($0).ft(13, .semibold, .ftInk3, ls: 0).padding(.horizontal, 10).padding(.vertical, 5).background(Color.ftFill, in: Capsule()) }
        }
    }
}

/// 별 다섯이 차례로 반짝(2.6초마다)
struct ProTwinkleStars: View {
    let rating: Double
    var size: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                let hold = 1.82 + Double(i) * 0.14
                star(min(1, max(0, rating - Double(i))))
                    .keyframeAnimator(initialValue: 1.0, repeating: !still && rating > 0) { view, k in view.scaleEffect(k) } keyframes: { _ in
                        LinearKeyframe(1, duration: hold)
                        CubicKeyframe(1.18, duration: 0.26)
                        CubicKeyframe(1, duration: 0.26)
                        LinearKeyframe(1, duration: max(0.02, 3.2 - hold - 0.52))
                    }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(format: "별점 %.1f", rating))
    }
    private func star(_ part: Double) -> some View {
        Image(systemName: "star.fill").font(.system(size: size)).foregroundStyle(Color.ftLine)
            .overlay { GeometryReader { box in
                Image(systemName: "star.fill").font(.system(size: size)).foregroundStyle(Color.ftStar).frame(width: box.size.width, height: box.size.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: box.size.width * part) }
            } }
    }
}

/// 주요 경력 — 처음 보일 때 파란 빛이 줄마다 한 번 훑고 지나간다
struct ProCareerList: View {
    let lines: [String]
    var size: CGFloat = 14
    @State private var swept = false
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                Text(line).ft(size, .semibold, .ftInk2, lh: 1.6)
                    .overlay {
                        GeometryReader { box in
                            Text(line).ft(size, .semibold, Color(ft: 0x3180F7), lh: 1.6)
                                .frame(width: box.size.width, height: box.size.height, alignment: .leading)
                                .mask(alignment: .leading) {
                                    LinearGradient(colors: [.clear, .black, .clear], startPoint: .leading, endPoint: .trailing)
                                        .frame(width: box.size.width * 0.9).rotationEffect(.degrees(10)).scaleEffect(y: 3)
                                        .offset(x: swept ? box.size.width * 1.1 : -box.size.width)
                                        .animation(.easeInOut(duration: 1.15).delay(0.25 + Double(i) * 0.12), value: swept)
                                }
                        }
                        .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Color.ftFill).frame(height: 1) } }
            }
        }
        .onGeometryChange(for: Bool.self) { box in
            box.frame(in: .scrollView(axis: .vertical)).minY < (box.bounds(of: .scrollView(axis: .vertical))?.height ?? 900) * 0.85
        } action: { if $0 { swept = true } }
    }
}

/// 별점 아래 어긋난 높이로 떠다니는 리뷰 카드
struct ProFloatingReviews: View {
    let reviews: [FTReview]
    /// 0 이면 옆으로 넘기기, 2 · 3 이면 나란히(넓은 화면)
    var columns = 0
    let onTap: () -> Void
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let list = Array(reviews.filter { !$0.text.isEmpty }.prefix(columns > 0 ? columns : 6))
        if columns > 0 {
            HStack(alignment: .top, spacing: 14) { ForEach(Array(list.enumerated()), id: \.element.id) { i, r in card(r, i).frame(maxWidth: .infinity) } }
                .padding(.vertical, 12)
                .onAppear { up = true }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) { ForEach(Array(list.enumerated()), id: \.element.id) { i, r in card(r, i).frame(width: 248) } }
                    .padding(.top, 14).padding(.bottom, 6)
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollClipDisabled()
            .onAppear { up = true }
        }
    }

    private func card(_ r: FTReview, _ i: Int) -> some View {
        Button { FTHaptic.tap(); onTap() } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    FTAvatar(r.avatar, seed: r.id, size: 28)
                    Text(r.name).ft(14, .bold, .ftInk2).lineLimit(1)
                    Spacer(minLength: 4)
                    if r.rating > 0 { FTStars(rating: r.rating.rounded(), size: 10.5) }
                }
                Text(r.text.replacingOccurrences(of: "\n", with: " ")).ft(14.5, .regular, .ftInk, lh: 1.55).lineLimit(3, reservesSpace: columns > 0).multilineTextAlignment(.leading).padding(.top, 8)
                if let date = r.date { Text(FTDate.relative(date)).ft(12.5, .regular, .ftHint).padding(.top, 8) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3)))
        }
        .buttonStyle(FTPress())
        .padding(.top, CGFloat(i % 3) * 14)
        .offset(y: up && !still ? -10 : 0)
        .animation(still ? nil : .easeInOut(duration: (4.2 + Double(i % 3) * 0.9) / 2).repeatForever(autoreverses: true).delay(Double(i) * 0.35), value: up)
    }
}

/// 언론 보도 한 장
struct ProArticleCard: View {
    let article: ProDetail.Article
    @Environment(\.ftNav) private var nav
    @State private var broken = false
    var body: some View {
        Button { FTHaptic.tap(); nav.open(article.url) } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let image = article.image, !broken {
                    Color.ftFill.aspectRatio(2, contentMode: .fit).overlay { FTImage(image, side: 400, onFail: { withAnimation(.ftOut(0.3)) { broken = true } }) }.clipped()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(article.title).ft(16, .bold, .ftInk, lh: 1.375).lineLimit(2)
                    if let desc = article.desc { Text(desc).ft(14, .regular, .ftSub, lh: 1.43).lineLimit(2) }
                    Text(article.source).ft(14, .regular, .ftBlue, lh: 1.43).underline().lineLimit(1).padding(.top, 2)
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftLine))
        }
        .buttonStyle(FTPress(scale: 0.985))
        .accessibilityLabel("\(article.title) — \(article.host) 기사 열기")
    }
}

/// 누르면 펼쳐지는 질문들(한 번에 하나)
struct ProFaqList: View {
    struct Item: Identifiable { let id: String; let title: String; let body: String; var refundNote = false }
    let items: [Item]
    var size: CGFloat = 15
    @State private var open: String?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                let on = open == item.id
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        FTHaptic.select()
                        withAnimation(.ftSlide(0.45)) { open = on ? nil : item.id }
                    } label: {
                        HStack(spacing: 16) {
                            Text(item.title).ft(size, .semibold, .ftInk, lh: 1.45).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(on ? Color(ft: 0x3180F7) : .ftHint).rotationEffect(.degrees(on ? 180 : 0))
                        }
                        .padding(.vertical, 16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(on ? "접기" : "펼치기")
                    if on {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.body).ft(size - 1.5, .regular, size > 15 ? .ftSub : .ftHint, lh: 1.8)
                            if item.refundNote { Text("※ 취소·환불은 프리티풀 플랫폼 환불 규정이 우선합니다.").ft(13, .regular, .ftHint, lh: 1.5) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 18)
                        .transition(.opacity.combined(with: .offset(y: -6)))
                    }
                }
                .clipped()
                .overlay(alignment: .bottom) { if item.id != items.last?.id { Rectangle().fill(Color.ftFill).frame(height: 1) } }
            }
        }
    }

    /// 사회자가 등록한 질문(정책과 제목이 같은 것은 빼고) + 정책 넷
    static func items(_ pro: ProDetail) -> [Item] {
        let policy = [
            Item(id: "service", title: "서비스 정보", body: "• 카테고리: MC / 아나운서\n• 평균 작업 기간: 20일 이내\n• 커뮤니케이션: 1시간 이내 응답\n• 수정 횟수: 1회 포함\n• 취소·환불 정책: 환불 규정 참고"),
            Item(id: "revision", title: "수정 및 재진행", body: "• 상품 구매 후 수정 횟수는 1회입니다.\n• 수정 요청은 작업 완료 전 요청 가능합니다.\n• 추가 수정이 필요한 경우 별도 협의가 필요합니다."),
            Item(id: "refund", title: "취소 및 환불 규정", body: "• 프리티풀 플랫폼 환불 규정을 따라요(입금일·예약 당일 포함 기준)\n• 입금일로부터 4일 이내: 100% 환불\n• 5~7일 이내: 50% 환불\n• 7일 경과 또는 사전미팅 진행 후: 환불 불가\n• 행사일이 입금일로부터 7일 이내면 환불 불가\n• 사회자 사정으로 취소되면 전액 환불 + 규정에 따른 보상"),
            Item(id: "notice", title: "상품정보고시", body: "• 제공자: \(pro.name)\n• 서비스 제공방식: 온/오프라인\n• 결제 후 계약 내용 변경은 상호 협의에 의해서만 가능합니다."),
        ]
        let keys = Set(policy.map { $0.title.filter { !$0.isWhitespace } })
        let own = pro.faqs.filter { !keys.contains($0.question.filter { !$0.isWhitespace && $0 != "?" && $0 != "？" }) }.enumerated().map { i, f in
            Item(id: "own-\(i)", title: "Q. \(f.question)", body: f.answer, refundNote: "\(f.question) \(f.answer)".range(of: "환불|취소|위약|예약금|계약금", options: .regularExpression) != nil)
        }
        return own + policy
    }
}

/// 맨 아래 환불 안내 상자
struct ProRefundBox: View {
    @Environment(\.ftNav) private var nav
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image("icon-pro-detail-counselor").resizable().scaledToFit().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text("환불 규정 안내").ft(14, .bold, .ftInk)
                Text("예약금은 입금일로부터 4일 이내 100%, 5~7일 이내 50% 환불됩니다. 7일이 지나거나 사전미팅이 진행된 뒤에는 환불이 어렵고, 사회자 귀책으로 진행이 취소된 경우에는 전액 환불과 함께 보상이 이뤄집니다.")
                    .ft(13, .regular, .ftHint, lh: 1.7)
                Button { FTHaptic.tap(); nav.push("/terms/refund") } label: {
                    HStack(spacing: 2) {
                        Text("자세한 환불 규정 보기").ft(13, .bold, Color(ft: 0x3180F7))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(ft: 0x3180F7))
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// 다른 사회자 한 장(3:4)
struct ProOtherCard: View {
    let pro: FTPro
    @Environment(\.ftNav) private var nav
    var body: some View {
        let zoom = "other-\(pro.id)"
        Button { FTHaptic.tap(); nav.push("/pros/\(pro.id)", zoom: zoom, seed: pro) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.ftFill.aspectRatio(3 / 4, contentMode: .fit)
                    .overlay { FTImage(pro.photo, side: 260, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if pro.isPartner {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                                Text("Partners").font(.ft(11, .bold))
                            }
                            .foregroundStyle(Color.ftInk).padding(.horizontal, 8).frame(height: 22).background(.white.opacity(0.92), in: Capsule()).padding(8)
                        }
                    }
                    .ftZoomSource(zoom, radius: 16)
                Text("\(pro.categories.first ?? "사회자") \(pro.name)").ft(15, .semibold, .ftInk).lineLimit(1).padding(.top, 10)
                HStack(spacing: 3) {
                    Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Color.ftStar)
                    Text(String(format: "%.1f", pro.reviews > 0 ? pro.rating : 0)).ft(13, .bold, .ftInk)
                    Text("(\(pro.reviews))").ft(12, .regular, .ftHint)
                }
                .padding(.top, 4)
            }
        }
        .buttonStyle(FTPress())
        .accessibilityLabel("\(pro.name) 사회자 보기")
    }
}
