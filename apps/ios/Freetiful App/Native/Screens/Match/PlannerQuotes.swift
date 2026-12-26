import SwiftUI

/// 보낸 견적서 — 이번 달 숫자 · 거르기 · 카드(누르면 상세 내용과 취소가 펼쳐진다)
struct PlannerQuotes: View {
    let store: PlannerStore
    let home: PlannerHome
    private enum Filter: String, CaseIterable, Identifiable {
        case all, open, paid
        var id: String { rawValue }
        var label: String { ["all": "전체", "open": "결제 전", "paid": "결제 완료"][rawValue] ?? "" }
        func has(_ status: String) -> Bool {
            switch self {
            case .all: true
            case .open: ["sent", "waiting_for_deposit"].contains(status)
            case .paid: ["paid", "refunded"].contains(status)
            }
        }
    }
    @State private var filter = Filter.all
    @State private var opened: String?
    @Environment(\.ftNav) private var nav

    var body: some View {
        let list = home.orders.filter { filter.has($0.status) }
        PlannerPage(store: store) {
            Text("이번 달").ft(17, .bold, .ftInk).padding(.top, 14)
            HStack(spacing: 8) {
                stat("보낸 견적서", home.sent, "건")
                stat("결제 완료", home.paid, "건")
                stat("판매 금액", Int((Double(home.net) / 10000).rounded()), "만원")
            }
            .padding(.top, 10)
            HStack(spacing: 6) {
                Text("견적서").ft(17, .bold, .ftInk)
                Spacer(minLength: 0)
                ForEach(Filter.allCases) { f in
                    let on = filter == f
                    Button { withAnimation(.ftSnappy) { filter = f; opened = nil } } label: {
                        Text(f.label).ft(13, .semibold, on ? Color(ft: 0x1B64DA) : Color(ft: 0x6B7684)).fixedSize()
                            .padding(.horizontal, 12).frame(height: 30)
                            .ftButtonGlass(on ? Color.ftBlueSoft : .white, in: Capsule())
                    }
                    .buttonStyle(FTPress(scale: 0.95))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.top, 24)
            .sensoryFeedback(.selection, trigger: filter)
            LazyVStack(spacing: 10) {
                ForEach(list) { o in card(o).transition(.opacity) }
                if list.isEmpty {
                    PlannerEmpty(text: home.orders.isEmpty ? "아직 보낸 견적서가 없어요\n견적서 작성에서 첫 견적서를 만들어 보세요" : "이 조건의 견적서가 없어요").transition(.opacity)
                }
            }
            .padding(.top, 10)
            .animation(.ftSnappy, value: list.map(\.id))
            PlannerNote("판매 집계·수수료는 업체로 매월 정산돼요.").padding(.top, 14)
        }
    }

    private func stat(_ label: String, _ value: Int, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).ft(13, .medium, .ftHint).lineLimit(1).minimumScaleFactor(0.85)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value.comma).ft(19, .bold, .ftInk).monospacedDigit().contentTransition(.numericText(value: Double(value))).lineLimit(1).minimumScaleFactor(0.7)
                Text(unit).ft(13, .semibold, Color(ft: 0x6B7684))
            }
            .animation(.ftSnappy, value: value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 14)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func card(_ o: PlannerOrder) -> some View {
        let open = opened == o.id
        return PlannerCard {
            Button { withAnimation(.ftSnappy) { opened = open ? nil : o.id } } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(o.customer).ft(17, .bold, .ftInk).lineLimit(1)
                        Spacer(minLength: 0)
                        PlannerBadge(text: o.badge.text, tone: o.badge.tone)
                    }
                    Text("\(PlannerDate.text(o.day, o.time))\n\(o.venue)").ft(14, .regular, Color(ft: 0x6B7684), lh: 1.55).padding(.top, 6)
                    Text("\(o.product) · \(o.amount.won)").ft(16, .bold, Color(ft: 0x333D4B)).monospacedDigit().padding(.top, 10)
                    if o.isPaid { Text(o.assigned).ft(14, .regular, Color(ft: 0x6B7684), lh: 1.55).padding(.top, 4) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            FTFlow(gap: 6, lineGap: 6) {
                if o.isOpen {
                    PlannerChip(title: "견적서 보내기", tone: .blue) { PlannerShare.send(o) }
                    PlannerChip(title: "링크 복사") { PlannerShare.copy(o) }
                }
                PlannerChip(title: "고객 화면") { nav.push("\(o.path)?preview=1") }
                if open, o.isOpen { PlannerChip(title: "견적서 취소", tone: .red) { cancel(o) }.transition(.opacity) }
            }
            .padding(.top, 12)
            if open, let detail = o.detail { PlannerNote(detail).padding(.top, 10).transition(.opacity) }
        }
    }

    private func cancel(_ o: PlannerOrder) {
        Task {
            guard await nav.confirm("\(o.customer)님 견적서를 취소할까요?", "고객이 링크를 열면 '취소된 견적'으로 보여요.", ok: "견적서 취소", cancel: "닫기") else { return }
            await store.cancel(o)
        }
    }
}
