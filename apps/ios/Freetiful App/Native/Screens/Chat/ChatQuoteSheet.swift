import SwiftUI
import UIKit

/// 견적서 쓰기 — 금액만 넣으면 행사 이름 · 날짜 · 장소는 의뢰에서 가져온다
struct ChatQuoteSheet: View {
    let thread: ChatThread
    let close: () -> Void
    @State private var digits = ""
    @State private var sending = false

    private var amount: Int { Int(digits) ?? 0 }
    private var deal: ChatDeal { ChatDeal(match: thread.match, quote: thread.quote) }

    /// '{고객명}님의 {행사 종류} 행사' — 퀵매칭은 종류가 비어 있고 결혼식 사회자 전용이라 결혼식으로 본다
    private var title: String {
        let deal = deal
        var kind = deal.match.eventCategory["name"].text ?? ""
        let category = deal.match.category["name"].str
        if kind.isEmpty, deal.raw.source.str == "landing_quick_match" || ["결혼", "웨딩", "예식"].contains(where: category.contains) { kind = "결혼식" }
        kind = kind.replacingOccurrences(of: #"\s*\(.*?\)\s*"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let what = kind.isEmpty ? "행사" : kind.hasSuffix("행사") ? kind : "\(kind) 행사"
        let who = thread.partner.name.trimmingCharacters(in: .whitespaces)
        return who.isEmpty ? what : "\(who)님의 \(what)"
    }

    var body: some View {
        let short = FTLayout.shared.height < 720
        FTSheet(inset: 24) {
            VStack(alignment: .leading, spacing: 0) {
                Text("견적 금액을 입력해주세요").ft(24, .semibold, lh: 1.4)
                Text(title).ft(15, .regular, .ftHint, lh: 1.5).lineLimit(1).padding(.top, 8)
                HStack(spacing: 2) {
                    Text(amount > 0 ? "\(amount.comma)원" : "0원").ft(28, .semibold, amount > 0 ? .ftInk : .ftMute, ls: 0.3)
                        .monospacedDigit().contentTransition(.numericText(value: Double(amount))).lineLimit(1).minimumScaleFactor(0.7)
                    ChatCaret()
                    Spacer(minLength: 0)
                }
                .animation(.ftSnappy, value: digits)
                .padding(.top, short ? 22 : 40).padding(.bottom, 14)
                .overlay(alignment: .bottom) { Rectangle().fill(amount > 0 ? Color.ftBlue : .ftLine).frame(height: 2).animation(.easeOut(duration: 0.15), value: amount > 0) }
                .accessibilityElement(children: .ignore).accessibilityLabel("견적 금액 \(amount.comma)원")
                // 큰 금액을 잘못 치지 않게 읽어 준다
                Text(amount >= 10000 ? Self.korean(amount) : " ").ft(14, .regular, .ftHint).padding(.top, 8)
            }
        } footer: {
            VStack(spacing: short ? 6 : 12) {
                FTButton("견적서 발송", loading: sending, enabled: amount > 0) { send() }
                ChatKeypad(height: short ? 48 : 60) { press($0) }.padding(.horizontal, -12)
            }
        }
        .task { await ChatQuotes.shared.loadPlans() }
    }

    private func press(_ key: String) {
        FTHaptic.select()
        if key == "back" { digits = String(digits.dropLast()); return }
        guard digits.count < 9, !(digits.isEmpty && key == "0") else { return }
        digits += key
    }

    static func korean(_ n: Int) -> String {
        var parts: [String] = []
        if n / 100_000_000 > 0 { parts.append("\((n / 100_000_000).comma)억") }
        if n % 100_000_000 / 10_000 > 0 { parts.append("\((n % 100_000_000 / 10_000).comma)만") }
        if n % 10_000 > 0 { parts.append((n % 10_000).comma) }
        return parts.joined(separator: " ") + "원"
    }

    private func send() {
        guard !sending, amount > 0 else { return }
        guard !thread.partner.id.isEmpty else { FTToast.show("상대방 정보를 찾을 수 없습니다", error: true); return }
        sending = true
        Task {
            defer { sending = false }
            await ChatQuotes.shared.loadPlans()
            let deal = deal, plans = ChatQuotes.shared.plans
            let want = deal.raw.planKey.text ?? deal.raw.plan.text ?? "premium"
            guard let plan = plans.first(where: { $0.key == want }) ?? plans.first(where: { $0.key == "premium" }) ?? plans.first else { FTToast.show("플랜 정보를 불러오는 중입니다", error: true); return }
            let name = title, day = ChatDeal.iso(deal.match.eventDate.text ?? deal.quote.eventDate.text ?? deal.raw["date"].text) ?? "", time = deal.time, place = deal.place
            var body: [String: Any] = ["userId": thread.partner.id, "amount": amount, "title": name, "description": ""]
            if !day.isEmpty { body["eventDate"] = day }
            if !time.isEmpty { body["eventTime"] = time }
            if !place.isEmpty { body["eventLocation"] = place }
            if !thread.isPending { body["chatRoomId"] = thread.roomId }
            do {
                let made = try await FTAPI.post("/quotation", body)
                var system: [String: Any] = ["kind": "quote", "plan": plan.key, "eventName": name, "amount": amount, "basePrice": amount, "options": [Any](),
                                             "eventDate": day, "eventTime": time, "eventLocation": place, "items": plan.items]
                if let id = made.id.text { system["quotationId"] = id }
                if let image = FTSession.shared.user?.image { system["proImage"] = image }
                FTHaptic.success()
                close()
                FTToast.show("견적서가 발송되었습니다")
                thread.sendSystem("💰 견적서 발송: \(amount.comma)원", system)
            } catch {
                if ChatGuard.show(error) { return }
                if let why = error.ftMessage { FTToast.show("견적서 발송 실패: \(why)", error: true) }
            }
        }
    }
}

/// 깜빡이는 파란 커서
private struct ChatCaret: View {
    @State private var off = false
    var body: some View {
        Rectangle().fill(Color.ftBlue).frame(width: 2, height: 28).opacity(off ? 0 : 1)
            .onAppear { withAnimation(.linear(duration: 0.01).delay(0.5).repeatForever(autoreverses: true)) { off = true } }
            .accessibilityHidden(true)
    }
}

/// 숫자 키패드(3열)
struct ChatKeypad: View {
    var height: CGFloat = 60
    let press: (String) -> Void
    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "back"]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 4) {
            ForEach(keys.indices, id: \.self) { i in
                if keys[i].isEmpty { Color.clear.frame(height: height) } else {
                    Button { press(keys[i]) } label: {
                        Group {
                            if keys[i] == "back" { Image(systemName: "delete.left").font(.system(size: 22, weight: .medium)).foregroundStyle(Color.ftInk) } else { Text(keys[i]).ft(26, .medium) }
                        }
                        .frame(maxWidth: .infinity).frame(height: height).contentShape(Rectangle())
                    }
                    .buttonStyle(KeyStyle())
                    .buttonRepeatBehavior(keys[i] == "back" ? .enabled : .disabled)
                    .accessibilityLabel(keys[i] == "back" ? "지우기" : keys[i])
                }
            }
        }
    }
    private struct KeyStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? Color.ftFill : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeOut(duration: configuration.isPressed ? 0.02 : 0.22), value: configuration.isPressed)
        }
    }
}

