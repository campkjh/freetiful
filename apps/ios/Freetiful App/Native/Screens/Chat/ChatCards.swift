import SwiftUI
import UIKit

/// 목록에 끼는 카드들 — 뷰와 높이(SwiftUI 로 재서 기억해 둔다)
@MainActor
final class ChatCardBox {
    private let model: ChatRoomModel
    private var heights: [String: CGFloat] = [:]
    private let ruler = UIHostingController(rootView: AnyView(EmptyView()))

    init(_ model: ChatRoomModel) {
        self.model = model
        ruler.safeAreaRegions = []
    }

    func view(_ body: ChatRow.Body, width: CGFloat) -> AnyView {
        switch body {
        case .card(let m, let latest): AnyView(ChatSystemCard(message: m, latest: latest, width: width, model: model))
        case .safety: AnyView(ChatNoticeCard.safety.padding(.vertical, 12))
        case .phone(let pro, let mine): AnyView(ChatNoticeCard.phone(senderIsPro: pro, viewerIsSender: mine).padding(.top, 12).padding(.bottom, 4))
        default: AnyView(EmptyView())
        }
    }

    func height(_ body: ChatRow.Body, _ id: String, width: CGFloat) -> CGFloat {
        let kind: String = switch body { case .safety: "safe"; case .phone(let a, let b): "phone\(a)\(b)"; default: id }
        let key = "\(kind)|\(Int(width))|\(model.thread.isPro)"
        if let hit = heights[key] { return hit }
        ruler.rootView = AnyView(view(body, width: width).frame(width: width))
        let h = ceil(ruler.sizeThatFits(in: CGSize(width: width, height: 6000)).height)
        heights[key] = h
        return h
    }
}

/// 유의(노랑) · 주의(빨강) · 안내(파랑) — 웹 ChatNotice
struct ChatNoticeCard: View {
    enum Tone { case caution, warning, info }
    let tone: Tone
    let title: String
    let text: String
    var report = false

    static let safety = ChatNoticeCard(tone: .info, title: "프리티풀 안전결제로 거래하세요", text: "결제 금액은 행사가 끝난 뒤 사회자에게 전달돼요. 직접 결제를 유도하면 신고해 주세요.", report: true)
    /// 전화번호가 든 말 아래 — 보낸 사람과 보는 사람에 따라 문구가 다르다
    static func phone(senderIsPro: Bool, viewerIsSender: Bool) -> ChatNoticeCard {
        switch (senderIsPro, viewerIsSender) {
        case (true, true): .init(tone: .warning, title: "개인 연락처 공유는 제한돼요", text: "프리티풀 밖 직거래는 약관상 금지돼 있어 반복되면 이용이 제한될 수 있어요. 고객과의 연락·결제는 채팅에서 해 주세요.")
        case (true, false): .init(tone: .warning, title: "사회자가 개인 연락처를 보냈어요", text: "채팅 밖 직거래는 환불·분쟁 조정 같은 안전결제 보호를 받을 수 없어요. 결제는 꼭 프리티풀 안에서 해 주세요.", report: true)
        case (false, true): .init(tone: .caution, title: "연락처로 직거래하지 마세요", text: "프리티풀 밖에서 거래하면 환불·분쟁 조정 같은 안전결제 보호를 받을 수 없어요. 예약과 결제는 채팅에서 진행해 주세요.")
        case (false, false): .init(tone: .caution, title: "고객님이 연락처를 남겼어요", text: "연락처로 직거래하는 건 약관상 금지돼 있어요. 견적과 결제는 채팅 안에서 진행해 주세요.")
        }
    }

    private var look: (label: String, icon: String, badge: Color, fg: Color, bg: Color) {
        switch tone {
        case .caution: ("유의", "caution", Color(ft: 0xFFB331, 0.16), Color(ft: 0xDD7D02), Color(ft: 0xFFFAF0))
        case .warning: ("주의", "warning", Color(ft: 0xF04452, 0.16), Color(ft: 0xE42939), Color(ft: 0xFFF6F7))
        case .info: ("안내", "info", Color(ft: 0x3182F6, 0.16), Color(ft: 0x2272EB), Color(ft: 0xF4F8FF))
        }
    }
    private var words: AttributedString {
        var out = AttributedString(text)
        guard report else { return out }
        var link = AttributedString("신고하기")
        link.link = URL(string: "chat-report://open")
        link.font = .ft(13.5, .semibold)
        link.foregroundColor = Color.ftInk3
        link.underlineStyle = .single
        out.append(AttributedString(" "))
        out.append(link)
        return out
    }

