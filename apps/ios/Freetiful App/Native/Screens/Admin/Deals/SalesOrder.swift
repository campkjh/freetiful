import SwiftUI

/// 견적서 한 장 — 사회자 배정 · 예식 · 고객과 플래너 · 결제 · 운영 메모
struct SalesOrderDetail: View {
    let id: String
    let desk: SalesDesk
    @Environment(\.ftNav) private var nav

    var body: some View {
        let o = desk[id]
        AdDetail("견적서", menu: o.map(menu) ?? []) {
            if let o {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(o.customer) · \(o.product)").ft(14, .medium, .ftSub)
                    AdMoneyHero(amount: o.amount, tag: o.tag)
                }
                if o.isPaid { SalesAssign(o: o, desk: desk).id(o.id) }
                AdSec("예식") { AdInfo([.init("날짜", o.day == nil ? "날짜 미정" : [o.dayText, o.time].compactMap { $0 }.joined(separator: " ")), .init("장소", o.venue), .init("상세 내용", o.detail)]) }
                AdSec("고객과 플래너") {
                    AdInfo([.init("고객", o.customer), o.phone == nil ? .init("연락처", "아직 없어요") : .phone("연락처", o.phone), .init("플래너", "\(o.plannerName) · \(o.partnerName)"), .time("쓴 날", o.createdAt)])
                }
                AdSec("결제") {
                    AdInfo([
                        .init("결제 수단", o.method.map { $0 + (o.toss ? " · 토스" : "") }), .time("결제한 때", o.paidAt), .init("입금자", o.depositor),
                        .init("환불", o.refunded > 0 ? [AdText.won(o.refunded), o.refundedAt.map { AdText.time($0) }].compactMap { $0 }.joined(separator: " · ") : nil), .init("환불한 까닭", o.refundReason),
                        .init("업체 수수료", "\(AdText.won(o.cut)) (\(o.rate)%)" + (o.isPaid ? "" : " 예정")), .init("견적서 번호", o.code),
                    ])
                }
                SalesNote(o: o, desk: desk).id("메모-\(o.id)")
            } else if desk.orders.loaded { FTEmpty("이 견적서를 찾지 못했어요").frame(minHeight: 280) } else { AdDetailSkeleton() }
        } foot: {
            if let o {
                FTButton("결제 링크 복사", .secondary) { DealText.copy(o.payLink, "결제 링크를 복사했어요") }
                switch o.status {
                case "sent": FTButton("수동 결제 확인", loading: desk.busy) { FTDialog.present { _ in SalesPaidForm(o: o, desk: desk) } }
                case "paid": FTButton("환불하기", loading: desk.busy) { FTDialog.present { _ in SalesRefundForm(o: o, desk: desk) } }
                case "cancelled": FTButton("되살리기", loading: desk.busy) { Task { await desk.revive(o) } }
                default: EmptyView()
                }
            }
        }
        .dealUndo(lift: 84)
    }

    private func menu(_ o: DealOrder) -> [FTMenuItem] {
        var out = [FTMenuItem("결제 화면 열어 보기", symbol: "safari") { nav.open(o.payLink) }, FTMenuItem("결제 링크 보내기", symbol: "square.and.arrow.up") { nav.share(path: "/pay/\(o.code)") }]
        if o.status == "paid", !o.toss, o.refunded == 0 { out.append(FTMenuItem("결제 확인 되돌리기", symbol: "arrow.uturn.backward") { Task { await desk.unpaid(o) } }) }
        if o.status == "sent" { out.append(FTMenuItem("견적서 취소", symbol: "xmark.circle", danger: true, separated: true) { Task { await desk.cancel(o) } }) }
        return out
    }
}

/// 사회자 배정 — 고른 사회자 · 진행 단계 · 다른 사회자로 · 풀기
private struct SalesAssign: View {
    struct Pro: Identifiable { let id: String; let name: String; let sex: String? }
    let o: DealOrder
    let desk: SalesDesk
    @Environment(\.ftNav) private var nav
    @State private var picking: Bool
    @State private var query = ""
    @State private var pros: [Pro]?
    @State private var failed = false

    init(o: DealOrder, desk: SalesDesk) { self.o = o; self.desk = desk; _picking = State(initialValue: o.proId == nil) }

