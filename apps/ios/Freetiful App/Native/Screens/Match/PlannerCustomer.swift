import SwiftUI

/// 고객 한 사람 — 보통은 시트, 듀오를 펼치면 오른쪽 칸(PlannerCustomerScreen)
struct PlannerCustomerSheet: View {
    let store: PlannerStore
    let id: String
    @Environment(\.ftDismissSheet) private var close
    var body: some View {
        // content: 이름표를 빼면 아래 고정 버튼 자리로 들어가 길 때 제목이 눌리고 스크롤도 안 된다
        FTSheet("고객", content: { PlannerCustomerBody(store: store, id: id, leave: close) })
    }
}

struct PlannerCustomerScreen: View {
    let store: PlannerStore
    let id: String
    @Environment(\.ftNav) private var nav
    var body: some View {
        ScrollView {
            PlannerCustomerBody(store: store, id: id) { if !FTLayout.shared.isWide || store.customer(id) == nil { nav.pop() } }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .ftBar("고객")
        .task { await store.load() }
    }
}

/// 전화 · 문자 · 정보 · 상담 메모 · 견적서 · 단계 옮기기
private struct PlannerCustomerBody: View {
    let store: PlannerStore
    let id: String
    let leave: () -> Void
    @Environment(\.ftNav) private var nav
    @State private var memo: String?
    @State private var saving = false
    @State private var editing = false

    var body: some View {
        ZStack { if let c = store.customer(id) { content(c) } }
            .ftSheet(isPresented: $editing) { PlannerCustomerForm(store: store, customer: store.customer(id)) { _ in } }
            // 지워지면(다른 기기에서 지운 것도) 빈 화면으로 남지 않게
            .onChange(of: store.customer(id) == nil) { _, gone in if gone { leave() } }
    }

    private func content(_ c: PlannerCustomer) -> some View {
        let orders = (store.home?.orders ?? []).filter { $0.customerId == c.id }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.name).ft(22, .bold, .ftInk)
                    Text(c.phone.map(FTPhone.pretty) ?? "번호 없음").ft(15, .regular, Color(ft: 0x6B7684)).monospacedDigit()
                }
                Spacer(minLength: 0)
                if let d = c.dday { Text(d).ft(12.5, .bold, .ftBlue).fixedSize().frame(height: 24) }
                PlannerBadge(text: c.stage.label, tone: c.stage.tone)
            }
            if let phone = c.phone {
                HStack(spacing: FT.buttonGap) {
                    FTButton("전화", .secondary) { nav.open("tel:\(FTPhone.digits(phone))") }
                    FTButton("문자", .secondary) { nav.open("sms:\(FTPhone.digits(phone))") }
                }
                .padding(.top, 14)
            }
            VStack(spacing: 0) {
                PlannerLine(label: "예식", value: c.day == nil ? "미정" : PlannerDate.text(c.day, c.time))
                PlannerLine(label: "예식장", value: c.venue ?? "미정")
                HStack {
                    Spacer()
                    Button { FTHaptic.tap(); editing = true } label: { Text("정보 고치기").ft(14, .semibold, .ftBlue).contentShape(Rectangle().inset(by: -10)) }.buttonStyle(.plain)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Color(ft: 0xF9FAFB), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.top, 14)
            memoField(c)
            Text(orders.isEmpty ? "견적서" : "견적서 \(orders.count)").ft(15, .bold, .ftInk).contentTransition(.numericText()).padding(.top, 24)
            if orders.isEmpty {
                Text("아직 보낸 견적서가 없어요").ft(14, .regular, .ftHint).padding(.top, 8)
            } else {
                VStack(spacing: 8) { ForEach(orders) { order($0) } }.padding(.top, 8)
            }
            actions(c).padding(.top, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func memoField(_ c: PlannerCustomer) -> some View {
        let text = Binding(get: { memo ?? c.memo ?? "" }, set: { memo = String($0.prefix(3000)) }), changed = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) != (c.memo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 8) {
            Text("상담 메모").ft(15, .bold, .ftInk)
            FTTextArea(nil, "상담 내용 · 원하는 분위기 · 다음 연락 날짜", text: text, minLines: 3)
            if changed { FTButton("메모 저장", .secondary, loading: saving) { save(text.wrappedValue, c) }.transition(.opacity) }
        }
        .padding(.top, 24)
        .animation(.ftSnappy, value: changed)
    }
    private func save(_ text: String, _ c: PlannerCustomer) {
        guard !saving else { return }
        ftHideKeyboard()
        saving = true
        Task {
            if await store.save(["memo": text], id: c.id) != nil { memo = nil }
            saving = false
        }
    }

    private func order(_ o: PlannerOrder) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("\(o.product) · \(o.amount.won)").ft(15, .semibold, .ftInk).lineLimit(1)
                Spacer(minLength: 0)
                PlannerBadge(text: o.badge.text, tone: o.badge.tone)
            }
            Text(PlannerDate.text(o.day, nil) + (o.status == "paid" ? " · \(o.assigned)" : "")).ft(14, .regular, Color(ft: 0x6B7684), lh: 1.55).padding(.top, 4)
            HStack(spacing: 6) {
                if o.isOpen { PlannerChip(title: "견적서 보내기", tone: .blue) { PlannerShare.send(o) } }
                PlannerChip(title: "고객 화면") { nav.push("\(o.path)?preview=1") }
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftFill, lineWidth: 1.5))
    }

    private func actions(_ c: PlannerCustomer) -> some View {
        VStack(spacing: 8) {
            FTButton("이 고객 견적서 작성하기") { store.write(for: c); leave() }
            HStack(spacing: FT.buttonGap) {
                if c.quotes == 0 { FTButton("고객 지우기", .secondary) { remove(c) } }
                if c.stage == .lost {
                    FTButton("상담 중으로 되돌리기", .secondary) { Task { _ = await store.save(["stage": "lead"], id: c.id) } }
                } else if c.stage == .lead || c.stage == .quoted {
                    FTButton("보류로 옮기기", .secondary) { Task { _ = await store.save(["stage": "lost"], id: c.id) } }
                }
            }
        }
    }
    private func remove(_ c: PlannerCustomer) {
        Task {
            guard await FTDialog.ask("\(c.name) 고객을 지울까요?", "메모도 함께 지워지고 되돌릴 수 없어요.", ok: "지우기") else { return }
            await store.remove(c)
        }
    }
}

