import Observation
import SwiftUI

/// 견적 결제(/pros/:id/checkout) — 무엇을 · 누구에게 · 얼마를 확인하고 결제한다
struct CheckoutScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var order: PayOrder
    @State private var widget = PayWidget()
    @State private var paying = false
    @State private var asked = false   // 번호를 한 번 확인한 뒤부터 틀렸다고 알린다
    private let path: String

    init(_ c: FTRoutes.Context) {
        path = c.path
        _order = State(initialValue: PayOrder(c))
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("프리티풀 안전결제").ft(13, .bold, .ftPrimary)
                    Text("견적 결제").ft(24, .bold, .ftInk, lh: 1.3, ls: -0.5).padding(.top, 4).accessibilityAddTraits(.isHeader)
                    Text("행사 진행이 끝난 뒤 대금이 사회자에게 전달됩니다.").ft(14, .regular, .ftHint, lh: 1.6).padding(.top, 6)
                    PayColumns {
                        service
                        contact.id("phone")
                        methods
                        total
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, 20).padding(.top, FTLayout.shared.hasRail ? 20 : 4).padding(.bottom, 24)
                .frame(maxWidth: 1000).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .ftBottomBar {
                FTButton("\(order.total.won) 결제하기", loading: paying, enabled: widget.phase == .ready) { pay(scroll) }
                    .contentTransition(.numericText())
            }
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("견적 결제", style: FTLayout.shared.hasRail ? .hidden : .clear)
        .task { await begin() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in release(after: 4) }
    }

    // MARK: 칸들

    private var service: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("선택 서비스").ft(13, .bold, .ftHint)
            HStack(spacing: 12) {
                FTImage(order.photo, side: 56, anchor: UnitPoint(x: 0.5, y: 0.2), fallback: "web-default-profile")
                    .frame(width: 56, height: 56).clipShape(.rect(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(order.proName).ft(16, .bold, .ftInk).lineLimit(1)
                    Text(order.planName).ft(13, .medium, .ftHint).lineLimit(1)
                }
            }
        }
        .modifier(PayCard())
        .accessibilityElement(children: .combine)
    }

    private var contact: some View {
        VStack(alignment: .leading, spacing: 12) {
            PayTitle("연락처")
            FTField(nil, "010-1234-5678", text: $order.phone, keyboard: .phonePad, content: .telephoneNumber,
                    helper: "결제·환불 안내와 행사 확인을 위해 사용됩니다", error: asked && !order.phoneOK ? "휴대폰번호를 정확히 입력해주세요" : nil)
                .onChange(of: order.phone) { _, next in
                    let pretty = FTPhone.pretty(next)
                    if pretty != next { order.phone = pretty }
                }
        }
    }

    /// 토스 칸은 스스로 '결제 방법' 제목과 안쪽 여백(좌우 24 · 위 36)을 갖고 있다 → 그만큼 넓히고 끌어올려 다른 칸과 줄을 맞춘다
    private var methods: some View {
        ZStack(alignment: .top) {
            // 높이는 토스 칸이 알려 준 만큼. 첫 그림 전에도 폭을 알아야 하므로 처음부터 깔아 둔다
            PayWidgetView(widget: widget)
                .frame(height: max(widget.height, 440))
                .padding(.horizontal, -24)
                .opacity(widget.phase == .ready ? 1 : 0)
                .accessibilityHidden(widget.phase != .ready)
            Group {
                switch widget.phase {
                case .ready: EmptyView()
                case .loading: skeleton.transition(.opacity)
                case .broken(let message): broken(message).transition(.opacity)
                }
            }
            .padding(.top, 28)
        }
        .padding(.top, -28)
        .animation(.ftOut(0.3), value: widget.phase)
        .animation(.ftSnappy, value: widget.height)
    }
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("결제 방법").ft(17, .bold, .ftInk).padding(.bottom, 4)
            FTSkeleton(nil, 56, radius: 6)
            HStack(spacing: 8) { ForEach(0 ..< 3, id: \.self) { _ in FTSkeleton(nil, 56, radius: 6) } }
            FTSkeleton(nil, 108, radius: 10)
            Text("결제창을 불러오는 중입니다...").ft(13, .medium, .ftHint).frame(maxWidth: .infinity).padding(.top, 10)
        }
    }
    /// 토스 칸을 못 불러왔을 때 — 다시, 그래도 안 되면 웹 결제 화면으로
    private func broken(_ message: String) -> some View {
        VStack(spacing: 14) {
            Text(message).ft(15, .semibold, .ftInk3).multilineTextAlignment(.center)
            HStack(spacing: FT.buttonGap) {
                FTButton("웹으로 결제하기", .secondary) { FTNav.shared.root?.show(FTWebController(path: path), from: nil, route: nil, replace: true, animated: true) }
                FTButton("다시 시도") { widget.start(amount: order.total) }
            }
        }
        .padding(20).frame(maxWidth: .infinity)
        .background(Color.ftFillSoft, in: .rect(cornerRadius: 16, style: .continuous))
    }

    private var total: some View {
        VStack(spacing: 8) {
            line("공급가액", order.supply.won)
            line("부가세 (10%)", order.vat.won)
            Color.ftFill.frame(height: 1).padding(.top, 6)
            HStack(alignment: .firstTextBaseline) {
                Text("총 결제금액").ft(15, .bold, .ftInk)
                Spacer(minLength: 8)
                Text(order.total.won).ft(24, .bold, .ftInk, ls: -0.5).monospacedDigit().contentTransition(.numericText())
            }
            .padding(.top, 6)
        }
        .modifier(PayCard())
        .animation(.ftSnappy, value: order.total)
    }
    private func line(_ title: String, _ value: String) -> some View {
        HStack { Text(title).ft(14, .regular, .ftHint); Spacer(minLength: 8); Text(value).ft(14, .regular, .ftHint).monospacedDigit() }
            .accessibilityElement(children: .combine)
    }

    // MARK: 결제

    private func begin() async {
        guard widget.onOutcome == nil else { return }   // 결제창에서 돌아올 때 다시 불리지 않게
        widget.onOutcome = { ended($0) }
        if order.total > 0 { widget.start(amount: order.total) }
        await order.load()
        if widget.phase == .loading, order.given == 0 { widget.start(amount: order.total) } else { widget.change(amount: order.total) }
    }

    private func pay(_ scroll: ScrollViewProxy) {
        guard !paying else { return }
        ftHideKeyboard()
        guard order.total > 0 else { nav.toast("결제 금액이 올바르지 않습니다", error: true); return }
        guard order.phoneOK else {
            asked = true
            FTHaptic.error()
            nav.toast("연락받으실 휴대폰번호를 입력해주세요", error: true)
            withAnimation(.ftSpring) { scroll.scrollTo("phone", anchor: .center) }
            return
        }
        paying = true
        Task {
            do {
                widget.change(amount: order.total)
                widget.request(try await order.create())
                release(after: 15)
            } catch {
                paying = false
                nav.toast(error.ftMessage ?? "결제를 시작하지 못했습니다", error: true)
            }
        }
    }

    /// 결제창이 뜨지 않았거나, 간편결제 앱에 갔다가 그냥 돌아왔으면 단추를 다시 누를 수 있게
    private func release(after seconds: Double) {
        guard paying else { return }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if paying, !widget.isWindowOpen { paying = false }
        }
    }

    private func ended(_ outcome: PayWidget.Outcome) {
        paying = false
        switch outcome {
        case .success(let query): nav.replace("/payment/success?\(query)", seed: path)   // 승인이 안 되면 이 주문서로 되돌아온다
        case .closed: nav.toast("결제가 취소되었습니다")
        case .failed(let code, let message, let window):
            if ["USER_CANCEL", "PAY_PROCESS_CANCELED"].contains(code) { nav.toast("결제가 취소되었습니다") }
            else if window { nav.push(FTRoutes.path("/payment/fail", ["code": code, "message": message])) }
            else { FTHaptic.error(); nav.toast(message.isEmpty ? "결제를 시작하지 못했습니다" : message, error: true) }
        }
    }
}