    var body: some View {
        AdSec("사회자 배정", trailing: {
            if o.proId != nil { FTPill(title: picking ? "그만 고르기" : "다른 사회자로") { withAnimation(.ftSpring) { picking.toggle() } } }
        }) {
            VStack(alignment: .leading, spacing: 14) {
                if let pro = o.proId {
                    AdInfo([.init("사회자", o.proName ?? "사회자") { nav.push("/admin/pros?open=\(DealText.q(pro))") }])
                    HStack(spacing: 10) {
                        Menu {
                            Picker("진행 단계", selection: Binding(get: { o.assign }, set: { next in
                                guard next != o.assign, let name = DealOrder.steps.first(where: { $0.0 == next })?.1 else { return }
                                Task { await desk.assign(o, ["assignStatus": next], "‘\(name)’로 바꿨어요") }
                            })) {
                                ForEach(DealOrder.steps.filter { $0.0 != "waiting" || o.assign == "waiting" }, id: \.0) { Text($0.1).tag($0.0) }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(DealOrder.steps.first { $0.0 == o.assign }?.1 ?? o.assign).ft(15, .semibold, .ftInk2)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftHint)
                            }
                            .padding(.horizontal, 16).frame(height: 46).ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .accessibilityLabel("진행 단계")
                        FTPill(title: "배정 풀기", height: 46) { Task { await desk.assign(o, ["assignedProProfileId": ""], "\(o.proName ?? "사회자")님 배정을 풀었어요") } }
                    }
                    .disabled(desk.busy)
                }
                if picking {
                    VStack(alignment: .leading, spacing: 12) {
                        FTSearchField("사회자 이름 찾기", text: $query)
                        if let pros {
                            if pros.isEmpty { Text("찾는 사회자가 없어요").ft(14, .medium, .ftHint) }
                            FTFlow(gap: 8, lineGap: 8) {
                                ForEach(pros) { p in
                                    let on = p.id == o.proId
                                    Button { FTHaptic.select(); Task { await desk.assign(o, ["assignedProProfileId": p.id], "\(p.name)님을 배정했어요") } } label: {
                                        HStack(spacing: 5) {
                                            Text(p.name).ft(15, .semibold, on ? .ftBlueDeep : .ftInk3)
                                            if let sex = p.sex { Text(sex).ft(12, .medium, on ? .ftBlueDeep : .ftHint) }
                                        }
                                        .padding(.horizontal, 14).frame(height: 38).ftButtonGlass(on ? Color.ftBlueSoft : .ftFill, in: Capsule())
                                    }
                                    .buttonStyle(FTPress(scale: 0.96)).disabled(desk.busy)
                                }
                            }
                            .ftGlassGroup(4)
                        } else if failed { Text("사회자를 불러오지 못했어요").ft(14, .medium, .ftHint) } else { FTSkeleton(nil, 38, radius: 19) }
                    }
                    .transition(.opacity)
                    .task(id: query) { await find() }
                }
            }
        }
        // 배정되면 고르는 칸을 접는다(웹은 배정마다 칸을 새로 그린다)
        .onChange(of: o.proId) { _, now in withAnimation(.ftSpring) { picking = now == nil; query = "" } }
    }

    private func find() async {
        if pros != nil { try? await Task.sleep(for: .milliseconds(200)) }
        guard !Task.isCancelled else { return }
        do {
            let j = try await AdAPI.get("/planner-sales/pros", ["q": query.trimmingCharacters(in: .whitespaces)])
            guard !Task.isCancelled else { return }
            pros = j.pros.arr.prefix(12).compactMap { p in p.id.text.map { Pro(id: $0, name: p.name.str, sex: Self.sex(p.gender.text)) } }
            failed = false
        } catch { if pros == nil, error.ftMessage != nil { failed = true } }
    }
    private static func sex(_ g: String?) -> String? { g.map { ["male", "남성"].contains($0) ? "남" : ["female", "여성"].contains($0) ? "여" : $0 } }
}

/// 운영 메모 — 고치면 [저장]이 나온다
private struct SalesNote: View {
    let o: DealOrder
    let desk: SalesDesk
    @State private var note: String
    init(o: DealOrder, desk: SalesDesk) { self.o = o; self.desk = desk; _note = State(initialValue: o.note) }
    var body: some View {
        AdSec("운영 메모", trailing: {
            if note != o.note {
                FTPill(title: "저장") { let next = note; Task { await desk.act(o.id, done: "메모를 저장했어요") { try await desk.patch(o, ["adminNote": next]) } } }.disabled(desk.busy).transition(.opacity)
            }
        }) { FTTextArea(nil, "고객 연락 · 식순 확정 · 특이사항", text: $note, minLines: 2, limit: 1000) }
        .animation(.easeOut(duration: 0.18), value: note != o.note)
    }
}

// MARK: - 창

/// 원 단위 금액 칸 — 쉼표를 붙여 보이고 숫자만 담는다
struct DealWonField: View {
    let label: String
    @Binding var won: String
    var required = false
    var helper: String?
    var error: String?
    init(_ label: String, _ won: Binding<String>, required: Bool = false, helper: String? = nil, error: String? = nil) { self.label = label; _won = won; self.required = required; self.helper = helper; self.error = error }
    var body: some View {
        FTField(label, "0", text: Binding(get: { Int(won).map(\.comma) ?? "" }, set: { won = String($0.filter(\.isNumber).prefix(10)) }), keyboard: .numberPad, required: required, helper: helper, error: error)
            .overlay(alignment: .topTrailing) { Text("원").ft(17, .medium, .ftHint).padding(.trailing, 46).frame(height: 52).padding(.top, 28).allowsHitTesting(false) }
    }
}