    var body: some View {
        let look = look
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FTIcon("icon-chat-notice-\(look.icon)", 22)
                Text(look.label).ft(13.5, .bold, look.fg).padding(.horizontal, 10).frame(height: 27)
                    .background(look.badge, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                Text(title).ft(15, .bold, lh: 1.35).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            Text(words).ft(13.5, .regular, .ftSub, lh: 1.6).tint(.ftInk3).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: 440, alignment: .leading)
        .background(look.bg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(maxWidth: .infinity)
        .environment(\.openURL, OpenURLAction { _ in FTNav.shared.push("/my/support"); return .handled })
    }
}

/// 견적 · 결제 · 예약 상태 글
struct ChatSystemCard: View {
    let message: ChatMessage
    let latest: Bool
    let width: CGFloat
    let model: ChatRoomModel

    private var sys: J { message.system }
    private var isPro: Bool { model.thread.isPro }

    var body: some View {
        switch sys.kind.str {
        case "quote": ChatQuoteCard(message: message, latest: latest, width: width, model: model)
        case "payment_paid": paid
        case "payment_request": small { request }
        case "booking_confirmed": small { confirmed }
        case "event_today": small { today }
        case "event_done": small { done }
        case "review_request": small { review }
        case "refund": small { refund }
        case "cancel": small { cancel }
        case "reminder": reminder
        default:
            Text(message.content).ft(12, .regular, Color(ft: 0x6B7280), lh: 1.4).multilineTextAlignment(.center)
                .padding(.horizontal, 14).padding(.vertical, 5)
                .background(Color(ft: 0xF3F4F6), in: Capsule())
                .frame(maxWidth: .infinity).padding(.vertical, 12)
        }
    }

    /// 상대 사진 폭만큼 들여 쓴 작은 카드
    private func small(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(width: min(280, width - 56), alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 56).padding(.vertical, 8)
    }

    // MARK: 결제

