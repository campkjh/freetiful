import SwiftUI

/// 사회자에게 바로 문의 — 웹 components/pros/InquirySheet. 보내면 1:1 채팅방이 열린다
struct ProInquirySheet: View {
    let pro: ProDetail
    /// 만들어진 방 번호(못 받으면 nil)
    let onSent: (String?) -> Void

    private enum Pick: String, Identifiable { case day, time, place; var id: Self { self } }
    @Environment(\.ftDismissSheet) private var close
    @State private var day: Date?
    @State private var time: Date?
    @State private var place = ""
    @State private var pick: Pick?
    @State private var sending = false

    var body: some View {
        FTSheet(nil) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    FTAvatar(pro.avatar, seed: pro.id, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pro.name).ft(16, .bold, .ftInk)
                        Text(pro.line).ft(14, .regular, .ftHint).lineLimit(1)
                    }
                }
                Text("1:1 문의").ft(21, .bold, .ftInk, lh: 1.42).padding(.top, 18)
                Text("보내면 바로 채팅방이 열리고\n\(pro.name) 사회자가 먼저 인사드려요.").ft(16, .regular, .ftSub, lh: 1.55).padding(.top, 6)
                VStack(spacing: 10) {
                    row("ic-Calendar", "행사 날짜", day.map { FTDate.text($0, "yyyy년 M월 d일 (E)") }) { pick = .day }
                    row("ic-Clock", "시작 시간", time.map { FTDate.text($0, "a h:mm") }) { pick = .time }
                    row("ic-PinLocation", "행사 장소 (예: 서울 강남구)", place.isEmpty ? nil : place) { pick = .place }
                }
                .padding(.top, 20)
                Text("아직 정하지 않았다면 비워 두고 채팅에서 이야기해도 돼요.").ft(13, .regular, .ftHint, lh: 1.5).padding(.top, 12)
            }
        } footer: {
            FTButton("채팅으로 문의하기", loading: sending, action: send)
        }
        .interactiveDismissDisabled(sending)
        .ftSheet(item: $pick, large: false) { which in
            switch which {
            case .day:
                FTDateSheet("행사 날짜", date: day, range: FTDate.calendar.startOfDay(for: Date())...Date().addingTimeInterval(86400 * 1095), skip: day == nil ? nil : ("지우기", { day = nil })) { day = $0 }
            case .time:
                FTDateSheet("시작 시간", date: time, kind: .time, skip: time == nil ? nil : ("지우기", { time = nil })) { time = $0 }
            case .place:
                FTPlaceSheet("행사 장소", query: place, placeholder: "예식장 이름이나 지역") { p in
                    place = String((p.address.isEmpty ? p.name : "\(p.name) (\(p.address))").prefix(80))
                }
                .presentationDetents([.large])
            }
        }
    }

    private func row(_ icon: String, _ placeholder: String, _ value: String?, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 12) {
                FTIcon(icon, 22, value == nil ? .ftMute : .ftBlue)
                Text(value ?? placeholder).ft(16, value == nil ? .regular : .semibold, value == nil ? .ftHint : .ftInk).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftDash)
            }
            .padding(.horizontal, 16).frame(height: 60)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
        .animation(.ftSnappy, value: value)
    }

    private func send() {
        guard !sending else { return }
        sending = true
        let date = day.map { FTDate.text($0, "yyyy-MM-dd") }, start = time.map { FTDate.text($0, "HH:mm") }, where_ = place.trimmingCharacters(in: .whitespaces)
        var raw: [String: Any] = [
            "source": "pro_detail_inquiry", "categoryName": pro.kind, "eventType": "\(pro.kind) 문의", "eventName": "\(pro.kind) 문의",
            "location": where_.isEmpty ? "추후 협의" : where_, "timeStart": start ?? "협의", "targetScope": "single", "requestKind": "single",
            "note": "사회자 상세페이지에서 보낸 문의 요청입니다.", "targetProProfileId": pro.id, "targetProName": pro.name,
        ]
        if let date { raw["date"] = date }
        var body: [String: Any] = [
            "categoryId": pro.kind, "eventTime": start ?? "협의", "eventLocation": where_.isEmpty ? "추후 협의" : where_,
            "type": "single", "selectedProProfileIds": [pro.id], "rawUserInput": raw,
        ]
        if let date { body["eventDate"] = date }
        Task {
            defer { sending = false }
            do {
                let j = try await FTAPI.post("/match/request", body)
                FTHaptic.success()
                let room = j.roomId.text ?? j.data.roomId.text
                close()
                onSent(room)
            } catch {
                guard let text = error.ftMessage else { return }
                FTHaptic.error()
                FTToast.show(text.isEmpty ? "문의요청에 실패했습니다. 잠시 후 다시 시도해주세요." : text, error: true)
            }
        }
    }
}