/// 토스 밖 결제(현장 · 계좌) 확인 — 받은 금액이 견적서와 다르면 받은 금액으로 고쳐진다(수수료도 그 금액 기준)
private struct SalesPaidForm: View {
    let o: DealOrder
    let desk: SalesDesk
    @Environment(\.ftDismissSheet) private var close
    @State private var amount: String
    @State private var day: Date? = Date()
    @State private var method = "법인계좌 입금"
    @State private var name: String
    @State private var busy = false

    init(o: DealOrder, desk: SalesDesk) {
        self.o = o; self.desk = desk
        _amount = State(initialValue: "\(o.amount)"); _name = State(initialValue: o.depositor ?? "")
    }
    private var n: Int { Int(amount) ?? 0 }

    var body: some View {
        FTSheet("토스 밖에서 받았나요?", desc: "현장이나 계좌로 받은 결제만 확인해 주세요. 결제 링크로 낸 건 저절로 바뀌어요") {
            VStack(alignment: .leading, spacing: 20) {
                DealWonField("받은 금액", $amount, error: n > 0 && n < 10_000 ? "1만원부터 적을 수 있어요" : nil)
                FTDateField(label: "받은 날", date: $day, range: (AdText.date("2020-01-01") ?? .distantPast)...Date())
                VStack(alignment: .leading, spacing: 8) {
                    FTLabel("결제 수단")
                    Picker("결제 수단", selection: $method) { ForEach(["법인계좌 입금", "현장 결제", "기타"], id: \.self) { Text($0).tag($0) } }.pickerStyle(.segmented)
                }
                FTField("입금자 이름", "통장에 찍힌 이름", text: $name, limit: 30)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { close() }
                FTButton("결제 확인", loading: busy, enabled: n >= 10_000) { Task { await submit() } }
            }
        }
        .interactiveDismissDisabled(busy)
    }
    private func submit() async {
        guard n >= 10_000, !busy else { return }
        if n != o.amount, !(await FTDialog.ask("받은 금액이 견적서와 달라요", "견적서 \(AdText.won(o.amount)), 받은 금액 \(AdText.won(n))이에요. 받은 금액으로 고쳐 확인할까요? 수수료도 그 금액으로 셈해요.", ok: "받은 금액으로 확인")) { return }
        busy = true
        let body: [String: Any] = ["paidAt": AdText.ymd(day ?? Date()), "payMethod": method, "amount": n, "depositorName": name.trimmingCharacters(in: .whitespaces)]
        if await desk.act(o.id, done: "결제를 확인했어요. 판매에 들어갔어요", { try await AdAPI.post("/planner-sales/orders/\(FTRoutes.escape(o.id))/paid", body) }) { close() }
        busy = false
    }
}

private struct SalesRefundForm: View {
    let o: DealOrder
    let desk: SalesDesk
    @Environment(\.ftDismissSheet) private var close
    @State private var amount: String
    @State private var reason = ""
    @State private var busy = false

    init(o: DealOrder, desk: SalesDesk) { self.o = o; self.desk = desk; _amount = State(initialValue: "\(o.amount - o.refunded)") }
    private var left: Int { o.amount - o.refunded }
    private var n: Int { Int(amount) ?? 0 }
    private var why: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { n > 0 && n <= left && why.count >= 2 }

    var body: some View {
        FTSheet("\(o.customer)님 결제를 환불해요", desc: o.toss ? "토스 결제가 바로 취소돼요" : "토스 밖 결제라 기록만 남아요") {
            VStack(alignment: .leading, spacing: 20) {
                DealWonField("환불할 금액", $amount, helper: "\(AdText.won(left))까지", error: n > left ? "\(AdText.won(left))까지 환불할 수 있어요" : nil)
                FTTextArea("환불하는 까닭", "예) 예식 날짜가 바뀌었어요", text: $reason, minLines: 2, limit: 200, required: true)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { close() }
                FTButton("환불하기", loading: busy, enabled: ready) { Task { await submit() } }
            }
        }
        .interactiveDismissDisabled(busy)
    }
    private func submit() async {
        guard ready, !busy else { return }
        guard await FTDialog.ask("\(AdText.won(n))을 환불할까요?", (o.toss ? "토스 결제가 바로 취소되고 되돌릴 수 없어요." : "토스 밖 결제라 기록만 남아요. 돈은 고객에게 직접 보내 주세요.") + " 업체 수수료도 그만큼 줄어요.", ok: "환불하기") else { return }
        busy = true
        let body: [String: Any] = ["amount": n, "reason": why]
        if await desk.act(o.id, done: o.toss ? "토스 결제를 환불했어요" : "환불을 적어 뒀어요. 돈은 고객에게 직접 보내 주세요", { try await AdAPI.post("/planner-sales/orders/\(FTRoutes.escape(o.id))/refund", body) }) { close() }
        busy = false
    }
}
