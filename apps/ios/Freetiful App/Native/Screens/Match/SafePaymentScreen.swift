import SwiftUI

/// 안전결제 안내 글(웹 /safe-payment) — 채팅 위 '프리티풀 안전결제로 안전하게 예약하세요' 띠에서 연다
struct SafePaymentScreen: View {
    @Environment(\.ftNav) private var nav
    private var wide: Bool { FTLayout.shared.isWide }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                intro
                chat.padding(.top, 64)
                safe.padding(.top, 80)
                warning.padding(.top, 80)
                refund.padding(.top, 80)
                closing.padding(.top, 80)
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 56)
            .frame(maxWidth: .infinity)
        }
        .background(Color.white)
        .ftBar("")
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            GuideReveal {
                Text("행사가 끝날 때까지 지켜 드리는\n프리티풀 안전결제").ft(wide ? 40 : 29, .bold, .ftInk, lh: 1.32, ls: wide ? -1.2 : -0.9).padding(.top, wide ? 32 : 16)
                    .accessibilityAddTraits(.isHeader)
                Text("프리티풀").ft(15, .semibold, Color(ft: 0x4E5968)).padding(.top, 28)
                Text("2026년 9월 29일").ft(14, .regular, .ftHint).padding(.top, 4)
            }
            GuideReveal(delay: 0.08) {
                GuideText("결혼식 사회자를 고르는 일은 생각보다 오래 걸려요. 여러 사회자와 이야기해 보고, 마음에 드는 분을 찾았다면 이제 예약할 차례예요. 그런데 결제를 어떻게 하느냐에 따라 행사 날까지의 마음이 꽤 달라져요. 이 글에서는 프리티풀 안전결제가 어떻게 돈과 예약을 지켜 드리는지 차근차근 설명해 드릴게요.")
                    .padding(.top, 28)
            }
        }
    }

    // MARK: 1 채팅 → 견적서

    private var chat: some View {
        VStack(alignment: .leading, spacing: 0) {
            head("대화는 채팅에서, 예약은 안전결제로", art: "art-chat", "사회자와 채팅으로 이야기하는 모습")
            GuideReveal {
                GuideText("프리티풀에서는 사회자와 채팅으로 일정과 진행 방식을 편하게 이야기할 수 있어요. 이야기가 끝나면 사회자가 채팅으로 견적서를 보내 드리고, 견적서에는 제공 서비스와 행사일, 금액이 한 장에 담겨 있어요.")
                GuideText("채팅 맨 위의 *‘프리티풀 안전결제로 안전하게 예약하세요’* 띠는 지금 보고 계신 이 안내로 이어져요. 견적서를 받았다면 견적 카드에서 바로 결제로 넘어갈 수 있어요.", strong: Color(ft: 0x1B64DA))
            }
            phones("채팅 위 안전결제 띠(왼쪽)와 사회자가 보낸 견적 카드(오른쪽)",
                   GuidePhone(shot: "shot-chat", label: "채팅 화면 위쪽의 안전결제 띠", mark: 0.216...0.278), GuidePhone(shot: "shot-quote", label: "채팅 속 견적 카드와 안전결제 안내 카드"))
        }
    }

    // MARK: 2 결제 금액은 행사 뒤에 전달

    private var safe: some View {
        VStack(alignment: .leading, spacing: 0) {
            head("결제 금액은 행사가 끝난 뒤에 전달돼요", art: "art-safe", "방패와 카드, 자물쇠로 표현한 안전결제")
            GuideReveal {
                GuideText("안전결제로 결제한 금액은 바로 사회자에게 가지 않아요. *행사 진행이 끝난 뒤에 사회자에게 전달*되기 때문에, 예약한 날까지 마음 놓고 기다리실 수 있어요.")
                GuideText("결제 화면에서는 선택한 서비스와 연락처, 결제 금액을 한 번 더 확인해요. 견적 금액에 부가세 10%가 더해진 금액으로 결제되고, 결제를 마치면 채팅에 결제 내역이 남고 거래 카드가 ‘예약확정’으로 바뀌어요.")
                GuideText("대화와 견적, 결제 기록이 모두 프리티풀 안에 남기 때문에, 혹시 문제가 생기면 프리티풀이 기록을 바탕으로 사실 확인과 조정을 도와 드려요.")
            }
            phones("결제 화면(왼쪽)과 결제를 마친 뒤의 채팅(오른쪽)", GuidePhone(shot: "shot-checkout", label: "견적 결제 화면"), GuidePhone(shot: "shot-paid", label: "결제 완료 후 채팅 화면"))
        }
    }

    // MARK: 3 직거래 주의

    private var warning: some View {
        VStack(alignment: .leading, spacing: 0) {
            head("이런 요청은 꼭 조심하세요", art: "art-warning", "경고 표시와 금지된 영수증")
            GuideReveal {
                GuideText("안전결제를 피해 직접 돈을 보내 달라는 요청이 사고의 대부분이에요. 아래처럼 말하면 결제하기 전에 한 번 멈춰 주세요.")
                VStack(spacing: 12) {
                    ForEach(["계좌이체나 현금으로 직접 보내 달라고 해요", "채팅 밖 메신저나 전화로 결제를 하자고 해요", "견적서 없이 입금부터 먼저 해 달라고 해요"], id: \.self) { line in
                        HStack(alignment: .top, spacing: 12) {
                            Text("!").ft(13, .bold, .white).frame(width: 20, height: 20).background(Color(ft: 0xF04452), in: Circle()).padding(.top, 3).accessibilityHidden(true)
                            Text(line).ft(16, .regular, Color(ft: 0x333D4B), lh: 1.6, ls: -0.2).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        .background(Color(ft: 0xFFF4F4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.top, 24)
                GuideText("채팅 밖에서 직접 거래하면 *환불이나 분쟁 조정 같은 안전결제 보호를 받을 수 없어요.* 이런 요청을 받았다면 채팅 속 안내 카드의 ‘신고하기’나 고객센터로 알려 주세요.")
            }
        }
    }

    // MARK: 4 환불

    private var refund: some View {
        VStack(alignment: .leading, spacing: 0) {
            GuideReveal { title("환불은 이렇게 돼요") }
            GuideReveal {
                GuideText("예약을 취소하면 입금한 날을 기준으로 아래와 같이 환불돼요.")
                table.padding(.top, 24)
                Text(rule).ft(14, .regular, .ftHint, lh: 1.7).tint(Color(ft: 0x4E5968)).padding(.top, 16)
                    .environment(\.openURL, OpenURLAction { _ in nav.push("/terms/refund"); return .handled })
            }
        }
    }
    private var rule: AttributedString {
        var link = AttributedString("플랫폼 환불 규정")
        link.font = .ft(14, .semibold)
        link.foregroundColor = Color(ft: 0x4E5968)
        link.underlineStyle = .single
        link.link = URL(string: "freetiful://terms/refund")
        return AttributedString("행사일이 입금일로부터 7일 이내(예약 당일 포함)라면 예약금 환불이 어려워요. 사회자 사정으로 인한 보상과 회원 사정에 따른 위약금은 ") + link + AttributedString("을 따라요.")
    }
    private var table: some View {
        let rows = [("입금일로부터 4일 이내 (예약 당일 포함)", "예약금액의 100% 환불"), ("입금일로부터 5일~7일 이내 (예약 당일 포함)", "예약금액의 50% 환불"), ("입금일로부터 7일 경과 또는 사전미팅 진행 후", "환불 불가")]
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 0) {
            GuideRow { Text("환불 요청 시점").ft(14, .semibold, Color(ft: 0x6B7684)) } right: { Text("환불 금액").ft(14, .semibold, Color(ft: 0x6B7684)) }
                .padding(.vertical, 12).background(Color(ft: 0xF7F8FA))
            ForEach(rows, id: \.0) { when, amount in
                Rectangle().fill(Color(ft: 0xEEF0F3)).frame(height: 1)
                GuideRow { Text(when).ft(15, .regular, Color(ft: 0x333D4B), lh: 1.55, ls: -0.2) } right: { Text(amount).ft(15, .semibold, .ftInk, lh: 1.55, ls: -0.2) }.padding(.vertical, 14)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1))
    }

    private var closing: some View {
        GuideReveal {
            VStack(alignment: .leading, spacing: 0) {
                Text("안심하고 예약하세요").ft(20, .bold, .ftInk, lh: 1.45, ls: -0.5)
                Text("대화부터 결제, 행사 날까지 프리티풀 안에서 이어지면 가장 안전해요. 궁금한 점이 있다면 언제든 물어봐 주세요.").ft(15, .regular, Color(ft: 0x4E5968), lh: 1.7).padding(.top, 8)
                HStack(spacing: FT.buttonGap) {
                    FTButton("고객센터 문의", .secondary) { nav.push("/my/support") }
                    FTButton("채팅으로 돌아가기", action: back)
                }
                .frame(maxWidth: 420)
                .padding(.top, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 28)
            .background(Color(ft: 0xF2F7FF), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
    /// 온 곳으로 — 링크로 바로 열려 돌아갈 화면이 없으면 채팅 탭
    private func back() {
        if (nav.host?.navigationController?.viewControllers.count ?? 0) > 1 { nav.pop() } else { nav.tab("chat") }
    }

    // MARK: 조각

    private func title(_ text: String) -> some View {
        Text(text).ft(wide ? 27 : 23, .bold, .ftInk, lh: 1.4, ls: -0.6).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    @ViewBuilder private func head(_ text: String, art: String, _ label: String) -> some View {
        GuideReveal { title(text) }
        GuideReveal {
            Color(ft: 0xEEF3FA).aspectRatio(3 / 2, contentMode: .fit)
                .overlay { FTImage("/images/guide/safe-payment/\(art).webp", side: wide ? 720 : 440, placeholder: .clear) }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage)
                .padding(.top, 32)
        }
    }
    private func phones(_ caption: String, _ left: GuidePhone, _ right: GuidePhone) -> some View {
        GuideReveal {
            HStack(alignment: .top, spacing: wide ? 24 : 14) { left; right }
                .frame(maxWidth: wide ? 524 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16).padding(.vertical, wide ? 44 : 32)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.top, 32)
            Text(caption).ft(14, .regular, .ftHint, ls: -0.2).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12)
        }
    }
}

/// 화면에 들어올 때 아래에서 살짝 떠오른다(한 번)
private struct GuideReveal<Content: View>: View {
    var delay = 0.0
    @ViewBuilder let content: () -> Content
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(shown ? 1 : 0)
            .offset(y: shown || still ? 0 : 22)
            .onScrollVisibilityChange(threshold: 0.12) { visible in
                guard visible, !shown else { return }
                withAnimation(.ftSlide(0.7).delay(delay)) { shown = true }
            }
    }
}

/// 본문 한 문단 — *별표* 안은 굵게
private struct GuideText: View {
    let text: AttributedString
    init(_ raw: String, strong: Color = .ftInk) {
        var out = AttributedString()
        for (i, bit) in raw.components(separatedBy: "*").enumerated() {
            var piece = AttributedString(bit)
            if i % 2 == 1 { piece.font = .ft(17, .semibold); piece.foregroundColor = strong }
            out += piece
        }
        text = out
    }
    var body: some View {
        Text(text).ft(17, .regular, Color(ft: 0x333D4B), lh: 1.85, ls: -0.2).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
    }
}

/// 환불표 한 줄(1.35 : 1)
private struct GuideRow<Left: View, Right: View>: View {
    @ViewBuilder let left: () -> Left
    @ViewBuilder let right: () -> Right
    var body: some View {
        Grid2(ratio: 1.35 / 2.35) {
            left().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
            right().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
        }
    }
    /// 두 칸을 정한 비율로
    private struct Grid2: Layout {
        let ratio: CGFloat
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let w = proposal.width ?? 320
            let h = zip(subviews, [ratio, 1 - ratio]).map { $0.sizeThatFits(.init(width: w * $1, height: nil)).height }.max() ?? 0
            return CGSize(width: w, height: h)
        }
        func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            var x = b.minX
            for (s, r) in zip(subviews, [ratio, 1 - ratio]) {
                s.place(at: CGPoint(x: x, y: b.minY), proposal: .init(width: b.width * r, height: b.height))
                x += b.width * r
            }
        }
    }
}

/// 폰 화면 한 장 — 위 상태 줄 + 실제 화면. mark = 강조할 칸(위에서부터 비율)
private struct GuidePhone: View {
    let shot: String
    let label: String
    var mark: ClosedRange<CGFloat>?
    @State private var lit = 0.0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("9:41").ft(11, .semibold, .ftInk)
                Spacer(minLength: 0)
                Image(systemName: "cellularbars").font(.system(size: 10, weight: .semibold))
                Image(systemName: "battery.100").font(.system(size: 13))
            }
            .foregroundStyle(Color.ftInk)
            .padding(.horizontal, 18)
            .frame(height: 28)
            .accessibilityHidden(true)
            Color.ftFillSoft.aspectRatio(720 / 1558, contentMode: .fit)
                .overlay { FTImage("/images/guide/safe-payment/\(shot).webp", side: 520, placeholder: .clear) }
                .overlay {
                    if let mark {
                        GeometryReader { box in
                            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.ftBlue, lineWidth: 2)
                                .shadow(color: .ftBlue.opacity(0.45), radius: 9)
                                .frame(width: box.size.width - 8, height: box.size.height * (mark.upperBound - mark.lowerBound))
                                .offset(x: 4, y: box.size.height * mark.lowerBound)
                                .opacity(lit)
                        }
                        .onScrollVisibilityChange(threshold: 0.3) { if $0, lit == 0 { blink() } }
                    }
                }
                .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color(ft: 0x0F172A).opacity(0.10), radius: 16, y: 12)
        .frame(maxWidth: 250)
    }
    /// 켜졌다 → 옅어졌다 → 다시(1.6초)
    private func blink() {
        withAnimation(.easeInOut(duration: 0.53).delay(0.5)) { lit = 1 } completion: {
            withAnimation(.easeInOut(duration: 0.53)) { lit = 0.55 } completion: { withAnimation(.easeInOut(duration: 0.53)) { lit = 1 } }
        }
    }
}

/// 옛 견적 알림 링크(/quote/:id) — 그 견적의 채팅방으로 보내고, 방이 없으면 구매 내역(사회자는 받은 결제 내역)
struct QuoteOpenScreen: View {
    let id: String
    @Environment(\.ftNav) private var nav
    var body: some View {
        ProgressView().controlSize(.regular).tint(.ftBlue)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .accessibilityLabel("이동하는 중")
            .ftBar("")
            .task {
                let q = try? await FTAPI.get("/quotation/\(id)")
                guard !Task.isCancelled else { return }
                if let room = q.flatMap({ $0.chatRoomId.text ?? $0.chatRoom.id.text }) { nav.replace("/chat/\(room)") }
                else { nav.replace(FTSession.shared.user?.role == "pro" ? "/my/payment-history" : "/my/purchase-history") }
            }
    }
}
