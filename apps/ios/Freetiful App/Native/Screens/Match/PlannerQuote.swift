import SwiftUI

/// 견적서 작성 — 사회자 등급을 고르고 고객 · 예식을 적으면 결제 링크가 만들어진다
struct PlannerQuote: View {
    @Bindable var store: PlannerStore
    let home: PlannerHome
    @State private var picking = false
    @Environment(\.ftNav) private var nav

    var body: some View {
        PlannerPage(store: store) {
            if let made = store.made { PlannerMade(store: store, order: made) } else { form }
        }
        .id(store.made?.id)   // 완료 ↔ 새로 쓰기는 맨 위에서 다시 들어온다
        .ftSheet(isPresented: $picking) { PlannerPick(customers: home.customers.filter { $0.stage != .done }) { store.fill($0) } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("견적서 작성하기").ft(24, .bold, .ftInk, lh: 1.35).padding(.top, 14)
            Text("사회자를 고르고 예식 정보를 적으면 고객에게 보낼 견적서(결제 링크)가 만들어져요.").ft(15, .regular, Color(ft: 0x6B7684), lh: 1.55)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            tiers.padding(.top, 18)
            customer.padding(.top, 18)
            labeled("고객 휴대폰", "선택") {
                FTField(nil, "010-0000-0000", text: $store.form.phone, keyboard: .numberPad, content: .telephoneNumber)
                    .onChange(of: store.form.phone) { _, next in let clean = FTPhone.pretty(next); if clean != next { store.form.phone = clean } }
            }
            PlannerWhen(day: $store.form.day, time: $store.form.time, timeLabel: "예식 시간").padding(.top, 18)
            labeled("예식장") { FTField(nil, "예) 빌라드지디 강남 3층 그랜드홀", text: $store.form.venue, limit: 80) }
            labeled("상세 내용", "선택 · 고객 견적서에 보여요") { FTTextArea(nil, "원하는 사회자 스타일 · 2부 진행 여부 · 식순 · 특이사항", text: $store.form.detail, minLines: 3, limit: 2000) }
            FTButton("견적서 만들기\(store.product.map { " · \($0.price.won)" } ?? "")", loading: store.busy) {
                ftHideKeyboard()
                Task { if let text = await store.create() { nav.toast(text) } }
            }
            .padding(.top, 24)
            PlannerNote(promise).padding(.top, 12)
        }
    }
    private var promise: AttributedString {
        var strong = AttributedString("7일 안에 전문사회자를 배정")
        strong.font = .ft(13.5, .bold)
        strong.foregroundColor = Color(ft: 0x4E5968)
        return AttributedString("고객이 결제하면 프리티풀이 ") + strong + AttributedString("하고 프로필·진행 영상을 고객에게 보내 드려요(불만족 시 1회 교체).")
    }
    private func labeled<Field: View>(_ text: String, _ note: String? = nil, @ViewBuilder _ field: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 8) { PlannerLabel(text: text, note: note); field() }.padding(.top, 18)
    }

    // MARK: 등급

    private var tiers: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlannerLabel(text: "사회자")
            if home.products.isEmpty {
                PlannerNote("사회자 상품이 아직 없어요. 프리티풀에 문의해 주세요.")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    ForEach(home.products) { p in tier(p, store.form.product == p.id) }
                }
                .sensoryFeedback(.selection, trigger: store.form.product)
            }
            Text("VAT 포함 · 고객 결제 금액이에요").ft(12.5, .regular, .ftHint).padding(.horizontal, 4)
        }
    }
    private func tier(_ p: PlannerProduct, _ on: Bool) -> some View {
        let color = p.isPremium ? Color(ft: 0x7A1F2B) : .ftBlue, shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button { store.form.product = p.id } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.name).ft(16, .bold, p.isPremium ? Color(ft: 0x7A1F2B) : .ftInk).padding(.trailing, 22)
                Text(p.isPremium ? "상위 등급 전문사회자" : "검증된 전문사회자").ft(12.5, .regular, .ftHint)
                Text(p.price.won).ft(18, .bold, .ftInk).monospacedDigit().padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 14)
            .background(on ? (p.isPremium ? Color(ft: 0xFBF5F4) : Color(ft: 0xF4F9FF)) : .white, in: shape)
            .overlay(shape.strokeBorder(on ? color : Color(ft: 0xE5E8EB), lineWidth: 1.5))
            .overlay(alignment: .topTrailing) {
                Circle().fill(on ? color : .clear).overlay(Circle().strokeBorder(on ? color : Color(ft: 0xD1D6DB), lineWidth: 1.5))
                    .overlay { FTIcon("qm-check", 12, .white).scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0) }
                    .frame(width: 20, height: 20).padding(12)
            }
            .contentShape(shape)
        }
        .buttonStyle(FTPress(scale: 0.98))
        .animation(.easeOut(duration: 0.18), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: 고객

    private var customer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                PlannerLabel(text: "고객")
                Spacer()
                if !home.customers.isEmpty {
                    Button { ftHideKeyboard(); picking = true } label: {
                        Text(store.picked == nil ? "내 고객에서 고르기" : "다른 고객 고르기").ft(14, .semibold, .ftBlue).contentShape(Rectangle().inset(by: -10))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let c = store.picked {
                HStack(spacing: 8) {
                    Text("\(c.name) 고객 정보로 채웠어요").ft(13.5, .semibold, Color(ft: 0x1B64DA)).lineLimit(1)
                    Spacer(minLength: 0)
                    Button { withAnimation(.ftSnappy) { store.clearCustomer() } } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(ft: 0x1B64DA)).frame(width: 24, height: 24).contentShape(Rectangle().inset(by: -8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("고른 고객 지우기")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .transition(.opacity)
            }
            FTField(nil, "예) 김신랑 · 이신부", text: $store.form.name, limit: 40)
        }
        .animation(.ftSnappy, value: store.picked?.id)
    }
}

/// 만든 뒤 — 고객에게 보내기
private struct PlannerMade: View {
    let store: PlannerStore
    let order: PlannerOrder
    @Environment(\.ftNav) private var nav
    @State private var drawn = false

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                Circle().fill(Color.ftBlueSoft).frame(width: 64, height: 64)
                    .overlay { QuickTick().trim(from: 0, to: drawn ? 1 : 0).stroke(Color.ftBlue, style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)).frame(width: 30, height: 30) }
                Text("견적서를 만들었어요").ft(22, .bold, .ftInk, lh: 1.35).padding(.top, 16)
                Text(lead).ft(15, .regular, Color(ft: 0x6B7684), lh: 1.55).multilineTextAlignment(.center).padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 24)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            VStack(spacing: 0) {
                PlannerLine(label: "사회자", value: order.product)
                PlannerLine(label: "고객", value: order.customer)
                PlannerLine(label: "예식", value: PlannerDate.text(order.day, order.time))
                PlannerLine(label: "예식장", value: order.venue)
                Rectangle().fill(Color.ftFill).frame(height: 1).padding(.vertical, 10)
                HStack(alignment: .firstTextBaseline) {
                    Text("결제할 금액").ft(15, .semibold, Color(ft: 0x4E5968))
                    Spacer()
                    Text(order.amount.won).ft(24, .bold, .ftInk).monospacedDigit()
                }
            }
            .padding(20)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            VStack(spacing: 8) {
                FTButton("고객에게 견적서 보내기") { PlannerShare.send(order) }
                HStack(spacing: FT.buttonGap) {
                    FTButton("링크 복사", .secondary) { PlannerShare.copy(order) }
                    FTButton("고객 화면 보기", .secondary) { nav.push("\(order.path)?preview=1") }
                }
                Button { FTHaptic.tap(); store.made = nil } label: {
                    Text("새 견적서 작성하기").ft(17, .semibold, Color(ft: 0x4E5968)).frame(maxWidth: .infinity).frame(height: 48).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.98))
            }
            .padding(.top, 4)
        }
        .padding(.top, 8)
        .onAppear { withAnimation(.easeInOut(duration: 0.4).delay(0.2)) { drawn = true } }
    }
    private var lead: AttributedString {
        var amount = AttributedString(order.amount.won)
        amount.font = .ft(15, .bold)
        amount.foregroundColor = .ftInk
        return AttributedString("\(order.customer)님에게 견적서를 보내 주세요.\n고객이 링크에서 ") + amount + AttributedString("을 결제하면\n보낸 견적서에 결제 완료로 표시돼요.")
    }
}

/// 내 고객에서 고르기
private struct PlannerPick: View {
    let customers: [PlannerCustomer]
    let pick: (PlannerCustomer) -> Void
    @Environment(\.ftDismissSheet) private var close
    var body: some View {
        FTSheet("내 고객에서 고르기", inset: 0) {
            LazyVStack(spacing: 0) {
                ForEach(customers) { c in
                    Button { FTHaptic.select(); pick(c); close() } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).ft(16, .semibold, .ftInk)
                                Text([c.day == nil ? "예식일 미정" : PlannerDate.text(c.day, nil, year: false), c.venue ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).ft(13, .regular, .ftHint).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            PlannerBadge(text: c.stage.label, tone: c.stage.tone)
                        }
                        .padding(.horizontal, 24).padding(.vertical, 14)
                        .overlay(alignment: .bottom) { if c.id != customers.last?.id { Rectangle().fill(Color.ftFill).frame(height: 1).padding(.horizontal, 24) } }
                    }
                    .buttonStyle(FTRowPress())
                }
            }
        }
    }
}
