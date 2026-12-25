import Observation
import SwiftUI

/// 결제 승인(/payment/success?paymentKey&orderId&amount&proId) → 완료 · 입금 대기(가상계좌) · 실패
struct PaySuccessScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var pay: PayConfirm
    /// 결제하던 주문서 주소 — '다시 시도하기'가 돌아갈 곳
    private let checkout: String?

    init(_ c: FTRoutes.Context) {
        checkout = c.seed as? String
        _pay = State(initialValue: PayConfirm.of(key: c["paymentKey"], order: c["orderId"], amount: Int(Double(c["amount"]) ?? 0)))
    }

    var body: some View {
        Group {
            switch pay.state {
            case .loading: loading.transition(.opacity)
            case .done(let room): done(room).transition(.opacity)
            case .waiting(let account): PayWaiting(account: account, amount: pay.amount).transition(.opacity)
            case .failed(let message):
                PayNotice(mark: .fail, title: "결제 실패", message: message) {
                    FTButton("홈으로", .secondary) { PayExit.home() }
                    FTButton("다시 시도하기") { if let checkout { nav.replace(checkout) } else { nav.pop() } }
                }
                .transition(.opacity)
                .onAppear { FTHaptic.error() }
            case .unsure:
                PayNotice(mark: .wait, title: "결제 결과를 확인하지 못했어요", message: "인터넷 연결을 확인하고 다시 눌러 주세요.\n결제가 됐는지 먼저 확인하니 두 번 결제되지 않아요.") {
                    FTButton("다시 확인하기") { Task { await pay.check() } }
                }
                .transition(.opacity)
            }
        }
        .animation(.ftOut(0.35), value: pay.step)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .ftBar("", style: FTLayout.shared.hasRail ? .hidden : .clear, hidesBack: pay.step < 2)
        .task {
            await pay.run()
            guard case .done(let room?) = pay.state else { return }
            // 채팅방으로 저절로 — 그사이 다른 곳으로 갔으면 그대로 둔다
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { PayExit.chat(room) }
        }
    }

    private var loading: some View {
        VStack(spacing: 0) {
            ProgressView().controlSize(.large).tint(.ftBlue).padding(.bottom, 22)
            Text("결제 승인 중...").ft(17, .bold, .ftInk)
            Text("잠시만 기다려주세요").ft(14, .regular, .ftHint).padding(.top, 4)
        }
        .frame(maxHeight: .infinity)
    }

    private func done(_ room: String?) -> some View {
        PayNotice(mark: .done, title: "결제 완료!", message: "결제가 정상적으로 완료되었습니다", small: "주문번호: \(pay.order)") {
            FTButton("홈으로", .secondary) { PayExit.home() }
            FTButton(room == nil ? "채팅 목록으로" : "채팅으로 돌아가기") { PayExit.chat(room) }
        }
        .onAppear { FTHaptic.success() }
    }
}

/// 결제창에서 실패로 돌아왔을 때(/payment/fail?code&message)
struct PayFailScreen: View {
    @Environment(\.ftNav) private var nav
    private let code: String, message: String
    init(_ c: FTRoutes.Context) { code = c["code"]; message = c["message"] }

    var body: some View {
        PayNotice(mark: .fail, title: "결제 실패", message: message.isEmpty ? "결제가 완료되지 않았습니다" : message, small: code.isEmpty ? nil : "오류 코드: \(code)") {
            FTButton("홈으로", .secondary) { PayExit.home() }
            FTButton("다시 시도하기") { nav.pop() }
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("", style: FTLayout.shared.hasRail ? .hidden : .clear)
        .onAppear { FTHaptic.error() }
    }
}

/// 가상계좌 — 계좌만 나왔고 아직 입금 전이다
private struct PayWaiting: View {
    let account: J
    let amount: Int