// MARK: - 주문

@MainActor
@Observable
final class PayOrder {
    let proId: String
    let given: Int
    private let quotationId: String, plan: String, event: [String: String]
    private var quote: J = .null
    private var pro: J = .null
    var phone: String

    init(_ c: FTRoutes.Context) {
        proId = c["id"]
        given = max(0, Int(Double(c["price"]) ?? 0))
        quotationId = c["quotationId"]
        plan = c["plan"].isEmpty ? "premium" : c["plan"]
        event = ["eventDate": c["eventDate"], "eventTime": c["slots"], "eventLocation": c["eventLocation"]].filter { !$0.value.isEmpty }
        phone = FTPhone.pretty(FTSession.shared.user?.phone ?? "")   // 등록된 번호가 있으면 미리 채운다
    }

    /// 견적 금액 = 공급가액, 결제는 부가세(10%)를 더한 총액으로
    var supply: Int { let q = quote.amount.int; return q > 0 ? q : given }
    var vat: Int { Int((Double(supply) * 0.1).rounded()) }
    var total: Int { supply + vat }
    var phoneOK: Bool { FTPhone.digits(phone).wholeMatch(of: /01[016789][0-9]{7,8}/) != nil }

    private var person: J { quote.proProfile.isObject ? quote.proProfile : pro }
    var proName: String { person.user["name"].text ?? person["name"].text ?? "사회자" }
    var photo: String? { person.images[0].imageUrl.text ?? person.user.profileImageUrl.text }
    var planName: String { quote.title.text ?? Self.label(plan) ?? "견적 결제" }

