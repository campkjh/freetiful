import SwiftUI

/// 업체 만들기 · 고치기 — 이름 · 수수료 · 사회자 가격, 아래에 플래너 화면 미리보기
struct PartnerForm: View {
    /// nil = 새 업체
    let partner: DealPartner?
    let planner: String?
    let desk: PartnersDesk
    var made: (String) -> Void = { _ in }
    @Environment(\.ftDismissSheet) private var close
    @State private var name: String
    @State private var rate: String
    @State private var prices: [String]
    @State private var busy = false

    /// 새 업체의 상품은 서버가 만든다(스탠다드 35만 · 프리미엄 45만)
    private static let base = [DealPartner.Product(id: "standard", name: "스탠다드 사회자", price: 350_000), .init(id: "premium", name: "프리미엄 사회자", price: 450_000)]
    private var products: [DealPartner.Product] { partner?.products ?? Self.base }

    init(partner: DealPartner?, planner: String?, desk: PartnersDesk, made: @escaping (String) -> Void = { _ in }) {
        self.partner = partner; self.planner = planner; self.desk = desk; self.made = made
        _name = State(initialValue: partner?.name ?? ""); _rate = State(initialValue: "\(partner?.rate ?? 30)")
        _prices = State(initialValue: (partner?.products ?? Self.base).map { "\($0.price)" })
    }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dirty: Bool { name != partner?.name ?? "" || rate != "\(partner?.rate ?? 30)" || prices != products.map { "\($0.price)" } }
    private var ready: Bool { !clean.isEmpty && !rate.isEmpty && prices.allSatisfy { !$0.isEmpty } }
    private var percent: Int { Int(rate) ?? 0 }
    private var draft: [(name: String, price: Int)] { products.enumerated().map { ($0.element.name, Int(prices[$0.offset]) ?? 0) } }

    var body: some View {
        FTSheet(partner == nil ? "업체를 추가해요" : "이름과 가격을 고쳐요", desc: partner == nil ? "업체를 만들면 플래너를 배정할 수 있어요" : nil) {
            VStack(alignment: .leading, spacing: 20) {
                FTField("업체 이름", "예) 예시플랜 웨딩", text: $name, required: true, limit: 40)
                FTField("업체 수수료", "30", text: Binding(get: { rate }, set: { next in let d = next.filter(\.isNumber); rate = d.isEmpty ? "" : "\(min(90, Int(d.prefix(3)) ?? 0))" }), keyboard: .numberPad, required: true)
                    .overlay(alignment: .topTrailing) { Text("%").ft(17, .medium, .ftHint).padding(.trailing, 46).frame(height: 52).padding(.top, 28).allowsHitTesting(false) }
                if partner != nil {
                    ForEach(Array(products.enumerated()), id: \.element.id) { i, p in
                        DealWonField(p.name, Binding(get: { prices[i] }, set: { prices[i] = $0 }), error: prices[i].isEmpty ? "금액을 적어 주세요" : nil)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(partner == nil ? "사회자 가격" : "업체가 가져가는 몫").ft(15, .semibold, .ftInk3)
                        AdHelp(partner == nil ? "새 업체는 이 가격으로 만들어져요. 만든 뒤에 고칠 수 있어요." : "수수료는 결제 금액에서 업체가 가져가는 몫이에요. 이미 쓴 견적서는 쓴 때 금액 그대로예요.")
                    }
                    PartnerPrices(products: draft, rate: percent)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("플래너 화면 미리보기").ft(15, .semibold, .ftInk3)
                    PartnerPreview(partner: clean, planner: planner, products: draft)
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, enabled: !busy) { Task { await leave() } }
                FTButton(partner == nil ? "만들기" : "저장하기", loading: busy, enabled: ready && dirty) { Task { await save() } }
            }
        }
        .interactiveDismissDisabled(dirty || busy)
    }

    private func leave() async {
        if dirty, !(await FTDialog.ask("저장하지 않고 옮길까요?", "바꾼 내용이 사라져요.", ok: "옮기기", cancel: "계속 고치기")) { return }
        close()
    }
    private func save() async {
        guard ready, dirty, !busy else { return }
        busy = true
        defer { busy = false }
        if let partner {
            let body: [String: Any] = ["name": clean, "commissionRate": percent, "products": products.enumerated().map { ["key": $0.element.id, "name": $0.element.name, "price": Int(prices[$0.offset]) ?? 0] as [String: Any] }]
            if await desk.act("저장했어요. 이미 쓴 견적서는 쓴 때 금액 그대로예요", "저장하지 못했어요", { try await AdAPI.patch("/planner-sales/partners/\(FTRoutes.escape(partner.id))", body) }) != nil { close() }
        } else if let j = await desk.act("\(clean) 업체를 만들었어요", "업체를 만들지 못했어요", { try await AdAPI.post("/planner-sales/partners", ["name": clean, "commissionRate": percent]) }) {
            let id = j.id.str
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { made(id) }
        }
    }
}