/// 리뷰 신고 · 차단 — 신고는 고객센터 메일함으로 진짜 접수된다(웹은 알림 글만 뜨고 남지 않았다)
@MainActor
enum ProReviewGuard {
    static let reasons = ["욕설/비방", "허위 후기", "스팸/광고", "개인정보 노출", "기타"]

    static func menu(_ review: FTReview, pro: String, onHide: @escaping () -> Void) -> [FTMenuItem] {
        var items = [FTMenuItem("신고하기", symbol: "exclamationmark.bubble") { report(review, pro: pro) }]
        if !review.authorId.isEmpty, review.authorId != FTSession.shared.user?.id {
            items.append(FTMenuItem("차단하기", symbol: "person.slash") { FTReport.block(userId: review.authorId, name: review.name) { hide(review.authorId); onHide() } })
        }
        if !review.text.isEmpty { items.append(FTMenuItem("복사하기", symbol: "doc.on.doc") { UIPasteboard.general.string = review.text; FTToast.show("리뷰를 복사했어요") }) }
        return items
    }

    /// 차단한 사람의 리뷰는 이 기기에서 바로 안 보인다
    static var hidden: Set<String> { Set(FTStore.list("review.blocked")) }
    private static func hide(_ author: String) { FTStore.set("review.blocked", Array(hidden.union([author]))) }

    private static func report(_ review: FTReview, pro: String) {
        FTNav.shared.requireLogin {
            FTDialog.present { _ in
                FTPickSheet("신고 사유를 선택해 주세요", items: reasons.map { (id: $0, title: $0) }) { reason in
                    Task {
                        do {
                            try await send(review, pro: pro, reason: reason)
                            FTHaptic.success()
                            FTToast.show("신고가 접수되었어요. 확인 후 조치할게요")
                        } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
                    }
                }
            }
        }
    }
    private static func send(_ review: FTReview, pro: String, reason: String) async throws {
        guard !FTAPI.isMock else { return }
        let me = FTSession.shared.user
        try await FTAPI.form(FTAPI.webBase + "/api/inquiry", fields: [
            "company": "프리티풀 앱", "name": me?.name.isEmpty == false ? me!.name : "앱 회원", "phone": me?.phone ?? "-", "email": me?.email ?? "",
            "type": "리뷰 신고", "requestId": "review-\(UUID().uuidString.prefix(24))",
            "message": "신고 사유: \(reason)\n사회자: \(pro)\n리뷰 번호: \(review.id)\n리뷰 글: \(review.text.prefix(300))",
        ])
    }
}

/// 리뷰 줄 오른쪽 ⋯
struct ProReviewMenu: View {
    let review: FTReview
    let pro: String
    let onHide: () -> Void
    var body: some View {
        Menu {
            ForEach(ProReviewGuard.menu(review, pro: pro, onHide: onHide)) { item in
                Button(role: item.danger ? .destructive : nil, action: item.action) { Label(item.title, systemImage: item.symbol ?? "circle") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ftMute).frame(width: 32, height: 28).contentShape(Rectangle())
        }
        .accessibilityLabel("리뷰 메뉴")
    }
}
