import Observation
import SwiftUI
import UIKit

/// 견적 상세와 플랜 — 카드가 결제됐는지 보고, 플랜 이름을 붙인다
@MainActor
@Observable
final class ChatQuotes {
    struct Plan { let key: String; let label: String; let price: Int; let items: [String] }
    static let shared = ChatQuotes()
    private(set) var detail: [String: J] = [:]
    private(set) var plans: [Plan] = []
    @ObservationIgnored private var asked: [String: Date] = [:]
    @ObservationIgnored private var plansAt = Date.distantPast

    func load(_ id: String) async {
        if let at = asked[id], Date().timeIntervalSince(at) < 4 { return }
        asked[id] = Date()
        guard let j = try? await FTAPI.get("/quotation/\(id)", fresh: true), j.isObject else { return }
        detail[id] = j
    }

    /// 어드민 플랜 템플릿 — 1분 기억, 못 받으면 기본 세 가지
    func loadPlans() async {
        guard plans.isEmpty || Date().timeIntervalSince(plansAt) > 60 else { return }
        plansAt = Date()
        let rows = (try? await FTAPI.send("GET", "/plan-templates", auth: false))?.rows ?? []
        let got = rows.filter { $0.isActive.raw == nil || $0.isActive.bool }.sorted { ($0.displayOrder.i ?? 0) < ($1.displayOrder.i ?? 0) }
            .compactMap { r in r.planKey.text.map { Plan(key: $0, label: r.label.text ?? $0, price: r.defaultPrice.i ?? 0, items: r.includedItems.arr.compactMap(\.text)) } }
        plans = !got.isEmpty ? got : !plans.isEmpty ? plans : [
            Plan(key: "premium", label: "Premium", price: 450_000, items: []),
            Plan(key: "superior", label: "Superior", price: 800_000, items: []),
            Plan(key: "enterprise", label: "Enterprise", price: 1_700_000, items: []),
        ]
    }

    func label(_ raw: String) -> String {
        let key = raw.lowercased()
        if let hit = plans.first(where: { $0.key.lowercased() == key }) { return hit.label }
        if key.isEmpty { return "1부 예식" }
        if ["wedding_part12", "wedding-part12", "part12", "superior", "enterprise"].contains(key) || ["1+2", "2부", "피로연"].contains(where: key.contains) { return "1+2부 예식" }
        if ["wedding_part1", "wedding-part1", "part1", "premium"].contains(key) || ["1부", "본식"].contains(where: key.contains) { return "1부 예식" }
        return key.prefix(1).uppercased() + key.dropFirst()
    }
}

/// 견적 카드의 글 · 사진 · 결제 주소
@MainActor
enum ChatPay {
    static func image(_ t: ChatThread, _ sys: J) -> String? { sys.proImage.text ?? (t.isPro ? FTSession.shared.user?.image : t.partner.image) }

    /// 누구의 무슨 행사인지 한 줄로 — 이미 문장처럼 들어온 이름은 그대로
    static func title(_ t: ChatThread, _ sys: J) -> String {
        let who = (t.isPro ? t.partner.name : FTSession.shared.user?.name ?? "").trimmingCharacters(in: .whitespaces)
        let what = sys.eventName.text ?? "행사"
        if what.count > 12 || what.contains("섭외") || what.contains("님의") { return what }
        return who.isEmpty ? "\(what) 사회 섭외건" : "\(who)님의 \(what) 사회 섭외건"
    }
    static func day(_ sys: J, _ detail: J) -> String {
        guard let raw = sys.eventDate.text ?? detail.request.eventDate.text ?? detail.eventDate.text else { return "사회자와 협의" }
        let day = ChatDeal.iso(raw)?.replacingOccurrences(of: "-", with: ".") ?? raw
        let time = ChatDeal.time(sys.eventTime.text ?? detail.request.eventTime.text)
        return time.isEmpty ? day : "\(day) \(time)"
    }
    /// '2026년 5월 12일 (화)'
    static func longDay(_ raw: String) -> String {
        guard let d = ChatDeal.day(raw), let y = d.year, let m = d.month, let n = d.day, let date = ChatDeal.utc.date(from: DateComponents(year: y, month: m, day: n)) else { return raw }
        return "\(y)년 \(m)월 \(n)일 (\(["일", "월", "화", "수", "목", "금", "토"][ChatDeal.utc.component(.weekday, from: date) - 1]))"
    }
    static func path(_ t: ChatThread, _ sys: J, _ detail: J) -> String {
        let id = t.proId ?? t.partner.id
        return FTRoutes.path(id.isEmpty ? "/pros/checkout" : "/pros/\(id)/checkout", [
            "price": "\(sys.amount.i ?? detail.amount.i ?? 0)", "plan": sys.plan.text ?? "premium", "quotationId": sys.quotationId.text ?? detail.id.text,
            "eventDate": ChatDeal.iso(sys.eventDate.text ?? detail.eventDate.text), "slots": ChatDeal.time(sys.eventTime.text ?? detail.eventTime.text),
            "eventLocation": sys.eventLocation.text ?? detail.eventLocation.text,
        ])
    }
}