    private var paid: some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text("결제한 서비스").font(.ft(15, .bold)) + Text(" (\(FTDate.text(message.at, "yy.MM.dd HH:mm")))").font(.ft(14)))
                .ft(15, .regular, Color(ft: 0x2F3A2A))
            HStack(alignment: .top, spacing: 12) {
                ChatThumb(src: ChatPay.image(model.thread, sys), width: 78, height: 62, radius: 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ChatPay.title(model.thread, sys)).ft(14, .regular, lh: 1.5).fixedSize(horizontal: false, vertical: true)
                    if let no = orderNo { Text("주문번호: \(no)").ft(14, .bold).monospacedDigit() }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            Rectangle().fill(Color(ft: 0xDCEBD1)).frame(height: 1).padding(.top, 12)
            Text("결제금액 \((sys.amount.i ?? 0).comma)원").ft(13, .bold, Color(ft: 0x2F3A2A)).monospacedDigit().padding(.top, 10)
        }
        .padding(16)
        .frame(width: min(320, width * 0.86), alignment: .leading)
        .background(Color(ft: 0xEDF7E6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8).padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
    /// 토스에 넘긴 주문번호의 뒤 8자리만
    private var orderNo: String? {
        guard let raw = sys.orderId.text ?? sys.paymentId.text ?? sys.quotationId.text else { return nil }
        return String((raw.split(separator: "-").last.map(String.init) ?? raw).suffix(8)).uppercased()
    }

    private var request: some View {
        let total = sys.amount.i ?? 0, base = Int((Double(total) / 1.1).rounded())
        return card {
            HStack(spacing: 10) {
                Image(uiImage: ChatGlyph.image("chat-Card", 22, UIColor(ft: 0x3180F7)) ?? UIImage())
                VStack(alignment: .leading, spacing: 2) {
                    Text("프리티풀 안전결제 요청").ft(14, .semibold)
                    Text("프리티풀을 통해 안전하게 결제됩니다").ft(11, .regular, .ftHint)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            Rectangle().fill(Color.ftFill).frame(height: 1)
            VStack(spacing: 6) {
                line("서비스 금액", "\(base.comma)원")
                line("부가세 (10%)", "\((total - base).comma)원")
                line("플랫폼 수수료", "₩0", .ftHint)
                Rectangle().fill(Color.ftFill).frame(height: 1).padding(.vertical, 4)
                HStack { Text("총 결제금액").ft(13, .semibold); Spacer(); Text("\(total.comma)원").ft(15, .semibold).monospacedDigit() }
                HStack(spacing: 6) {
                    Image(uiImage: ChatGlyph.image("icon-chat-kr-shield", 13, UIColor(ft: 0x3180F7)) ?? UIImage())
                    Text("프리티풀 구매안심보호").ft(11, .medium, Color(ft: 0x3180F7))
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
                if !isPro { FTButton("안전결제하기") { model.pay(sys) } }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }
    private func line(_ name: String, _ value: String, _ color: Color = .ftInk) -> some View {
        HStack { Text(name).ft(12, .regular, .ftSub); Spacer(); Text(value).ft(12, .regular, color).monospacedDigit() }
    }

    // MARK: 예약

    private var confirmed: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(uiImage: ChatGlyph.image("chat-CalendarCheck", 16, .white) ?? UIImage())
                    Text("CONFIRMED").ft(11, .semibold, .white.opacity(0.8), ls: 0.6)
                }
                .padding(.bottom, 6)
                Text("예약이 확정되었습니다").ft(16, .semibold, .white)
                Text("내 스케줄에 자동 추가되었습니다").ft(12, .regular, .white.opacity(0.6)).padding(.top, 2)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(ft: 0x3180F7))
            if let venue = sys.venue.text { ChatVenueMap(venue: venue) }
            if sys.eventDate.text != nil || sys.venue.text != nil {
                VStack(alignment: .leading, spacing: 6) {
                    if let day = sys.eventDate.text { info("icon-chat-kr-calendar", ChatPay.longDay(day) + (sys.eventTime.text.map { " · \($0)" } ?? "")) }
                    if let venue = sys.venue.text { info("icon-chat-kr-pin", venue) }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
    }
    private func info(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(uiImage: ChatGlyph.image(icon, 14, .ftHint) ?? UIImage()).padding(.top, 1)
            Text(text).ft(12, .regular, .ftInk3).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var reminder: some View {
        let left = sys.daysLeft.i ?? 0
        return HStack(spacing: 10) {
            Text("D-\(left)").ft(13, .bold, Color(ft: 0x3180F7)).monospacedDigit()
            Text("\(sys.eventName.text ?? "본식")까지 \(left)일 남았습니다").ft(13, .regular, .ftInk3).lineLimit(1)
            Spacer(minLength: 4)
            if let day = sys.eventDate.text { Text(ChatPay.longDay(day)).ft(11, .regular, .ftHint).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .padding(.horizontal, 16).frame(minHeight: 40)
        .background(Color(ft: 0xEFF6FF), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var today: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "star.fill").font(.system(size: 14)).foregroundStyle(.white.opacity(0.5))
                Text("D-DAY").ft(11, .bold, .white.opacity(0.8), ls: 0.6)
            }
            Text("오늘은 \(sys.eventName.text ?? "본식") 당일입니다").ft(18, .bold, .white).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            Text("멋진 순간을 만들어보세요").ft(12, .regular, .white.opacity(0.7)).padding(.top, 2)
            if sys.eventTime.text != nil || sys.venue.text != nil {
                Rectangle().fill(.white.opacity(0.2)).frame(height: 1).padding(.vertical, 12)
                VStack(alignment: .leading, spacing: 4) {
                    if let time = sys.eventTime.text { Text(time).ft(12, .regular, .white.opacity(0.8)) }
                    if let venue = sys.venue.text { Text(venue).ft(12, .regular, .white.opacity(0.8)) }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xEF4444), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: 끝난 뒤

    private var done: some View {
        card {
            result("checkmark.circle.fill", Color(ft: 0x9CA3AF)) {
                Text("행사가 종료되었습니다").ft(14, .bold)
                Text("사회자님과 함께한 시간 어떠셨나요?").ft(12, .regular, .ftHint)
            }
        }
    }
    private var review: some View {
        card {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "star.fill").font(.system(size: 15)).foregroundStyle(Color(ft: 0xFBBF24))
                        Text("후기를 남겨주세요").ft(14, .bold)
                    }
                    Text("소중한 후기는 다른 고객에게 큰 도움이 됩니다").ft(12, .regular, .ftHint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) { ForEach(0..<5, id: \.self) { _ in Image(systemName: "star.fill").font(.system(size: 21)).foregroundStyle(Color.ftLine) } }
                if !isPro { FTButton("후기 작성하기") { if let id = model.thread.proId { model.nav?.push("/pros/\(id)/reviews/write") } } }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }
    private var refund: some View {
        card {
            result("arrow.uturn.backward.circle.fill", Color(ft: 0x60A5FA)) {
                Text("REFUND").ft(10, .bold, .ftSub, ls: 0.6)
                Text("환불이 완료되었습니다").ft(14, .bold)
                Text("\((sys.amount.i ?? 0).comma)원").ft(12, .regular, .ftSub).monospacedDigit()
            }
        }
    }
    private var cancel: some View {
        result("xmark.circle.fill", Color(ft: 0xEF4444)) {
            Text("CANCELLED").ft(10, .bold, Color(ft: 0xEF4444), ls: 0.6)
            Text("예약이 취소되었습니다").ft(14, .bold)
            Text(message.content).ft(12, .regular, .ftSub).fixedSize(horizontal: false, vertical: true)
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(ft: 0xFECACA, 0.6), lineWidth: 1))
    }

    private func result(_ symbol: String, _ color: Color, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) { content() }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
    }
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.ftFill, lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
    }
}

/// 예약 확정 카드의 지도 — 장소 이름으로 찾아 그림 한 장만. 못 찾으면 같은 높이의 주소 칸
struct ChatVenueMap: View {
    let venue: String
    @State private var shot: UIImage?
    @State private var place: FTPlace?
    @State private var looking = true
    private static var known: [String: FTPlace] = [:]

    var body: some View {
        Button { FTHaptic.tap(); FTNav.shared.openExternal((place ?? FTPlace(name: venue, address: "", lat: nil, lng: nil)).naverURL) } label: {
            ZStack {
                Color.ftFill
                if let shot { Image(uiImage: shot).resizable().scaledToFill().transition(.opacity) } else if !looking {
                    VStack(spacing: 4) {
                        Image(uiImage: ChatGlyph.image("icon-chat-kr-pin", 22, .ftBlue) ?? UIImage())
                        Text(venue).ft(13, .semibold).lineLimit(1)
                        Text("네이버 지도에서 보기").ft(12, .medium, .ftBlue)
                    }
                    .padding(.horizontal, 16)
                }
            }
            .frame(height: 120).frame(maxWidth: .infinity).clipped()
            .overlay(alignment: .bottomTrailing) {
                if shot != nil {
                    Text("네이버 지도에서 보기").ft(11, .semibold, .ftInk2).padding(.horizontal, 9).frame(height: 24)
                        .ftButtonGlass(.white.opacity(0.92), in: Capsule()).padding(8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(venue), 네이버 지도에서 보기")
        .task(id: venue) {
            var hit = Self.known[venue]
            if hit == nil {
                hit = (try? await FTPlace.search(venue))?.first { p in p.lat.map { lat in p.lng.map { ChatPlaceCard.inKorea(lat, $0) } ?? false } ?? false }
                if let hit { Self.known[venue] = hit }
            }
            place = hit
            if let lat = hit?.lat, let lng = hit?.lng, let image = await ChatMapShot.load(lat, lng, CGSize(width: 280, height: 120)) { withAnimation(.easeOut(duration: 0.2)) { shot = image } }
            looking = false
        }
    }
}