/// 플래너 앱 '견적서 작성' 화면 모양 — 이름 · 가격이 바로 비친다
struct PartnerPreview: View {
    let partner: String
    let planner: String?
    let products: [(name: String, price: Int)]
    /// 휴대폰 틀 안에 넣을 때는 테두리 없이
    var bare = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(partner.isEmpty ? "새 업체" : partner) · \(planner ?? "예시") 플래너").ft(13, .semibold, .ftBlue).lineLimit(1)
            HStack(spacing: 2) {
                ForEach(["견적서 작성", "고객 관리", "보낸 견적서"], id: \.self) { t in
                    let on = t == "견적서 작성"
                    Text(t).ft(13, .semibold, on ? .ftInk : .ftSub).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).frame(height: 34)
                        .background(on ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(4).background(Color(ft: 0xE9ECF1), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 12)
            Text("견적서 작성하기").ft(20, .bold, .ftInk).padding(.top, 18)
            Text("사회자를 고르고 예식 정보를 적으면 고객에게 보낼 견적서(결제 링크)가 만들어져요.").ft(13, .regular, .ftSub, lh: 1.5).padding(.top, 4)
            label("사회자")
            HStack(spacing: 8) { ForEach(Array(products.enumerated()), id: \.offset) { i, p in tier(p.name, p.price, on: i == 0) } }.padding(.top, 8)
            Text("VAT 포함 · 고객 결제 금액이에요").ft(12, .regular, .ftHint).padding(.top, 8)
            label("고객"); blank("예) 김신랑 · 이신부")
            label("고객 휴대폰"); blank("010-0000-0000")
        }
        .padding(18)
        .background(bare ? Color.clear : Color(ft: 0xF4F6FA), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(bare ? Color.clear : Color.ftLine, lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
    private func label(_ t: String) -> some View { Text(t).ft(14, .semibold, .ftInk3).padding(.top, 16) }
    private func blank(_ t: String) -> some View {
        Text(t).ft(15, .regular, .ftMute).padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading).frame(height: 46)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5)).padding(.top, 8)
    }
    private func tier(_ name: String, _ price: Int, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Text(name).ft(14, .bold, name.contains("프리미엄") ? Color(ft: 0x7A1F2B) : .ftInk).lineLimit(2).padding(.trailing, 18)
            Text(AdText.won(price)).ft(16, .bold, .ftInk).monospacedDigit().contentTransition(.numericText()).animation(.ftSnappy, value: price).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(on ? Color(ft: 0xF4F9FF) : .white, in: shape).overlay(shape.strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: 1.5))
        .overlay(alignment: .topTrailing) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 17)).foregroundStyle(on ? Color.ftBlue : .ftDash).padding(10)
        }
    }
}

/// 회원을 찾아 이 업체 플래너로
struct PlannerAdd: View {
    struct Found: Identifiable {
        let id: String, name: String, email: String?, phone: String?, role: String, planner: Bool
        init?(_ j: J) {
            guard let id = j.id.text else { return nil }
            self.id = id; name = j.name.str; email = j.email.text; phone = j.phone.text; role = j.role.str; planner = j.salesPlanner.isObject
        }
    }
    let partner: DealPartner
    let desk: PartnersDesk
    @Environment(\.ftDismissSheet) private var close
    @State private var query = ""
    @State private var found: [Found]?
    @State private var failed = false
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FTSheet("어떤 회원을 플래너로 둘까요?", desc: "\(partner.name) 소속이 돼요") {
            VStack(spacing: 12) {
                FTSearchField("이름 · 이메일 · 휴대폰 4자리 이상", text: $query, autofocus: true)
                Group {
                    if term.count < 2 { FTEmpty("두 글자 이상 적어 주세요", "플래너가 먼저 프리티풀에 가입해 있어야 해요", paper: 0).padding(.top, 50) }
                    else if failed { FTEmpty("회원을 찾지 못했어요", "잠시 뒤 다시 해 주세요", paper: 0).padding(.top, 50) }
                    else if let found {
                        if found.isEmpty { FTEmpty("찾는 회원이 없어요", "플래너가 먼저 프리티풀에 가입해야 해요").padding(.top, 50) }
                        else { LazyVStack(spacing: 0) { ForEach(found) { row($0) } } }
                    } else { VStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in AdRowSkeleton().padding(.horizontal, -16) } } }
                }
                .frame(minHeight: 260, alignment: .top)
            }
        } footer: { FTButton("닫기", .secondary) { close() } }
        .task(id: term) {
            guard term.count >= 2 else { found = nil; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            do {
                let j = try await AdAPI.get("/planner-sales/users", ["q": term])
                guard !Task.isCancelled else { return }
                found = j.users.arr.compactMap(Found.init); failed = false
            } catch { if error.ftMessage != nil { failed = true } }
        }
    }
    private func row(_ u: Found) -> some View {
        Button { Task { await pick(u) } } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(u.name).ft(16, .semibold, .ftInk)
                    let sub = [u.email, u.phone.map { AdText.phone($0) }].compactMap { $0 }.joined(separator: " · ")
                    Text(sub.isEmpty ? "연락처 없음" : sub).ft(14, .medium, .ftSub).lineLimit(1)
                }
                Spacer(minLength: 8)
                u.planner ? AdTag("이미 플래너", .blue) : AdTag(DealPlanner.roles[u.role] ?? u.role)
            }
            .padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }
    private func pick(_ u: Found) async {
        if u.planner, !(await FTDialog.ask("\(u.name)님은 이미 플래너예요", "\(DealText.ro(partner.name)) 옮길까요? 그동안 쓴 견적서와 판매 기록은 원래 업체에 그대로 남아요.", ok: "옮기기")) { return }
        close()
        await desk.assign(user: u.id, name: u.name, to: partner)
    }
}