    var body: some View {
        let number = account.accountNumber.text, bank = account.bank.str
        PayNotice(mark: .wait, title: "입금 대기 중", message: "아래 가상계좌로 입금하시면\n결제가 완료됩니다.") {
            FTButton("홈으로", .secondary) { PayExit.home() }
            FTButton("채팅 목록으로") { PayExit.chat(nil) }
        } extra: {
            VStack(spacing: 12) {
                if let number {
                    row("입금 계좌", "\(bank) \(number)".trimmingCharacters(in: .whitespaces))
                    row("입금 금액", amount.won, .ftBlue)
                    if let due = account.dueDate.date { row("입금 기한", FTDate.text(due, "M월 d일 a h:mm")) }
                    FTPill(title: "계좌번호 복사", height: 38) {
                        UIPasteboard.general.string = number
                        FTHaptic.success()
                        FTToast.show("계좌번호를 복사했어요")
                    }
                    .padding(.top, 4)
                } else {
                    Text("발급된 가상계좌 정보는 문자 및 결제 내역에서 확인하실 수 있습니다.").ft(14, .regular, .ftSub, lh: 1.6)
                }
            }
            .padding(20).frame(maxWidth: .infinity)
            .background(Color.ftFillSoft, in: .rect(cornerRadius: 16, style: .continuous))
            Text("입금이 확인되면 자동으로 결제가 완료 처리됩니다.").ft(13, .regular, .ftHint).padding(.top, 14)
        }
    }
    private func row(_ title: String, _ value: String, _ color: Color = .ftInk) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).ft(14, .regular, .ftHint)
            Spacer(minLength: 12)
            Text(value).ft(15, .bold, color).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 승인

/// 주문 하나의 승인. 화면이 다시 그려지거나 주소가 다시 열려도 승인 요청은 한 번만 나간다
@MainActor
@Observable
final class PayConfirm {
    enum State { case loading, done(room: String?), waiting(J), failed(String), unsure }
    private static var made: [String: PayConfirm] = [:]
    static func of(key: String, order: String, amount: Int) -> PayConfirm {
        if let hit = made[key + order] { return hit }
        let new = PayConfirm(key, order, amount)
        made[key + order] = new
        return new
    }

    let order: String
    let amount: Int
    private let key: String
    private(set) var state = State.loading
    @ObservationIgnored private var started = false

    private init(_ key: String, _ order: String, _ amount: Int) { self.key = key; self.order = order; self.amount = amount }

    /// 화면 바뀜을 알아보는 번호(2 이상 = 끝나서 뒤로 갈 수 있다)
    var step: Int { switch state { case .loading: 0; case .unsure: 1; case .done: 2; case .waiting: 3; case .failed: 4 } }

    func run() async {
        guard !started else { return }
        started = true
        guard !key.isEmpty, !order.isEmpty, amount > 0 else { state = .failed("결제 정보가 올바르지 않습니다."); return }
        // 화면이 먼저 사라져도 승인은 끝까지 간다
        await Task { await self.confirm() }.value
    }

    /// 응답을 못 받았을 때 — 이미 승인됐는지부터 보고, 아니면 다시 승인한다
    func check() async {
        state = .loading
        if let hit = await found() { settle(hit); return }
        await confirm()
    }

    private func confirm() async {
        do {
            settle(try await FTAPI.post("/payment/confirm", ["paymentKey": key, "orderId": order, "amount": amount], timeout: 45))
        } catch {
            if let hit = await found() { settle(hit); return }
            let failure = error as? FTAPI.Failure
            state = failure?.isOffline != false || (failure?.status ?? 0) >= 502 ? .unsure : .failed(failure?.message ?? "결제 승인에 실패했습니다.")
        }
    }

    private func settle(_ j: J) {
        if j.awaitingDeposit.bool || j.status.str == "waiting_for_deposit" { state = .waiting(j.virtualAccount) } else { state = .done(room: j.chatRoomId.text ?? j.quotations[0].chatRoomId.text) }
        FTBadges.shared.refresh()
    }

    /// 승인이 끝난 결제는 주문번호 자리에 paymentKey 가 들어간다 → 내 결제 목록에서 찾는다
    private func found() async -> J? {
        guard let list = try? await FTAPI.get("/payment", ["limit": 10], fresh: true) else { return nil }
        return list.rows.first { $0.pgTransactionId.str == key && ["completed", "escrowed", "settled", "waiting_for_deposit"].contains($0.status.str) }
    }
}

/// 결제가 끝난 뒤 갈 곳
@MainActor
enum PayExit {
    static func home() { FTNav.shared.selectTab("home") }