/// 고객 추가 · 정보 고치기
struct PlannerCustomerForm: View {
    let store: PlannerStore
    var customer: PlannerCustomer?
    let done: (String) -> Void
    @Environment(\.ftDismissSheet) private var close
    @State private var name: String
    @State private var phone: String
    @State private var day: Date?
    @State private var time: Date?
    @State private var venue: String
    @State private var memo = ""
    @State private var saving = false

    init(store: PlannerStore, customer: PlannerCustomer? = nil, done: @escaping (String) -> Void) {
        self.store = store; self.customer = customer; self.done = done
        _name = State(initialValue: customer?.name ?? "")
        _phone = State(initialValue: customer?.phone.map(FTPhone.pretty) ?? "")
        _day = State(initialValue: PlannerDate.day(customer?.day))
        _time = State(initialValue: PlannerDate.clock(customer?.time))
        _venue = State(initialValue: customer?.venue ?? "")
    }

    var body: some View {
        FTSheet(customer == nil ? "고객 추가" : "고객 정보 고치기") {
            VStack(alignment: .leading, spacing: 18) {
                labeled("이름") { FTField(nil, "예) 김신랑 · 이신부", text: $name, limit: 40) }
                labeled("휴대폰", "선택") {
                    FTField(nil, "010-0000-0000", text: $phone, keyboard: .numberPad, content: .telephoneNumber)
                        .onChange(of: phone) { _, next in let clean = FTPhone.pretty(next); if clean != next { phone = clean } }
                }
                PlannerWhen(day: $day, time: $time, dayNote: "선택", timeLabel: "시간")
                labeled("예식장", "선택") { FTField(nil, "예) 빌라드지디 강남", text: $venue, limit: 80) }
                if customer == nil {
                    labeled("상담 메모", "선택") { FTTextArea(nil, "상담 내용 · 원하는 분위기 · 다음 연락 날짜", text: $memo, minLines: 3) }
                }
            }
        } footer: {
            FTButton(customer == nil ? "고객 추가" : "저장", loading: saving, enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty, action: save)
        }
    }
    private func labeled<Field: View>(_ text: String, _ note: String? = nil, @ViewBuilder _ field: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 8) { PlannerLabel(text: text, note: note); field() }
    }
    private func save() {
        guard !saving else { return }
        ftHideKeyboard()
        saving = true
        let place = venue.trimmingCharacters(in: .whitespaces), note = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces),
            "phone": phone.isEmpty ? NSNull() : phone,
            "weddingDate": day.map { FTDate.text($0, "yyyy-MM-dd") } ?? NSNull(),
            "weddingTime": time.map { FTDate.text($0, "HH:mm") } ?? NSNull(),
            "venue": place.isEmpty ? NSNull() : place,
        ]
        if customer == nil, !note.isEmpty { body["memo"] = String(note.prefix(3000)) }
        Task {
            if let id = await store.save(body, id: customer?.id) { done(id); close() }
            saving = false
        }
    }
}