extension ChatRoomModel {
    func pay(_ sys: J) {
        var from = sys
        // 견적 번호 없이 온 결제 요청은 최근 견적으로 잇는다
        if sys.quotationId.text == nil, let last = thread.messages.last(where: { $0.isQuote && $0.system.quotationId.text != nil }) { from = last.system }
        nav?.push(ChatPay.path(thread, from, from.quotationId.text.flatMap { ChatQuotes.shared.detail[$0] } ?? .null))
    }
}

/// 견적서 — 무엇을 · 언제 · 얼마에, 그리고 결제 화면으로
struct ChatQuoteCard: View {
    enum Status { case paid, open, closed }
    let message: ChatMessage
    let latest: Bool
    let width: CGFloat
    let model: ChatRoomModel

    private var sys: J { message.system }
    private var thread: ChatThread { model.thread }
    private var id: String? { sys.quotationId.text }
    private var detail: J { id.flatMap { ChatQuotes.shared.detail[$0] } ?? .null }

    static func status(_ thread: ChatThread, _ sys: J, latest: Bool) -> Status {
        guard let id = sys.quotationId.text else { return .open }
        let now = [ChatQuotes.shared.detail[id]?.status.str, thread.quote.id.str == id ? thread.quote.status.str : nil].compactMap { $0 }
        if now.contains("paid") { return .paid }
        if now.contains(where: ["cancelled", "expired", "refunded"].contains) { return .closed }
        return latest || thread.isPro ? .open : .closed
    }

    var body: some View {
        let _ = thread.revision
        let status = Self.status(thread, sys, latest: latest)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("프리티풀 안전 결제").ft(17, .bold)
                Text("행사 진행이 끝난 뒤 결제 대금이\n사회자에게 전달되기 때문에 안전하게 거래하실 수 있어요.").ft(13, .regular, .ftHint, lh: 1.55)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                HStack(alignment: .top, spacing: 12) {
                    ChatThumb(src: ChatPay.image(thread, sys), width: 86, height: 62, radius: 10)
                    Text(ChatPay.title(thread, sys)).ft(14, .medium, lh: 1.5).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("제공 서비스").ft(15, .bold)
                        Text(ChatQuotes.shared.label(sys.plan.str) + (sys.options.arr.isEmpty ? "" : " + 추가 \(sys.options.arr.count)종")).ft(14, .regular, .ftInk2).lineLimit(1)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("행사일").ft(15, .bold)
                        Text(ChatPay.day(sys, detail)).ft(14, .regular, .ftInk2).lineLimit(1).monospacedDigit()
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("금액").ft(15, .bold)
                        Spacer()
                        Text("\((sys.amount.i ?? 0).comma)원").ft(19, .bold).monospacedDigit()
                    }
                }
                .padding(.top, 16)
                Button { FTHaptic.tap(); openDetail() } label: {
                    HStack(spacing: 4) {
                        Text("수수료 별도 안내").ft(12, .regular, Color(ft: 0xA4ABBA))
                        Text("?").ft(10, .bold, .white).frame(width: 15, height: 15).background(Color(ft: 0xC8CEDA), in: Circle())
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if id != nil { foot(status).padding(.top, 10) }
            }
            .padding(16)
            .frame(width: min(320, width * 0.86), alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(ft: 0xEEF1F5), lineWidth: 1))
            .shadow(color: Color(ft: 0x0F172A, 0.06), radius: 10, y: 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 8).padding(.top, 8).padding(.bottom, 12)
            ChatNoticeCard.safety.padding(.bottom, 12)
        }
        // 결제될 때까지 상태를 본다 — 카드가 뜰 때 · 새 글이 올 때 · 15초마다 · 앱으로 돌아올 때
        .task(id: "\(id ?? "")|\(status == .paid)|\(thread.messages.count)") {
            await ChatQuotes.shared.loadPlans()
            guard let id else { return }
            while !Task.isCancelled {
                await ChatQuotes.shared.load(id)
                if Self.status(thread, sys, latest: latest) == .paid { return }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if let id { Task { await ChatQuotes.shared.load(id) } }
        }
    }

    @ViewBuilder
    private func foot(_ status: Status) -> some View {
        switch status {
        case .paid: state(thread.isPro ? "고객 결제 완료" : "결제 완료", "chat-CheckCircle", Color(ft: 0x12B76A), Color(ft: 0xE9F8EF))
        case .closed: state("만료된 견적", nil, Color(ft: 0xA4ABBA), Color(ft: 0xF2F4F6))
        case .open:
            if thread.isPro { state("결제 대기 중", "chat-Clock", Color(ft: 0xD98A00), Color(ft: 0xFFF6E5)) } else { FTButton("거래 화면으로 이동") { model.pay(sys) } }
        }
    }
    private func state(_ text: String, _ icon: String?, _ fg: Color, _ bg: Color) -> some View {
        HStack(spacing: 6) {
            if let icon { Image(uiImage: ChatGlyph.image(icon, 17, UIColor(fg)) ?? UIImage()) }
            Text(text).ft(15, .bold, fg)
        }
        .frame(maxWidth: .infinity).frame(height: FT.buttonHeight)
        .background(bg, in: RoundedRectangle(cornerRadius: FT.buttonRadius, style: .continuous))
    }

    private func openDetail() {
        if let id { Task { await ChatQuotes.shared.load(id) } }
        FTDialog.present { close in ChatQuoteDetail(message: message, latest: latest, model: model) { close { model.pay(sys) } } }
    }
}