    /// 채팅방에서 결제하러 온 것이면 그 방으로 되돌아간다(같은 방을 위에 또 쌓지 않게)
    static func chat(_ room: String?) {
        guard let root = FTNav.shared.root else { return }
        guard let room else { FTNav.shared.selectTab("chat"); return }
        let same: (UIViewController) -> Bool = { ($0 as? FTScreenController)?.path.split(separator: "?").first.map(String.init) == "/chat/\(room)" }
        if let hit = root.main.viewControllers.last(where: same) { root.main.popToViewController(hit, animated: true); return }
        if root.main.viewControllers.count > 1, root.tabs.page?.detailScreens.last.map(same) == true { root.main.popToRootViewController(animated: true); return }
        FTNav.shared.push("/chat/\(room)", replace: true)
    }
}

// MARK: - 모양

/// 결과 한 장 — 그림 · 제목 · 설명 · (덧붙임) · 아래 단추
private struct PayNotice<Buttons: View, Extra: View>: View {
    let mark: PayMark.Kind
    let title: String
    let message: String
    var small: String?
    @ViewBuilder let buttons: () -> Buttons
    @ViewBuilder var extra: () -> Extra

    init(mark: PayMark.Kind, title: String, message: String, small: String? = nil, @ViewBuilder buttons: @escaping () -> Buttons, @ViewBuilder extra: @escaping () -> Extra = { EmptyView() }) {
        self.mark = mark; self.title = title; self.message = message; self.small = small; self.buttons = buttons; self.extra = extra
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    PayMark(kind: mark).padding(.bottom, 20)
                    Text(title).ft(22, .bold, .ftInk, lh: 1.35, ls: -0.4).multilineTextAlignment(.center).ftRise(0.12).accessibilityAddTraits(.isHeader)
                    Text(message).ft(15, .regular, .ftSub, lh: 1.6).multilineTextAlignment(.center).padding(.top, 6).ftRise(0.18)
                    if let small { Text(small).ft(13, .regular, .ftHint).multilineTextAlignment(.center).textSelection(.disabled).padding(.top, 8).ftRise(0.24) }
                    extra().padding(.top, 24).ftRise(0.24)
                }
                .frame(maxWidth: 420).padding(.horizontal, 24).padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .ftBottomBar { HStack(spacing: FT.buttonGap) { buttons() } }
    }
}

/// 동그라미가 부풀고 표시가 그어진다
struct PayMark: View {
    enum Kind { case done, wait, fail }
    let kind: Kind
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let color: Color = switch kind { case .done: .ftBlue; case .wait: .ftBlue; case .fail: .ftRed }
        ZStack {
            Circle().fill(kind == .done ? color : color.opacity(0.12)).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0)
            PayMarkLine(kind: kind)
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(kind == .done ? .white : color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                .frame(width: 32, height: 32)
                .animation(still ? nil : .ftOut(0.45).delay(0.18), value: on)
        }
        .frame(width: 72, height: 72)
        .animation(still ? nil : .spring(response: 0.42, dampingFraction: 0.62), value: on)
        .onAppear { on = true }
        .accessibilityHidden(true)
    }
}
private struct PayMarkLine: Shape {
    let kind: PayMark.Kind
    func path(in r: CGRect) -> Path {
        var p = Path()
        let at = { (x: CGFloat, y: CGFloat) in CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        switch kind {
        case .done: p.move(to: at(0.08, 0.54)); p.addLine(to: at(0.38, 0.82)); p.addLine(to: at(0.94, 0.22))
        case .wait: p.move(to: at(0.5, 0.08)); p.addLine(to: at(0.5, 0.56)); p.addLine(to: at(0.84, 0.76))
        case .fail: p.move(to: at(0.16, 0.16)); p.addLine(to: at(0.84, 0.84)); p.move(to: at(0.84, 0.16)); p.addLine(to: at(0.16, 0.84))
        }
        return p
    }
}