    /// 견적 응답에 사회자가 들어 있으면 그것으로, 없으면 상세에서
    func load() async {
        if !quotationId.isEmpty, let j = try? await FTAPI.get("/quotation/\(quotationId)") { quote = j }
        if !quote.proProfile.isObject, !proId.isEmpty, let j = try? await FTAPI.get("/discovery/pros/\(proId)") { pro = j }
    }

    /// 주문 만들기 → 결제창에 넘길 값. 같은 견적의 대기 주문은 서버가 다시 쓴다
    func create() async throws -> [String: Any] {
        let name = String("\(proName) 사회자 - \(planName)".prefix(100))
        let digits = FTPhone.digits(phone)
        let seller = proId.isEmpty ? quote.proProfileId.str : proId
        var body: [String: Any] = ["amount": total, "orderName": name, "proProfileId": seller, "customerPhone": digits]
        if !quotationId.isEmpty { body["quotationId"] = quotationId }
        body.merge(event) { old, _ in old }
        let made = try await FTAPI.post("/payment/order", body, timeout: 25)
        guard let id = made.orderId.text else { throw FTAPI.Failure(status: 500, message: "결제를 시작하지 못했습니다", body: made) }
        var out: [String: Any] = ["orderId": id, "orderName": String((made.orderName.text ?? name).prefix(100)), "proId": seller, "phone": digits]
        if let user = FTSession.shared.user {
            out["name"] = user.name
            if let email = user.raw.email.text { out["email"] = email }
        }
        return out
    }

    /// 플랜 이름(웹 lib/wedding-plans.ts 와 같은 판정)
    private static func label(_ raw: String) -> String? {
        let key = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if key.isEmpty { return nil }
        if ["wedding_part12", "wedding-part12", "part12", "superior", "enterprise"].contains(key) || ["1+2", "1＋2", "2부", "피로연"].contains(where: key.contains) { return "1+2부 예식" }
        if ["wedding_part1", "wedding-part1", "part1", "premium"].contains(key) || ["1부", "본식"].contains(where: key.contains) { return "1부 예식" }
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }
}

// MARK: - 모양

struct PayTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        HStack { Text(title).ft(17, .bold, .ftInk); Spacer(minLength: 8); Text("필수").ft(13, .bold, .ftPrimary) }
            .accessibilityElement(children: .combine)
    }
}

struct PayCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(ft: 0xF1F3F6), lineWidth: 1))
            .shadow(color: Color(ft: 0x0F172A, 0.04), radius: 12, y: 8)
    }
}

/// 네 칸(서비스 · 연락처 · 결제 수단 · 금액) — 좁으면 한 줄로, 넓으면(펼친 듀오) 왼쪽에 주문 · 오른쪽에 결제 수단.
/// 접고 펴도 토스 칸과 쓰던 번호가 그대로 있게 뷰를 갈아 끼우지 않고 자리만 옮긴다
private struct PayColumns: Layout {
    private let gap: CGFloat = 28
    private func frames(_ width: CGFloat, _ views: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let wide = width >= 700
        let left = wide ? min(400, width * 0.44) : width, right = width - left - 36
        var y: CGFloat = 0, rects = [CGRect](repeating: .zero, count: views.count), tall: CGFloat = 0
        for (i, v) in views.enumerated() {
            if wide, i == 2 {
                let h = v.sizeThatFits(.init(width: right, height: nil)).height
                rects[i] = CGRect(x: left + 36, y: 0, width: right, height: h)
                tall = h
            } else {
                let h = v.sizeThatFits(.init(width: left, height: nil)).height
                rects[i] = CGRect(x: 0, y: y, width: left, height: h)
                y += h + gap
            }
        }
        return (rects, max(tall, y - gap))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: frames(width, subviews).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, f) in zip(subviews, frames(b.width, subviews).frames) { v.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: .init(f.size)) }
    }
}