/// 견적 상세 시트
struct ChatQuoteDetail: View {
    let message: ChatMessage
    let latest: Bool
    let model: ChatRoomModel
    let pay: () -> Void

    var body: some View {
        let sys = message.system, thread = model.thread
        let detail = sys.quotationId.text.flatMap { ChatQuotes.shared.detail[$0] } ?? .null
        let status = ChatQuoteCard.status(thread, sys, latest: latest), paid = status == .paid
        FTSheet(thread.isPro ? "내가 보낸 견적" : paid ? "결제 내역" : "받은 견적") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(uiImage: ChatGlyph.image(paid ? "chat-CheckCircle" : "chat-Clock", 14, UIColor(ft: paid ? 0x059669 : 0xD97706)) ?? UIImage())
                    Text(paid ? "결제완료" : status == .closed ? "만료된 견적" : "결제 대기 중").ft(12, .bold, Color(ft: paid ? 0x059669 : 0xD97706))
                }
                .padding(.horizontal, 12).frame(height: 30)
                .background(Color(ft: paid ? 0xECFDF5 : 0xFFFBEB), in: Capsule())
                .padding(.bottom, 16)
                VStack(alignment: .leading, spacing: 14) {
                    item("행사명", sys.eventName.text ?? detail.title.text ?? "행사 진행")
                    if let day = sys.eventDate.text ?? detail.eventDate.text {
                        let time = ChatDeal.time(sys.eventTime.text ?? detail.eventTime.text)
                        item("행사 일정", ChatPay.longDay(day) + (time.isEmpty ? "" : " · \(time)"))
                    }
                    if let place = detail.eventLocation.text { item("장소", place) }
                    if let memo = detail["description"].text { item("메모", memo) }
                    if !sys.options.arr.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("추가 옵션").ft(12, .semibold, .ftHint)
                            ForEach(Array(sys.options.arr.enumerated()), id: \.offset) { _, o in
                                HStack { Text("+ \(o["name"].str)").ft(14, .regular, .ftInk2); Spacer(); Text("+\((o.price.i ?? 0).comma)원").ft(14, .semibold).monospacedDigit() }
                            }
                        }
                    }
                }
                HStack {
                    Text("총 견적 금액").ft(14, .regular, .ftSub)
                    Spacer()
                    Text("\((sys.amount.i ?? 0).comma)원").ft(20, .bold, Color(ft: 0x3180F7)).monospacedDigit()
                }
                .padding(.horizontal, 16).frame(height: 56)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.top, 20)
                if thread.isPro { Text("고객의 결제 상태는 자동으로 갱신됩니다").ft(12, .regular, .ftHint).frame(maxWidth: .infinity).padding(.top, 16) }
            }
        } footer: {
            if !thread.isPro, status == .open, sys.quotationId.text != nil { FTButton("결제하기") { pay() } }
        }
    }
    private func item(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).ft(12, .semibold, .ftHint)
            Text(value).ft(16, .medium, lh: 1.45).fixedSize(horizontal: false, vertical: true)
        }
    }
}
