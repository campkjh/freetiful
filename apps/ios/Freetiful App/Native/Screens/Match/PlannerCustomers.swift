import SwiftUI

/// 고객 관리 — 찾기 · 단계 칩 · 카드. 카드를 누르면 고객 시트
struct PlannerCustomers: View {
    let store: PlannerStore
    let home: PlannerHome
    let pane: MatchPane
    @Environment(\.ftNav) private var nav
    @State private var query = ""
    @State private var stage: PlannerCustomer.Stage?
    @State private var opened: Opened?
    @State private var adding = false
    /// 새로 담은 고객은 시트가 닫힌 뒤 바로 연다
    @State private var added: String?
    private struct Opened: Identifiable { let id: String }

    private var shown: [PlannerCustomer] {
        let q = query.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "-", with: "")
        return home.customers.filter { c in
            guard stage == nil || c.stage == stage else { return false }
            return q.isEmpty || [c.name, (c.phone ?? "").replacingOccurrences(of: "-", with: ""), c.venue ?? ""].contains { $0.contains(q) }
        }
    }

    var body: some View {
        let list = shown
        PlannerPage(store: store) {
            PlannerSearch(placeholder: "이름 · 번호 · 예식장 검색", text: $query).padding(.top, 14)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    chip("전체", home.customers.count, nil)
                    ForEach(PlannerCustomer.Stage.allCases) { s in chip(s.label, home.customers.count { $0.stage == s }, s) }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, 20)
            }
            .ftChipScroll()
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
            .padding(.top, 10)
            .sensoryFeedback(.selection, trigger: stage)
            FTButton("＋ 고객 추가", .secondary) { ftHideKeyboard(); adding = true }.padding(.top, 12)
            LazyVStack(spacing: 10) {
                ForEach(list) { c in
                    Button { ftHideKeyboard(); open(c.id) } label: { card(c) }
                        .buttonStyle(FTPress(scale: 0.985))
                        .contextMenu { menu(c) }
                        .transition(.opacity)
                }
                if list.isEmpty {
                    PlannerEmpty(text: home.customers.isEmpty ? "아직 고객이 없어요\n상담한 고객을 추가하거나 견적서를 쓰면 여기 모여요" : "이 조건의 고객이 없어요").transition(.opacity)
                }
            }
            .padding(.top, 12)
            .animation(.ftSnappy, value: list.map(\.id))
        }
        .ftSheet(isPresented: $adding, onDismiss: { if let id = added { added = nil; open(id) } }) {
            PlannerCustomerForm(store: store) { added = $0 }
        }
        .ftSheet(item: $opened) { PlannerCustomerSheet(store: store, id: $0.id) }
    }

    /// 듀오를 펼쳤으면 오른쪽 칸에, 아니면 시트로
    private func open(_ id: String) {
        if FTLayout.shared.isWide { nav.push(Self.path(id), seed: store) } else { opened = Opened(id: id) }
    }
    static func path(_ id: String) -> String { "/planner/customers/\(id)" }

    private func chip(_ title: String, _ count: Int, _ value: PlannerCustomer.Stage?) -> some View {
        let on = stage == value
        return Button { withAnimation(.ftSnappy) { stage = value } } label: {
            HStack(spacing: 5) {
                Text(title).ft(13.5, .semibold, on ? .white : Color(ft: 0x4E5968))
                Text("\(count)").ft(13.5, .semibold, on ? .white.opacity(0.75) : Color(ft: 0x4E5968).opacity(0.75)).monospacedDigit().contentTransition(.numericText())
            }
            .fixedSize()
            .padding(.horizontal, 12).frame(height: 34)
            .ftButtonGlass(on ? Color.ftInk : .white, in: Capsule())
        }
        .buttonStyle(FTPress(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func menu(_ c: PlannerCustomer) -> some View {
        if let phone = c.phone {
            Button { FTNav.shared.openExternal("tel:\(FTPhone.digits(phone))") } label: { Label("전화", systemImage: "phone") }
            Button { FTNav.shared.openExternal("sms:\(FTPhone.digits(phone))") } label: { Label("문자", systemImage: "message") }
        }
        Button { store.write(for: c) } label: { Label("이 고객 견적서 작성하기", systemImage: "doc.text") }
    }

    private func card(_ c: PlannerCustomer) -> some View {
        PlannerCard(on: pane.path == Self.path(c.id)) {
            HStack(spacing: 8) {
                Text(c.name).ft(17, .bold, .ftInk).lineLimit(1)
                Spacer(minLength: 0)
                if let d = c.dday { Text(d).ft(12.5, .bold, .ftBlue).fixedSize() }
                PlannerBadge(text: c.stage.label, tone: c.stage.tone)
            }
            Text((c.day == nil ? "예식일 미정" : PlannerDate.text(c.day, c.time)) + (c.venue.map { " · \($0)" } ?? ""))
                .ft(14, .regular, Color(ft: 0x6B7684), lh: 1.55).lineLimit(1).padding(.top, 6)
            if let q = c.lastQuote {
                Text(q).ft(13.5, .semibold, Color(ft: 0x4E5968)).lineLimit(1).padding(.top, 8)
            } else if let memo = c.memo {
                Text(memo.components(separatedBy: "\n")[0]).ft(13.5, .medium, .ftHint).lineLimit(1).padding(.top, 8)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