/// 고객 의뢰 정보(사회자)
struct ChatRequestSheet: View {
    let partner: ChatThread.Partner
    let deal: ChatDeal

    var body: some View {
        let m = deal.match, q = deal.quote, raw = deal.raw
        let day = ChatDeal.day(m.eventDate.text ?? raw["date"].text ?? q.eventDate.text)
        let from = ChatDeal.time(m.eventTime.text ?? raw.timeStart.text ?? q.eventTime.text), to = ChatDeal.time(raw.timeEnd.text)
        let moods = raw.moods.arr.compactMap(\.text)
        FTSheet(inset: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ChatAvatar(src: partner.image, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(partner.name.isEmpty ? "고객" : partner.name).ft(20, .bold)
                        Text("고객 의뢰 정보").ft(12, .semibold, Color(ft: 0x3180F7))
                    }
                }
                .padding(.bottom, 10)
                box("행사", raw.eventName.text ?? q.title.text ?? m.eventCategory["name"].text ?? "의뢰 정보", blue: true)
                HStack(alignment: .top, spacing: 8) {
                    box("일정", (day.flatMap { d in d.year.map { "\($0). \(d.month ?? 1). \(d.day ?? 1)." } } ?? "미정") + (from.isEmpty ? "" : " \(from)\(to.isEmpty ? "" : " ~ \(to)")"))
                    box("예산", budget)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let place = m.eventLocation.text ?? raw.location.text ?? q.eventLocation.text { box("장소", place) }
                if !moods.isEmpty {
                    FTFlow(gap: 6, lineGap: 6) { ForEach(moods, id: \.self) { mood in Text(mood).ft(13, .semibold, .ftInk2).padding(.horizontal, 10).frame(height: 28).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous)) } }
                }
                if let note = raw.note.text ?? raw.request.text ?? raw.requirements.text { box("요청사항", note, long: true) }
            }
        } footer: { EmptyView() }
    }
    private var budget: String {
        let low = deal.match.budgetMin.i, high = deal.match.budgetMax.i
        guard (low ?? 0) > 0 || (high ?? 0) > 0 else { return "협의" }
        return "\((low ?? 0).comma)원 ~ \(high.map { $0 > 0 ? $0.comma : "협의" } ?? "협의")"
    }
    private func box(_ name: String, _ value: String, blue: Bool = false, long: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).ft(12, .bold, blue ? Color(ft: 0x3180F7) : .ftHint)
            Text(value).ft(blue ? 16 : long ? 14 : 15, blue ? .bold : long ? .regular : .semibold, long ? .ftInk2 : .ftInk, lh: long ? 1.6 : 1.35).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(blue ? Color(ft: 0xEFF6FF) : .ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
